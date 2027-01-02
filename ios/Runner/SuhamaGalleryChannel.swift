import Flutter
import Photos
import UIKit

final class SuhamaGalleryChannel: NSObject {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.vzpyr.suhama/gallery",
      binaryMessenger: messenger
    )
    let instance = SuhamaGalleryChannel()
    channel.setMethodCallHandler { call, result in
      instance.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard call.method == "saveImage" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard
      let arguments = call.arguments as? [String: Any],
      let typedData = arguments["bytes"] as? FlutterStandardTypedData,
      let fileName = arguments["fileName"] as? String,
      !fileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else {
      result(
        FlutterError(
          code: "INVALID_ARGS",
          message: "Missing image data or file name",
          details: nil
        )
      )
      return
    }
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      guard status == .authorized || status == .limited else {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "PERMISSION_DENIED",
              message: "Photo access denied",
              details: nil
            )
          )
        }
        return
      }
      self.save(data: typedData.data, fileName: fileName, result: result)
    }
  }

  private func save(data: Data, fileName: String, result: @escaping FlutterResult) {
    PHPhotoLibrary.shared().performChanges({
      let request = PHAssetCreationRequest.forAsset()
      let options = PHAssetResourceCreationOptions()
      options.originalFilename = fileName
      request.addResource(with: .photo, data: data, options: options)
    }) { success, error in
      DispatchQueue.main.async {
        if success {
          result(true)
        } else {
          result(
            FlutterError(
              code: "SAVE_FAILED",
              message: error?.localizedDescription ?? "Failed to save image",
              details: nil
            )
          )
        }
      }
    }
  }
}
