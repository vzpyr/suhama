#include "platform_channels.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>
#include <flutter/standard_method_codec.h>
#include <knownfolders.h>
#include <shlobj.h>
#include <windows.h>

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <exception>
#include <filesystem>
#include <fstream>
#include <memory>
#include <string>
#include <thread>
#include <vector>

#include "waifu2x_engine.h"

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;
using flutter::MethodCall;
using flutter::MethodChannel;
using flutter::MethodResult;

std::string StringArg(const EncodableMap& map, const char* key) {
  const auto it = map.find(EncodableValue(key));
  if (it == map.end() || !std::holds_alternative<std::string>(it->second)) {
    return std::string();
  }
  return std::get<std::string>(it->second);
}

int IntArg(const EncodableMap& map, const char* key, int fallback) {
  const auto it = map.find(EncodableValue(key));
  if (it == map.end()) {
    return fallback;
  }
  if (std::holds_alternative<int32_t>(it->second)) {
    return static_cast<int>(std::get<int32_t>(it->second));
  }
  if (std::holds_alternative<int64_t>(it->second)) {
    return static_cast<int>(std::get<int64_t>(it->second));
  }
  return fallback;
}

std::vector<uint8_t> BytesArg(const EncodableMap& map, const char* key) {
  const auto it = map.find(EncodableValue(key));
  if (it == map.end() ||
      !std::holds_alternative<std::vector<uint8_t>>(it->second)) {
    return std::vector<uint8_t>();
  }
  return std::get<std::vector<uint8_t>>(it->second);
}

std::string SanitizeFileName(const std::string& raw) {
  const size_t separator = raw.find_last_of("/\\");
  const std::string name =
      separator == std::string::npos ? raw : raw.substr(separator + 1);
  if (name.empty() || name == "." || name == "..") {
    return std::string();
  }
  return name;
}

std::filesystem::path PicturesDirectory() {
  PWSTR raw_path = nullptr;
  if (SUCCEEDED(::SHGetKnownFolderPath(
          FOLDERID_Pictures,
          0,
          nullptr,
          &raw_path)) &&
      raw_path != nullptr) {
    std::filesystem::path path(raw_path);
    ::CoTaskMemFree(raw_path);
    return path;
  }
  if (raw_path != nullptr) {
    ::CoTaskMemFree(raw_path);
  }
  wchar_t* profile = nullptr;
  size_t length = 0;
  if (_wdupenv_s(&profile, &length, L"USERPROFILE") == 0 &&
      profile != nullptr) {
    std::filesystem::path path(profile);
    std::free(profile);
    return path / L"Pictures";
  }
  return std::filesystem::current_path();
}

void HandleGalleryCall(
    const MethodCall<EncodableValue>& method_call,
    std::unique_ptr<MethodResult<EncodableValue>> result) {
  if (method_call.method_name() != "saveImage") {
    result->NotImplemented();
    return;
  }
  const auto* arguments =
      std::get_if<EncodableMap>(method_call.arguments());
  if (arguments == nullptr) {
    result->Error("INVALID_ARGS", "Missing image data or file name");
    return;
  }
  const std::vector<uint8_t> bytes = BytesArg(*arguments, "bytes");
  const std::string file_name =
      SanitizeFileName(StringArg(*arguments, "fileName"));
  if (bytes.empty() || file_name.empty()) {
    result->Error("INVALID_ARGS", "Missing image data or file name");
    return;
  }
  try {
    const std::filesystem::path directory =
        PicturesDirectory() / L"Suhama";
    std::filesystem::create_directories(directory);
    const std::filesystem::path target = directory / file_name;
    std::ofstream stream(target, std::ios::binary | std::ios::trunc);
    if (!stream) {
      result->Error("SAVE_FAILED", "Could not create gallery output stream");
      return;
    }
    stream.write(
        reinterpret_cast<const char*>(bytes.data()),
        static_cast<std::streamsize>(bytes.size()));
    stream.flush();
    if (!stream) {
      result->Error("SAVE_FAILED", "Failed to save image");
      return;
    }
    result->Success(EncodableValue(true));
  } catch (const std::exception& error) {
    result->Error("SAVE_FAILED", error.what());
  }
}

void HandleUpscalerCall(
    flutter::FlutterEngine* engine,
    const MethodCall<EncodableValue>& method_call,
    std::unique_ptr<MethodResult<EncodableValue>> result) {
  if (method_call.method_name() == "releaseModel") {
    std::shared_ptr<MethodResult<EncodableValue>> shared_result(
        result.release());
    std::thread([engine, shared_result]() {
      suhama::ReleaseUpscaleModel();
      engine->PostPlatformThreadTask([shared_result]() {
        shared_result->Success(EncodableValue(true));
      });
    }).detach();
    return;
  }
  if (method_call.method_name() != "upscaleImage") {
    result->NotImplemented();
    return;
  }
  const auto* arguments =
      std::get_if<EncodableMap>(method_call.arguments());
  if (arguments == nullptr) {
    result->Error("INVALID_ARGS", "Missing upscaler arguments");
    return;
  }
  std::vector<uint8_t> pixels = BytesArg(*arguments, "pixels");
  const int width = IntArg(*arguments, "width", 0);
  const int height = IntArg(*arguments, "height", 0);
  const std::string param_path = StringArg(*arguments, "paramPath");
  const std::string bin_path = StringArg(*arguments, "binPath");
  const int prepadding = IntArg(*arguments, "prepadding", 18);
  const int tile_size = IntArg(*arguments, "tileSize", 256);
  if (pixels.empty() || width <= 0 || height <= 0 || param_path.empty() ||
      bin_path.empty()) {
    result->Success(EncodableValue(false));
    return;
  }
  std::shared_ptr<MethodResult<EncodableValue>> shared_result(result.release());
  std::thread([engine,
               shared_result,
               pixels = std::move(pixels),
               width,
               height,
               param_path,
               bin_path,
               prepadding,
               tile_size]() mutable {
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
    engine->PostPlatformThreadTask(
        [shared_result,
         ok,
         output = std::move(output),
         error]() {
          if (ok) {
            shared_result->Success(EncodableValue(output));
          } else if (!error.empty()) {
            shared_result->Error("UPSCALE_FAILED", error);
          } else {
            shared_result->Success(EncodableValue(false));
          }
        });
  }).detach();
}

std::unique_ptr<MethodChannel<EncodableValue>> g_gallery_channel;
std::unique_ptr<MethodChannel<EncodableValue>> g_upscaler_channel;
flutter::FlutterEngine* g_engine = nullptr;

}

void suhama_register_platform_channels(flutter::FlutterEngine* engine) {
  if (g_gallery_channel != nullptr) {
    return;
  }
  g_engine = engine;
  const auto* codec = &flutter::StandardMethodCodec::GetInstance();
  g_gallery_channel = std::make_unique<MethodChannel<EncodableValue>>(
      engine->messenger(),
      "com.vzpyr.suhama/gallery",
      codec);
  g_gallery_channel->SetMethodCallHandler(
      [](const MethodCall<EncodableValue>& call,
         std::unique_ptr<MethodResult<EncodableValue>> result) {
        HandleGalleryCall(call, std::move(result));
      });
  g_upscaler_channel = std::make_unique<MethodChannel<EncodableValue>>(
      engine->messenger(),
      "com.vzpyr.suhama/upscaler",
      codec);
  g_upscaler_channel->SetMethodCallHandler(
      [](const MethodCall<EncodableValue>& call,
         std::unique_ptr<MethodResult<EncodableValue>> result) {
        HandleUpscalerCall(g_engine, call, std::move(result));
      });
}
