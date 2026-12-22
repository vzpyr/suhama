import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';

enum DohPreset {
  system(label: 'System default', description: 'Use device DNS settings'),
  cloudflare(
    label: 'Cloudflare',
    url: 'https://cloudflare-dns.com/dns-query',
    description: 'https://cloudflare-dns.com/dns-query',
  ),
  google(
    label: 'Google',
    url: 'https://dns.google/dns-query',
    description: 'https://dns.google/dns-query',
  ),
  quad9(
    label: 'Quad9',
    url: 'https://dns.quad9.net/dns-query',
    description: 'https://dns.quad9.net/dns-query',
  ),
  adguard(
    label: 'AdGuard',
    url: 'https://dns.adguard-dns.com/dns-query',
    description: 'https://dns.adguard-dns.com/dns-query',
  ),
  custom(label: 'Custom', description: 'Enter a custom DoH server URL');

  const DohPreset({required this.label, required this.description, this.url});

  final String label;
  final String description;
  final String? url;

  static DohPreset fromName(String? raw) {
    for (final DohPreset preset in DohPreset.values) {
      if (preset.name == raw) {
        return preset;
      }
    }
    return DohPreset.system;
  }
}

enum UserAgentPreset {
  defaultAgent(label: 'Suhama default'),
  chrome(
    label: 'Chrome',
    value: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    description: 'Desktop Chrome browser',
  ),
  firefox(
    label: 'Firefox',
    value: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:133.0) Gecko/20100101 Firefox/133.0',
    description: 'Desktop Firefox browser',
  ),
  safari(
    label: 'Safari',
    value: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15',
    description: 'macOS Safari browser',
  ),
  custom(
    label: 'Custom',
    value: '',
    description: 'Enter a custom user agent string',
  );

  const UserAgentPreset({
    required this.label,
    this._value = '',
    this._description = '',
  });

  final String label;
  final String _value;
  final String _description;

  String get value =>
      this == UserAgentPreset.defaultAgent ? AppConfig.userAgent : _value;

  String get description =>
      this == UserAgentPreset.defaultAgent ? AppConfig.userAgent : _description;

  static UserAgentPreset fromName(String? raw) {
    for (final UserAgentPreset preset in UserAgentPreset.values) {
      if (preset.name == raw) {
        return preset;
      }
    }
    return UserAgentPreset.defaultAgent;
  }
}

String? validateDohUrl(String raw) {
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return 'Enter a DNS server URL';
  }
  final Uri? uri = Uri.tryParse(trimmed);
  if (uri == null ||
      !uri.isAbsolute ||
      uri.scheme != 'https' ||
      uri.host.isEmpty) {
    return 'Enter a valid https:// URL';
  }
  return null;
}

@immutable
class NetworkSettings {
  const NetworkSettings({
    this.dohPreset = DohPreset.system,
    this.customDohUrl = '',
    this.userAgentPreset = UserAgentPreset.defaultAgent,
    this.customUserAgent = '',
    this.overrideAllUserAgents = false,
  });

  final DohPreset dohPreset;
  final String customDohUrl;
  final UserAgentPreset userAgentPreset;
  final String customUserAgent;
  final bool overrideAllUserAgents;

  String? get resolvedDohUrl {
    if (dohPreset == DohPreset.system) {
      return null;
    }
    if (dohPreset == DohPreset.custom) {
      final String trimmed = customDohUrl.trim();
      return validateDohUrl(trimmed) == null ? trimmed : null;
    }
    return dohPreset.url;
  }

  bool get isDohEnabled => resolvedDohUrl != null;

  String get resolvedUserAgent {
    if (userAgentPreset == UserAgentPreset.custom) {
      final String trimmed = customUserAgent.trim();
      return trimmed.isEmpty ? AppConfig.userAgent : trimmed;
    }
    return userAgentPreset.value;
  }

  String get dohSummary {
    if (dohPreset == DohPreset.custom) {
      final String trimmed = customDohUrl.trim();
      final Uri? uri = Uri.tryParse(trimmed);
      if (uri != null && uri.host.isNotEmpty) {
        return uri.host;
      }
      return 'Custom';
    }
    return dohPreset.label;
  }

  String get userAgentSummary => userAgentPreset.label;

  Map<String, String> applyUserAgent(Map<String, String> headers) {
    final Map<String, String> next = {...headers};
    final List<String> uaKeys = [
      for (final String key in next.keys)
        if (key.toLowerCase() == 'user-agent') key,
    ];
    if (overrideAllUserAgents) {
      for (final String key in uaKeys) {
        next.remove(key);
      }
      next['User-Agent'] = resolvedUserAgent;
      return next;
    }
    final bool hasValue = uaKeys.any(
      (String key) => (next[key] ?? '').trim().isNotEmpty,
    );
    if (!hasValue) {
      for (final String key in uaKeys) {
        next.remove(key);
      }
      next['User-Agent'] = resolvedUserAgent;
    }
    return next;
  }

  Map<String, Object?> toIsolateMap() => {
    'appVersion': AppConfig.appVersion,
    'dohPreset': dohPreset.name,
    'customDohUrl': customDohUrl,
    'userAgentPreset': userAgentPreset.name,
    'customUserAgent': customUserAgent,
    'overrideAllUserAgents': overrideAllUserAgents,
  };

  static NetworkSettings fromIsolateMap(Object? raw) {
    if (raw is! Map) {
      return const NetworkSettings();
    }
    final String? appVersion = raw['appVersion'] as String?;
    if (appVersion != null) {
      AppConfig.setAppVersion(appVersion);
    }
    return NetworkSettings(
      dohPreset: DohPreset.fromName(raw['dohPreset'] as String?),
      customDohUrl: raw['customDohUrl'] as String? ?? '',
      userAgentPreset: UserAgentPreset.fromName(
        raw['userAgentPreset'] as String?,
      ),
      customUserAgent: raw['customUserAgent'] as String? ?? '',
      overrideAllUserAgents: raw['overrideAllUserAgents'] as bool? ?? false,
    );
  }

  NetworkSettings copyWith({
    DohPreset? dohPreset,
    String? customDohUrl,
    UserAgentPreset? userAgentPreset,
    String? customUserAgent,
    bool? overrideAllUserAgents,
  }) {
    return NetworkSettings(
      dohPreset: dohPreset ?? this.dohPreset,
      customDohUrl: customDohUrl ?? this.customDohUrl,
      userAgentPreset: userAgentPreset ?? this.userAgentPreset,
      customUserAgent: customUserAgent ?? this.customUserAgent,
      overrideAllUserAgents:
          overrideAllUserAgents ?? this.overrideAllUserAgents,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is NetworkSettings &&
        other.dohPreset == dohPreset &&
        other.customDohUrl == customDohUrl &&
        other.userAgentPreset == userAgentPreset &&
        other.customUserAgent == customUserAgent &&
        other.overrideAllUserAgents == overrideAllUserAgents;
  }

  @override
  int get hashCode => Object.hash(
    dohPreset,
    customDohUrl,
    userAgentPreset,
    customUserAgent,
    overrideAllUserAgents,
  );
}

final initialNetworkSettingsProvider = Provider<NetworkSettings?>(
  (ref) => null,
);

class NetworkSettingsNotifier extends Notifier<NetworkSettings> {
  static const String _keyDohPreset = 'network_doh_preset';
  static const String _keyCustomDohUrl = 'network_custom_doh_url';
  static const String _keyUserAgentPreset = 'network_ua_preset';
  static const String _keyCustomUserAgent = 'network_custom_ua';
  static const String _keyOverrideAllUserAgents = 'network_ua_override_all';

  static NetworkSettings readFromPreferences(SharedPreferences prefs) {
    return NetworkSettings(
      dohPreset: DohPreset.fromName(prefs.getString(_keyDohPreset)),
      customDohUrl: prefs.getString(_keyCustomDohUrl) ?? '',
      userAgentPreset: UserAgentPreset.fromName(
        prefs.getString(_keyUserAgentPreset),
      ),
      customUserAgent: prefs.getString(_keyCustomUserAgent) ?? '',
      overrideAllUserAgents: prefs.getBool(_keyOverrideAllUserAgents) ?? false,
    );
  }

  static void Function(NetworkSettings settings)? onSettingsChanged;

  @override
  NetworkSettings build() {
    final NetworkSettings? initial = ref.read(initialNetworkSettingsProvider);
    if (initial != null) {
      onSettingsChanged?.call(initial);
      return initial;
    }
    Future.microtask(_load);
    return const NetworkSettings();
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) {
      return;
    }
    final NetworkSettings loaded = readFromPreferences(prefs);
    state = loaded;
    onSettingsChanged?.call(loaded);
  }

  Future<void> setDohPreset(DohPreset preset) async {
    final NetworkSettings next = state.copyWith(dohPreset: preset);
    state = next;
    onSettingsChanged?.call(next);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDohPreset, preset.name);
  }

  Future<void> setCustomDohUrl(String url) async {
    final String trimmed = url.trim();
    final NetworkSettings next = state.copyWith(
      dohPreset: DohPreset.custom,
      customDohUrl: trimmed,
    );
    state = next;
    onSettingsChanged?.call(next);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDohPreset, DohPreset.custom.name);
    await prefs.setString(_keyCustomDohUrl, trimmed);
  }

  Future<void> setUserAgentPreset(UserAgentPreset preset) async {
    final NetworkSettings next = state.copyWith(userAgentPreset: preset);
    state = next;
    onSettingsChanged?.call(next);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUserAgentPreset, preset.name);
  }

  Future<void> setCustomUserAgent(String userAgent) async {
    final String trimmed = userAgent.trim();
    final NetworkSettings next = state.copyWith(
      userAgentPreset: UserAgentPreset.custom,
      customUserAgent: trimmed,
    );
    state = next;
    onSettingsChanged?.call(next);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUserAgentPreset, UserAgentPreset.custom.name);
    await prefs.setString(_keyCustomUserAgent, trimmed);
  }

  Future<void> setOverrideAllUserAgents(bool enabled) async {
    final NetworkSettings next = state.copyWith(overrideAllUserAgents: enabled);
    state = next;
    onSettingsChanged?.call(next);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyOverrideAllUserAgents, enabled);
  }
}

final networkSettingsProvider =
    NotifierProvider<NetworkSettingsNotifier, NetworkSettings>(
      NetworkSettingsNotifier.new,
    );
