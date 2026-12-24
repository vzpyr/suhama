import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

bool suhamaPlatformIsDesktop(TargetPlatform platform) {
  return platform == TargetPlatform.linux ||
      platform == TargetPlatform.windows ||
      platform == TargetPlatform.macOS;
}

bool suhamaPlatformIsApple(TargetPlatform platform) {
  return platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
}

bool suhamaPlatformIsMobile(TargetPlatform platform) {
  return platform == TargetPlatform.android ||
      platform == TargetPlatform.iOS ||
      platform == TargetPlatform.fuchsia;
}

bool get suhamaIsDesktopPlatform =>
    suhamaPlatformIsDesktop(defaultTargetPlatform);

bool get suhamaIsMobilePlatform =>
    suhamaPlatformIsMobile(defaultTargetPlatform);

bool get suhamaIsApplePlatform => suhamaPlatformIsApple(defaultTargetPlatform);

bool suhamaIsDesktop(BuildContext context) {
  return suhamaPlatformIsDesktop(Theme.of(context).platform);
}

bool suhamaIsMobile(BuildContext context) {
  return suhamaPlatformIsMobile(Theme.of(context).platform);
}

bool get suhamaSupportsScreenBrightness {
  return switch (defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.windows ||
    TargetPlatform.macOS => true,
    TargetPlatform.linux || TargetPlatform.fuchsia => false,
  };
}

Window? get suhamaDesktopWindow {
  if (!suhamaIsDesktopPlatform) {
    return null;
  }
  try {
    return WindowManager.instance.getCurrent();
  } catch (_) {
    return null;
  }
}
