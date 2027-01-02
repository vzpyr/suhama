enum UserAgentEngine { chromium, firefox, webkit, other }

class UserAgentProfile {
  const UserAgentProfile({
    required this.userAgent,
    required this.engine,
    required this.version,
    required this.platform,
    required this.vendor,
    required this.appVersion,
    required this.webglVendor,
    required this.webglRenderer,
    required this.mobile,
  });

  final String userAgent;
  final UserAgentEngine engine;
  final String version;
  final String platform;
  final String vendor;
  final String appVersion;
  final String webglVendor;
  final String webglRenderer;
  final bool mobile;

  bool get isChromium => engine == UserAgentEngine.chromium;
  bool get isFirefox => engine == UserAgentEngine.firefox;
  bool get isWebkit => engine == UserAgentEngine.webkit;
  bool get supportsUserAgentData => isChromium;

  List<Map<String, String>> get brands {
    if (!isChromium) {
      return const [];
    }
    final String resolved = version.isEmpty ? '131.0.0.0' : version;
    return [
      {'brand': 'Google Chrome', 'version': resolved},
      {'brand': 'Chromium', 'version': resolved},
      {'brand': 'Not_A Brand', 'version': '24.0.0.0'},
    ];
  }

  static UserAgentProfile parse(String rawUserAgent) {
    final String userAgent = rawUserAgent.trim();
    final String lower = userAgent.toLowerCase();
    final bool mobile =
        lower.contains('mobile') ||
        lower.contains('android') ||
        lower.contains('iphone') ||
        lower.contains('ipad');
    final bool firefox =
        lower.contains('firefox/') && !lower.contains('seamonkey/');
    final bool chromium =
        !firefox &&
        (lower.contains('chrome/') ||
            lower.contains('chromium/') ||
            lower.contains('edg/'));
    final bool webkit =
        !firefox &&
        !chromium &&
        lower.contains('safari/') &&
        lower.contains('version/');
    final UserAgentEngine engine = chromium
        ? UserAgentEngine.chromium
        : firefox
        ? UserAgentEngine.firefox
        : webkit
        ? UserAgentEngine.webkit
        : UserAgentEngine.other;
    final String platform;
    final bool isWindows = lower.contains('windows');
    final bool isAndroid = lower.contains('android');
    final bool isIphone = lower.contains('iphone') || lower.contains('ipod');
    final bool isIpad = lower.contains('ipad');
    final bool isMac =
        lower.contains('macintosh') || lower.contains('mac os x');
    if (isAndroid) {
      platform = 'Linux armv8l';
    } else if (isWindows) {
      platform = 'Win32';
    } else if (isIphone) {
      platform = 'iPhone';
    } else if (isIpad) {
      platform = 'iPad';
    } else if (isMac) {
      platform = 'MacIntel';
    } else {
      platform = 'Linux x86_64';
    }
    final String version;
    if (engine == UserAgentEngine.chromium) {
      version = _matchVersion(userAgent, [
        RegExp(r'Chrome/([\d.]+)'),
        RegExp(r'Chromium/([\d.]+)'),
        RegExp(r'Edg/([\d.]+)'),
      ]);
    } else if (engine == UserAgentEngine.firefox) {
      version = _matchVersion(userAgent, [RegExp(r'Firefox/([\d.]+)')]);
    } else if (engine == UserAgentEngine.webkit) {
      version = _matchVersion(userAgent, [RegExp(r'Version/([\d.]+)')]);
    } else {
      version = '';
    }
    final String vendor = switch (engine) {
      UserAgentEngine.chromium => 'Google Inc.',
      UserAgentEngine.webkit => 'Apple Computer, Inc.',
      _ => '',
    };
    final String appVersion = userAgent.startsWith('Mozilla/')
        ? userAgent.substring('Mozilla/'.length)
        : isWindows
        ? '5.0 (Windows NT 10.0; Win64; x64)'
        : isMac
        ? '5.0 (Macintosh; Intel Mac OS X 14_7)'
        : isAndroid
        ? '5.0 (Linux; Android 13)'
        : isIphone
        ? '5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X)'
        : '5.0 (X11; Linux x86_64)';
    final String webglVendor;
    final String webglRenderer;
    if (isAndroid) {
      webglVendor = 'Qualcomm';
      webglRenderer = 'Adreno (TM) 640';
    } else if (isIphone || isIpad) {
      webglVendor = 'Apple Inc.';
      webglRenderer = 'Apple GPU';
    } else if (isWindows) {
      webglVendor = engine == UserAgentEngine.webkit
          ? 'Apple Inc.'
          : 'Google Inc. (Intel)';
      webglRenderer = engine == UserAgentEngine.webkit ? 'Apple GPU' : 'ANGLE (Intel, Intel(R) UHD Graphics 630 Direct3D11 vs_5_0 ps_5_0, D3D11)';
    } else if (isMac) {
      webglVendor = engine == UserAgentEngine.webkit
          ? 'Apple Inc.'
          : 'Google Inc. (Apple)';
      webglRenderer = engine == UserAgentEngine.webkit ? 'Apple GPU' : 'ANGLE (Apple, ANGLE Metal Renderer: Apple M1, Unspecified Version)';
    } else {
      webglVendor = 'Google Inc. (Intel)';
      webglRenderer = 'ANGLE (Intel, Intel(R) UHD Graphics 630, OpenGL 4.5)';
    }
    return UserAgentProfile(
      userAgent: userAgent,
      engine: engine,
      version: version,
      platform: platform,
      vendor: vendor,
      appVersion: appVersion,
      webglVendor: webglVendor,
      webglRenderer: webglRenderer,
      mobile: mobile,
    );
  }

  static String _matchVersion(String source, List<RegExp> patterns) {
    for (final RegExp pattern in patterns) {
      final RegExpMatch? match = pattern.firstMatch(source);
      if (match != null) {
        return match.group(1) ?? '';
      }
    }
    return '';
  }
}
