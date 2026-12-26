import '../core/config.dart';
import '../core/platform.dart';

enum DiscordMode {
  ipc,
  gateway;

  String get label => switch (this) {
    DiscordMode.ipc => 'Local RPC',
    DiscordMode.gateway => 'Direct gateway',
  };

  String get description => switch (this) {
    DiscordMode.ipc => 'Connects to the Discord desktop app on this device',
    DiscordMode.gateway =>
      'Connects directly to Discord using your account token',
  };
}

enum DiscordActivityKind {
  anime,
  video,
  manga,
  book;

  int get activityType => 3;

  String get hiddenTitleLabel => switch (this) {
    DiscordActivityKind.anime => 'Watching anime',
    DiscordActivityKind.video => 'Watching video',
    DiscordActivityKind.manga => 'Reading manga',
    DiscordActivityKind.book => 'Reading book',
  };

  String get verbLabel => switch (this) {
    DiscordActivityKind.anime || DiscordActivityKind.video => 'Watching',
    DiscordActivityKind.manga || DiscordActivityKind.book => 'Reading',
  };
}

class DiscordActivity {
  const DiscordActivity({
    required this.kind,
    required this.title,
    this.subtitle,
    this.coverUrl,
    this.startedAt,
    this.endsAt,
    this.isPaused = false,
  });

  final DiscordActivityKind kind;
  final String title;
  final String? subtitle;
  final String? coverUrl;
  final DateTime? startedAt;
  final DateTime? endsAt;
  final bool isPaused;

  DiscordActivity copyWith({
    DiscordActivityKind? kind,
    String? title,
    String? subtitle,
    String? coverUrl,
    DateTime? startedAt,
    DateTime? endsAt,
    bool? isPaused,
  }) {
    return DiscordActivity(
      kind: kind ?? this.kind,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      coverUrl: coverUrl ?? this.coverUrl,
      startedAt: startedAt ?? this.startedAt,
      endsAt: endsAt ?? this.endsAt,
      isPaused: isPaused ?? this.isPaused,
    );
  }
}

class DiscordSettings {
  const DiscordSettings({
    this.enabled = false,
    this.mode = DiscordMode.ipc,
    this.gatewayWarningAccepted = false,
    this.showTimestamps = true,
    this.showCoverArt = true,
    this.hideTitles = false,
  });

  static DiscordMode defaultModeForPlatform() {
    return suhamaIsDesktopPlatform ? DiscordMode.ipc : DiscordMode.gateway;
  }

  final bool enabled;
  final DiscordMode mode;
  final bool gatewayWarningAccepted;
  final bool showTimestamps;
  final bool showCoverArt;
  final bool hideTitles;

  DiscordMode get effectiveMode {
    if (mode == DiscordMode.ipc && !suhamaIsDesktopPlatform) {
      return DiscordMode.gateway;
    }
    return mode;
  }

  DiscordSettings copyWith({
    bool? enabled,
    DiscordMode? mode,
    bool? gatewayWarningAccepted,
    bool? showTimestamps,
    bool? showCoverArt,
    bool? hideTitles,
  }) {
    return DiscordSettings(
      enabled: enabled ?? this.enabled,
      mode: mode ?? this.mode,
      gatewayWarningAccepted:
          gatewayWarningAccepted ?? this.gatewayWarningAccepted,
      showTimestamps: showTimestamps ?? this.showTimestamps,
      showCoverArt: showCoverArt ?? this.showCoverArt,
      hideTitles: hideTitles ?? this.hideTitles,
    );
  }
}

enum DiscordConnectionStatus {
  disabled,
  disconnected,
  connecting,
  connected,
  error,
}

class DiscordConnectionState {
  const DiscordConnectionState({
    this.status = DiscordConnectionStatus.disabled,
    this.activeMode,
    this.username,
    this.message,
  });

  static const DiscordConnectionState disabled = DiscordConnectionState();

  final DiscordConnectionStatus status;
  final DiscordMode? activeMode;
  final String? username;
  final String? message;

  DiscordConnectionState copyWith({
    DiscordConnectionStatus? status,
    DiscordMode? activeMode,
    String? username,
    String? message,
  }) {
    return DiscordConnectionState(
      status: status ?? this.status,
      activeMode: activeMode ?? this.activeMode,
      username: username ?? this.username,
      message: message ?? this.message,
    );
  }
}

class DiscordPresencePayload {
  const DiscordPresencePayload({
    required this.type,
    required this.name,
    required this.details,
    this.state,
    this.largeImageUrl,
    this.largeImageText,
    this.startMs,
    this.endMs,
  });

  final int type;
  final String name;
  final String details;
  final String? state;
  final String? largeImageUrl;
  final String? largeImageText;
  final int? startMs;
  final int? endMs;
}

String _clampDiscordText(String value) {
  final String trimmed = value.trim();
  if (trimmed.length <= 128) {
    return trimmed;
  }
  return trimmed.substring(0, 128);
}

String? _validImageUrl(String? url) {
  if (url == null) {
    return null;
  }
  final String trimmed = url.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final Uri? uri = Uri.tryParse(trimmed);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  return trimmed;
}

DiscordPresencePayload buildDiscordPresencePayload(
  DiscordActivity activity,
  DiscordSettings settings,
) {
  final String cleanedTitle = activity.title.trim();
  final String details = settings.hideTitles || cleanedTitle.isEmpty
      ? activity.kind.hiddenTitleLabel
      : _clampDiscordText(cleanedTitle);

  final List<String> stateParts = [];
  if (activity.isPaused) {
    stateParts.add('Paused');
  }
  if (!settings.hideTitles &&
      activity.subtitle != null &&
      activity.subtitle!.trim().isNotEmpty) {
    stateParts.add(activity.subtitle!.trim());
  } else if (settings.hideTitles && !activity.isPaused) {
    stateParts.add(AppConfig.appName);
  }
  final String? state = stateParts.isEmpty
      ? null
      : _clampDiscordText(stateParts.join(' · '));

  final String? imageUrl = settings.showCoverArt && !settings.hideTitles
      ? _validImageUrl(activity.coverUrl)
      : null;

  int? startMs;
  int? endMs;
  if (settings.showTimestamps && !activity.isPaused) {
    startMs = activity.startedAt?.millisecondsSinceEpoch;
    endMs = activity.endsAt?.millisecondsSinceEpoch;
    if (startMs != null && endMs != null && endMs <= startMs) {
      endMs = null;
    }
  }

  return DiscordPresencePayload(
    type: activity.kind.activityType,
    name: AppConfig.appName,
    details: details,
    state: state,
    largeImageUrl: imageUrl,
    largeImageText: settings.hideTitles || cleanedTitle.isEmpty
        ? AppConfig.appName
        : _clampDiscordText(cleanedTitle),
    startMs: startMs,
    endMs: endMs,
  );
}
