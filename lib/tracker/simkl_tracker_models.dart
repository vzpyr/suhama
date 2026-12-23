import '../core/models.dart';

const String simklUnknownDateIso = '1970-01-01T00:00:01Z';
const int simklMaxMemoLength = 140;

bool isSimklUnknownDate(DateTime? value) {
  if (value == null) {
    return false;
  }
  final DateTime utc = value.toUtc();
  return utc.year == 1970 &&
      utc.month == 1 &&
      utc.day == 1 &&
      utc.hour == 0 &&
      utc.minute == 0 &&
      utc.second <= 2;
}

enum SimklListStatus {
  watching('watching', 'Watching'),
  plantowatch('plantowatch', 'Plan to watch'),
  completed('completed', 'Completed'),
  hold('hold', 'Paused'),
  dropped('dropped', 'Dropped');

  const SimklListStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static List<SimklListStatus> allowedFor({required bool isMovie}) {
    if (isMovie) {
      return const [
        SimklListStatus.plantowatch,
        SimklListStatus.completed,
        SimklListStatus.dropped,
      ];
    }
    return SimklListStatus.values;
  }

  static SimklListStatus fromApi(String? raw) {
    final String normalized = (raw ?? '')
        .toLowerCase()
        .replaceAll(' ', '')
        .replaceAll('_', '');
    return switch (normalized) {
      'watching' => SimklListStatus.watching,
      'plantowatch' => SimklListStatus.plantowatch,
      'completed' => SimklListStatus.completed,
      'hold' || 'onhold' || 'paused' => SimklListStatus.hold,
      'dropped' => SimklListStatus.dropped,
      _ => SimklListStatus.plantowatch,
    };
  }
}

class SimklSessionTokens {
  const SimklSessionTokens({
    required this.accessToken,
    this.refreshToken,
    this.expiresAt,
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;

  bool get isExpired {
    final DateTime? expiry = expiresAt;
    if (expiry == null) {
      return false;
    }
    return DateTime.now().toUtc().isAfter(
      expiry.toUtc().subtract(const Duration(seconds: 60)),
    );
  }

  Map<String, Object?> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt?.toUtc().toIso8601String(),
  };

  static SimklSessionTokens? fromJson(Map<String, Object?> json) {
    final String? access = _asNullableString(json['accessToken']);
    if (access == null) {
      return null;
    }
    final String? refresh = _asNullableString(json['refreshToken']);
    final String? expiryRaw = _asNullableString(json['expiresAt']);
    final DateTime? expiry = expiryRaw != null
        ? DateTime.tryParse(expiryRaw)?.toUtc()
        : null;
    return SimklSessionTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expiry,
    );
  }

  static SimklSessionTokens fromOAuthResponse(
    Map<String, dynamic> json, {
    String? fallbackRefreshToken,
  }) {
    final String? access = _asNullableString(json['access_token']);
    if (access == null) {
      throw const FormatException('Missing Simkl access token');
    }
    final String? refresh =
        _asNullableString(json['refresh_token']) ?? fallbackRefreshToken;
    final int? expiresIn = _asInt(json['expires_in']);
    final DateTime? expiresAt = expiresIn != null && expiresIn > 0
        ? DateTime.now().toUtc().add(Duration(seconds: expiresIn))
        : null;
    return SimklSessionTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expiresAt,
    );
  }
}

class SimklDeviceCode {
  const SimklDeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUri,
    this.verificationUriComplete,
    this.intervalSeconds = 5,
    this.expiresInSeconds = 900,
  });

  final String deviceCode;
  final String userCode;
  final String verificationUri;
  final String? verificationUriComplete;
  final int intervalSeconds;
  final int expiresInSeconds;

  String get openUrl => verificationUriComplete ?? verificationUri;

  static SimklDeviceCode fromJson(Map<String, dynamic> json) {
    final String? deviceCode = _asNullableString(json['device_code']);
    final String? userCode = _asNullableString(json['user_code']);
    final String verificationUri =
        _asNullableString(json['verification_uri']) ?? 'https://simkl.com/pin';
    if (deviceCode == null || userCode == null) {
      throw const FormatException('Invalid Simkl device code response');
    }
    return SimklDeviceCode(
      deviceCode: deviceCode,
      userCode: userCode,
      verificationUri: verificationUri,
      verificationUriComplete: _asNullableString(
        json['verification_uri_complete'],
      ),
      intervalSeconds: (_asInt(json['interval']) ?? 5).clamp(1, 30),
      expiresInSeconds: (_asInt(json['expires_in']) ?? 900).clamp(30, 3600),
    );
  }
}

enum SimklWatchedDatePreference {
  ask,
  now,
  released,
  unknown;

  static SimklWatchedDatePreference fromApi(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'now' => SimklWatchedDatePreference.now,
      'released' => SimklWatchedDatePreference.released,
      'unknown' => SimklWatchedDatePreference.unknown,
      _ => SimklWatchedDatePreference.ask,
    };
  }
}

class SimklWatchDateDefaults {
  const SimklWatchDateDefaults({
    this.tv = SimklWatchedDatePreference.ask,
    this.anime = SimklWatchedDatePreference.ask,
    this.movies = SimklWatchedDatePreference.ask,
  });

  final SimklWatchedDatePreference tv;
  final SimklWatchedDatePreference anime;
  final SimklWatchedDatePreference movies;

  SimklWatchedDatePreference preferenceFor({
    required bool isMovie,
    required bool isAnime,
  }) {
    if (isAnime) {
      return anime;
    }
    return isMovie ? movies : tv;
  }

  static SimklWatchDateDefaults fromJson(Object? raw) {
    final Map<String, dynamic>? map = _asMap(raw);
    if (map == null) {
      return const SimklWatchDateDefaults();
    }
    return SimklWatchDateDefaults(
      tv: SimklWatchedDatePreference.fromApi(map['tv']?.toString()),
      anime: SimklWatchedDatePreference.fromApi(map['anime']?.toString()),
      movies: SimklWatchedDatePreference.fromApi(map['movies']?.toString()),
    );
  }
}

class SimklViewer {
  const SimklViewer({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.watchedDateDefaults = const SimklWatchDateDefaults(),
  });

  final int id;
  final String name;
  final String? avatarUrl;
  final SimklWatchDateDefaults watchedDateDefaults;

  static SimklViewer fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? user = _asMap(json['user']);
    final Map<String, dynamic>? account = _asMap(json['account']);
    final Map<String, dynamic>? preferences = _asMap(json['preferences']);
    final int? id = _asInt(account?['id']) ?? _asInt(user?['id']);
    final String? name =
        _asNullableString(user?['name']) ??
        _asNullableString(user?['username']);
    if (id == null || name == null) {
      throw const FormatException('Invalid Simkl user settings response');
    }
    return SimklViewer(
      id: id,
      name: name,
      avatarUrl: _asNullableString(user?['avatar']),
      watchedDateDefaults: SimklWatchDateDefaults.fromJson(
        preferences?['default_watched_date'],
      ),
    );
  }
}

class SimklMemo {
  const SimklMemo({required this.text, this.isPrivate = false});

  final String text;
  final bool isPrivate;

  static SimklMemo? fromJson(Object? raw) {
    if (raw is String) {
      final String trimmed = raw.trim();
      return trimmed.isEmpty ? null : SimklMemo(text: trimmed);
    }
    if (raw is Map) {
      final String? text = _asNullableString(raw['text']);
      if (text == null) {
        return null;
      }
      return SimklMemo(text: text, isPrivate: raw['is_private'] == true);
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    return other is SimklMemo &&
        other.text == text &&
        other.isPrivate == isPrivate;
  }

  @override
  int get hashCode => Object.hash(text, isPrivate);
}

class SimklMediaListEntry {
  const SimklMediaListEntry({
    required this.simklId,
    required this.isMovie,
    required this.status,
    this.rating,
    this.watchedAt,
    this.addedAt,
    this.ratedAt,
    this.memo,
    this.watchedEpisodes = const {},
    this.watchedCountOverride,
  });

  final int simklId;
  final bool isMovie;
  final SimklListStatus status;
  final int? rating;
  final DateTime? watchedAt;
  final DateTime? addedAt;
  final DateTime? ratedAt;
  final SimklMemo? memo;
  final Map<int, Map<int, DateTime?>> watchedEpisodes;
  final int? watchedCountOverride;

  int get watchedEpisodeCount {
    if (watchedEpisodes.isNotEmpty) {
      int total = 0;
      for (final Map<int, DateTime?> episodes in watchedEpisodes.values) {
        total += episodes.length;
      }
      return total;
    }
    return watchedCountOverride ?? 0;
  }

  Map<int, Set<int>> get watchedEpisodeSets => {
    for (final MapEntry<int, Map<int, DateTime?>> entry
        in watchedEpisodes.entries)
      entry.key: Set<int>.of(entry.value.keys),
  };

  bool isEpisodeWatched(int season, int episode) {
    return watchedEpisodes[season]?.containsKey(episode) ?? false;
  }
}

class SimklCollectionItem {
  const SimklCollectionItem({
    required this.entry,
    required this.summary,
    this.totalEpisodes,
  });

  final SimklMediaListEntry entry;
  final MediaSummary summary;
  final int? totalEpisodes;
}

class SimklAuthState {
  const SimklAuthState({this.tokens, this.viewer, this.errorMessage});

  static const SimklAuthState loggedOut = SimklAuthState();

  final SimklSessionTokens? tokens;
  final SimklViewer? viewer;
  final String? errorMessage;

  bool get isLoggedIn => tokens != null && tokens!.accessToken.isNotEmpty;
}

Map<String, dynamic>? _asMap(Object? raw) {
  if (raw is! Map) {
    return null;
  }
  return raw.map((Object? key, Object? value) => MapEntry('$key', value));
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

String? _asNullableString(Object? raw) {
  if (raw == null) {
    return null;
  }
  final String text = raw.toString().trim();
  return text.isEmpty ? null : text;
}
