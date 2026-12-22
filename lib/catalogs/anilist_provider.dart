import 'package:dio/dio.dart';

import '../core/catalog_provider.dart';
import '../core/config.dart';
import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/html_text.dart';
import '../core/models.dart';
import '../core/network.dart';

class AniListCatalogProvider implements CatalogProvider {
  AniListCatalogProvider(this._dio, this.domain);

  final Dio _dio;

  @override
  final MediaDomain domain;

  @override
  String get providerName => 'AniList';

  @override
  List<CatalogFilter> get supportedFilters => switch (domain) {
    MediaDomain.anime => const [
      CatalogFilter.all,
      CatalogFilter.series,
      CatalogFilter.movies,
    ],
    MediaDomain.manga || MediaDomain.novels => const [],
    MediaDomain.tv => const [CatalogFilter.all],
  };

  static const String _summaryFields = '''
id
type
title {
  userPreferred
  english
  romaji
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
genres
description(asHtml: false)
''';

  static const String _compactFields = '''
id
type
title {
  userPreferred
  english
  romaji
}
coverImage {
  large
}
bannerImage
format
status
averageScore
seasonYear
episodes
chapters
''';

  String _baseArgs(CatalogFilter filter) {
    return switch (domain) {
      MediaDomain.anime => switch (filter) {
        CatalogFilter.series =>
          'type: ANIME, isAdult: false, format_in: [TV, TV_SHORT, OVA, ONA]',
        CatalogFilter.movies => 'type: ANIME, isAdult: false, format: MOVIE',
        _ => 'type: ANIME, isAdult: false',
      },
      MediaDomain.manga =>
        'type: MANGA, isAdult: false, format_in: [MANGA, ONE_SHOT]',
      MediaDomain.novels => 'type: MANGA, isAdult: false, format: NOVEL',
      MediaDomain.tv => 'type: ANIME, isAdult: false',
    };
  }

  @override
  Future<BrowseFeed> fetchHomeFeed({
    CatalogFilter filter = CatalogFilter.all,
  }) async {
    final String base = _baseArgs(filter);

    final String query =
        '''
query {
  trending: Page(page: 1, perPage: 20) {
    media($base, sort: [TRENDING_DESC, POPULARITY_DESC]) {
      $_summaryFields
    }
  }
  popular: Page(page: 1, perPage: 20) {
    media($base, sort: [POPULARITY_DESC]) {
      $_summaryFields
    }
  }
  topRated: Page(page: 1, perPage: 20) {
    media($base, sort: [SCORE_DESC, POPULARITY_DESC]) {
      $_summaryFields
    }
  }
}
''';

    final Map<String, dynamic> data;
    try {
      data = await _postGraphQL(query, const {});
    } catch (error) {
      throw AppNetworkException(
        'Could not load feed: ${describeDioError(error)}',
      );
    }

    final List<MediaSummary> trending = _parsePageList(data['trending']);
    final List<MediaSummary> popular = _parsePageList(data['popular']);
    final List<MediaSummary> topRated = _parsePageList(data['topRated']);

    final List<MediaSection> ordered = [
      MediaSection(
        id: CatalogSections.trendingId,
        title: CatalogSections.trendingTitle,
        items: trending,
      ),
      MediaSection(
        id: CatalogSections.popularId,
        title: CatalogSections.popularTitle,
        items: popular,
      ),
      MediaSection(
        id: CatalogSections.topRatedId,
        title: CatalogSections.topRatedTitle,
        items: topRated,
      ),
    ].where((section) => section.items.isNotEmpty).toList();

    final List<MediaSummary> featuredSource = ordered.isNotEmpty
        ? ordered.first.items
        : const [];
    final List<MediaSummary> featured = _pickFeatured(featuredSource);

    return BrowseFeed(featured: featured, sections: ordered);
  }

  @override
  Future<SearchResponse> search(
    String query, {
    CatalogFilter filter = CatalogFilter.all,
    int page = 1,
  }) async {
    final String trimmed = query.trim();
    final String base = _baseArgs(filter);
    final bool hasQuery = trimmed.isNotEmpty;

    final String sort = hasQuery
        ? '[SEARCH_MATCH, POPULARITY_DESC]'
        : '[POPULARITY_DESC]';

    final String graphql = hasQuery
        ? '''
query (\$search: String, \$page: Int) {
  Page(page: \$page, perPage: 24) {
    pageInfo {
      hasNextPage
    }
    media($base, search: \$search, sort: $sort) {
      $_summaryFields
    }
  }
}
'''
        : '''
query (\$page: Int) {
  Page(page: \$page, perPage: 24) {
    pageInfo {
      hasNextPage
    }
    media($base, sort: $sort) {
      $_summaryFields
    }
  }
}
''';

    final Map<String, dynamic> variables = hasQuery
        ? {'search': trimmed, 'page': page}
        : {'page': page};

    final Map<String, dynamic> data;
    try {
      data = await _postGraphQL(graphql, variables);
    } catch (error) {
      throw AppNetworkException(
        'Could not search AniList: ${describeDioError(error)}',
      );
    }

    final Map<String, dynamic>? pageMap = _asMap(data['Page']);
    final Map<String, dynamic>? pageInfo = _asMap(pageMap?['pageInfo']);
    final List<MediaSummary> items = _parsePageList(pageMap);
    final bool hasMore = pageInfo?['hasNextPage'] == true;

    return SearchResponse(items: items, hasMore: hasMore);
  }

  @override
  Future<MediaDetail> fetchDetail(String id, {String? mediaTypeTag}) async {
    final int? mediaId = int.tryParse(id);
    if (mediaId == null) {
      throw const AppNetworkException('Could not load details: invalid ID');
    }

    const String query =
        '''
query (\$id: Int) {
  Media(id: \$id) {
    id
    idMal
    type
    title {
      userPreferred
      romaji
      english
      native
    }
    synonyms
    coverImage {
      extraLarge
      large
    }
    bannerImage
    description(asHtml: false)
    format
    status
    source
    season
    seasonYear
    startDate {
      year
      month
      day
    }
    endDate {
      year
      month
      day
    }
    duration
    episodes
    chapters
    volumes
    countryOfOrigin
    averageScore
    meanScore
    popularity
    favourites
    genres
    tags {
      name
      description
      category
      rank
      isMediaSpoiler
      isAdult
    }
    studios(isMain: true) {
      nodes {
        name
      }
    }
    allStudios: studios(isMain: false) {
      nodes {
        name
      }
    }
    nextAiringEpisode {
      episode
      airingAt
    }
    streamingEpisodes {
      title
      thumbnail
    }
    airingSchedule {
      nodes {
        episode
        airingAt
      }
    }
    rankings {
      rank
      type
      context
      year
      season
      allTime
    }
    stats {
      statusDistribution {
        status
        amount
      }
    }
    trailer {
      id
      site
    }
    externalLinks {
      site
      url
      type
    }
    characters(sort: [ROLE, RELEVANCE, ID], perPage: 25) {
      edges {
        role
        node {
          id
          name {
            full
          }
          image {
            large
          }
        }
        voiceActors {
          id
          name {
            full
          }
          languageV2
          image {
            large
          }
        }
      }
    }
    staff(sort: [RELEVANCE, ID], perPage: 20) {
      edges {
        role
        node {
          id
          name {
            full
          }
          image {
            large
          }
        }
      }
    }
    relations {
      edges {
        relationType
        node {
          $_compactFields
        }
      }
    }
    recommendations(sort: [RATING_DESC], perPage: 16) {
      nodes {
        mediaRecommendation {
          $_compactFields
        }
      }
    }
  }
}
''';

    final Map<String, dynamic> data;
    try {
      data = await _postGraphQL(query, {'id': mediaId});
    } catch (error) {
      throw AppNetworkException(
        'Could not load details: ${describeDioError(error)}',
      );
    }

    final Map<String, dynamic>? media = _asMap(data['Media']);
    if (media == null) {
      throw const AppNetworkException('Could not load details: item not found');
    }

    final MediaDomain resolvedDomain = _domainFromNode(media, fallback: domain);
    final MediaSummary summary = _parseSummary(media, resolvedDomain);
    final Map<String, dynamic>? titles = _asMap(media['title']);
    final String? nativeTitle = _cleanNullable(titles?['native']);
    final String? englishTitle = _cleanNullable(titles?['english']);
    final String? romajiTitle = _cleanNullable(titles?['romaji']);

    final List<String> synonyms = _asStringList(media['synonyms']);
    final String description = HtmlText.clean(media['description']?.toString());
    final String? format = _formatEnum(media['format']);
    final String? status = _formatEnum(media['status']);
    final String? sourceMaterial = _formatEnum(media['source']);

    final String? rawSeason = _cleanNullable(media['season']);
    final int? seasonYear = _asInt(media['seasonYear']);
    final String? seasonLabel = rawSeason != null && seasonYear != null
        ? '${AppFormatters.sentenceCase(rawSeason)} $seasonYear'
        : (rawSeason != null
              ? AppFormatters.sentenceCase(rawSeason)
              : seasonYear?.toString());

    final String? startDate = _parseFuzzyDate(_asMap(media['startDate']));
    final String? endDate = _parseFuzzyDate(_asMap(media['endDate']));
    final int? runtimeMinutes = _asInt(media['duration']);
    final int? episodeCount = _asInt(media['episodes']);
    final int? chapterCount = _asInt(media['chapters']);
    final int? volumeCount = _asInt(media['volumes']);
    final String? country = _cleanNullable(media['countryOfOrigin']);

    final int? averageScore = _asInt(media['averageScore']);
    final int? meanScore = _asInt(media['meanScore']);
    final int? popularity = _asInt(media['popularity']);
    final int? favourites = _asInt(media['favourites']);

    final List<MediaStat> stats = [
      if (averageScore != null && averageScore > 0)
        MediaStat(
          label: 'Score',
          value: AppFormatters.scorePercent(averageScore.toDouble()),
        ),
      if (meanScore != null && meanScore > 0)
        MediaStat(
          label: 'Mean score',
          value: AppFormatters.scorePercent(meanScore.toDouble()),
        ),
      if (popularity != null && popularity > 0)
        MediaStat(
          label: 'Popularity',
          value: AppFormatters.compactCount(popularity),
        ),
      if (favourites != null && favourites > 0)
        MediaStat(
          label: 'Favorites',
          value: AppFormatters.compactCount(favourites),
        ),
    ];

    final List<RatingEntry> ratings = [
      if (averageScore != null && averageScore > 0)
        RatingEntry(source: 'AniList', score: averageScore / 10),
    ];

    final List<String> genres = _asStringList(media['genres']);
    final List<MediaTag> tags = _parseTags(media['tags']);
    final List<String> mainStudios = _parseStudioNames(
      _asMap(media['studios']),
    );
    final List<String> studios = mainStudios.isNotEmpty
        ? mainStudios
        : _parseStudioNames(_asMap(media['allStudios']));

    final AiringScheduleInfo? nextAiring = _parseNextAiring(
      _asMap(media['nextAiringEpisode']),
    );
    final List<EpisodeInfo> episodes = resolvedDomain == MediaDomain.anime
        ? _parseEpisodes(
            streamingEpisodes: media['streamingEpisodes'],
            airingSchedule: _asMap(media['airingSchedule']),
          )
        : const [];
    final List<MediaRanking> rankings = _parseRankings(media['rankings']);
    final Map<String, int> statusCounts = _parseStatusCounts(
      _asMap(media['stats']),
    );
    final String? trailerUrl = _parseTrailerUrl(_asMap(media['trailer']));

    final Map<String, String> externalIds = {'anilist': summary.id};
    final int? idMal = _asInt(media['idMal']);
    if (idMal != null) {
      externalIds['mal'] = '$idMal';
    }

    final String mediaType = (media['type']?.toString() ?? 'ANIME')
        .toLowerCase();
    final List<ExternalLinkInfo> externalLinks = _parseExternalLinks(
      media['externalLinks'],
      fallbackAniListUrl: 'https://anilist.co/$mediaType/${summary.id}',
      malUrl: idMal != null
          ? 'https://myanimelist.net/${mediaType == 'manga' ? 'manga' : 'anime'}/$idMal'
          : null,
    );

    final List<CharacterRole> characters = _parseCharacters(
      _asMap(media['characters']),
    );
    final List<StaffCredit> staff = _parseStaff(_asMap(media['staff']));
    final List<MediaRelation> relations = _parseRelations(
      _asMap(media['relations']),
    );
    final List<MediaSummary> recommendations = _parseRecommendations(
      _asMap(media['recommendations']),
    );

    return MediaDetail(
      summary: summary,
      nativeTitle: nativeTitle,
      englishTitle: englishTitle,
      romajiTitle: romajiTitle,
      synonyms: synonyms,
      description: description.isEmpty ? null : description,
      format: format,
      status: status,
      sourceMaterial: sourceMaterial,
      seasonLabel: seasonLabel,
      startDate: startDate,
      endDate: endDate,
      runtimeMinutes: runtimeMinutes,
      episodeCount: episodeCount,
      chapterCount: chapterCount,
      volumeCount: volumeCount,
      countryOfOrigin: country,
      studios: studios,
      genres: genres,
      tags: tags,
      stats: stats,
      ratings: ratings,
      rankings: rankings,
      characters: characters,
      staff: staff,
      relations: relations,
      recommendations: recommendations,
      externalLinks: externalLinks,
      episodes: episodes,
      trailerUrl: trailerUrl,
      nextAiring: nextAiring,
      externalIds: externalIds,
      statusCounts: statusCounts,
    );
  }

  Future<Map<String, dynamic>> _postGraphQL(
    String query,
    Map<String, dynamic> variables,
  ) async {
    final Response<dynamic> response = await _dio.post<dynamic>(
      AppConfig.anilistEndpoint,
      data: {'query': query, 'variables': variables},
      options: Options(
        contentType: Headers.jsonContentType,
        headers: const {'Accept': 'application/json'},
      ),
    );
    final Map<String, dynamic>? body = _asMap(response.data);
    if (body == null) {
      throw const AppNetworkException('Unexpected response format');
    }
    final dynamic errors = body['errors'];
    if (errors is List && errors.isNotEmpty) {
      final Map<String, dynamic>? first = _asMap(errors.first);
      final String message =
          first?['message']?.toString() ?? 'GraphQL request failed';
      throw AppNetworkException(message);
    }
    final Map<String, dynamic>? data = _asMap(body['data']);
    if (data == null) {
      throw const AppNetworkException('Missing response data');
    }
    return data;
  }

  List<MediaSummary> _parsePageList(dynamic pageNode) {
    final Map<String, dynamic>? page = _asMap(pageNode);
    final dynamic mediaList = page?['media'];
    if (mediaList is! List) {
      return const [];
    }
    final Set<String> seen = {};
    final List<MediaSummary> items = [];
    for (final dynamic entry in mediaList) {
      final Map<String, dynamic>? map = _asMap(entry);
      if (map == null) {
        continue;
      }
      final MediaSummary summary = _parseSummary(map, domain);
      if (seen.add(summary.id)) {
        items.add(summary);
      }
    }
    return items;
  }

  List<MediaSummary> _pickFeatured(List<MediaSummary> source) {
    if (source.isEmpty) {
      return const [];
    }
    final List<MediaSummary> withBanner = source
        .where((item) => item.bannerUrl != null && item.bannerUrl!.isNotEmpty)
        .toList();
    final List<MediaSummary> withoutBanner = source
        .where((item) => item.bannerUrl == null || item.bannerUrl!.isEmpty)
        .toList();
    return [...withBanner, ...withoutBanner].take(6).toList();
  }

  MediaSummary _parseSummary(
    Map<String, dynamic> map,
    MediaDomain targetDomain,
  ) {
    final String id = map['id']?.toString() ?? '';
    final Map<String, dynamic>? titles = _asMap(map['title']);
    final String title =
        _cleanNullable(titles?['english']) ??
        _cleanNullable(titles?['userPreferred']) ??
        _cleanNullable(titles?['romaji']) ??
        'Untitled';
    final String? subtitle = _pickSubtitle(title, titles);

    final Map<String, dynamic>? cover = _asMap(map['coverImage']);
    final String? coverUrl =
        _cleanNullable(cover?['extraLarge']) ?? _cleanNullable(cover?['large']);
    final String? bannerUrl = _cleanNullable(map['bannerImage']);
    final String? rawFormat = _cleanNullable(map['format']);
    final int? averageScore = _asInt(map['averageScore']);
    final int? episodes = _asInt(map['episodes']);
    final int? chapters = _asInt(map['chapters']);
    final String overview = HtmlText.clean(map['description']?.toString());

    return MediaSummary(
      id: id,
      domain: targetDomain,
      provider: providerName,
      title: title,
      subtitle: subtitle,
      coverUrl: coverUrl,
      bannerUrl: bannerUrl,
      format: _formatEnum(rawFormat),
      status: _formatEnum(map['status']),
      score: averageScore != null && averageScore > 0
          ? averageScore / 10
          : null,
      year: _asInt(map['seasonYear']),
      unitCount: targetDomain.medium == MediaMedium.video ? episodes : chapters,
      genres: _asStringList(map['genres']),
      overview: overview.isEmpty ? null : overview,
      isMovie: rawFormat == 'MOVIE',
      mediaTypeTag: (map['type']?.toString() ?? '').toLowerCase(),
    );
  }

  String? _pickSubtitle(String title, Map<String, dynamic>? titles) {
    if (titles == null) {
      return null;
    }
    final String? romaji = _cleanNullable(titles['romaji']);
    if (romaji != null && romaji != title) {
      return romaji;
    }
    final String? native = _cleanNullable(titles['native']);
    if (native != null && native != title) {
      return native;
    }
    return null;
  }

  MediaDomain _domainFromNode(
    Map<String, dynamic> node, {
    required MediaDomain fallback,
  }) {
    final String? format = _cleanNullable(node['format'])?.toUpperCase();
    final String? type = _cleanNullable(node['type'])?.toUpperCase();
    if (format == 'NOVEL') {
      return MediaDomain.novels;
    }
    if (type == 'MANGA') {
      return MediaDomain.manga;
    }
    if (type == 'ANIME') {
      return MediaDomain.anime;
    }
    return fallback;
  }

  List<MediaTag> _parseTags(dynamic raw) {
    if (raw is! List) {
      return const [];
    }
    final List<MediaTag> tags = [];
    for (final dynamic entry in raw) {
      final Map<String, dynamic>? map = _asMap(entry);
      if (map == null || map['isAdult'] == true) {
        continue;
      }
      final String? name = _cleanNullable(map['name']);
      if (name == null) {
        continue;
      }
      tags.add(
        MediaTag(
          name: name,
          description: _cleanNullable(map['description']),
          category: _cleanNullable(map['category']),
          rank: _asInt(map['rank']),
          isSpoiler: map['isMediaSpoiler'] == true,
          isAdult: false,
        ),
      );
    }
    return tags;
  }

  List<String> _parseStudioNames(Map<String, dynamic>? studiosMap) {
    final dynamic nodes = studiosMap?['nodes'];
    if (nodes is! List) {
      return const [];
    }
    final List<String> names = [];
    for (final dynamic node in nodes) {
      final String? name = _cleanNullable(_asMap(node)?['name']);
      if (name != null && !names.contains(name)) {
        names.add(name);
      }
    }
    return names;
  }

  AiringScheduleInfo? _parseNextAiring(Map<String, dynamic>? map) {
    if (map == null) {
      return null;
    }
    final int? episode = _asInt(map['episode']);
    final int? airingAt = _asInt(map['airingAt']);
    if (episode == null || airingAt == null) {
      return null;
    }
    return AiringScheduleInfo(
      episode: episode,
      airingAt: DateTime.fromMillisecondsSinceEpoch(
        airingAt * 1000,
        isUtc: true,
      ),
    );
  }

  List<EpisodeInfo> _parseEpisodes({
    required dynamic streamingEpisodes,
    required Map<String, dynamic>? airingSchedule,
  }) {
    final Map<int, ({String? title, String? thumbnailUrl})> streamingByNumber =
        {};
    final List<({String rawTitle, String? thumbnailUrl})> streamingItems = [];
    if (streamingEpisodes is List) {
      for (final dynamic entry in streamingEpisodes) {
        final Map<String, dynamic>? map = _asMap(entry);
        if (map == null) {
          continue;
        }
        final String rawTitle = _cleanNullable(map['title']) ?? '';
        final String? thumbnailUrl = _cleanNullable(map['thumbnail']);
        if (rawTitle.isEmpty && thumbnailUrl == null) {
          continue;
        }
        streamingItems.add((rawTitle: rawTitle, thumbnailUrl: thumbnailUrl));
      }
    }

    for (final item in streamingItems) {
      final ({int number, String title})? parsed = _parseStreamingEpisodeTitle(
        item.rawTitle,
      );
      if (parsed == null) {
        continue;
      }
      streamingByNumber.putIfAbsent(
        parsed.number,
        () => (
          title: parsed.title.isEmpty ? null : parsed.title,
          thumbnailUrl: item.thumbnailUrl,
        ),
      );
    }

    final Map<int, DateTime> airDatesByNumber = {};
    final dynamic scheduleNodes = airingSchedule?['nodes'];
    if (scheduleNodes is List) {
      for (final dynamic node in scheduleNodes) {
        final Map<String, dynamic>? map = _asMap(node);
        final int? episode = _asInt(map?['episode']);
        final int? airingAt = _asInt(map?['airingAt']);
        if (episode == null || episode <= 0 || airingAt == null) {
          continue;
        }
        airDatesByNumber[episode] = DateTime.fromMillisecondsSinceEpoch(
          airingAt * 1000,
          isUtc: true,
        );
      }
    }

    final Set<int> numbers = {
      ...streamingByNumber.keys,
      ...airDatesByNumber.keys,
    };
    if (numbers.isEmpty) {
      return const [];
    }

    final DateTime nowUtc = DateTime.now().toUtc();
    final List<int> sortedNumbers = numbers.toList()..sort();
    return [
      for (final int number in sortedNumbers)
        EpisodeInfo(
          number: number,
          title: streamingByNumber[number]?.title ?? 'Episode $number',
          thumbnailUrl: streamingByNumber[number]?.thumbnailUrl,
          airDate: airDatesByNumber[number],
          isAired:
              airDatesByNumber[number] == null ||
              !airDatesByNumber[number]!.isAfter(nowUtc),
        ),
    ];
  }

  ({int number, String title})? _parseStreamingEpisodeTitle(String rawTitle) {
    final String trimmed = rawTitle.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final RegExp decimalPattern = RegExp(
      r'^(?:episode|ep\.?)\s*\d+\.\d+(?:\b|[\s:\-\u2013\u2014])',
      caseSensitive: false,
    );
    if (decimalPattern.hasMatch(trimmed)) {
      return null;
    }
    final RegExp prefixed = RegExp(
      r'^(?:episode|ep\.?)\s*(\d+)(?:\s*[-:\u2013\u2014]\s*(.*))?$',
      caseSensitive: false,
    );
    final RegExpMatch? prefixedMatch = prefixed.firstMatch(trimmed);
    if (prefixedMatch != null) {
      final int? number = int.tryParse(prefixedMatch.group(1) ?? '');
      if (number != null && number > 0) {
        final String title = (prefixedMatch.group(2) ?? '').trim();
        return (number: number, title: title);
      }
    }
    final RegExp bareNumber = RegExp(r'^(\d+)\s*[.:\-\u2013\u2014]\s*(.+)$');
    final RegExpMatch? bareMatch = bareNumber.firstMatch(trimmed);
    if (bareMatch != null) {
      final int? number = int.tryParse(bareMatch.group(1) ?? '');
      if (number != null && number > 0) {
        return (number: number, title: (bareMatch.group(2) ?? '').trim());
      }
    }
    return null;
  }

  List<MediaRanking> _parseRankings(dynamic raw) {
    if (raw is! List) {
      return const [];
    }
    final List<MediaRanking> rankings = [];
    for (final dynamic entry in raw) {
      final Map<String, dynamic>? map = _asMap(entry);
      final int? rank = _asInt(map?['rank']);
      final String? context = _cleanNullable(map?['context']);
      if (map == null || rank == null || context == null) {
        continue;
      }
      final String? season = _cleanNullable(map['season']);
      rankings.add(
        MediaRanking(
          rank: rank,
          context: AppFormatters.sentenceCase(context),
          year: _asInt(map['year']),
          season: season != null ? AppFormatters.sentenceCase(season) : null,
          allTime: map['allTime'] == true,
        ),
      );
    }
    return rankings;
  }

  Map<String, int> _parseStatusCounts(Map<String, dynamic>? statsMap) {
    final dynamic distribution = statsMap?['statusDistribution'];
    if (distribution is! List) {
      return const {};
    }
    final Map<String, int> counts = {};
    for (final dynamic entry in distribution) {
      final Map<String, dynamic>? map = _asMap(entry);
      final String? status = _cleanNullable(map?['status']);
      final int? amount = _asInt(map?['amount']);
      if (status != null && amount != null && amount > 0) {
        counts[AppFormatters.humanizeEnum(status)] = amount;
      }
    }
    return counts;
  }

  String? _parseTrailerUrl(Map<String, dynamic>? trailer) {
    final String? id = _cleanNullable(trailer?['id']);
    final String? site = _cleanNullable(trailer?['site'])?.toLowerCase();
    if (id == null || site == null) {
      return null;
    }
    return switch (site) {
      'youtube' => 'https://www.youtube.com/watch?v=$id',
      'dailymotion' => 'https://www.dailymotion.com/video/$id',
      _ => null,
    };
  }

  List<ExternalLinkInfo> _parseExternalLinks(
    dynamic raw, {
    required String fallbackAniListUrl,
    String? malUrl,
  }) {
    final List<ExternalLinkInfo> links = [
      ExternalLinkInfo(
        label: 'AniList',
        url: fallbackAniListUrl,
        siteType: 'INFO',
      ),
      if (malUrl != null)
        ExternalLinkInfo(label: 'MyAnimeList', url: malUrl, siteType: 'INFO'),
    ];
    final Set<String> seenUrls = links.map((link) => link.url).toSet();
    if (raw is List) {
      for (final dynamic entry in raw) {
        final Map<String, dynamic>? map = _asMap(entry);
        final String? label = _cleanNullable(map?['site']);
        final String? url = _cleanNullable(map?['url']);
        if (label == null || url == null || !seenUrls.add(url)) {
          continue;
        }
        links.add(
          ExternalLinkInfo(
            label: label,
            url: url,
            siteType: _cleanNullable(map?['type']),
          ),
        );
      }
    }
    return links;
  }

  List<CharacterRole> _parseCharacters(Map<String, dynamic>? charactersMap) {
    final dynamic edges = charactersMap?['edges'];
    if (edges is! List) {
      return const [];
    }
    final List<CharacterRole> characters = [];
    for (final dynamic edge in edges) {
      final Map<String, dynamic>? edgeMap = _asMap(edge);
      final Map<String, dynamic>? node = _asMap(edgeMap?['node']);
      if (edgeMap == null || node == null) {
        continue;
      }
      final String id = node['id']?.toString() ?? '';
      final String? name = _cleanNullable(_asMap(node['name'])?['full']);
      if (id.isEmpty || name == null) {
        continue;
      }
      final List<VoiceActorInfo> voiceActors = [];
      final dynamic rawVas = edgeMap['voiceActors'];
      if (rawVas is List) {
        for (final dynamic va in rawVas) {
          final Map<String, dynamic>? vaMap = _asMap(va);
          final String vaId = vaMap?['id']?.toString() ?? '';
          final String? vaName = _cleanNullable(
            _asMap(vaMap?['name'])?['full'],
          );
          if (vaId.isEmpty || vaName == null) {
            continue;
          }
          voiceActors.add(
            VoiceActorInfo(
              id: vaId,
              name: vaName,
              imageUrl: _cleanNullable(_asMap(vaMap?['image'])?['large']),
              language: _cleanNullable(vaMap?['languageV2']),
            ),
          );
        }
      }
      characters.add(
        CharacterRole(
          id: id,
          name: name,
          role: _formatEnum(edgeMap['role']),
          imageUrl: _cleanNullable(_asMap(node['image'])?['large']),
          voiceActors: voiceActors,
        ),
      );
    }
    return characters;
  }

  List<StaffCredit> _parseStaff(Map<String, dynamic>? staffMap) {
    final dynamic edges = staffMap?['edges'];
    if (edges is! List) {
      return const [];
    }
    final List<StaffCredit> staff = [];
    for (final dynamic edge in edges) {
      final Map<String, dynamic>? edgeMap = _asMap(edge);
      final Map<String, dynamic>? node = _asMap(edgeMap?['node']);
      if (edgeMap == null || node == null) {
        continue;
      }
      final String id = node['id']?.toString() ?? '';
      final String? name = _cleanNullable(_asMap(node['name'])?['full']);
      if (id.isEmpty || name == null) {
        continue;
      }
      staff.add(
        StaffCredit(
          id: id,
          name: name,
          role: _cleanNullable(edgeMap['role']),
          imageUrl: _cleanNullable(_asMap(node['image'])?['large']),
        ),
      );
    }
    return staff;
  }

  List<MediaRelation> _parseRelations(Map<String, dynamic>? relationsMap) {
    final dynamic edges = relationsMap?['edges'];
    if (edges is! List) {
      return const [];
    }
    final List<MediaRelation> relations = [];
    for (final dynamic edge in edges) {
      final Map<String, dynamic>? edgeMap = _asMap(edge);
      final Map<String, dynamic>? node = _asMap(edgeMap?['node']);
      if (edgeMap == null || node == null) {
        continue;
      }
      final MediaDomain targetDomain = _domainFromNode(node, fallback: domain);
      final MediaSummary summary = _parseSummary(node, targetDomain);
      if (summary.id.isEmpty) {
        continue;
      }
      final String relationType =
          _formatEnum(edgeMap['relationType']) ?? 'Related';
      relations.add(
        MediaRelation(relationType: relationType, summary: summary),
      );
    }
    return relations;
  }

  List<MediaSummary> _parseRecommendations(Map<String, dynamic>? recMap) {
    final dynamic nodes = recMap?['nodes'];
    if (nodes is! List) {
      return const [];
    }
    final Set<String> seen = {};
    final List<MediaSummary> items = [];
    for (final dynamic entry in nodes) {
      final Map<String, dynamic>? rec = _asMap(
        _asMap(entry)?['mediaRecommendation'],
      );
      if (rec == null) {
        continue;
      }
      final MediaDomain targetDomain = _domainFromNode(rec, fallback: domain);
      final MediaSummary summary = _parseSummary(rec, targetDomain);
      if (summary.id.isNotEmpty &&
          seen.add('${targetDomain.name}_${summary.id}')) {
        items.add(summary);
      }
    }
    return items;
  }

  String? _parseFuzzyDate(Map<String, dynamic>? date) {
    if (date == null) {
      return null;
    }
    final String formatted = AppFormatters.fuzzyDate(
      year: _asInt(date['year']),
      month: _asInt(date['month']),
      day: _asInt(date['day']),
    );
    return formatted.isEmpty ? null : formatted;
  }

  String? _formatEnum(dynamic value) {
    final String? raw = _cleanNullable(value);
    if (raw == null) {
      return null;
    }
    final String formatted = AppFormatters.humanizeEnum(raw);
    return formatted.isEmpty ? null : formatted;
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return value.map((key, entry) => MapEntry(key.toString(), entry));
    }
    return null;
  }

  int? _asInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value);
    }
    return null;
  }

  List<String> _asStringList(dynamic value) {
    if (value is! List) {
      return const [];
    }
    return value
        .map((entry) => entry?.toString().trim() ?? '')
        .where((entry) => entry.isNotEmpty)
        .toList();
  }

  String? _cleanNullable(dynamic value) {
    final String? text = value?.toString().trim();
    if (text == null || text.isEmpty) {
      return null;
    }
    return text;
  }
}
