import '../core/enums.dart';
import '../core/models.dart';

enum PrimaryTracker {
  local('Local'),
  native('AniList, Simkl, and Hardcover'),
  yamtrack('Yamtrack');

  const PrimaryTracker(this.label);

  final String label;

  List<PrimaryTracker> get priorityOrder => [
    this,
    for (final PrimaryTracker tracker in PrimaryTracker.values)
      if (tracker != this) tracker,
  ];
}

List<PrimaryTracker> availablePrimaryTrackers({
  required bool nativeConnected,
  required bool yamtrackConnected,
}) {
  return [
    PrimaryTracker.local,
    if (nativeConnected) PrimaryTracker.native,
    if (yamtrackConnected) PrimaryTracker.yamtrack,
  ];
}

PrimaryTracker resolvePrimaryTracker(
  PrimaryTracker stored, {
  required bool nativeConnected,
  required bool yamtrackConnected,
}) {
  final List<PrimaryTracker> options = availablePrimaryTrackers(
    nativeConnected: nativeConnected,
    yamtrackConnected: yamtrackConnected,
  );
  return options.contains(stored) ? stored : PrimaryTracker.local;
}

enum YamtrackListStatus {
  planning(0, 'Planning'),
  inProgress(1, 'In progress'),
  paused(2, 'Paused'),
  completed(3, 'Completed'),
  dropped(4, 'Dropped');

  const YamtrackListStatus(this.apiValue, this.label);

  final int apiValue;
  final String label;

  static YamtrackListStatus fromApi(int? raw) {
    return switch (raw) {
      0 => YamtrackListStatus.planning,
      1 => YamtrackListStatus.inProgress,
      2 => YamtrackListStatus.paused,
      3 => YamtrackListStatus.completed,
      4 => YamtrackListStatus.dropped,
      _ => YamtrackListStatus.planning,
    };
  }
}

class YamtrackCredentials {
  const YamtrackCredentials({required this.serverUrl, required this.token});

  final String serverUrl;
  final String token;

  String get displayHost {
    final Uri? uri = Uri.tryParse(serverUrl);
    if (uri == null || uri.host.isEmpty) {
      return serverUrl;
    }
    return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
  }

  Map<String, Object?> toJson() => {'serverUrl': serverUrl, 'token': token};

  static YamtrackCredentials? fromJson(Map<String, Object?> json) {
    final String? serverUrl = _asNullableString(json['serverUrl']);
    final String? token = _asNullableString(json['token']);
    if (serverUrl == null || token == null) {
      return null;
    }
    return YamtrackCredentials(serverUrl: serverUrl, token: token);
  }
}

class YamtrackAuthState {
  const YamtrackAuthState({
    this.credentials,
    this.serverVersion,
    this.errorMessage,
  });

  static const YamtrackAuthState loggedOut = YamtrackAuthState();

  final YamtrackCredentials? credentials;
  final String? serverVersion;
  final String? errorMessage;

  bool get isLoggedIn => credentials != null;
}

class YamtrackTarget {
  const YamtrackTarget({
    required this.mediaType,
    required this.source,
    required this.mediaId,
  });

  final String mediaType;
  final String source;
  final String mediaId;

  bool get isTv => mediaType == 'tv';
  bool get isMovie => mediaType == 'movie';
  bool get supportsLinearProgress => !isTv && !isMovie;

  String get itemKey => '$mediaType/$source/$mediaId';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is YamtrackTarget &&
          mediaType == other.mediaType &&
          source == other.source &&
          mediaId == other.mediaId;

  @override
  int get hashCode => Object.hash(mediaType, source, mediaId);
}

YamtrackTarget? resolveYamtrackTarget(
  MediaSummary summary, {
  MediaDetail? detail,
}) {
  return switch (summary.domain) {
    MediaDomain.anime => YamtrackTarget(
      mediaType: 'anime',
      source: 'anilist',
      mediaId: summary.id,
    ),
    MediaDomain.manga => YamtrackTarget(
      mediaType: 'manga',
      source: 'anilist',
      mediaId: summary.id,
    ),
    MediaDomain.books =>
      summary.provider.trim().toLowerCase() == 'anilist'
          ? YamtrackTarget(
              mediaType: 'manga',
              source: 'anilist',
              mediaId: summary.id,
            )
          : null,
    MediaDomain.tv => () {
      final String? tmdbId = detail?.externalIds['tmdb']?.trim();
      if (tmdbId == null || tmdbId.isEmpty) {
        return null;
      }
      return YamtrackTarget(
        mediaType: summary.isMovie ? 'movie' : 'tv',
        source: 'tmdb',
        mediaId: tmdbId,
      );
    }(),
  };
}

List<String> yamtrackMediaTypesForDomain(MediaDomain domain) {
  return switch (domain) {
    MediaDomain.anime => const ['anime'],
    MediaDomain.manga || MediaDomain.books => const ['manga'],
    MediaDomain.tv => const ['tv', 'movie'],
  };
}

class YamtrackMediaEntry {
  const YamtrackMediaEntry({
    required this.mediaType,
    required this.source,
    required this.mediaId,
    required this.title,
    this.imageUrl,
    required this.status,
    this.score,
    this.progress = 0,
    this.maxProgress,
    this.startDate,
    this.endDate,
    this.progressedAt,
    this.createdAt,
    this.notes,
    this.seasonNumber,
    this.episodeNumber,
  });

  final String mediaType;
  final String source;
  final String mediaId;
  final String title;
  final String? imageUrl;
  final YamtrackListStatus status;
  final double? score;
  final int progress;
  final int? maxProgress;
  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? progressedAt;
  final DateTime? createdAt;
  final String? notes;
  final int? seasonNumber;
  final int? episodeNumber;

  String get itemKey => '$mediaType/$source/$mediaId';

  bool get isMovie => mediaType == 'movie';
  bool get isTv => mediaType == 'tv';
  bool get canOpenDirectly =>
      ((mediaType == 'anime' || mediaType == 'manga') && source == 'anilist');
  bool get needsSimklLookup =>
      (mediaType == 'tv' || mediaType == 'movie') && source == 'tmdb';

  MediaDomain get domain => switch (mediaType) {
    'anime' => MediaDomain.anime,
    'manga' => MediaDomain.manga,
    _ => MediaDomain.tv,
  };

  MediaSummary toMediaSummary() {
    final bool movie = mediaType == 'movie';
    return MediaSummary(
      id: mediaId,
      domain: domain,
      provider: 'Yamtrack',
      title: title,
      coverUrl: imageUrl,
      format: switch (mediaType) {
        'movie' => 'Movie',
        'tv' => 'TV series',
        'anime' => 'Anime',
        'manga' => 'Manga',
        _ => null,
      },
      unitCount: maxProgress != null && maxProgress! > 0 ? maxProgress : null,
      isMovie: movie,
      mediaTypeTag: movie
          ? 'movie'
          : mediaType == 'tv'
          ? 'tv'
          : null,
    );
  }

  static YamtrackMediaEntry? fromMediaJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? item = _asMap(json['item']);
    if (item == null) {
      return null;
    }
    final String? mediaType = _asNullableString(item['media_type']);
    final String? source = _asNullableString(item['source']);
    final String? mediaId = _asNullableString(item['media_id']);
    if (mediaType == null || source == null || mediaId == null) {
      return null;
    }
    final String title = _asNullableString(item['title']) ?? 'Untitled';
    return YamtrackMediaEntry(
      mediaType: mediaType,
      source: source,
      mediaId: mediaId,
      title: title,
      imageUrl: _asNullableString(item['image']),
      status: YamtrackListStatus.fromApi(_asInt(json['status'])),
      score: _asDouble(json['score']),
      progress: _asInt(json['progress']) ?? 0,
      startDate: _asDateTime(json['start_date']),
      endDate: _asDateTime(json['end_date']),
      progressedAt: _asDateTime(json['progressed_at']),
      createdAt: _asDateTime(json['created_at']),
      notes: _asNullableString(json['notes']),
      seasonNumber: _asInt(item['season_number']),
      episodeNumber: _asInt(item['episode_number']),
    );
  }

  static YamtrackMediaEntry? fromDetailJson(
    Map<String, dynamic> json, {
    required YamtrackTarget fallbackTarget,
  }) {
    final bool tracked = json['tracked'] == true;
    if (!tracked) {
      return null;
    }
    final dynamic rawConsumptions = json['consumptions'];
    Map<String, dynamic>? latest;
    if (rawConsumptions is List && rawConsumptions.isNotEmpty) {
      latest = _asMap(rawConsumptions.first);
    }
    return YamtrackMediaEntry(
      mediaType:
          _asNullableString(json['media_type']) ?? fallbackTarget.mediaType,
      source: _asNullableString(json['source']) ?? fallbackTarget.source,
      mediaId: _asNullableString(json['media_id']) ?? fallbackTarget.mediaId,
      title: _asNullableString(json['title']) ?? 'Untitled',
      imageUrl: _asNullableString(json['image']),
      status: YamtrackListStatus.fromApi(_asInt(latest?['status'])),
      score: _asDouble(latest?['score']),
      progress: _asInt(latest?['progress']) ?? 0,
      maxProgress: _asInt(json['max_progress']),
      startDate: _asDateTime(latest?['start_date']),
      endDate: _asDateTime(latest?['end_date']),
      progressedAt: _asDateTime(latest?['progressed_at']),
      createdAt: _asDateTime(latest?['created']),
      notes: _asNullableString(latest?['notes']),
    );
  }
}

Map<String, dynamic>? _asMap(Object? raw) {
  if (raw is Map<String, dynamic>) {
    return raw;
  }
  if (raw is Map) {
    return raw.map((Object? key, Object? value) => MapEntry('$key', value));
  }
  return null;
}

int? _asInt(Object? raw) {
  if (raw is int) {
    return raw;
  }
  if (raw is num) {
    return raw.toInt();
  }
  if (raw is String) {
    return int.tryParse(raw);
  }
  return null;
}

double? _asDouble(Object? raw) {
  if (raw is num) {
    return raw.toDouble();
  }
  if (raw is String) {
    return double.tryParse(raw);
  }
  return null;
}

String? _asNullableString(Object? raw) {
  if (raw == null) {
    return null;
  }
  final String text = raw.toString().trim();
  return text.isEmpty ? null : text;
}

DateTime? _asDateTime(Object? raw) {
  final String? text = _asNullableString(raw);
  if (text == null) {
    return null;
  }
  return DateTime.tryParse(text)?.toUtc();
}
