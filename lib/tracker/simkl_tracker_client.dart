import 'package:dio/dio.dart';

import '../core/config.dart';
import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/html_text.dart';
import '../core/models.dart';
import '../core/network.dart';
import 'simkl_tracker_models.dart';

class SimklAuthException extends AppNetworkException {
  const SimklAuthException(super.message, {super.statusCode = 401});
}

class SimklDevicePollPending implements Exception {
  const SimklDevicePollPending({this.slowDown = false});

  final bool slowDown;
}

class SimklDeviceCodeTerminalException extends AppNetworkException {
  const SimklDeviceCodeTerminalException(super.message);
}

class SimklTrackerClient {
  SimklTrackerClient(this._dio);

  final Dio _dio;

  Map<String, String> _authHeaders(String accessToken) => {
    'Accept': 'application/json',
    'Authorization': 'Bearer ${accessToken.trim()}',
    'simkl-api-key': AppConfig.simklClientId,
  };

  Future<SimklDeviceCode> requestDeviceCode() async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        AppConfig.simklOAuthDeviceUrl,
        data: {
          'client_id': AppConfig.simklClientId,
          'scope': AppConfig.simklOAuthScope,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: const {'Accept': 'application/json'},
        ),
      );
    } on DioException catch (error) {
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: error.response?.statusCode,
      );
    }
    final Map<String, dynamic>? body = _asMap(response.data);
    if (body == null) {
      throw const AppNetworkException('Unexpected response format');
    }
    return SimklDeviceCode.fromJson(body);
  }

  Future<SimklSessionTokens> pollDeviceToken(String deviceCode) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        AppConfig.simklOAuthTokenUrl,
        data: {
          'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
          'client_id': AppConfig.simklClientId,
          'device_code': deviceCode,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: const {'Accept': 'application/json'},
          validateStatus: (int? status) => status != null && status < 500,
        ),
      );
    } on DioException catch (error) {
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: error.response?.statusCode,
      );
    }
    final Map<String, dynamic>? body = _asMap(response.data);
    final int status = response.statusCode ?? 0;
    if (status == 200 && body != null) {
      return SimklSessionTokens.fromOAuthResponse(body);
    }
    final String errorCode = (body?['error']?.toString() ?? '').toLowerCase();
    if (errorCode == 'authorization_pending') {
      throw const SimklDevicePollPending();
    }
    if (errorCode == 'slow_down') {
      throw const SimklDevicePollPending(slowDown: true);
    }
    if (errorCode == 'expired_token') {
      throw const SimklDeviceCodeTerminalException('Code expired');
    }
    if (errorCode == 'access_denied') {
      throw const SimklDeviceCodeTerminalException('Authorization denied');
    }
    final String? desc = _asNullableString(body?['error_description']);
    throw AppNetworkException(desc ?? 'Could not complete login');
  }

  Future<SimklSessionTokens> refreshAccessToken(String refreshToken) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        AppConfig.simklOAuthTokenUrl,
        data: {
          'grant_type': 'refresh_token',
          'client_id': AppConfig.simklClientId,
          'refresh_token': refreshToken,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: const {'Accept': 'application/json'},
        ),
      );
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 400 || status == 401 || status == 403) {
        throw const SimklAuthException('Session expired or revoked');
      }
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: status,
      );
    }
    final Map<String, dynamic>? body = _asMap(response.data);
    if (body == null) {
      throw const SimklAuthException('Session expired or revoked');
    }
    return SimklSessionTokens.fromOAuthResponse(
      body,
      fallbackRefreshToken: refreshToken,
    );
  }

  Future<SimklViewer> fetchViewer(String accessToken) async {
    final Map<String, dynamic>? body = await _getJson(
      '${AppConfig.simklApiBase}/users/settings',
      accessToken: accessToken,
    );
    if (body == null) {
      throw const SimklAuthException('Authentication required');
    }
    return SimklViewer.fromJson(body);
  }

  Future<List<SimklCollectionItem>> fetchCollection(String accessToken) async {
    final List<Map<String, dynamic>?> results = await Future.wait([
      _getJson(
        '${AppConfig.simklApiBase}/sync/all-items/shows',
        accessToken: accessToken,
        queryParameters: const {
          'extended': 'full',
          'memos': 'yes',
          'episode_watched_at': 'yes',
        },
      ),
      _getJson(
        '${AppConfig.simklApiBase}/sync/all-items/movies',
        accessToken: accessToken,
        queryParameters: const {'extended': 'full', 'memos': 'yes'},
      ),
    ]);
    final Map<String, SimklCollectionItem> byKey = {};
    _parseCollectionBucket(
      results[0],
      key: 'shows',
      isMovie: false,
      out: byKey,
    );
    _parseCollectionBucket(
      results[1],
      key: 'movies',
      isMovie: true,
      out: byKey,
    );
    return List<SimklCollectionItem>.unmodifiable(byKey.values);
  }

  void _parseCollectionBucket(
    Map<String, dynamic>? body, {
    required String key,
    required bool isMovie,
    required Map<String, SimklCollectionItem> out,
  }) {
    if (body == null) {
      return;
    }
    final dynamic rawList = body[key];
    if (rawList is! List) {
      return;
    }
    for (final dynamic rawItem in rawList) {
      final Map<String, dynamic>? itemMap = _asMap(rawItem);
      if (itemMap == null) {
        continue;
      }
      final Map<String, dynamic>? mediaMap = _asMap(
        itemMap[isMovie ? 'movie' : 'show'],
      );
      if (mediaMap == null) {
        continue;
      }
      final Map<String, dynamic>? ids = _asMap(mediaMap['ids']);
      final int? simklId = _asInt(ids?['simkl']) ?? _asInt(ids?['simkl_id']);
      if (simklId == null) {
        continue;
      }
      final String dedupeKey = '${isMovie ? 'movie' : 'tv'}_$simklId';
      if (out.containsKey(dedupeKey)) {
        continue;
      }
      final Map<int, Map<int, DateTime?>> watchedEpisodes = isMovie
          ? const {}
          : _parseSeasons(itemMap['seasons']);
      final int? watchedCount = _asInt(itemMap['watched_episodes_count']);
      final SimklMediaListEntry entry = SimklMediaListEntry(
        simklId: simklId,
        isMovie: isMovie,
        status: SimklListStatus.fromApi(itemMap['status']?.toString()),
        rating: _asInt(itemMap['user_rating']),
        watchedAt: _asDateTime(
          itemMap[isMovie ? 'watched_at' : 'last_watched_at'] ??
              itemMap['last_watched_at'],
        ),
        addedAt: _asDateTime(itemMap['added_to_watchlist_at']),
        ratedAt: _asDateTime(itemMap['user_rated_at']),
        memo: SimklMemo.fromJson(itemMap['memo']),
        watchedEpisodes: watchedEpisodes,
        watchedCountOverride: watchedCount,
      );
      final MediaSummary summary = _parseSummary(
        mediaMap,
        simklId: simklId,
        isMovie: isMovie,
      );
      final int? totalEpisodes =
          _asInt(itemMap['total_episodes_count']) ??
          _asInt(mediaMap['total_episodes']);
      out[dedupeKey] = SimklCollectionItem(
        entry: entry,
        summary: summary,
        totalEpisodes: totalEpisodes,
      );
    }
  }

  Future<void> setStatus(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    required SimklListStatus status,
  }) async {
    await _postJson(
      '${AppConfig.simklApiBase}/sync/add-to-list',
      accessToken: accessToken,
      data: {
        isMovie ? 'movies' : 'shows': [
          {
            'to': status.apiValue,
            'ids': {'simkl': simklId},
          },
        ],
      },
    );
  }

  Future<void> setRating(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    required int? rating,
  }) async {
    final String path = rating == null
        ? '/sync/ratings/remove'
        : '/sync/ratings';
    await _postJson(
      '${AppConfig.simklApiBase}$path',
      accessToken: accessToken,
      data: {
        isMovie ? 'movies' : 'shows': [
          {
            'ids': {'simkl': simklId},
            'rating': ?rating,
          },
        ],
      },
    );
  }

  Future<void> markWatched(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    Map<int, Set<int>>? episodes,
    DateTime? watchedAt,
    bool unknownDate = false,
    Map<int, Map<int, DateTime?>>? episodeDates,
  }) async {
    final String? timestamp = unknownDate
        ? simklUnknownDateIso
        : watchedAt?.toUtc().toIso8601String();
    if (isMovie) {
      await _postJson(
        '${AppConfig.simklApiBase}/sync/history',
        accessToken: accessToken,
        data: {
          'movies': [
            {
              'ids': {'simkl': simklId},
              'watched_at': ?timestamp,
            },
          ],
        },
      );
      return;
    }
    final List<Map<String, dynamic>> seasons = _buildSeasonsPayload(
      episodes ?? const {},
      watchedAt: timestamp,
      episodeDates: episodeDates,
    );
    await _postJson(
      '${AppConfig.simklApiBase}/sync/history',
      accessToken: accessToken,
      data: {
        'shows': [
          {
            'ids': {'simkl': simklId},
            if (seasons.isNotEmpty) 'seasons': seasons,
          },
        ],
      },
    );
  }

  Future<void> unmarkWatched(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    Map<int, Set<int>>? episodes,
  }) async {
    if (isMovie) {
      await _postJson(
        '${AppConfig.simklApiBase}/sync/history/remove',
        accessToken: accessToken,
        data: {
          'movies': [
            {
              'ids': {'simkl': simklId},
            },
          ],
        },
      );
      return;
    }
    final List<Map<String, dynamic>> seasons = _buildSeasonsPayload(
      episodes ?? const {},
    );
    await _postJson(
      '${AppConfig.simklApiBase}/sync/history/remove',
      accessToken: accessToken,
      data: {
        'shows': [
          {
            'ids': {'simkl': simklId},
            if (seasons.isNotEmpty) 'seasons': seasons,
          },
        ],
      },
    );
  }

  Future<void> removeEntry(
    String accessToken, {
    required int simklId,
    required bool isMovie,
  }) async {
    await _postJson(
      '${AppConfig.simklApiBase}/sync/history/remove',
      accessToken: accessToken,
      data: {
        isMovie ? 'movies' : 'shows': [
          {
            'ids': {'simkl': simklId},
          },
        ],
      },
    );
  }

  Future<void> editDates(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    DateTime? watchedAt,
    bool unknownDate = false,
  }) async {
    final String timestamp = unknownDate
        ? simklUnknownDateIso
        : (watchedAt ?? DateTime.now()).toUtc().toIso8601String();
    await _postJson(
      '${AppConfig.simklApiBase}/sync/history/edit-dates',
      accessToken: accessToken,
      data: {
        isMovie ? 'movies' : 'shows': [
          {
            'ids': {'simkl': simklId},
            'watched_at': timestamp,
          },
        ],
      },
    );
  }

  Future<void> editMemo(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    required SimklMemo? memo,
  }) async {
    final Object memoPayload = memo == null || memo.text.trim().isEmpty
        ? ''
        : {'text': memo.text.trim(), 'is_private': memo.isPrivate};
    await _postJson(
      '${AppConfig.simklApiBase}/sync/history/edit-memos',
      accessToken: accessToken,
      data: {
        isMovie ? 'movies' : 'shows': [
          {
            'ids': {'simkl': simklId},
            'memo': memoPayload,
          },
        ],
      },
    );
  }

  Future<Map<String, dynamic>?> _getJson(
    String url, {
    required String accessToken,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        url,
        queryParameters: queryParameters,
        options: Options(headers: _authHeaders(accessToken)),
      );
      if (response.statusCode == 204 || response.data == null) {
        return null;
      }
      return _asMap(response.data);
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 401) {
        throw const SimklAuthException('Authentication required');
      }
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: status,
      );
    }
  }

  Future<void> _postJson(
    String url, {
    required String accessToken,
    required Map<String, dynamic> data,
  }) async {
    try {
      await _dio.post<dynamic>(
        url,
        data: data,
        options: Options(
          contentType: Headers.jsonContentType,
          headers: _authHeaders(accessToken),
        ),
      );
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 401) {
        throw const SimklAuthException('Authentication required');
      }
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: status,
      );
    }
  }

  List<Map<String, dynamic>> _buildSeasonsPayload(
    Map<int, Set<int>> episodes, {
    String? watchedAt,
    Map<int, Map<int, DateTime?>>? episodeDates,
  }) {
    final List<int> sortedSeasons = episodes.keys.toList()..sort();
    final List<Map<String, dynamic>> seasons = [];
    for (final int season in sortedSeasons) {
      final List<int> sortedEps = episodes[season]!.toList()..sort();
      if (sortedEps.isEmpty) {
        continue;
      }
      seasons.add({
        'number': season,
        'episodes': [
          for (final int ep in sortedEps)
            {
              'number': ep,
              'watched_at': ?_watchedAtForEpisode(
                season: season,
                episode: ep,
                fallback: watchedAt,
                episodeDates: episodeDates,
              ),
            },
        ],
      });
    }
    return seasons;
  }

  String? _watchedAtForEpisode({
    required int season,
    required int episode,
    required String? fallback,
    Map<int, Map<int, DateTime?>>? episodeDates,
  }) {
    final DateTime? specific = episodeDates?[season]?[episode];
    if (specific != null) {
      return specific.toUtc().toIso8601String();
    }
    return fallback;
  }

  Map<int, Map<int, DateTime?>> _parseSeasons(Object? raw) {
    final Map<int, Map<int, DateTime?>> result = {};
    if (raw is List) {
      for (final dynamic seasonNode in raw) {
        final Map<String, dynamic>? seasonMap = _asMap(seasonNode);
        final int? seasonNumber = _asInt(seasonMap?['number']);
        if (seasonMap == null || seasonNumber == null) {
          continue;
        }
        final Map<int, DateTime?> eps = _parseEpisodeList(
          seasonMap['episodes'],
        );
        if (eps.isNotEmpty) {
          result[seasonNumber] = eps;
        }
      }
    } else if (raw is Map) {
      for (final MapEntry<Object?, Object?> entry in raw.entries) {
        final int? seasonNumber = _asInt(entry.key);
        final Map<String, dynamic>? seasonMap = _asMap(entry.value);
        if (seasonNumber == null || seasonMap == null) {
          continue;
        }
        final Map<int, DateTime?> eps = _parseEpisodeList(
          seasonMap['episodes'],
        );
        if (eps.isNotEmpty) {
          result[seasonNumber] = eps;
        }
      }
    }
    return result;
  }

  Map<int, DateTime?> _parseEpisodeList(Object? raw) {
    final Map<int, DateTime?> episodes = {};
    if (raw is! List) {
      return episodes;
    }
    for (final dynamic node in raw) {
      final Map<String, dynamic>? ep = _asMap(node);
      final int? number = _asInt(ep?['number']);
      if (ep == null || number == null) {
        continue;
      }
      if (ep['watched'] == false) {
        continue;
      }
      episodes[number] = _asDateTime(ep['watched_at']);
    }
    return episodes;
  }

  MediaSummary _parseSummary(
    Map<String, dynamic> map, {
    required int simklId,
    required bool isMovie,
  }) {
    final String title = _asNullableString(map['title']) ?? 'Untitled';
    final String? posterPath = _asNullableString(map['poster']);
    final String? rawStatus = _asNullableString(map['status']);
    final String overview = HtmlText.clean(map['overview']?.toString());
    final dynamic rawGenres = map['genres'];
    final List<String> genres = rawGenres is List
        ? [
            for (final dynamic item in rawGenres)
              if (_asNullableString(item) != null) _asNullableString(item)!,
          ]
        : const [];
    return MediaSummary(
      id: simklId.toString(),
      domain: MediaDomain.tv,
      provider: 'Simkl',
      title: title,
      coverUrl: _posterUrl(posterPath),
      format: isMovie ? 'Movie' : 'TV series',
      status: rawStatus != null ? AppFormatters.humanizeEnum(rawStatus) : null,
      year: _asInt(map['year']),
      unitCount: isMovie ? null : _asInt(map['total_episodes']),
      genres: genres,
      overview: overview.isEmpty ? null : overview,
      isMovie: isMovie,
      mediaTypeTag: isMovie ? 'movie' : 'tv',
    );
  }

  String? _posterUrl(String? path) {
    if (path == null || path.isEmpty) {
      return null;
    }
    final String encoded = Uri.encodeComponent(
      'https://simkl.in/posters/${path}_m.webp',
    );
    return 'https://wsrv.nl/?url=$encoded&q=90';
  }

  String? _extractErrorMessage(DioException error) {
    final Map<String, dynamic>? body = _asMap(error.response?.data);
    return _asNullableString(body?['error_description']) ??
        _asNullableString(body?['error']) ??
        _asNullableString(body?['message']);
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
