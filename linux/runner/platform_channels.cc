#include "platform_channels.h"

#include <glib.h>

#include <algorithm>
#include <cstdint>
#include <string>
#include <thread>
#include <vector>

#include "../../native/waifu2x_engine.h"
#include "mpris_service.h"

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

FlMethodChannel* g_gallery_channel = nullptr;
FlMethodChannel* g_upscaler_channel = nullptr;
FlMethodChannel* g_mpris_channel = nullptr;
FlEventChannel* g_mpris_event_channel = nullptr;
bool g_mpris_listening = false;

std::string string_arg(FlValue* map, const gchar* key) {
  FlValue* value = fl_value_lookup_string(map, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_STRING) {
    return std::string();
  }
  return std::string(fl_value_get_string(value));
}

bool has_arg(FlValue* map, const gchar* key) {
  FlValue* value = fl_value_lookup_string(map, key);
  return value != nullptr && fl_value_get_type(value) != FL_VALUE_TYPE_NULL;
}

int int_arg(FlValue* map, const gchar* key, int fallback) {
  FlValue* value = fl_value_lookup_string(map, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_INT) {
    return fallback;
  }
  return static_cast<int>(fl_value_get_int(value));
}

int64_t int64_arg(FlValue* map, const gchar* key, int64_t fallback) {
  FlValue* value = fl_value_lookup_string(map, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_INT) {
    return fallback;
  }
  return fl_value_get_int(value);
}

double double_arg(FlValue* map, const gchar* key, double fallback) {
  FlValue* value = fl_value_lookup_string(map, key);
  if (value == nullptr) {
    return fallback;
  }
  if (fl_value_get_type(value) == FL_VALUE_TYPE_FLOAT) {
    return fl_value_get_float(value);
  }
  if (fl_value_get_type(value) == FL_VALUE_TYPE_INT) {
    return static_cast<double>(fl_value_get_int(value));
  }
  return fallback;
}

bool bool_arg(FlValue* map, const gchar* key, bool fallback) {
  FlValue* value = fl_value_lookup_string(map, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_BOOL) {
    return fallback;
  }
  return fl_value_get_bool(value);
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

void send_mpris_command(const MprisCommand& command) {
  if (!g_mpris_listening || g_mpris_event_channel == nullptr) {
    return;
  }
  g_autoptr(FlValue) map = fl_value_new_map();
  switch (command.kind) {
    case MprisCommandKind::kPlay:
      fl_value_set_string_take(map, "event", fl_value_new_string("play"));
      break;
    case MprisCommandKind::kPause:
      fl_value_set_string_take(map, "event", fl_value_new_string("pause"));
      break;
    case MprisCommandKind::kPlayPause:
      fl_value_set_string_take(map, "event", fl_value_new_string("playPause"));
      break;
    case MprisCommandKind::kStop:
      fl_value_set_string_take(map, "event", fl_value_new_string("stop"));
      break;
    case MprisCommandKind::kNext:
      fl_value_set_string_take(map, "event", fl_value_new_string("next"));
      break;
    case MprisCommandKind::kPrevious:
      fl_value_set_string_take(map, "event", fl_value_new_string("previous"));
      break;
    case MprisCommandKind::kSeek:
      fl_value_set_string_take(map, "event", fl_value_new_string("seek"));
      fl_value_set_string_take(
          map,
          "offsetUs",
          fl_value_new_int(command.value_i64));
      break;
    case MprisCommandKind::kSetPosition:
      fl_value_set_string_take(
          map,
          "event",
          fl_value_new_string("setPosition"));
      fl_value_set_string_take(
          map,
          "positionUs",
          fl_value_new_int(command.value_i64));
      break;
    case MprisCommandKind::kSetVolume:
      fl_value_set_string_take(map, "event", fl_value_new_string("setVolume"));
      fl_value_set_string_take(
          map,
          "volume",
          fl_value_new_float(command.value_f64));
      break;
    case MprisCommandKind::kSetRate:
      fl_value_set_string_take(map, "event", fl_value_new_string("setRate"));
      fl_value_set_string_take(
          map,
          "rate",
          fl_value_new_float(command.value_f64));
      break;
  }
  g_autoptr(GError) error = nullptr;
  fl_event_channel_send(g_mpris_event_channel, map, nullptr, &error);
}

FlMethodErrorResponse* on_mpris_listen(
    FlEventChannel* channel,
    FlValue* args,
    gpointer user_data) {
  g_mpris_listening = true;
  return nullptr;
}

FlMethodErrorResponse* on_mpris_cancel(
    FlEventChannel* channel,
    FlValue* args,
    gpointer user_data) {
  g_mpris_listening = false;
  return nullptr;
}

void handle_mpris_call(
    FlMethodChannel* channel,
    FlMethodCall* method_call,
    gpointer user_data) {
  const gchar* method = fl_method_call_get_name(method_call);
  if (g_strcmp0(method, "activate") == 0) {
    suhama_mpris_activate();
    g_autoptr(FlValue) result = fl_value_new_bool(true);
    fl_method_call_respond_success(method_call, result, nullptr);
    return;
  }
  if (g_strcmp0(method, "deactivate") == 0) {
    suhama_mpris_deactivate();
    g_autoptr(FlValue) result = fl_value_new_bool(true);
    fl_method_call_respond_success(method_call, result, nullptr);
    return;
  }
  if (g_strcmp0(method, "seeked") == 0) {
    FlValue* args = fl_method_call_get_args(method_call);
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      suhama_mpris_seeked(int64_arg(args, "positionUs", 0));
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  if (g_strcmp0(method, "update") == 0) {
    FlValue* args = fl_method_call_get_args(method_call);
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      MprisStateUpdate update;
      update.has_playback_status = has_arg(args, "playbackStatus");
      if (update.has_playback_status) {
        update.playback_status = string_arg(args, "playbackStatus");
      }
      update.has_position = has_arg(args, "positionUs");
      if (update.has_position) {
        update.position_us = int64_arg(args, "positionUs", 0);
      }
      update.has_rate = has_arg(args, "rate");
      if (update.has_rate) {
        update.rate = double_arg(args, "rate", 1.0);
      }
      update.has_volume = has_arg(args, "volume");
      if (update.has_volume) {
        update.volume = double_arg(args, "volume", 1.0);
      }
      update.can_go_next = bool_arg(args, "canGoNext", false);
      update.can_go_previous = bool_arg(args, "canGoPrevious", false);
      update.can_play = bool_arg(args, "canPlay", true);
      update.can_pause = bool_arg(args, "canPause", true);
      update.can_seek = bool_arg(args, "canSeek", true);
      update.has_metadata =
          has_arg(args, "trackId") || has_arg(args, "title") ||
          has_arg(args, "artist") || has_arg(args, "artUrl") ||
          has_arg(args, "durationUs");
      if (update.has_metadata) {
        update.metadata.track_id = string_arg(args, "trackId");
        update.metadata.title = string_arg(args, "title");
        update.metadata.artist = string_arg(args, "artist");
        update.metadata.art_url = string_arg(args, "artUrl");
        update.metadata.duration_us = int64_arg(args, "durationUs", 0);
      }
      suhama_mpris_update(update);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  fl_method_call_respond_not_implemented(method_call, nullptr);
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

}

void suhama_register_platform_channels(FlView* view, GApplication* application) {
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
  if (g_mpris_event_channel == nullptr) {
    g_mpris_event_channel = fl_event_channel_new(
        messenger,
        "com.vzpyr.suhama/mpris/events",
        FL_METHOD_CODEC(codec));
    fl_event_channel_set_stream_handlers(
        g_mpris_event_channel,
        on_mpris_listen,
        on_mpris_cancel,
        nullptr,
        nullptr);
  }
  if (g_mpris_channel == nullptr) {
    suhama_mpris_init(application, send_mpris_command);
    g_mpris_channel = fl_method_channel_new(
        messenger,
        "com.vzpyr.suhama/mpris",
        FL_METHOD_CODEC(codec));
    fl_method_channel_set_method_call_handler(
        g_mpris_channel,
        handle_mpris_call,
        nullptr,
        nullptr);
  }
}

void suhama_shutdown_platform_channels() {
  g_mpris_listening = false;
  suhama_mpris_shutdown();
}
