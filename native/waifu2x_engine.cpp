#include "waifu2x_engine.h"

#include <algorithm>
#include <mutex>

#if defined(__APPLE__)
#include "ncnn/cpu.h"
#include "ncnn/net.h"
#else
#include "cpu.h"
#include "gpu.h"
#include "net.h"
#endif

namespace {

std::mutex g_mutex;
ncnn::Net* g_net = nullptr;
std::string g_param_path;
std::string g_bin_path;
int g_prepadding = 0;

void release_model_locked() {
  if (g_net != nullptr) {
    delete g_net;
    g_net = nullptr;
  }
  g_param_path.clear();
  g_bin_path.clear();
}

bool ensure_model_locked(
    const std::string& param_path,
    const std::string& bin_path,
    int prepadding,
    std::string* error) {
  if (g_net != nullptr && g_param_path == param_path &&
      g_bin_path == bin_path && g_prepadding == prepadding) {
    return true;
  }
  release_model_locked();
  ncnn::Net* net = new ncnn::Net();
  bool use_vulkan = false;
#if NCNN_VULKAN
  ncnn::create_gpu_instance();
  if (ncnn::get_gpu_count() > 0) {
    const int gpu_index = ncnn::get_default_gpu_index();
    ncnn::VulkanDevice* vkdev = ncnn::get_gpu_device(gpu_index);
    if (vkdev != nullptr) {
      net->set_vulkan_device(vkdev);
      net->opt.use_vulkan_compute = true;
      use_vulkan = true;
    }
  }
#endif
  net->opt.use_fp16_packed = true;
  net->opt.use_fp16_storage = true;
#if defined(__ARM_NEON) || defined(__aarch64__)
  net->opt.use_fp16_arithmetic = true;
#else
  net->opt.use_fp16_arithmetic = use_vulkan;
#endif
  net->opt.use_int8_storage = false;
  if (!use_vulkan) {
    net->opt.openmp_blocktime = 0;
    const int big_cpus = ncnn::get_big_cpu_count();
    net->opt.num_threads = std::max(1, big_cpus > 0 ? big_cpus : ncnn::get_cpu_count());
  }
  if (net->load_param(param_path.c_str()) != 0 ||
      net->load_model(bin_path.c_str()) != 0) {
    if (error != nullptr) {
      *error = "Could not load upscaler model";
    }
    delete net;
    return false;
  }
  g_net = net;
  g_param_path = param_path;
  g_bin_path = bin_path;
  g_prepadding = prepadding;
  return true;
}

}

namespace suhama {

bool UpscaleRgba(
    const std::vector<uint8_t>& input,
    int width,
    int height,
    const std::string& param_path,
    const std::string& bin_path,
    int prepadding,
    int tile_size,
    std::vector<uint8_t>* output,
    std::string* error) {
  if (width <= 0 || height <= 0 || output == nullptr ||
      input.size() < static_cast<size_t>(width) * height * 4) {
    if (error != nullptr) {
      *error = "Invalid image data";
    }
    return false;
  }
  if (width >= 1600 || height >= 2400 ||
      static_cast<int64_t>(width) * height >= 2800000) {
    return false;
  }
  constexpr int scale = 2;
  output->assign(static_cast<size_t>(width) * scale * height * scale * 4, 0);
  std::lock_guard<std::mutex> guard(g_mutex);
  if (!ensure_model_locked(param_path, bin_path, prepadding, error)) {
    return false;
  }
  const int pad = prepadding;
  const int safe_tile = std::max(64, (tile_size / 4) * 4);
  const int in_size = safe_tile + pad * 2;
  ncnn::Mat in_tile(in_size, in_size, 3);
  const float inv255 = 1.0f / 255.0f;
  uint8_t* dst_bytes = output->data();
  const int dst_stride = width * scale * 4;
  for (int y = 0; y < height; y += safe_tile) {
    const int valid_h = std::min(safe_tile, height - y);
    for (int x = 0; x < width; x += safe_tile) {
      const int valid_w = std::min(safe_tile, width - x);
      float* r_ptr = in_tile.channel(0);
      float* g_ptr = in_tile.channel(1);
      float* b_ptr = in_tile.channel(2);
      for (int ty = 0; ty < in_size; ++ty) {
        const int sy = std::max(0, std::min(height - 1, y + ty - pad));
        const uint8_t* row = input.data() + static_cast<size_t>(sy) * width * 4;
        const int row_offset = ty * in_size;
        for (int tx = 0; tx < in_size; ++tx) {
          const int sx = std::max(0, std::min(width - 1, x + tx - pad));
          const uint8_t* px = row + static_cast<size_t>(sx) * 4;
          const int idx = row_offset + tx;
          r_ptr[idx] = px[0] * inv255;
          g_ptr[idx] = px[1] * inv255;
          b_ptr[idx] = px[2] * inv255;
        }
      }
      ncnn::Extractor ex = g_net->create_extractor();
      ex.set_light_mode(true);
      ex.input("Input1", in_tile);
      ncnn::Mat out_tile;
      if (ex.extract("Eltwise4", out_tile) != 0 || out_tile.c < 3 ||
          out_tile.w <= 0 || out_tile.h <= 0) {
        if (error != nullptr) {
          *error = "Upscaler inference failed";
        }
        return false;
      }
      const int copy_w = std::min(valid_w * scale, out_tile.w);
      const int copy_h = std::min(valid_h * scale, out_tile.h);
      const ncnn::Mat ch0 = out_tile.channel(0);
      const ncnn::Mat ch1 = out_tile.channel(1);
      const ncnn::Mat ch2 = out_tile.channel(2);
      for (int oy = 0; oy < copy_h; ++oy) {
        const float* or_ptr = ch0.row(oy);
        const float* og_ptr = ch1.row(oy);
        const float* ob_ptr = ch2.row(oy);
        uint8_t* dst_row = dst_bytes +
                           static_cast<size_t>(y * scale + oy) * dst_stride +
                           static_cast<size_t>(x * scale) * 4;
        for (int ox = 0; ox < copy_w; ++ox) {
          const int r = static_cast<int>(or_ptr[ox] * 255.0f + 0.5f);
          const int g = static_cast<int>(og_ptr[ox] * 255.0f + 0.5f);
          const int b = static_cast<int>(ob_ptr[ox] * 255.0f + 0.5f);
          dst_row[ox * 4 + 0] = static_cast<uint8_t>(std::max(0, std::min(255, r)));
          dst_row[ox * 4 + 1] = static_cast<uint8_t>(std::max(0, std::min(255, g)));
          dst_row[ox * 4 + 2] = static_cast<uint8_t>(std::max(0, std::min(255, b)));
          dst_row[ox * 4 + 3] = 255;
        }
      }
    }
  }
  return true;
}

void ReleaseUpscaleModel() {
  std::lock_guard<std::mutex> guard(g_mutex);
  release_model_locked();
}

}

