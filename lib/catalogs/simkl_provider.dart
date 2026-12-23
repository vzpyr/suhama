import 'package:dio/dio.dart';

import '../core/catalog_provider.dart';
import '../core/config.dart';
import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/html_text.dart';
import '../core/models.dart';
import '../core/network.dart';
import '../tracker/simkl_tracker_client.dart';

typedef SimklAuthorizedRunner = Future<T> Function<T>(
  Future<T> Function(String accessToken) action,
);

class SimklCatalogProvider implements CatalogProvider {
  SimklCatalogProvider(
    this._dio, {
    this.isLoggedIn = false,
    this.runAuthorized,
  });

  final Dio _dio;
  final bool isLoggedIn;
  final SimklAuthorizedRunner? runAuthorized;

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

  Map<String, dynamic> get _publicParams => {
    'client_id': AppConfig.simklClientId,
    'app-name': AppConfig.appSlug,
    'app-version': AppConfig.appVersion,
  };

  @override
  Future<BrowseFeed> fetchHomeFeed({
    CatalogFilter filter = CatalogFilter.all,
  }) async {
    try {
      Future<List<MediaSummary>> load(String window) async {
        if (filter == CatalogFilter.series) {
          return _fetchTrending('tv', window);
        }
        if (filter == CatalogFilter.movies) {
          return _fetchTrending('movies', window);
        }
        final List<List<MediaSummary>> lists = await Future.wait([
          _fetchTrending('tv', window),
          _fetchTrending('movies', window),
        ]);
        return _merge(lists[0], lists[1]);
      }

      final List<List<MediaSummary>> lists = await Future.wait([
        load('today_100'),
        load('week_100'),
        load('month_100'),
      ]);
      final List<MediaSummary> trending = lists[0];
      final List<MediaSummary> popular = lists[1];
      final List<MediaSummary> topRated = [...lists[2]]
        ..sort(
          (MediaSummary a, MediaSummary b) =>
              (b.score ?? 0).compareTo(a.score ?? 0),
        );

      final List<MediaSection> sections = [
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
      final List<MediaSummary> featured = _pickFeatured(trending);

      return BrowseFeed(featured: featured, sections: sections);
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
    final SimklAuthorizedRunner? runner = runAuthorized;
    if (trimmed.isNotEmpty && isLoggedIn && runner != null) {
      return _searchRemote(trimmed, filter: filter, page: page, runner: runner);
    }

    return _searchCached(trimmed, filter: filter);
  }

  Future<SearchResponse> _searchCached(
    String trimmed, {
    required CatalogFilter filter,
  }) async {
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
      notice: 'Log in to Simkl in settings for full search',
    );
  }

  Future<SearchResponse> _searchRemote(
    String query, {
    required CatalogFilter filter,
    required int page,
    required SimklAuthorizedRunner runner,
  }) async {
    const int limit = 20;
    try {
      return await runner((String accessToken) async {
        Future<List<MediaSummary>> fetchType(String type, bool isMovie) async {
          final Response<dynamic> response;
          try {
            response = await _dio.get<dynamic>(
              '${AppConfig.simklApiBase}/search/$type',
              queryParameters: {
                'q': query,
                'limit': limit,
                'page': page,
                'extended': 'full',
                'client_id': AppConfig.simklClientId,
              },
              options: Options(
                headers: {
                  'Accept': 'application/json',
                  'Authorization': 'Bearer ${accessToken.trim()}',
                  'simkl-api-key': AppConfig.simklClientId,
                },
              ),
            );
          } on DioException catch (error) {
            if (error.response?.statusCode == 401) {
              throw const SimklAuthException('Authentication required');
            }
            rethrow;
          }
          final dynamic data = response.data;
          if (data is! List) {
            return const [];
          }
          final List<MediaSummary> parsed = [];
          for (final dynamic raw in data) {
            final Map<String, dynamic>? outer = _asMap(raw);
            if (outer == null) {
              continue;
            }
            final Map<String, dynamic> map =
                _asMap(outer[isMovie ? 'movie' : 'show']) ?? outer;
            final MediaSummary? summary = _parseSummary(map, isMovie: isMovie);
            if (summary != null) {
              parsed.add(summary);
            }
          }
          return parsed;
        }

        if (filter == CatalogFilter.series) {
          final List<MediaSummary> items = await fetchType('tv', false);
          return SearchResponse(items: items, hasMore: items.length >= limit);
        }
        if (filter == CatalogFilter.movies) {
          final List<MediaSummary> items = await fetchType('movie', true);
          return SearchResponse(items: items, hasMore: items.length >= limit);
        }
        final List<List<MediaSummary>> results = await Future.wait([
          fetchType('tv', false),
          fetchType('movie', true),
        ]);
        return SearchResponse(
          items: _merge(results[0], results[1]),
          hasMore: results[0].length >= limit || results[1].length >= limit,
        );
      });
    } on SimklAuthException {
      return _searchCached(query, filter: filter);
    } on DioException catch (error) {
      throw AppNetworkException(
        'Could not search: ${describeDioError(error)}',
        statusCode: error.response?.statusCode,
      );
    }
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

      final String? rawStartDate =
          _cleanNullable(data['first_aired']) ??
          _cleanNullable(data['released']) ??
          _cleanNullable(data['release_date']);
      final String? startDate = _parseDateString(rawStartDate);
      final DateTime? startDateTime = _parseDateTimeString(rawStartDate);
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
        startDateTime: startDateTime,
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

  List<MediaSummary> _merge(
    List<MediaSummary> first,
    List<MediaSummary> second,
  ) {
    final List<MediaSummary> merged = [];
    final Set<String> seen = {};
    final int maxLen = first.length > second.length
        ? first.length
        : second.length;
    for (int index = 0; index < maxLen; index++) {
      if (index < first.length) {
        final MediaSummary item = first[index];
        if (seen.add('${item.mediaTypeTag ?? 'tv'}_${item.id}')) {
          merged.add(item);
        }
      }
      if (index < second.length) {
        final MediaSummary item = second[index];
        if (seen.add('${item.mediaTypeTag ?? 'tv'}_${item.id}')) {
          merged.add(item);
        }
      }
    }
    return merged;
  }

  List<MediaSummary> _pickFeatured(List<MediaSummary> items) {
    final List<MediaSummary> withBanner = items
        .where((item) => item.bannerUrl != null && item.bannerUrl!.isNotEmpty)
        .toList();
    final List<MediaSummary> withoutBanner = items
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

  DateTime? _parseDateTimeString(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final DateTime? iso = DateTime.tryParse(raw);
    if (iso != null) {
      return DateTime(iso.year, iso.month, iso.day);
    }
    final List<String> slashParts = raw.split('/');
    if (slashParts.length == 3) {
      final int? month = int.tryParse(slashParts[0]);
      final int? day = int.tryParse(slashParts[1]);
      final int? year = int.tryParse(slashParts[2]);
      if (month != null && day != null && year != null) {
        return DateTime(year, month, day);
      }
    }
    return null;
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
