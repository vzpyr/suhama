#include "platform_channels.h"

#include <glib.h>

#include <algorithm>
#include <cstdint>
#include <string>
#include <thread>
#include <vector>

#include "../../native/waifu2x_engine.h"

namespace {

struct UpscaleReply {
  FlMethodCall* call = nullptr;
  bool ok = false;
  std::vector<uint8_t> data;
  std::string error;
};

struct BoolReply {
  FlMethodCall* call = nullptr;
  bool ok = false;
  std::string error;
};

std::string string_arg(FlValue* map, const gchar* key) {
  FlValue* value = fl_value_lookup_string(map, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_STRING) {
    return std::string();
  }
  return std::string(fl_value_get_string(value));
}

int int_arg(FlValue* map, const gchar* key, int fallback) {
  FlValue* value = fl_value_lookup_string(map, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_INT) {
    return fallback;
  }
  return static_cast<int>(fl_value_get_int(value));
}

std::vector<uint8_t> bytes_arg(FlValue* map, const gchar* key) {
  FlValue* value = fl_value_lookup_string(map, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_UINT8_LIST) {
    return std::vector<uint8_t>();
  }
  const size_t length = fl_value_get_length(value);
  const uint8_t* bytes = fl_value_get_uint8_list(value);
  if (bytes == nullptr || length == 0) {
    return std::vector<uint8_t>();
  }
  return std::vector<uint8_t>(bytes, bytes + length);
}

std::string sanitize_file_name(const std::string& raw) {
  const size_t separator = raw.find_last_of("/\\");
  const std::string name =
      separator == std::string::npos ? raw : raw.substr(separator + 1);
  if (name.empty() || name == "." || name == "..") {
    return std::string();
  }
  return name;
}

gboolean deliver_upscale_reply(gpointer user_data) {
  auto* reply = static_cast<UpscaleReply*>(user_data);
  if (reply->ok) {
    g_autoptr(FlValue) value = fl_value_new_uint8_list(
        reply->data.data(),
        reply->data.size());
    g_autoptr(GError) error = nullptr;
    fl_method_call_respond_success(reply->call, value, &error);
  } else if (!reply->error.empty()) {
    g_autoptr(GError) error = nullptr;
    fl_method_call_respond_error(
        reply->call,
        "UPSCALE_FAILED",
        reply->error.c_str(),
        nullptr,
        &error);
  } else {
    g_autoptr(FlValue) value = fl_value_new_bool(false);
    g_autoptr(GError) error = nullptr;
    fl_method_call_respond_success(reply->call, value, &error);
  }
  g_object_unref(reply->call);
  delete reply;
  return G_SOURCE_REMOVE;
}

gboolean deliver_bool_reply(gpointer user_data) {
  auto* reply = static_cast<BoolReply*>(user_data);
  if (reply->ok) {
    g_autoptr(FlValue) value = fl_value_new_bool(true);
    g_autoptr(GError) error = nullptr;
    fl_method_call_respond_success(reply->call, value, &error);
  } else {
    g_autoptr(GError) error = nullptr;
    fl_method_call_respond_error(
        reply->call,
        "UPSCALE_FAILED",
        reply->error.c_str(),
        nullptr,
        &error);
  }
  g_object_unref(reply->call);
  delete reply;
  return G_SOURCE_REMOVE;
}

void handle_gallery_call(
    FlMethodChannel* channel,
    FlMethodCall* method_call,
    gpointer user_data) {
  const gchar* method = fl_method_call_get_name(method_call);
  if (g_strcmp0(method, "saveImage") != 0) {
    fl_method_call_respond_not_implemented(method_call, nullptr);
    return;
  }
  FlValue* args = fl_method_call_get_args(method_call);
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    fl_method_call_respond_error(
        method_call,
        "INVALID_ARGS",
        "Missing image data or file name",
        nullptr,
        nullptr);
    return;
  }
  const std::vector<uint8_t> bytes = bytes_arg(args, "bytes");
  const std::string file_name =
      sanitize_file_name(string_arg(args, "fileName"));
  if (bytes.empty() || file_name.empty()) {
    fl_method_call_respond_error(
        method_call,
        "INVALID_ARGS",
        "Missing image data or file name",
        nullptr,
        nullptr);
    return;
  }
  const gchar* pictures = g_get_user_special_dir(G_USER_DIRECTORY_PICTURES);
  g_autofree gchar* base_dir = pictures != nullptr && pictures[0] != '\0'
                                   ? g_strdup(pictures)
                                   : g_build_filename(g_get_home_dir(),
                                                      "Pictures", nullptr);
  g_autofree gchar* suhama_dir =
      g_build_filename(base_dir, "Suhama", nullptr);
  if (g_mkdir_with_parents(suhama_dir, 0755) != 0) {
    fl_method_call_respond_error(
        method_call,
        "SAVE_FAILED",
        "Could not create gallery directory",
        nullptr,
        nullptr);
    return;
  }
  g_autofree gchar* path =
      g_build_filename(suhama_dir, file_name.c_str(), nullptr);
  g_autoptr(GError) error = nullptr;
  if (!g_file_set_contents(
          path,
          reinterpret_cast<const gchar*>(bytes.data()),
          static_cast<gssize>(bytes.size()),
          &error)) {
    fl_method_call_respond_error(
        method_call,
        "SAVE_FAILED",
        error != nullptr ? error->message : "Failed to save image",
        nullptr,
        nullptr);
    return;
  }
  g_autoptr(FlValue) result = fl_value_new_bool(true);
  fl_method_call_respond_success(method_call, result, nullptr);
}

void handle_upscaler_call(
    FlMethodChannel* channel,
    FlMethodCall* method_call,
    gpointer user_data) {
  const gchar* method = fl_method_call_get_name(method_call);
  if (g_strcmp0(method, "releaseModel") == 0) {
    auto* reply = new BoolReply();
    reply->call = FL_METHOD_CALL(g_object_ref(method_call));
    std::thread([reply]() {
      suhama::ReleaseUpscaleModel();
      reply->ok = true;
      g_idle_add(deliver_bool_reply, reply);
    }).detach();
    return;
  }
  if (g_strcmp0(method, "upscaleImage") != 0) {
    fl_method_call_respond_not_implemented(method_call, nullptr);
    return;
  }
  FlValue* args = fl_method_call_get_args(method_call);
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    fl_method_call_respond_error(
        method_call,
        "INVALID_ARGS",
        "Missing upscaler arguments",
        nullptr,
        nullptr);
    return;
  }
  std::vector<uint8_t> pixels = bytes_arg(args, "pixels");
  const int width = int_arg(args, "width", 0);
  const int height = int_arg(args, "height", 0);
  const std::string param_path = string_arg(args, "paramPath");
  const std::string bin_path = string_arg(args, "binPath");
  const int prepadding = int_arg(args, "prepadding", 18);
  const int tile_size = int_arg(args, "tileSize", 256);
  if (pixels.empty() || width <= 0 || height <= 0 || param_path.empty() ||
      bin_path.empty()) {
    g_autoptr(FlValue) value = fl_value_new_bool(false);
    fl_method_call_respond_success(method_call, value, nullptr);
    return;
  }
  auto* reply = new UpscaleReply();
  reply->call = FL_METHOD_CALL(g_object_ref(method_call));
  std::thread([reply,
                pixels = std::move(pixels),
                width,
                height,
                param_path,
                bin_path,
                prepadding,
                tile_size]() {
    std::string error;
    std::vector<uint8_t> output;
    const bool ok = suhama::UpscaleRgba(
        pixels,
        width,
        height,
        param_path,
        bin_path,
        prepadding,
        tile_size,
        &output,
        &error);
    reply->ok = ok;
    reply->data = std::move(output);
    reply->error = std::move(error);
    g_idle_add(deliver_upscale_reply, reply);
  }).detach();
}

FlMethodChannel* g_gallery_channel = nullptr;
FlMethodChannel* g_upscaler_channel = nullptr;

}

void suhama_register_platform_channels(FlView* view) {
  FlBinaryMessenger* messenger =
      fl_engine_get_binary_messenger(fl_view_get_engine(view));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  if (g_gallery_channel == nullptr) {
    g_gallery_channel = fl_method_channel_new(
        messenger,
        "com.vzpyr.suhama/gallery",
        FL_METHOD_CODEC(codec));
    fl_method_channel_set_method_call_handler(
        g_gallery_channel,
        handle_gallery_call,
        nullptr,
        nullptr);
  }
  if (g_upscaler_channel == nullptr) {
    g_upscaler_channel = fl_method_channel_new(
        messenger,
        "com.vzpyr.suhama/upscaler",
        FL_METHOD_CODEC(codec));
    fl_method_channel_set_method_call_handler(
        g_upscaler_channel,
        handle_upscaler_call,
        nullptr,
        nullptr);
  }
}
