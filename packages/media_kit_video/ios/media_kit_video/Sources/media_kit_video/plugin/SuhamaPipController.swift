#if os(iOS)
  import AVFoundation
  import AVKit
  import CoreMedia
  import CoreVideo
  import Flutter
  import QuartzCore
  import UIKit

  private final class SuhamaPipDisplayView: UIView {
    override class var layerClass: AnyClass {
      AVSampleBufferDisplayLayer.self
    }

    var displayLayer: AVSampleBufferDisplayLayer {
      layer as! AVSampleBufferDisplayLayer
    }
  }

  final class SuhamaPipController: NSObject, AVPictureInPictureControllerDelegate,
    AVPictureInPictureSampleBufferPlaybackDelegate
  {
    static let shared = SuhamaPipController()

    private let lock = NSLock()
    private let frameQueue = DispatchQueue(
      label: "com.vzpyr.suhama.pip.frames",
      qos: .userInteractive
    )

    private var methodChannel: FlutterMethodChannel?
    private var eventChannel: FlutterEventChannel?
    private var eventSink: FlutterEventSink?

    private var enabled = false
    private var playing = false
    private var positionMs: Int64 = 0
    private var durationMs: Int64 = 0
    private var aspectWidth: CGFloat = 16
    private var aspectHeight: CGFloat = 9
    private var pipActive = false
    private var appActive = true
    private var lastDeliveredTime: CFTimeInterval = 0
    private var hasEnqueuedFrame = false
    private var observersInstalled = false
    private var possibleObservation: NSKeyValueObservation?
    private var pendingStart = false

    private var controller: AVPictureInPictureController?
    private var pipView: SuhamaPipDisplayView?
    private var layer: AVSampleBufferDisplayLayer?
    private var pool: CVPixelBufferPool?
    private var poolWidth = 0
    private var poolHeight = 0
    private var poolFormat: OSType = 0
    private var formatDescription: CMVideoFormatDescription?
    private var formatWidth = 0
    private var formatHeight = 0

    func register(messenger: FlutterBinaryMessenger) {
      let methodChannel = FlutterMethodChannel(
        name: "com.vzpyr.suhama/pip",
        binaryMessenger: messenger
      )
      methodChannel.setMethodCallHandler { [weak self] call, result in
        self?.handle(call, result: result)
      }
      let eventChannel = FlutterEventChannel(
        name: "com.vzpyr.suhama/pip/events",
        binaryMessenger: messenger
      )
      eventChannel.setStreamHandler(self)
      self.methodChannel = methodChannel
      self.eventChannel = eventChannel
      if !observersInstalled {
        observersInstalled = true
        NotificationCenter.default.addObserver(
          self,
          selector: #selector(appWillResignActive),
          name: UIApplication.willResignActiveNotification,
          object: nil
        )
        NotificationCenter.default.addObserver(
          self,
          selector: #selector(appDidBecomeActive),
          name: UIApplication.didBecomeActiveNotification,
          object: nil
        )
      }
    }

    func wantsFrame() -> Bool {
      lock.lock()
      defer { lock.unlock() }
      guard enabled else {
        return false
      }
      if pipActive || !appActive {
        return true
      }
      return CACurrentMediaTime() - lastDeliveredTime >= 0.25
    }

    @objc private func appWillResignActive() {
      lock.lock()
      appActive = false
      lock.unlock()
    }

    @objc private func appDidBecomeActive() {
      lock.lock()
      appActive = true
      lock.unlock()
    }

    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
      switch call.method {
      case "isSupported":
        result(AVPictureInPictureController.isPictureInPictureSupported())
      case "isInPip":
        result(controller?.isPictureInPictureActive ?? pipActive)
      case "setEnabled":
        let args = call.arguments as? [String: Any]
        let enabled = args?["enabled"] as? Bool ?? false
        let width = (args?["width"] as? NSNumber)?.doubleValue ?? 0
        let height = (args?["height"] as? NSNumber)?.doubleValue ?? 0
        setEnabled(enabled, width: width, height: height)
        result(AVPictureInPictureController.isPictureInPictureSupported())
      case "enter":
        result(startPictureInPicture())
      case "updatePlayback":
        let args = call.arguments as? [String: Any]
        let position = (args?["positionMs"] as? NSNumber)?.int64Value ?? 0
        let duration = (args?["durationMs"] as? NSNumber)?.int64Value ?? 0
        let playing = args?["playing"] as? Bool ?? false
        updatePlayback(positionMs: position, durationMs: duration, playing: playing)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    private func setEnabled(_ value: Bool, width: Double, height: Double) {
      lock.lock()
      enabled = value
      if width > 0 && height > 0 {
        aspectWidth = CGFloat(width)
        aspectHeight = CGFloat(height)
      }
      lock.unlock()
      if value {
        configureAudioSession()
        prepareIfNeeded()
        updatePipViewLayout()
        controller?.canStartPictureInPictureAutomaticallyFromInline = true
        controller?.invalidatePlaybackState()
      } else {
        pendingStart = false
        controller?.canStartPictureInPictureAutomaticallyFromInline = false
        if controller?.isPictureInPictureActive == true {
          controller?.stopPictureInPicture()
        } else {
          teardown()
        }
      }
    }

    private func startPictureInPicture() -> Bool {
      guard AVPictureInPictureController.isPictureInPictureSupported() else {
        return false
      }
      configureAudioSession()
      prepareIfNeeded()
      updatePipViewLayout()
      guard let controller else {
        return false
      }
      controller.invalidatePlaybackState()
      if controller.isPictureInPictureActive {
        return true
      }
      if controller.isPictureInPicturePossible {
        pendingStart = false
        controller.startPictureInPicture()
        return true
      }
      pendingStart = true
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
        guard let self, self.pendingStart else {
          return
        }
        self.pendingStart = false
        guard let controller = self.controller else {
          return
        }
        if controller.isPictureInPicturePossible {
          controller.startPictureInPicture()
        } else {
          self.emit([
            "event": "failed",
            "message": "Picture in picture is not ready yet",
          ])
        }
      }
      return false
    }

    private func configureAudioSession() {
      let session = AVAudioSession.sharedInstance()
      do {
        try session.setCategory(
          .playback,
          mode: .moviePlayback,
          options: []
        )
        try session.setActive(true)
      } catch {}
    }

    private func prepareIfNeeded() {
      dispatchPrecondition(condition: .onQueue(.main))
      guard let window = currentWindow() else {
        return
      }
      if let pipView {
        if pipView.superview !== window {
          window.insertSubview(pipView, at: 0)
        }
        updatePipViewLayout()
        if controller == nil {
          attachController(to: pipView.displayLayer)
        }
        return
      }
      let view = SuhamaPipDisplayView(frame: fittedFrame(in: window.bounds))
      view.isUserInteractionEnabled = false
      view.isHidden = false
      view.alpha = 1
      view.backgroundColor = .black
      view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      let displayLayer = view.displayLayer
      displayLayer.videoGravity = .resizeAspect
      displayLayer.backgroundColor = UIColor.black.cgColor
      var timebase: CMTimebase?
      if CMTimebaseCreateWithSourceClock(
        allocator: kCFAllocatorDefault,
        sourceClock: CMClockGetHostTimeClock(),
        timebaseOut: &timebase
      ) == noErr, let timebase {
        lock.lock()
        let initialPosition = positionMs
        let initialPlaying = playing
        lock.unlock()
        CMTimebaseSetTime(
          timebase,
          time: CMTime(value: max(0, initialPosition), timescale: 1000)
        )
        CMTimebaseSetRate(timebase, rate: initialPlaying ? 1 : 0)
        displayLayer.controlTimebase = timebase
      }
      window.insertSubview(view, at: 0)
      pipView = view
      lock.lock()
      layer = displayLayer
      hasEnqueuedFrame = false
      lock.unlock()
      attachController(to: displayLayer)
    }

    private func attachController(to displayLayer: AVSampleBufferDisplayLayer) {
      let source = AVPictureInPictureController.ContentSource(
        sampleBufferDisplayLayer: displayLayer,
        playbackDelegate: self
      )
      let controller = AVPictureInPictureController(contentSource: source)
      controller.delegate = self
      controller.canStartPictureInPictureAutomaticallyFromInline = enabled
      possibleObservation = controller.observe(
        \.isPictureInPicturePossible,
        options: [.new]
      ) { [weak self] pipController, _ in
        DispatchQueue.main.async {
          guard let self else {
            return
          }
          if pipController.isPictureInPicturePossible && self.pendingStart {
            self.pendingStart = false
            pipController.startPictureInPicture()
          }
        }
      }
      self.controller = controller
      controller.invalidatePlaybackState()
    }

    private func fittedFrame(in bounds: CGRect) -> CGRect {
      guard bounds.width > 0, bounds.height > 0 else {
        return CGRect(x: 0, y: 0, width: 16, height: 9)
      }
      lock.lock()
      let w = aspectWidth
      let h = aspectHeight
      lock.unlock()
      guard w > 0, h > 0 else {
        return bounds
      }
      let scale = min(bounds.width / w, bounds.height / h)
      let fittedW = max(16, w * scale)
      let fittedH = max(9, h * scale)
      return CGRect(
        x: (bounds.width - fittedW) / 2,
        y: (bounds.height - fittedH) / 2,
        width: fittedW,
        height: fittedH
      )
    }

    private func updatePipViewLayout() {
      dispatchPrecondition(condition: .onQueue(.main))
      guard let pipView, let window = pipView.superview ?? currentWindow() else {
        return
      }
      pipView.frame = fittedFrame(in: window.bounds)
      pipView.setNeedsLayout()
      pipView.layoutIfNeeded()
    }

    private func teardown() {
      dispatchPrecondition(condition: .onQueue(.main))
      pendingStart = false
      possibleObservation?.invalidate()
      possibleObservation = nil
      controller?.delegate = nil
      controller = nil
      let oldView = pipView
      pipView = nil
      lock.lock()
      let oldLayer = layer
      layer = nil
      pool = nil
      poolWidth = 0
      poolHeight = 0
      poolFormat = 0
      formatDescription = nil
      formatWidth = 0
      formatHeight = 0
      pipActive = false
      hasEnqueuedFrame = false
      lock.unlock()
      if let oldLayer {
        if #available(iOS 17.0, *) {
          oldLayer.sampleBufferRenderer.flush(removingDisplayedImage: true)
        } else {
          oldLayer.flushAndRemoveImage()
        }
      }
      oldView?.removeFromSuperview()
    }

    private func currentWindow() -> UIWindow? {
      let scenes = UIApplication.shared.connectedScenes.compactMap {
        $0 as? UIWindowScene
      }
      let orderedScenes =
        scenes.filter { $0.activationState == .foregroundActive }
        + scenes.filter { $0.activationState != .foregroundActive }
      for windowScene in orderedScenes {
        if let keyWindow = windowScene.windows.first(where: { $0.isKeyWindow }) {
          return keyWindow
        }
      }
      for windowScene in orderedScenes {
        if let window = windowScene.windows.first {
          return window
        }
      }
      return nil
    }

    private func updatePlayback(
      positionMs: Int64,
      durationMs: Int64,
      playing: Bool
    ) {
      lock.lock()
      let playingChanged = playing != self.playing
      let durationChanged = durationMs != self.durationMs
      self.positionMs = max(0, positionMs)
      self.durationMs = max(0, durationMs)
      self.playing = playing
      lock.unlock()
      if enabled && controller == nil {
        configureAudioSession()
        prepareIfNeeded()
      }
      syncTimebase(positionMs: positionMs, playing: playing)
      if playingChanged || durationChanged {
        controller?.invalidatePlaybackState()
      }
    }

    private func syncTimebase(positionMs: Int64, playing: Bool) {
      dispatchPrecondition(condition: .onQueue(.main))
      guard let timebase = layer?.controlTimebase else {
        return
      }
      CMTimebaseSetTime(
        timebase,
        time: CMTime(value: max(0, positionMs), timescale: 1000)
      )
      CMTimebaseSetRate(timebase, rate: playing ? 1 : 0)
    }

    func pushFrame(_ pixelBuffer: CVPixelBuffer) {
      lock.lock()
      guard enabled, layer != nil else {
        lock.unlock()
        return
      }
      let now = CACurrentMediaTime()
      let immediate = pipActive || !appActive
      if !immediate && now - lastDeliveredTime < 0.25 {
        lock.unlock()
        return
      }
      lastDeliveredTime = now
      let width = CVPixelBufferGetWidth(pixelBuffer)
      let height = CVPixelBufferGetHeight(pixelBuffer)
      let format = CVPixelBufferGetPixelFormatType(pixelBuffer)
      guard width > 0, height > 0 else {
        lock.unlock()
        return
      }
      if pool == nil || poolWidth != width || poolHeight != height
        || poolFormat != format
      {
        createPoolLocked(width: width, height: height, format: format)
      }
      guard let pool else {
        lock.unlock()
        return
      }
      var destination: CVPixelBuffer?
      let poolStatus = CVPixelBufferPoolCreatePixelBuffer(
        kCFAllocatorDefault,
        pool,
        &destination
      )
      guard poolStatus == kCVReturnSuccess, let destination else {
        lock.unlock()
        return
      }
      guard copyPixelBuffer(source: pixelBuffer, destination: destination) else {
        lock.unlock()
        return
      }
      if formatDescription == nil || formatWidth != width
        || formatHeight != height
      {
        var description: CMVideoFormatDescription?
        let status = CMVideoFormatDescriptionCreateForImageBuffer(
          allocator: kCFAllocatorDefault,
          imageBuffer: destination,
          formatDescriptionOut: &description
        )
        if status == noErr {
          formatDescription = description
          formatWidth = width
          formatHeight = height
        } else {
          formatDescription = nil
        }
      }
      guard let formatDescription else {
        lock.unlock()
        return
      }
      let position = positionMs
      lock.unlock()
      var timing = CMSampleTimingInfo(
        duration: CMTime(value: 1, timescale: 30),
        presentationTimeStamp: CMTime(value: position, timescale: 1000),
        decodeTimeStamp: .invalid
      )
      var sampleBuffer: CMSampleBuffer?
      let status = CMSampleBufferCreateReadyWithImageBuffer(
        allocator: kCFAllocatorDefault,
        imageBuffer: destination,
        formatDescription: formatDescription,
        sampleTiming: &timing,
        sampleBufferOut: &sampleBuffer
      )
      guard status == noErr, let sampleBuffer else {
        return
      }
      if let attachments = CMSampleBufferGetSampleAttachmentsArray(
        sampleBuffer,
        createIfNecessary: true
      ) as? [NSMutableDictionary], let first = attachments.first {
        first[kCMSampleAttachmentKey_DisplayImmediately] = true
      }
      frameQueue.async { [weak self] in
        self?.enqueue(sampleBuffer)
      }
    }

    private func createPoolLocked(width: Int, height: Int, format: OSType) {
      let attributes: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: format,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferMetalCompatibilityKey as String: true,
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
      ]
      var newPool: CVPixelBufferPool?
      let status = CVPixelBufferPoolCreate(
        kCFAllocatorDefault,
        nil,
        attributes as CFDictionary,
        &newPool
      )
      if status == kCVReturnSuccess {
        pool = newPool
        poolWidth = width
        poolHeight = height
        poolFormat = format
      } else {
        pool = nil
        poolWidth = 0
        poolHeight = 0
        poolFormat = 0
      }
      formatDescription = nil
      formatWidth = 0
      formatHeight = 0
    }

    private func copyPixelBuffer(
      source: CVPixelBuffer,
      destination: CVPixelBuffer
    ) -> Bool {
      guard CVPixelBufferGetWidth(source) == CVPixelBufferGetWidth(destination),
        CVPixelBufferGetHeight(source) == CVPixelBufferGetHeight(destination)
      else {
        return false
      }
      CVPixelBufferLockBaseAddress(source, .readOnly)
      defer { CVPixelBufferUnlockBaseAddress(source, .readOnly) }
      CVPixelBufferLockBaseAddress(destination, [])
      defer { CVPixelBufferUnlockBaseAddress(destination, []) }
      guard let sourceBase = CVPixelBufferGetBaseAddress(source),
        let destinationBase = CVPixelBufferGetBaseAddress(destination)
      else {
        return false
      }
      let height = CVPixelBufferGetHeight(source)
      let sourceStride = CVPixelBufferGetBytesPerRow(source)
      let destinationStride = CVPixelBufferGetBytesPerRow(destination)
      let rowBytes = min(sourceStride, destinationStride)
      let sourcePointer = sourceBase.assumingMemoryBound(to: UInt8.self)
      let destinationPointer =
        destinationBase.assumingMemoryBound(to: UInt8.self)
      for row in 0..<height {
        memcpy(
          destinationPointer + row * destinationStride,
          sourcePointer + row * sourceStride,
          rowBytes
        )
      }
      return true
    }

    private func enqueue(_ sampleBuffer: CMSampleBuffer) {
      lock.lock()
      let currentLayer = layer
      lock.unlock()
      guard let currentLayer else {
        return
      }
      var enqueued = false
      if #available(iOS 17.0, *) {
        let renderer = currentLayer.sampleBufferRenderer
        if renderer.status == .failed {
          renderer.flush()
        }
        if renderer.isReadyForMoreMediaData {
          renderer.enqueue(sampleBuffer)
          enqueued = true
        }
      } else {
        if currentLayer.status == .failed {
          currentLayer.flush()
        }
        if currentLayer.isReadyForMoreMediaData {
          currentLayer.enqueue(sampleBuffer)
          enqueued = true
        }
      }
      if enqueued {
        lock.lock()
        let notifyFirst = !hasEnqueuedFrame
        if notifyFirst {
          hasEnqueuedFrame = true
        }
        lock.unlock()
        if notifyFirst {
          DispatchQueue.main.async { [weak self] in
            self?.controller?.invalidatePlaybackState()
          }
        }
      }
    }

    private func emit(_ event: [String: Any]) {
      if Thread.isMainThread {
        eventSink?(event)
      } else {
        DispatchQueue.main.async { [weak self] in
          self?.eventSink?(event)
        }
      }
    }

    func pictureInPictureControllerDidStartPictureInPicture(
      _ pictureInPictureController: AVPictureInPictureController
    ) {
      lock.lock()
      pipActive = true
      let position = positionMs
      let isPlaying = playing
      lock.unlock()
      syncTimebase(positionMs: position, playing: isPlaying)
      if let layer {
        if #available(iOS 17.0, *) {
          layer.sampleBufferRenderer.flush()
        } else {
          layer.flush()
        }
      }
      emit(["event": "started"])
    }

    func pictureInPictureControllerDidStopPictureInPicture(
      _ pictureInPictureController: AVPictureInPictureController
    ) {
      lock.lock()
      pipActive = false
      let isEnabled = enabled
      lock.unlock()
      emit(["event": "stopped"])
      if !isEnabled {
        teardown()
      }
    }

    func pictureInPictureController(
      _ pictureInPictureController: AVPictureInPictureController,
      failedToStartPictureInPictureWithError error: Error
    ) {
      emit(["event": "failed", "message": error.localizedDescription])
    }

    func pictureInPictureController(
      _ pictureInPictureController: AVPictureInPictureController,
      restoreUserInterfaceForPictureInPictureStopWithCompletionHandler
        completionHandler: @escaping (Bool) -> Void
    ) {
      DispatchQueue.main.async {
        completionHandler(true)
      }
    }

    func pictureInPictureControllerTimeRangeForPlayback(
      _ pictureInPictureController: AVPictureInPictureController
    ) -> CMTimeRange {
      lock.lock()
      let duration = max(durationMs, 0)
      lock.unlock()
      if duration <= 0 {
        return CMTimeRange(start: .zero, duration: .positiveInfinity)
      }
      return CMTimeRange(
        start: .zero,
        duration: CMTime(value: duration, timescale: 1000)
      )
    }

    func pictureInPictureControllerIsPlaybackPaused(
      _ pictureInPictureController: AVPictureInPictureController
    ) -> Bool {
      lock.lock()
      let isPlaying = playing
      lock.unlock()
      return !isPlaying
    }

    func pictureInPictureController(
      _ pictureInPictureController: AVPictureInPictureController,
      setPlaying isPlaying: Bool
    ) {
      lock.lock()
      playing = isPlaying
      let position = positionMs
      lock.unlock()
      syncTimebase(positionMs: position, playing: isPlaying)
      emit(["event": "play", "playing": isPlaying])
    }

    func pictureInPictureController(
      _ pictureInPictureController: AVPictureInPictureController,
      skipByInterval skipInterval: CMTime,
      completion completionHandler: @escaping () -> Void
    ) {
      let seconds = CMTimeGetSeconds(skipInterval)
      if seconds.isFinite && seconds != 0 {
        emit(["event": "seekBy", "seconds": seconds])
      }
      completionHandler()
    }

    func pictureInPictureController(
      _ pictureInPictureController: AVPictureInPictureController,
      didTransitionToRenderSize newRenderSize: CMVideoDimensions
    ) {}

    func pictureInPictureControllerShouldProhibitBackgroundAudioPlayback(
      _ pictureInPictureController: AVPictureInPictureController
    ) -> Bool {
      false
    }
  }

  extension SuhamaPipController: FlutterStreamHandler {
    func onListen(
      withArguments arguments: Any?,
      eventSink events: @escaping FlutterEventSink
    ) -> FlutterError? {
      eventSink = events
      return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
      eventSink = nil
      return nil
    }
  }
#endif
