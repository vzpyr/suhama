import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'platform.dart';

abstract final class SuhamaFullscreen {
  static bool _mobileImmersive = false;

  static bool get isDesktopFullScreen {
    final Window? window = suhamaDesktopWindow;
    return window?.isFullScreen ?? false;
  }

  static void setDesktop(bool value) {
    final Window? window = suhamaDesktopWindow;
    if (window == null) {
      return;
    }
    window.isFullScreen = value;
  }

  static Future<void> enter({bool lockLandscape = false}) async {
    if (suhamaIsDesktopPlatform) {
      setDesktop(true);
      return;
    }
    if (!suhamaIsMobilePlatform) {
      return;
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      _mobileImmersive = true;
    } catch (_) {}
    if (lockLandscape) {
      try {
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      } catch (_) {}
    }
  }

  static Future<void> exit({bool restoreOrientation = false}) async {
    if (suhamaIsDesktopPlatform) {
      setDesktop(false);
      return;
    }
    if (!suhamaIsMobilePlatform) {
      return;
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      _mobileImmersive = false;
    } catch (_) {}
    if (restoreOrientation) {
      try {
        await SystemChrome.setPreferredOrientations(const []);
      } catch (_) {}
    }
  }

  static Future<void> toggle({
    bool lockLandscape = false,
    bool restoreOrientation = false,
  }) async {
    if (suhamaIsDesktopPlatform) {
      setDesktop(!isDesktopFullScreen);
      return;
    }
    if (_mobileImmersive) {
      await exit(restoreOrientation: restoreOrientation);
    } else {
      await enter(lockLandscape: lockLandscape);
    }
  }
}
