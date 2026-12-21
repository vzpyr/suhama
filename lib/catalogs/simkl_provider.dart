import 'package:dio/dio.dart';

import '../core/catalog_provider.dart';
import '../core/config.dart';
import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/html_text.dart';
import '../core/models.dart';
import '../core/network.dart';

class SimklCatalogProvider implements CatalogProvider {
  SimklCatalogProvider(this._dio, this._readAccessToken);

  final Dio _dio;
  final String? Function() _readAccessToken;

  final Map<String, MediaSummary> _cachedCatalog = {};
  final Map<String, List<String>> _cachedAltTitles = {};

  @override
  MediaDomain get domain => MediaDomain.tv;

  @override
  String get providerName => 'Simkl';

  @override
  List<CatalogFilter> get supportedFilters => const [
    CatalogFilter.all,
    CatalogFilter.series,
    CatalogFilter.movies,
  ];

  Map<String, dynamic> get _publicParams => const {
    'client_id': AppConfig.simklClientId,
    'app-name': AppConfig.appSlug,
    'app-version': AppConfig.appVersion,
  };

  @override
  Future<BrowseFeed> fetchHomeFeed({
    CatalogFilter filter = CatalogFilter.all,
  }) async {
    try {
      final List<MediaSection> sections = [];
      List<MediaSummary> tvToday = const [];
      List<MediaSummary> movieToday = const [];

      if (filter == CatalogFilter.series) {
        final List<List<MediaSummary>> lists = await Future.wait([
          _fetchTrending('tv', 'today_100'),
          _fetchTrending('tv', 'week_100'),
          _fetchTrending('tv', 'month_100'),
        ]);
        tvToday = lists[0];
        sections.addAll([
          MediaSection(
            id: 'tv_today',
            title: 'Trending today',
            items: lists[0],
          ),
          MediaSection(
            id: 'tv_week',
            title: 'Popular this week',
            items: lists[1],
          ),
          MediaSection(
            id: 'tv_month',
            title: 'Top this month',
            items: lists[2],
          ),
        ]);
      } else if (filter == CatalogFilter.movies) {
        final List<List<MediaSummary>> lists = await Future.wait([
          _fetchTrending('movies', 'today_100'),
          _fetchTrending('movies', 'week_100'),
          _fetchTrending('movies', 'month_100'),
        ]);
        movieToday = lists[0];
        sections.addAll([
          MediaSection(
            id: 'movies_today',
            title: 'Trending today',
            items: lists[0],
          ),
          MediaSection(
            id: 'movies_week',
            title: 'Popular this week',
            items: lists[1],
          ),
          MediaSection(
            id: 'movies_month',
            title: 'Top this month',
            items: lists[2],
          ),
        ]);
      } else {
        final List<List<MediaSummary>> lists = await Future.wait([
          _fetchTrending('tv', 'today_100'),
          _fetchTrending('movies', 'today_100'),
          _fetchTrending('tv', 'week_100'),
          _fetchTrending('movies', 'week_100'),
          _fetchTrending('tv', 'month_100'),
          _fetchTrending('movies', 'month_100'),
        ]);
        tvToday = lists[0];
        movieToday = lists[1];
        sections.addAll([
          MediaSection(
            id: 'tv_today',
            title: 'Trending TV today',
            items: lists[0],
          ),
          MediaSection(
            id: 'movies_today',
            title: 'Trending movies today',
            items: lists[1],
          ),
          MediaSection(
            id: 'tv_week',
            title: 'Popular TV this week',
            items: lists[2],
          ),
          MediaSection(
            id: 'movies_week',
            title: 'Popular movies this week',
            items: lists[3],
          ),
          MediaSection(
            id: 'tv_month',
            title: 'Top TV this month',
            items: lists[4],
          ),
          MediaSection(
            id: 'movies_month',
            title: 'Top movies this month',
            items: lists[5],
          ),
        ]);
      }

      final List<MediaSection> nonEmpty = sections
          .where((section) => section.items.isNotEmpty)
          .toList();
      final List<MediaSummary> featured = _pickFeatured(tvToday, movieToday);

      return BrowseFeed(featured: featured, sections: nonEmpty);
    } catch (error) {
      throw AppNetworkException(
        'Could not load feed: ${describeDioError(error)}',
      );
    }
  }

  @override
  Future<SearchResponse> search(
    String query, {
    CatalogFilter filter = CatalogFilter.all,
    int page = 1,
  }) async {
    final String trimmed = query.trim();
    final String? token = _readAccessToken();

    if (token != null && token.isNotEmpty) {
      return _searchRemote(trimmed, token: token, filter: filter, page: page);
    }

    if (_cachedCatalog.isEmpty) {
      await fetchHomeFeed(filter: CatalogFilter.all);
    }

    final String lower = trimmed.toLowerCase();
    final List<MediaSummary> matches = [];
    for (final MapEntry<String, MediaSummary> entry in _cachedCatalog.entries) {
      final MediaSummary item = entry.value;
      if (filter == CatalogFilter.series && item.isMovie) {
        continue;
      }
      if (filter == CatalogFilter.movies && !item.isMovie) {
        continue;
      }
      if (lower.isEmpty) {
        matches.add(item);
        continue;
      }
      final bool titleMatch = item.title.toLowerCase().contains(lower);
      final bool genreMatch = item.genres.any(
        (genre) => genre.toLowerCase().contains(lower),
      );
      final List<String> altTitles = _cachedAltTitles[entry.key] ?? const [];
      final bool altMatch = altTitles.any(
        (alt) => alt.toLowerCase().contains(lower),
      );
      if (titleMatch || genreMatch || altMatch) {
        matches.add(item);
      }
    }

    return SearchResponse(
      items: matches,
      isPartialLocal: true,
      notice: 'Sign in to Simkl to search the full catalog',
    );
  }

  Future<SearchResponse> _searchRemote(
    String query, {
    required String token,
    required CatalogFilter filter,
    required int page,
  }) async {
    if (query.isEmpty) {
      final BrowseFeed feed = await fetchHomeFeed(filter: filter);
      final List<MediaSummary> items = feed.sections.isNotEmpty
          ? feed.sections.first.items
          : const [];
      return SearchResponse(items: items);
    }

    try {
      final Options options = Options(
        headers: {
          'Authorization': 'Bearer $token',
          'simkl-api-key': AppConfig.simklClientId,
        },
      );

      final List<Future<List<MediaSummary>>> requests = [];
      if (filter == CatalogFilter.all || filter == CatalogFilter.series) {
        requests.add(_searchEndpoint('tv', query, page, options));
      }
      if (filter == CatalogFilter.all || filter == CatalogFilter.movies) {
        requests.add(_searchEndpoint('movie', query, page, options));
      }

      final List<List<MediaSummary>> responses = await Future.wait(requests);
      final bool hasMore = responses.any((list) => list.length >= 20);

      final List<MediaSummary> combined = [];
      final Set<String> seen = {};
      final int maxLen = responses.fold<int>(
        0,
        (best, list) => list.length > best ? list.length : best,
      );
      for (int index = 0; index < maxLen; index++) {
        for (final List<MediaSummary> list in responses) {
          if (index < list.length) {
            final MediaSummary item = list[index];
            if (seen.add('${item.mediaTypeTag}_${item.id}')) {
              combined.add(item);
            }
          }
        }
      }

      return SearchResponse(items: combined, hasMore: hasMore);
    } catch (error) {
      throw AppNetworkException(
        'Could not search Simkl: ${describeDioError(error)}',
      );
    }
  }

  Future<List<MediaSummary>> _searchEndpoint(
    String type,
    String query,
    int page,
    Options options,
  ) async {
    final Response<dynamic> response = await _dio.get<dynamic>(
      '${AppConfig.simklApiBase}/search/$type',
      queryParameters: {
        'q': query,
        'page': page,
        'limit': 20,
        'extended': 'full',
        'client_id': AppConfig.simklClientId,
      },
      options: options,
    );
    final dynamic data = response.data;
    if (data is! List) {
      return const [];
    }
    final bool isMovie = type == 'movie';
    final List<MediaSummary> items = [];
    for (final dynamic entry in data) {
      final Map<String, dynamic>? map = _asMap(entry);
      if (map == null) {
        continue;
      }
      final MediaSummary? summary = _parseSummary(map, isMovie: isMovie);
      if (summary != null) {
        _cacheItem(summary, map['alt_titles']);
        items.add(summary);
      }
    }
    return items;
  }

  @override
  Future<MediaDetail> fetchDetail(String id, {String? mediaTypeTag}) async {
    final bool isMovie = mediaTypeTag == 'movie';
    final String pathSegment = isMovie ? 'movies' : 'tv';

    try {
      final Future<Response<dynamic>> detailFuture = _dio.get<dynamic>(
        '${AppConfig.simklApiBase}/$pathSegment/$id',
        queryParameters: {'extended': 'full', ..._publicParams},
      );
      final Future<List<EpisodeInfo>> episodesFuture = isMovie
          ? Future.value(const [])
          : _fetchEpisodes(id);

      final List<dynamic> results = await Future.wait([
        detailFuture,
        episodesFuture,
      ]);

      final Response<dynamic> detailResponse = results[0] as Response<dynamic>;
      final List<EpisodeInfo> episodes = results[1] as List<EpisodeInfo>;
      final Map<String, dynamic>? data = _asMap(detailResponse.data);
      if (data == null) {
        throw const AppNetworkException('Unexpected response format');
      }

      final String resolvedType = (data['type']?.toString() ?? '')
          .toLowerCase();
      final bool resolvedIsMovie = isMovie || resolvedType == 'movie';
      final MediaSummary? parsedSummary = _parseSummary(
        data,
        isMovie: resolvedIsMovie,
        fallbackId: id,
      );
      if (parsedSummary == null) {
        throw const AppNetworkException('Missing item ID');
      }

      final Map<String, dynamic>? ids = _asMap(data['ids']);
      final String? slug = _cleanNullable(ids?['slug']);
      final String? imdbId = _cleanNullable(ids?['imdb']);
      final String? tmdbId = _cleanNullable(ids?['tmdb']);
      final String? tvdbId = _cleanNullable(ids?['tvdb']);

      final Map<String, String> externalIds = {
        'simkl': parsedSummary.id,
        'imdb': ?imdbId,
        'tmdb': ?tmdbId,
        'tvdb': ?tvdbId,
        'slug': ?slug,
      };

      final String simklPath = resolvedIsMovie ? 'movies' : 'tv';
      final List<ExternalLinkInfo> externalLinks = [
        ExternalLinkInfo(
          label: 'Simkl',
          url:
              'https://simkl.com/$simklPath/${parsedSummary.id}${slug != null ? '/$slug' : ''}',
          siteType: 'INFO',
        ),
        if (imdbId != null)
          ExternalLinkInfo(
            label: 'IMDb',
            url: 'https://www.imdb.com/title/$imdbId/',
            siteType: 'INFO',
          ),
        if (tmdbId != null)
          ExternalLinkInfo(
            label: 'TMDB',
            url:
                'https://www.themoviedb.org/${resolvedIsMovie ? 'movie' : 'tv'}/$tmdbId',
            siteType: 'INFO',
          ),
      ];

      final List<RatingEntry> ratings = _parseRatings(_asMap(data['ratings']));
      final Map<String, int> statusCounts = _parseUserStats(
        _asMap(data['users_stats']),
      );

      final int? rank = _asInt(data['rank']);
      final String? dropRate =
          _cleanNullable(data['droprate']) ?? _cleanNullable(data['drop_rate']);
      final num? budget = _asNum(data['budget']);
      final num? revenue = _asNum(data['revenue']);
      final Map<String, dynamic>? usersStats = _asMap(data['users_stats']);
      final int? watchingCount = _asInt(usersStats?['watching']);
      final int? completedCount = _asInt(usersStats?['completed']);

      final List<MediaStat> stats = [
        if (rank != null && rank > 0) MediaStat(label: 'Rank', value: '#$rank'),
        if (dropRate != null) MediaStat(label: 'Drop rate', value: dropRate),
        if (watchingCount != null && watchingCount > 0)
          MediaStat(
            label: 'Watching',
            value: AppFormatters.compactCount(watchingCount),
          ),
        if (completedCount != null && completedCount > 0)
          MediaStat(
            label: 'Completed',
            value: AppFormatters.compactCount(completedCount),
          ),
        if (budget != null && budget > 0)
          MediaStat(label: 'Budget', value: AppFormatters.money(budget)),
        if (revenue != null && revenue > 0)
          MediaStat(label: 'Revenue', value: AppFormatters.money(revenue)),
      ];

      final String? director = _cleanNullable(data['director']);
      final List<StaffCredit> staff = director != null
          ? [StaffCredit(id: 'director', name: director, role: 'Director')]
          : const [];

      final String? trailerUrl = _parseTrailerUrl(data);
      final List<MediaSummary> recommendations = _parseRecommendations(
        data['users_recommendations'] ?? data['similar'],
      );

      final String? startDate = _parseDateString(
        _cleanNullable(data['first_aired']) ??
            _cleanNullable(data['released']) ??
            _cleanNullable(data['release_date']),
      );
      final String? endDate = _parseDateString(
        _cleanNullable(data['last_aired']),
      );
      final String? yearRange = _cleanNullable(data['year_start_end']);
      final String overview = HtmlText.clean(data['overview']?.toString());
      final String? rawStatus = _cleanNullable(data['status']);

      return MediaDetail(
        summary: parsedSummary,
        description: overview.isEmpty ? null : overview,
        format: resolvedIsMovie ? 'Movie' : 'TV series',
        status: rawStatus != null
            ? AppFormatters.humanizeEnum(rawStatus)
            : null,
        seasonLabel: yearRange ?? parsedSummary.year?.toString(),
        startDate: startDate,
        endDate: endDate,
        runtimeMinutes: _parseRuntime(data['runtime']),
        episodeCount: _asInt(data['total_episodes']),
        countryOfOrigin: _cleanNullable(data['country'])?.toUpperCase(),
        certification: _cleanNullable(data['certification']),
        network: _cleanNullable(data['network']),
        genres: _asStringList(data['genres']),
        stats: stats,
        ratings: ratings,
        staff: staff,
        recommendations: recommendations,
        externalLinks: externalLinks,
        episodes: episodes,
        trailerUrl: trailerUrl,
        dropRate: dropRate,
        externalIds: externalIds,
        statusCounts: statusCounts,
      );
    } catch (error) {
      throw AppNetworkException(
        'Could not load details: ${describeDioError(error)}',
      );
    }
  }

  Future<List<MediaSummary>> _fetchTrending(String type, String window) async {
    final Response<dynamic> response = await _dio.get<dynamic>(
      '${AppConfig.simklDataBase}/discover/trending/$type/$window.json',
      queryParameters: _publicParams,
    );
    final dynamic data = response.data;
    if (data is! List) {
      return const [];
    }
    final bool isMovie = type == 'movies';
    final List<MediaSummary> items = [];
    final Set<String> seen = {};
    for (final dynamic entry in data) {
      final Map<String, dynamic>? map = _asMap(entry);
      if (map == null) {
        continue;
      }
      final MediaSummary? summary = _parseSummary(map, isMovie: isMovie);
      if (summary == null) {
        continue;
      }
      if (seen.add(summary.id)) {
        _cacheItem(summary, map['alt_titles']);
        items.add(summary);
      }
    }
    return items;
  }

  Future<List<EpisodeInfo>> _fetchEpisodes(String id) async {
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        '${AppConfig.simklApiBase}/tv/episodes/$id',
        queryParameters: {'extended': 'full', ..._publicParams},
      );
      final dynamic data = response.data;
      if (data is! List) {
        return const [];
      }
      final List<EpisodeInfo> episodes = [];
      for (final dynamic entry in data) {
        final Map<String, dynamic>? map = _asMap(entry);
        if (map == null) {
          continue;
        }
        final String type = (map['type']?.toString() ?? '').toLowerCase();
        if (type != 'episode') {
          continue;
        }
        final int? number = _asInt(map['episode']);
        if (number == null) {
          continue;
        }
        final int? season = _asInt(map['season']);
        final String title = _cleanNullable(map['title']) ?? 'Episode $number';
        final String description = HtmlText.clean(
          map['description']?.toString(),
        );
        final String? dateRaw = _cleanNullable(map['date']);
        final DateTime? airDate = dateRaw != null
            ? DateTime.tryParse(dateRaw)
            : null;
        final Map<String, dynamic>? ratingsMap = _asMap(map['ratings']);
        final double? imdbRating = _asNum(
          _asMap(ratingsMap?['imdb'])?['rating'],
        )?.toDouble();

        episodes.add(
          EpisodeInfo(
            number: number,
            title: title,
            season: season,
            description: description.isEmpty ? null : description,
            thumbnailUrl: _episodeImageUrl(_cleanNullable(map['img'])),
            airDate: airDate,
            runtimeMinutes: _parseRuntime(map['runtime']),
            rating: imdbRating,
            isAired: map['aired'] == true,
          ),
        );
      }
      episodes.sort((a, b) {
        final int seasonCompare = (a.season ?? 0).compareTo(b.season ?? 0);
        if (seasonCompare != 0) {
          return seasonCompare;
        }
        return a.number.compareTo(b.number);
      });
      return episodes;
    } catch (_) {
      return const [];
    }
  }

  void _cacheItem(MediaSummary summary, dynamic rawAltTitles) {
    final String key = '${summary.mediaTypeTag ?? 'tv'}_${summary.id}';
    _cachedCatalog[key] = summary;
    final List<String> alts = _extractAltTitles(rawAltTitles);
    if (alts.isNotEmpty) {
      _cachedAltTitles[key] = alts;
    }
  }

  List<String> _extractAltTitles(dynamic raw) {
    if (raw is! List) {
      return const [];
    }
    final List<String> titles = [];
    for (final dynamic entry in raw) {
      if (entry is String) {
        final String trimmed = entry.trim();
        if (trimmed.isNotEmpty) {
          titles.add(trimmed);
        }
      } else {
        final String? name = _cleanNullable(_asMap(entry)?['name']);
        if (name != null) {
          titles.add(name);
        }
      }
    }
    return titles;
  }

  List<MediaSummary> _pickFeatured(
    List<MediaSummary> tvToday,
    List<MediaSummary> movieToday,
  ) {
    final List<MediaSummary> pool = [];
    final int maxLen = tvToday.length > movieToday.length
        ? tvToday.length
        : movieToday.length;
    for (int index = 0; index < maxLen; index++) {
      if (index < tvToday.length) {
        pool.add(tvToday[index]);
      }
      if (index < movieToday.length) {
        pool.add(movieToday[index]);
      }
    }
    final List<MediaSummary> withBanner = pool
        .where((item) => item.bannerUrl != null && item.bannerUrl!.isNotEmpty)
        .toList();
    final List<MediaSummary> withoutBanner = pool
        .where((item) => item.bannerUrl == null || item.bannerUrl!.isEmpty)
        .toList();
    return [...withBanner, ...withoutBanner].take(6).toList();
  }

  MediaSummary? _parseSummary(
    Map<String, dynamic> map, {
    required bool isMovie,
    String? fallbackId,
  }) {
    final Map<String, dynamic>? ids = _asMap(map['ids']);
    final String? resolvedId =
        _cleanNullable(ids?['simkl_id']) ??
        _cleanNullable(ids?['simkl']) ??
        fallbackId;
    if (resolvedId == null || resolvedId.isEmpty) {
      return null;
    }
    final String title = _cleanNullable(map['title']) ?? 'Untitled';
    final String? posterPath = _cleanNullable(map['poster']);
    final String? fanartPath = _cleanNullable(map['fanart']);
    final String? logoPath = _cleanNullable(map['logo']);
    final String? rawStatus = _cleanNullable(map['status']);
    final String overview = HtmlText.clean(map['overview']?.toString());
    final int? year =
        _asInt(map['year']) ??
        _parseYear(
          _cleanNullable(map['release_date']) ??
              _cleanNullable(map['released']) ??
              _cleanNullable(map['first_aired']),
        );
    final double? score = _bestScore(_asMap(map['ratings']));

    return MediaSummary(
      id: resolvedId,
      domain: MediaDomain.tv,
      provider: providerName,
      title: title,
      coverUrl: _posterUrl(posterPath),
      bannerUrl: _fanartUrl(fanartPath),
      logoUrl: _logoUrl(logoPath),
      format: isMovie ? 'Movie' : 'TV series',
      status: rawStatus != null ? AppFormatters.humanizeEnum(rawStatus) : null,
      score: score,
      year: year,
      unitCount: isMovie ? null : _asInt(map['total_episodes']),
      genres: _asStringList(map['genres']),
      overview: overview.isEmpty ? null : overview,
      isMovie: isMovie,
      mediaTypeTag: isMovie ? 'movie' : 'tv',
    );
  }

  List<MediaSummary> _parseRecommendations(dynamic raw) {
    if (raw is! List) {
      return const [];
    }
    final Set<String> seen = {};
    final List<MediaSummary> items = [];
    for (final dynamic entry in raw) {
      final Map<String, dynamic>? map = _asMap(entry);
      if (map == null) {
        continue;
      }
      final String type = (map['type']?.toString() ?? '').toLowerCase();
      final bool isMovie = type == 'movie';
      final MediaSummary? summary = _parseSummary(map, isMovie: isMovie);
      if (summary != null &&
          seen.add('${summary.mediaTypeTag}_${summary.id}')) {
        items.add(summary);
      }
    }
    return items;
  }

  List<RatingEntry> _parseRatings(Map<String, dynamic>? ratingsMap) {
    if (ratingsMap == null) {
      return const [];
    }
    final List<RatingEntry> entries = [];
    const List<({String key, String label})> sources = [
      (key: 'simkl', label: 'Simkl'),
      (key: 'imdb', label: 'IMDb'),
      (key: 'tmdb', label: 'TMDB'),
      (key: 'mal', label: 'MAL'),
    ];
    for (final ({String key, String label}) source in sources) {
      final Map<String, dynamic>? entry = _asMap(ratingsMap[source.key]);
      final num? rating = _asNum(entry?['rating']);
      if (rating == null || rating <= 0) {
        continue;
      }
      entries.add(
        RatingEntry(
          source: source.label,
          score: rating.toDouble(),
          votes: _asInt(entry?['votes']),
        ),
      );
    }
    return entries;
  }

  Map<String, int> _parseUserStats(Map<String, dynamic>? usersStats) {
    if (usersStats == null) {
      return const {};
    }
    final Map<String, int> counts = {};
    const List<({String key, String label})> fields = [
      (key: 'watching', label: 'Watching'),
      (key: 'plan_to_watch', label: 'Plan to watch'),
      (key: 'completed', label: 'Completed'),
      (key: 'hold', label: 'On hold'),
      (key: 'dropped', label: 'Dropped'),
    ];
    for (final ({String key, String label}) field in fields) {
      final int? count = _asInt(usersStats[field.key]);
      if (count != null && count > 0) {
        counts[field.label] = count;
      }
    }
    return counts;
  }

  String? _parseTrailerUrl(Map<String, dynamic> data) {
    final dynamic trailers = data['trailers'];
    if (trailers is List) {
      for (final dynamic entry in trailers) {
        final String? youtube = _cleanNullable(_asMap(entry)?['youtube']);
        if (youtube != null) {
          return 'https://www.youtube.com/watch?v=$youtube';
        }
      }
    }
    final String? single = _cleanNullable(data['trailer']);
    if (single != null) {
      return 'https://www.youtube.com/watch?v=$single';
    }
    return null;
  }

  double? _bestScore(Map<String, dynamic>? ratingsMap) {
    if (ratingsMap == null) {
      return null;
    }
    final num? simkl = _asNum(_asMap(ratingsMap['simkl'])?['rating']);
    if (simkl != null && simkl > 0) {
      return simkl.toDouble();
    }
    final num? imdb = _asNum(_asMap(ratingsMap['imdb'])?['rating']);
    if (imdb != null && imdb > 0) {
      return imdb.toDouble();
    }
    return null;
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

  String? _fanartUrl(String? path) {
    if (path == null || path.isEmpty) {
      return null;
    }
    final String encoded = Uri.encodeComponent(
      'https://simkl.in/fanart/${path}_medium.webp',
    );
    return 'https://wsrv.nl/?url=$encoded&q=90';
  }

  String? _episodeImageUrl(String? path) {
    if (path == null || path.isEmpty) {
      return null;
    }
    final String encoded = Uri.encodeComponent(
      'https://simkl.in/episodes/${path}_m.webp',
    );
    return 'https://wsrv.nl/?url=$encoded&q=90';
  }

  String? _logoUrl(String? path) {
    if (path == null || path.isEmpty) {
      return null;
    }
    return 'https://simkl.in/logos/${path}_w.avif';
  }

  int? _parseYear(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final DateTime? iso = DateTime.tryParse(raw);
    if (iso != null) {
      return iso.year;
    }
    final List<String> slashParts = raw.split('/');
    if (slashParts.length == 3) {
      return int.tryParse(slashParts[2]);
    }
    final RegExpMatch? match = RegExp(r'\b(19|20)\d{2}\b').firstMatch(raw);
    return match != null ? int.tryParse(match.group(0)!) : null;
  }

  String? _parseDateString(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final DateTime? iso = DateTime.tryParse(raw);
    if (iso != null) {
      return AppFormatters.date(iso);
    }
    final List<String> slashParts = raw.split('/');
    if (slashParts.length == 3) {
      final int? month = int.tryParse(slashParts[0]);
      final int? day = int.tryParse(slashParts[1]);
      final int? year = int.tryParse(slashParts[2]);
      final String formatted = AppFormatters.fuzzyDate(
        year: year,
        month: month,
        day: day,
      );
      return formatted.isEmpty ? null : formatted;
    }
    return raw;
  }

  int? _parseRuntime(dynamic raw) {
    if (raw is int) {
      return raw > 0 ? raw : null;
    }
    if (raw is num) {
      final int value = raw.toInt();
      return value > 0 ? value : null;
    }
    if (raw is String) {
      final RegExpMatch? match = RegExp(r'\d+').firstMatch(raw);
      if (match == null) {
        return null;
      }
      final int? value = int.tryParse(match.group(0)!);
      return value != null && value > 0 ? value : null;
    }
    return null;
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

  num? _asNum(dynamic value) {
    if (value is num) {
      return value;
    }
    if (value is String) {
      return num.tryParse(value);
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
