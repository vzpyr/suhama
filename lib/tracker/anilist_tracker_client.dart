import 'package:dio/dio.dart';

import '../core/config.dart';
import '../core/enums.dart';
import '../core/html_text.dart';
import '../core/models.dart';
import '../core/network.dart';
import 'anilist_tracker_models.dart';

class AniListAuthException extends AppNetworkException {
  const AniListAuthException(super.message, {super.statusCode = 401});
}

class AniListTrackerClient {
  AniListTrackerClient(this._dio);

  final Dio _dio;

  static const String _entryFields = '''
id
userId
mediaId
status
score
progress
progressVolumes
repeat
priority
private
notes
hiddenFromStatusLists
customLists
advancedScores
startedAt {
  year
  month
  day
}
completedAt {
  year
  month
  day
}
createdAt
updatedAt
''';

  static const String _viewerQuery = '''
query {
  Viewer {
    id
    name
    avatar {
      medium
      large
    }
    mediaListOptions {
      scoreFormat
      rowOrder
      animeList {
        sectionOrder
        splitCompletedSectionByFormat
        customLists
        advancedScoring
        advancedScoringEnabled
      }
      mangaList {
        sectionOrder
        splitCompletedSectionByFormat
        customLists
        advancedScoring
        advancedScoringEnabled
      }
    }
  }
}
''';

  static const String _entryQuery =
      '''
query (\$id: Int) {
  Media(id: \$id) {
    id
    type
    episodes
    chapters
    volumes
    mediaListEntry {
      $_entryFields
    }
  }
}
''';

  static String _saveMutation({
    required bool includeId,
    required bool includeProgressVolumes,
    required bool includeCustomLists,
    required bool includeAdvancedScores,
  }) {
    final List<String> varDefs = [
      if (includeId) r'$id: Int',
      r'$mediaId: Int',
      r'$status: MediaListStatus',
      r'$score: Float',
      r'$progress: Int',
      if (includeProgressVolumes) r'$progressVolumes: Int',
      r'$repeat: Int',
      r'$priority: Int',
      r'$private: Boolean',
      r'$notes: String',
      r'$hiddenFromStatusLists: Boolean',
      if (includeCustomLists) r'$customLists: [String]',
      if (includeAdvancedScores) r'$advancedScores: [Float]',
      r'$startedAt: FuzzyDateInput',
      r'$completedAt: FuzzyDateInput',
    ];
    final List<String> args = [
      if (includeId) r'id: $id',
      r'mediaId: $mediaId',
      r'status: $status',
      r'score: $score',
      r'progress: $progress',
      if (includeProgressVolumes) r'progressVolumes: $progressVolumes',
      r'repeat: $repeat',
      r'priority: $priority',
      r'private: $private',
      r'notes: $notes',
      r'hiddenFromStatusLists: $hiddenFromStatusLists',
      if (includeCustomLists) r'customLists: $customLists',
      if (includeAdvancedScores) r'advancedScores: $advancedScores',
      r'startedAt: $startedAt',
      r'completedAt: $completedAt',
    ];
    return '''
mutation (${varDefs.join(', ')}) {
  SaveMediaListEntry(${args.join(', ')}) {
    $_entryFields
  }
}
''';
  }

  static const String _deleteMutation = '''
mutation (\$id: Int) {
  DeleteMediaListEntry(id: \$id) {
    deleted
  }
}
''';

  static const String _collectionQuery =
      '''
query (\$userId: Int, \$type: MediaType, \$chunk: Int) {
  MediaListCollection(
    userId: \$userId
    type: \$type
    chunk: \$chunk
    perChunk: 500
    forceSingleCompletedList: true
  ) {
    hasNextChunk
    lists {
      entries {
        $_entryFields
        media {
          id
          type
          title {
            userPreferred
            english
            romaji
            native
          }
          coverImage {
            extraLarge
            large
          }
          bannerImage
          format
          status
          averageScore
          seasonYear
          episodes
          chapters
          volumes
          genres
          description(asHtml: false)
        }
      }
    }
  }
}
''';

  Future<AniListViewer> fetchViewer(String token) async {
    final Map<String, dynamic> data = await _postGraphQL(
      token: token,
      query: _viewerQuery,
      variables: const {},
    );
    final Map<String, dynamic>? viewer = _asMap(data['Viewer']);
    if (viewer == null) {
      throw const AniListAuthException('Authentication required');
    }
    return AniListViewer.fromJson(viewer);
  }

  Future<AniListMediaTrackingInfo> fetchEntry(String token, int mediaId) async {
    final Map<String, dynamic> data = await _postGraphQL(
      token: token,
      query: _entryQuery,
      variables: {'id': mediaId},
    );
    final Map<String, dynamic>? media = _asMap(data['Media']);
    if (media == null) {
      throw const AppNetworkException('Item not found');
    }
    final bool isManga = media['type']?.toString().toUpperCase() == 'MANGA';
    final Map<String, dynamic>? entryMap = _asMap(media['mediaListEntry']);
    return AniListMediaTrackingInfo(
      mediaId: _asInt(media['id']) ?? mediaId,
      isManga: isManga,
      episodes: _asInt(media['episodes']),
      chapters: _asInt(media['chapters']),
      volumes: _asInt(media['volumes']),
      entry: entryMap == null ? null : AniListMediaListEntry.fromJson(entryMap),
    );
  }

  Future<AniListMediaListEntry> saveEntry(
    String token,
    AniListMediaListDraft draft, {
    required bool isManga,
  }) async {
    final String query = _saveMutation(
      includeId: draft.id != null,
      includeProgressVolumes: isManga,
      includeCustomLists: draft.customLists != null,
      includeAdvancedScores: draft.advancedScores != null,
    );
    final Map<String, dynamic> data = await _postGraphQL(
      token: token,
      query: query,
      variables: draft.toVariables(isManga: isManga),
    );
    final Map<String, dynamic>? saved = _asMap(data['SaveMediaListEntry']);
    if (saved == null) {
      throw const AppNetworkException('Unexpected response format');
    }
    return AniListMediaListEntry.fromJson(saved);
  }

  Future<bool> deleteEntry(String token, int entryId) async {
    final Map<String, dynamic> data = await _postGraphQL(
      token: token,
      query: _deleteMutation,
      variables: {'id': entryId},
    );
    final Map<String, dynamic>? result = _asMap(data['DeleteMediaListEntry']);
    return result?['deleted'] == true;
  }

  Future<List<AniListCollectionItem>> fetchCollection(
    String token, {
    required int userId,
    required bool isManga,
  }) async {
    final Map<int, AniListCollectionItem> byMediaId = {};
    int chunk = 1;
    bool hasNextChunk = true;
    while (hasNextChunk) {
      final Map<String, dynamic> data = await _postGraphQL(
        token: token,
        query: _collectionQuery,
        variables: {
          'userId': userId,
          'type': isManga ? 'MANGA' : 'ANIME',
          'chunk': chunk,
        },
      );
      final Map<String, dynamic>? collection = _asMap(
        data['MediaListCollection'],
      );
      if (collection == null) {
        break;
      }
      final dynamic lists = collection['lists'];
      if (lists is List) {
        for (final dynamic listNode in lists) {
          final Map<String, dynamic>? group = _asMap(listNode);
          final dynamic entries = group?['entries'];
          if (entries is! List) {
            continue;
          }
          for (final dynamic rawEntry in entries) {
            final Map<String, dynamic>? entryMap = _asMap(rawEntry);
            final Map<String, dynamic>? mediaMap = _asMap(entryMap?['media']);
            if (entryMap == null || mediaMap == null) {
              continue;
            }
            final AniListMediaListEntry entry = AniListMediaListEntry.fromJson(
              entryMap,
            );
            if (byMediaId.containsKey(entry.mediaId)) {
              continue;
            }
            final String? format = _asNullableString(mediaMap['format']);
            final MediaDomain domain = !isManga
                ? MediaDomain.anime
                : format?.toUpperCase() == 'NOVEL'
                ? MediaDomain.novels
                : MediaDomain.manga;
            final MediaSummary summary = _parseCollectionSummary(
              mediaMap,
              domain,
            );
            byMediaId[entry.mediaId] = AniListCollectionItem(
              entry: entry,
              summary: summary,
              episodes: _asInt(mediaMap['episodes']),
              chapters: _asInt(mediaMap['chapters']),
              volumes: _asInt(mediaMap['volumes']),
            );
          }
        }
      }
      hasNextChunk = collection['hasNextChunk'] == true;
      chunk++;
    }
    return List<AniListCollectionItem>.unmodifiable(byMediaId.values);
  }

  MediaSummary _parseCollectionSummary(
    Map<String, dynamic> map,
    MediaDomain domain,
  ) {
    final String id = map['id']?.toString() ?? '';
    final Map<String, dynamic>? titles = _asMap(map['title']);
    final String title =
        _asNullableString(titles?['english']) ??
        _asNullableString(titles?['userPreferred']) ??
        _asNullableString(titles?['romaji']) ??
        'Untitled';
    final String? romaji = _asNullableString(titles?['romaji']);
    final String? native = _asNullableString(titles?['native']);
    final String? subtitle = romaji != null && romaji != title
        ? romaji
        : native != null && native != title
        ? native
        : null;
    final Map<String, dynamic>? cover = _asMap(map['coverImage']);
    final String? coverUrl =
        _asNullableString(cover?['extraLarge']) ??
        _asNullableString(cover?['large']);
    final String? rawFormat = _asNullableString(map['format']);
    final int? averageScore = _asInt(map['averageScore']);
    final int? episodes = _asInt(map['episodes']);
    final int? chapters = _asInt(map['chapters']);
    final String overview = HtmlText.clean(map['description']?.toString());
    final dynamic rawGenres = map['genres'];
    final List<String> genres = rawGenres is List
        ? [
            for (final dynamic item in rawGenres)
              if (_asNullableString(item) != null) _asNullableString(item)!,
          ]
        : const [];

    return MediaSummary(
      id: id,
      domain: domain,
      provider: 'AniList',
      title: title,
      subtitle: subtitle,
      coverUrl: coverUrl,
      bannerUrl: _asNullableString(map['bannerImage']),
      format: rawFormat,
      status: _asNullableString(map['status']),
      score: averageScore != null && averageScore > 0
          ? averageScore / 10
          : null,
      year: _asInt(map['seasonYear']),
      unitCount: domain.medium == MediaMedium.video ? episodes : chapters,
      genres: genres,
      overview: overview.isEmpty ? null : overview,
      isMovie: false,
      mediaTypeTag: (map['type']?.toString() ?? '').toLowerCase(),
    );
  }

  Future<Map<String, dynamic>> _postGraphQL({
    required String token,
    required String query,
    required Map<String, dynamic> variables,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        AppConfig.anilistEndpoint,
        data: {'query': query, 'variables': variables},
        options: Options(
          contentType: Headers.jsonContentType,
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer ${token.trim()}',
          },
        ),
      );
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 401 || _isAuthErrorBody(error.response?.data)) {
        throw const AniListAuthException('Authentication required');
      }
      throw AppNetworkException(describeDioError(error), statusCode: status);
    }
    final Map<String, dynamic>? body = _asMap(response.data);
    if (body == null) {
      throw const AppNetworkException('Unexpected response format');
    }
    final dynamic errors = body['errors'];
    if (errors is List && errors.isNotEmpty) {
      final Map<String, dynamic>? first = _asMap(errors.first);
      final int? status = _asInt(first?['status']);
      final String message =
          first?['message']?.toString() ?? 'GraphQL request failed';
      if (status == 401 || _looksLikeInvalidToken(message)) {
        throw AniListAuthException(message, statusCode: 401);
      }
      throw AppNetworkException(message, statusCode: status);
    }
    final Map<String, dynamic>? data = _asMap(body['data']);
    if (data == null) {
      throw const AppNetworkException('Missing response data');
    }
    return data;
  }

  bool _isAuthErrorBody(Object? raw) {
    final Map<String, dynamic>? body = _asMap(raw);
    final dynamic errors = body?['errors'];
    if (errors is! List || errors.isEmpty) {
      return false;
    }
    final Map<String, dynamic>? first = _asMap(errors.first);
    final int? status = _asInt(first?['status']);
    final String message = first?['message']?.toString() ?? '';
    return status == 401 || _looksLikeInvalidToken(message);
  }

  bool _looksLikeInvalidToken(String message) {
    final String lower = message.toLowerCase();
    return lower.contains('invalid token') ||
        lower.contains('unauthenticated') ||
        lower.contains('unauthorized');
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
