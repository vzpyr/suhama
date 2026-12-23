import 'package:dio/dio.dart';

import '../core/config.dart';
import '../core/network.dart';
import 'simkl_tracker_client.dart';
import 'yamtrack_tracker_models.dart';

class YamtrackAuthException extends AppNetworkException {
  const YamtrackAuthException(super.message, {super.statusCode = 401});
}

String normalizeYamtrackServerUrl(String raw) {
  String trimmed = raw.trim();
  while (trimmed.endsWith('/')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  if (trimmed.isEmpty) {
    throw const AppNetworkException('Enter a server URL');
  }
  final Uri? uri = Uri.tryParse(trimmed);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    throw const AppNetworkException('Enter a valid http or https server URL');
  }
  return trimmed;
}

class YamtrackTrackerClient {
  YamtrackTrackerClient(this._dio);

  static const int _pageSize = 200;

  final Dio _dio;

  Map<String, String> _headers(String token) => {
    'Accept': 'application/json',
    'X-API-Key': token.trim(),
  };

  Future<String?> fetchServerVersion(String serverUrl) async {
    final String base = normalizeYamtrackServerUrl(serverUrl);
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        '$base/api/v1/info/',
        options: Options(headers: const {'Accept': 'application/json'}),
      );
      final Map<String, dynamic> body = _requireJsonMap(response.data);
      return _asNullableString(body['version']);
    } on DioException catch (error) {
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<void> verifyCredentials(YamtrackCredentials credentials) async {
    final String base = normalizeYamtrackServerUrl(credentials.serverUrl);
    final Map<String, dynamic>? body = await _getJson(
      '$base/api/v1/media/',
      credentials: credentials,
      queryParameters: const {'limit': 1},
    );
    if (body == null || body['results'] is! List) {
      throw const AppNetworkException(
        'Unexpected response from server: check server URL and API token',
      );
    }
  }

  Future<List<YamtrackMediaEntry>> fetchCollection(
    YamtrackCredentials credentials, {
    required List<String> mediaTypes,
  }) async {
    final List<List<YamtrackMediaEntry>> buckets = await Future.wait([
      for (final String mediaType in mediaTypes)
        _fetchTypeCollection(credentials, mediaType),
    ]);
    final Map<String, YamtrackMediaEntry> byKey = {};
    for (final List<YamtrackMediaEntry> bucket in buckets) {
      for (final YamtrackMediaEntry entry in bucket) {
        byKey[entry.itemKey] = entry;
      }
    }
    return List<YamtrackMediaEntry>.unmodifiable(byKey.values);
  }

  Future<List<YamtrackMediaEntry>> _fetchTypeCollection(
    YamtrackCredentials credentials,
    String mediaType,
  ) async {
    final String base = normalizeYamtrackServerUrl(credentials.serverUrl);
    final List<YamtrackMediaEntry> results = [];
    int offset = 0;
    while (true) {
      final Map<String, dynamic>? body = await _getJson(
        '$base/api/v1/media/$mediaType/',
        credentials: credentials,
        queryParameters: {'limit': _pageSize, 'offset': offset},
      );
      final dynamic rawResults = body?['results'];
      if (rawResults is! List || rawResults.isEmpty) {
        break;
      }
      for (final dynamic item in rawResults) {
        final Map<String, dynamic>? map = _asMap(item);
        if (map == null) {
          continue;
        }
        final YamtrackMediaEntry? parsed = YamtrackMediaEntry.fromMediaJson(
          map,
        );
        if (parsed != null) {
          results.add(parsed);
        }
      }
      final Map<String, dynamic>? pagination = _asMap(body?['pagination']);
      final String? next = _asNullableString(pagination?['next']);
      if (next == null || rawResults.length < _pageSize) {
        break;
      }
      offset += _pageSize;
    }
    return results;
  }

  Future<YamtrackMediaEntry?> fetchEntry(
    YamtrackCredentials credentials,
    YamtrackTarget target,
  ) async {
    final String base = normalizeYamtrackServerUrl(credentials.serverUrl);
    try {
      final Map<String, dynamic>? body = await _getJson(
        '$base/api/v1/media/${target.mediaType}/${target.source}/${target.mediaId}/',
        credentials: credentials,
      );
      if (body == null) {
        return null;
      }
      return YamtrackMediaEntry.fromDetailJson(body, fallbackTarget: target);
    } on AppNetworkException catch (error) {
      if (error.statusCode == 404) {
        return null;
      }
      rethrow;
    }
  }

  Future<YamtrackMediaEntry> trackEntry(
    YamtrackCredentials credentials,
    YamtrackTarget target, {
    required YamtrackListStatus status,
    double? score,
    int? progress,
    DateTime? startDate,
    DateTime? endDate,
    String? notes,
  }) async {
    final String base = normalizeYamtrackServerUrl(credentials.serverUrl);
    final Map<String, dynamic> payload = {
      'source': target.source,
      'media_id': target.mediaId,
      'status': status.apiValue,
      'score': ?score,
      if (target.supportsLinearProgress && progress != null)
        'progress': progress,
      if (startDate != null) 'start_date': startDate.toUtc().toIso8601String(),
      if (endDate != null) 'end_date': endDate.toUtc().toIso8601String(),
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    };
    final Map<String, dynamic>? body = await _sendJson(
      'POST',
      '$base/api/v1/media/${target.mediaType}/',
      credentials: credentials,
      data: payload,
    );
    final YamtrackMediaEntry? entry = body != null
        ? YamtrackMediaEntry.fromMediaJson(body)
        : null;
    if (entry != null) {
      return entry;
    }
    return YamtrackMediaEntry(
      mediaType: target.mediaType,
      source: target.source,
      mediaId: target.mediaId,
      title: 'Untitled',
      status: status,
      score: score,
      progress: progress ?? 0,
      startDate: startDate,
      endDate: endDate,
      notes: notes,
    );
  }

  Future<YamtrackMediaEntry> updateEntry(
    YamtrackCredentials credentials,
    YamtrackTarget target, {
    required YamtrackListStatus status,
    double? score,
    int? progress,
    DateTime? startDate,
    DateTime? endDate,
    String? notes,
  }) async {
    final String base = normalizeYamtrackServerUrl(credentials.serverUrl);
    final Map<String, dynamic> payload = {
      'status': status.apiValue,
      'score': score,
      if (target.supportsLinearProgress && progress != null)
        'progress': progress,
      'start_date': startDate?.toUtc().toIso8601String(),
      'end_date': endDate?.toUtc().toIso8601String(),
      'notes': (notes ?? '').trim(),
    };
    final Map<String, dynamic>? body = await _sendJson(
      'PATCH',
      '$base/api/v1/media/${target.mediaType}/${target.source}/${target.mediaId}/',
      credentials: credentials,
      data: payload,
    );
    final YamtrackMediaEntry? entry = body != null
        ? YamtrackMediaEntry.fromDetailJson(body, fallbackTarget: target)
        : null;
    if (entry != null) {
      return entry;
    }
    return YamtrackMediaEntry(
      mediaType: target.mediaType,
      source: target.source,
      mediaId: target.mediaId,
      title: 'Untitled',
      status: status,
      score: score,
      progress: progress ?? 0,
      startDate: startDate,
      endDate: endDate,
      notes: notes,
    );
  }

  Future<void> deleteEntry(
    YamtrackCredentials credentials,
    YamtrackTarget target,
  ) async {
    final String base = normalizeYamtrackServerUrl(credentials.serverUrl);
    try {
      await _dio.delete<dynamic>(
        '$base/api/v1/media/${target.mediaType}/${target.source}/${target.mediaId}/',
        options: Options(headers: _headers(credentials.token)),
      );
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        throw const YamtrackAuthException('Invalid or revoked API token');
      }
      if (status == 404) {
        return;
      }
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: status,
      );
    }
  }

  Future<Map<int, Set<int>>> fetchWatchedEpisodes(
    YamtrackCredentials credentials,
    String tmdbId,
  ) async {
    final String base = normalizeYamtrackServerUrl(credentials.serverUrl);
    final List<int> trackedSeasons = [];
    int seasonOffset = 0;
    while (true) {
      final Map<String, dynamic>? body = await _getJson(
        '$base/api/v1/media/tv/tmdb/$tmdbId/seasons/',
        credentials: credentials,
        queryParameters: {'limit': _pageSize, 'offset': seasonOffset},
      );
      final dynamic rawResults = body?['results'];
      if (rawResults is! List || rawResults.isEmpty) {
        break;
      }
      for (final dynamic node in rawResults) {
        final Map<String, dynamic>? map = _asMap(node);
        if (map == null || map['tracked'] != true) {
          continue;
        }
        final Map<String, dynamic>? item = _asMap(map['item']);
        final int? seasonNumber = _asInt(item?['season_number']);
        if (seasonNumber != null) {
          trackedSeasons.add(seasonNumber);
        }
      }
      final Map<String, dynamic>? pagination = _asMap(body?['pagination']);
      final String? next = _asNullableString(pagination?['next']);
      if (next == null || rawResults.length < _pageSize) {
        break;
      }
      seasonOffset += _pageSize;
    }
    if (trackedSeasons.isEmpty) {
      return const {};
    }
    final List<MapEntry<int, Set<int>>> seasonEntries = await Future.wait(
      trackedSeasons.map((int season) async {
        final Set<int> watched = {};
        int epOffset = 0;
        while (true) {
          final Map<String, dynamic>? body = await _getJson(
            '$base/api/v1/media/tv/tmdb/$tmdbId/$season/episodes/',
            credentials: credentials,
            queryParameters: {'limit': _pageSize, 'offset': epOffset},
          );
          final dynamic rawResults = body?['results'];
          if (rawResults is! List || rawResults.isEmpty) {
            break;
          }
          for (final dynamic node in rawResults) {
            final Map<String, dynamic>? map = _asMap(node);
            if (map == null || map['tracked'] != true) {
              continue;
            }
            final Map<String, dynamic>? item = _asMap(map['item']);
            final int? episodeNumber = _asInt(item?['episode_number']);
            if (episodeNumber != null) {
              watched.add(episodeNumber);
            }
          }
          final Map<String, dynamic>? pagination = _asMap(body?['pagination']);
          final String? next = _asNullableString(pagination?['next']);
          if (next == null || rawResults.length < _pageSize) {
            break;
          }
          epOffset += _pageSize;
        }
        return MapEntry(season, watched);
      }),
    );
    return {
      for (final MapEntry<int, Set<int>> entry in seasonEntries)
        if (entry.value.isNotEmpty) entry.key: entry.value,
    };
  }

  Future<void> watchEpisode(
    YamtrackCredentials credentials, {
    required String tmdbId,
    required int season,
    required int episode,
    DateTime? endDate,
  }) async {
    final String base = normalizeYamtrackServerUrl(credentials.serverUrl);
    await _sendJson(
      'POST',
      '$base/api/v1/media/episode/',
      credentials: credentials,
      data: {
        'source': 'tmdb',
        'media_id': tmdbId,
        'season_number': season,
        'episode_number': episode,
        if (endDate != null) 'end_date': endDate.toUtc().toIso8601String(),
      },
    );
  }

  Future<void> unwatchEpisode(
    YamtrackCredentials credentials, {
    required String tmdbId,
    required int season,
    required int episode,
  }) async {
    final String base = normalizeYamtrackServerUrl(credentials.serverUrl);
    try {
      await _dio.delete<dynamic>(
        '$base/api/v1/media/tv/tmdb/$tmdbId/$season/$episode/',
        options: Options(headers: _headers(credentials.token)),
      );
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        throw const YamtrackAuthException('Invalid or revoked API token');
      }
      if (status == 404) {
        return;
      }
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: status,
      );
    }
  }

  Future<int?> resolveSimklIdFromTmdb(
    String tmdbId, {
    required bool isMovie,
    String? simklAccessToken,
  }) async {
    final Map<String, String> headers = {
      'Accept': 'application/json',
      'simkl-api-key': AppConfig.simklClientId,
      if (simklAccessToken != null && simklAccessToken.trim().isNotEmpty)
        'Authorization': 'Bearer ${simklAccessToken.trim()}',
    };
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        '${AppConfig.simklApiBase}/search/id',
        queryParameters: {
          'tmdb': tmdbId,
          'type': isMovie ? 'movie' : 'show',
          'client_id': AppConfig.simklClientId,
        },
        options: Options(headers: headers),
      );
      final dynamic data = response.data;
      if (data is! List || data.isEmpty) {
        return null;
      }
      int? fallbackId;
      for (final dynamic raw in data) {
        final Map<String, dynamic>? outer = _asMap(raw);
        if (outer == null) {
          continue;
        }
        final Map<String, dynamic> media =
            _asMap(outer[isMovie ? 'movie' : 'show']) ?? outer;
        final Map<String, dynamic>? ids = _asMap(media['ids']);
        final int? simklId = _asInt(ids?['simkl']) ?? _asInt(ids?['simkl_id']);
        if (simklId == null) {
          continue;
        }
        final String rawType =
            (outer['type'] ?? media['type'])?.toString().toLowerCase() ?? '';
        final bool matchesType = isMovie
            ? rawType == 'movie'
            : (rawType == 'show' || rawType == 'tv');
        if (matchesType) {
          return simklId;
        }
        fallbackId ??= simklId;
      }
      return fallbackId;
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 401) {
        if (simklAccessToken != null && simklAccessToken.trim().isNotEmpty) {
          throw const SimklAuthException('Authentication required');
        }
        throw const AppNetworkException(
          'Log in to Simkl in settings to open this title',
          statusCode: 401,
        );
      }
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: status,
      );
    }
  }

  Future<Map<String, dynamic>?> _getJson(
    String url, {
    required YamtrackCredentials credentials,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        url,
        queryParameters: queryParameters,
        options: Options(headers: _headers(credentials.token)),
      );
      if (response.statusCode == 204 || response.data == null) {
        return null;
      }
      return _requireJsonMap(response.data);
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        throw const YamtrackAuthException('Invalid or revoked API token');
      }
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: status,
      );
    }
  }

  Future<Map<String, dynamic>?> _sendJson(
    String method,
    String url, {
    required YamtrackCredentials credentials,
    required Map<String, dynamic> data,
  }) async {
    try {
      final Response<dynamic> response = await _dio.request<dynamic>(
        url,
        data: data,
        options: Options(
          method: method,
          contentType: Headers.jsonContentType,
          headers: _headers(credentials.token),
        ),
      );
      if (response.statusCode == 204 || response.data == null) {
        return null;
      }
      return _requireJsonMap(response.data);
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        throw const YamtrackAuthException('Invalid or revoked API token');
      }
      throw AppNetworkException(
        _extractErrorMessage(error) ?? describeDioError(error),
        statusCode: status,
      );
    }
  }

  Map<String, dynamic> _requireJsonMap(Object? raw) {
    final Map<String, dynamic>? map = _asMap(raw);
    if (map != null) {
      return map;
    }
    if (raw is String && raw.trimLeft().startsWith('<')) {
      throw const AppNetworkException(
        'Server returned HTML instead of JSON: check proxy auth rules',
      );
    }
    throw const AppNetworkException('Unexpected response format');
  }

  String? _extractErrorMessage(DioException error) {
    final Map<String, dynamic>? body = _asMap(error.response?.data);
    final String? detail = _asNullableString(body?['detail']);
    if (detail != null) {
      return detail;
    }
    final Map<String, dynamic>? errors = _asMap(body?['errors']);
    if (errors != null && errors.isNotEmpty) {
      final MapEntry<String, dynamic> first = errors.entries.first;
      final dynamic value = first.value;
      if (value is List && value.isNotEmpty) {
        return _asNullableString(value.first);
      }
      return _asNullableString(value);
    }
    return null;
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
