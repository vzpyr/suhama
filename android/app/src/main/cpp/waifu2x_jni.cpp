#include <android/bitmap.h>
#include <android/log.h>
#include <jni.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <mutex>
#include <string>
#include <vector>

#include "cpu.h"
#include "gpu.h"
#include "net.h"

#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "SuhamaUpscaler", __VA_ARGS__)

namespace {

std::mutex g_mutex;
ncnn::Net* g_net = nullptr;
ncnn::VulkanDevice* g_vkdev = nullptr;
bool g_gpu_initialized = false;
std::string g_param_path;
std::string g_bin_path;
int g_prepadding = 18;

bool is_powervr_device(ncnn::VulkanDevice* dev) {
    if (dev == nullptr) {
        return false;
    }
    if (dev->info.vendor_id() == 0x1010) {
        return true;
    }
    const char* name = dev->info.device_name();
    if (name == nullptr) {
        return false;
    }
    std::string lower(name);
    for (char& ch : lower) {
        if (ch >= 'A' && ch <= 'Z') {
            ch = static_cast<char>(ch - 'A' + 'a');
        }
    }
    return lower.find("powervr") != std::string::npos ||
           lower.find("imagination") != std::string::npos;
}

void ensure_gpu() {
    if (g_gpu_initialized) {
        return;
    }
    g_gpu_initialized = true;
    ncnn::create_gpu_instance();
    const int gpu_count = ncnn::get_gpu_count();
    if (gpu_count > 0) {
        const int gpu_index = ncnn::get_default_gpu_index();
        ncnn::VulkanDevice* dev = ncnn::get_gpu_device(gpu_index);
        if (dev != nullptr) {
            g_vkdev = is_powervr_device(dev) ? nullptr : dev;
        }
    } else {
        g_vkdev = nullptr;
    }
}

void release_model_locked() {
    if (g_net != nullptr) {
        delete g_net;
        g_net = nullptr;
    }
    g_param_path.clear();
    g_bin_path.clear();
}

bool ensure_model_locked(const std::string& param_path, const std::string& bin_path, int prepadding) {
    if (g_net != nullptr && g_param_path == param_path && g_bin_path == bin_path && g_prepadding == prepadding) {
        return true;
    }
    release_model_locked();
    ensure_gpu();

    ncnn::Net* net = new ncnn::Net();
    net->opt.use_vulkan_compute = (g_vkdev != nullptr);
    net->opt.use_fp16_packed = true;
    net->opt.use_fp16_storage = true;
    net->opt.use_fp16_arithmetic = (g_vkdev == nullptr);
    net->opt.use_int8_storage = false;
    net->opt.openmp_blocktime = 0;
    if (g_vkdev == nullptr) {
        ncnn::set_cpu_powersave(2);
        net->opt.num_threads = std::max(1, std::min(4, ncnn::get_big_cpu_count()));
    } else {
        net->opt.num_threads = std::max(1, std::min(4, ncnn::get_big_cpu_count()));
        net->set_vulkan_device(g_vkdev);
    }
    if (net->load_param(param_path.c_str()) != 0 || net->load_model(bin_path.c_str()) != 0) {
        LOGE("failed to load ncnn model param=%s bin=%s", param_path.c_str(), bin_path.c_str());
        delete net;
        return false;
    }
    g_net = net;
    g_param_path = param_path;
    g_bin_path = bin_path;
    g_prepadding = prepadding;
    return true;
}

std::string jstring_to_string(JNIEnv* env, jstring value) {
    const char* chars = env->GetStringUTFChars(value, nullptr);
    if (chars == nullptr) {
        return "";
    }
    std::string out(chars);
    env->ReleaseStringUTFChars(value, chars);
    return out;
}

}

extern "C" JNIEXPORT void JNICALL
Java_com_vzpyr_suhama_MangaUpscaler_nativeReleaseModel(JNIEnv*, jobject) {
    std::lock_guard<std::mutex> guard(g_mutex);
    release_model_locked();
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_vzpyr_suhama_MangaUpscaler_nativeUpscaleBitmap(
    JNIEnv* env,
    jobject,
    jobject src_bitmap,
    jobject dst_bitmap,
    jstring j_param_path,
    jstring j_bin_path,
    jint prepadding,
    jint tile_size
) {
    const std::string param_path = jstring_to_string(env, j_param_path);
    const std::string bin_path = jstring_to_string(env, j_bin_path);
    if (param_path.empty() || bin_path.empty()) {
        return JNI_FALSE;
    }

    AndroidBitmapInfo src_info{};
    AndroidBitmapInfo dst_info{};
    if (AndroidBitmap_getInfo(env, src_bitmap, &src_info) != ANDROID_BITMAP_RESULT_SUCCESS ||
        AndroidBitmap_getInfo(env, dst_bitmap, &dst_info) != ANDROID_BITMAP_RESULT_SUCCESS) {
        return JNI_FALSE;
    }
    if (src_info.format != ANDROID_BITMAP_FORMAT_RGBA_8888 ||
        dst_info.format != ANDROID_BITMAP_FORMAT_RGBA_8888) {
        return JNI_FALSE;
    }

    const int w = static_cast<int>(src_info.width);
    const int h = static_cast<int>(src_info.height);
    constexpr int scale = 2;
    if (static_cast<int>(dst_info.width) != w * scale ||
        static_cast<int>(dst_info.height) != h * scale) {
        return JNI_FALSE;
    }

    void* src_pixels_raw = nullptr;
    void* dst_pixels_raw = nullptr;
    if (AndroidBitmap_lockPixels(env, src_bitmap, &src_pixels_raw) != ANDROID_BITMAP_RESULT_SUCCESS) {
        return JNI_FALSE;
    }
    if (AndroidBitmap_lockPixels(env, dst_bitmap, &dst_pixels_raw) != ANDROID_BITMAP_RESULT_SUCCESS) {
        AndroidBitmap_unlockPixels(env, src_bitmap);
        return JNI_FALSE;
    }

    bool ok = false;
    {
        std::lock_guard<std::mutex> guard(g_mutex);
        if (ensure_model_locked(param_path, bin_path, prepadding)) {
            const uint8_t* src_bytes = static_cast<const uint8_t*>(src_pixels_raw);
            uint8_t* dst_bytes = static_cast<uint8_t*>(dst_pixels_raw);
            const int src_stride = static_cast<int>(src_info.stride);
            const int dst_stride = static_cast<int>(dst_info.stride);
            const int pad = static_cast<int>(prepadding);
            const int safe_tile = std::max(64, (static_cast<int>(tile_size) / 4) * 4);
            const int in_size = safe_tile + pad * 2;

            ncnn::Mat in_tile(in_size, in_size, 3);
            const float inv255 = 1.0f / 255.0f;

            ok = true;
            for (int y = 0; y < h && ok; y += safe_tile) {
                const int valid_h = std::min(safe_tile, h - y);
                for (int x = 0; x < w && ok; x += safe_tile) {
                    const int valid_w = std::min(safe_tile, w - x);

                    float* r_ptr = in_tile.channel(0);
                    float* g_ptr = in_tile.channel(1);
                    float* b_ptr = in_tile.channel(2);
                    for (int ty = 0; ty < in_size; ++ty) {
                        const int sy = std::clamp(y + ty - pad, 0, h - 1);
                        const uint8_t* row = src_bytes + sy * src_stride;
                        const int dst_row = ty * in_size;
                        for (int tx = 0; tx < in_size; ++tx) {
                            const int sx = std::clamp(x + tx - pad, 0, w - 1);
                            const uint8_t* px = row + sx * 4;
                            const int idx = dst_row + tx;
                            r_ptr[idx] = px[0] * inv255;
                            g_ptr[idx] = px[1] * inv255;
                            b_ptr[idx] = px[2] * inv255;
                        }
                    }

                    ncnn::Extractor ex = g_net->create_extractor();
                    ex.set_light_mode(true);
                    ex.input("Input1", in_tile);
                    ncnn::Mat out_tile;
                    if (ex.extract("Eltwise4", out_tile) != 0 ||
                        out_tile.c < 3 || out_tile.w <= 0 || out_tile.h <= 0) {
                        LOGE("ncnn extract failed at tile (%d,%d)", x, y);
                        ok = false;
                        break;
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
                        uint8_t* dst_row = dst_bytes + (y * scale + oy) * dst_stride + (x * scale) * 4;
                        for (int ox = 0; ox < copy_w; ++ox) {
                            const int r = static_cast<int>(or_ptr[ox] * 255.0f + 0.5f);
                            const int g = static_cast<int>(og_ptr[ox] * 255.0f + 0.5f);
                            const int b = static_cast<int>(ob_ptr[ox] * 255.0f + 0.5f);
                            dst_row[ox * 4 + 0] = static_cast<uint8_t>(std::clamp(r, 0, 255));
                            dst_row[ox * 4 + 1] = static_cast<uint8_t>(std::clamp(g, 0, 255));
                            dst_row[ox * 4 + 2] = static_cast<uint8_t>(std::clamp(b, 0, 255));
                            dst_row[ox * 4 + 3] = 255;
                        }
                    }
                }
            }
        }
    }

    AndroidBitmap_unlockPixels(env, dst_bitmap);
    AndroidBitmap_unlockPixels(env, src_bitmap);
    return ok ? JNI_TRUE : JNI_FALSE;
}
