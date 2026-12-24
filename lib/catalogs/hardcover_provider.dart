import 'package:dio/dio.dart';

import '../core/catalog_provider.dart';
import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/html_text.dart';
import '../core/models.dart';
import '../core/network.dart';
import '../tracker/hardcover_tracker_client.dart';
import '../tracker/hardcover_tracker_models.dart';

class HardcoverCatalogProvider implements CatalogProvider {
  HardcoverCatalogProvider(this._dio, this._token);

  final Dio _dio;
  final String _token;

  @override
  MediaDomain get domain => MediaDomain.books;

  @override
  String get providerName => 'Hardcover';

  @override
  List<CatalogFilter> get supportedFilters => const [];

  static const String _summaryFields = '''
id
title
subtitle
description
image {
  url
}
release_year
pages
rating
ratings_count
users_count
book_category_id
contributions(limit: 4) {
  author {
    name
  }
}
taggings(limit: 5) {
  tag {
    tag
    tag_category {
      category
    }
  }
}
''';

  HardcoverTrackerClient get _client => HardcoverTrackerClient(_dio);

  @override
  Future<BrowseFeed> fetchHomeFeed({
    CatalogFilter filter = CatalogFilter.all,
  }) async {
    _requireToken();
    final String query =
        '''
query {
  trending: books_trending(duration: week, limit: 20) {
    ids
    error
  }
  popular: books(
    where: {book_status_id: {_eq: 1}}
    order_by: [{users_count: desc}, {users_read_count: desc}]
    limit: 20
  ) {
    $_summaryFields
  }
  topRated: books(
    where: {book_status_id: {_eq: 1}, ratings_count: {_gte: 50}, rating: {_gte: 3.5}}
    order_by: [{rating: desc}, {ratings_count: desc}]
    limit: 20
  ) {
    $_summaryFields
  }
}
''';
    final Map<String, dynamic> data = await _client.postGraphQL(
      token: _token,
      query: query,
    );
    final List<MediaSummary> trending = await _fetchTrendingBooks(
      _asMap(data['trending']),
    );
    final List<MediaSummary> popular = _parseBookList(data['popular']);
    final List<MediaSummary> topRated = _parseBookList(data['topRated']);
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
    final List<MediaSummary> featuredSource = sections.isNotEmpty
        ? sections.first.items
        : const [];
    final List<MediaSummary> featured = _pickFeatured(featuredSource);
    return BrowseFeed(featured: featured, sections: sections);
  }

  Future<List<MediaSummary>> _fetchTrendingBooks(
    Map<String, dynamic>? trending,
  ) async {
    if (trending == null) {
      return const [];
    }
    final String? error = _cleanNullable(trending['error']);
    if (error != null) {
      throw AppNetworkException(error);
    }
    final List<int> ids = _asIntList(trending['ids']);
    if (ids.isEmpty) {
      return const [];
    }
    final String query =
        '''
query (\$ids: [Int!]!) {
  books(where: {id: {_in: \$ids}, book_status_id: {_eq: 1}}, limit: 20) {
    $_summaryFields
  }
}
''';
    final Map<String, dynamic> data = await _client.postGraphQL(
      token: _token,
      query: query,
      variables: {'ids': ids},
    );
    final Map<String, MediaSummary> byId = {};
    for (final MediaSummary item in _parseBookList(data['books'])) {
      byId[item.id] = item;
    }
    final List<MediaSummary> ordered = [];
    for (final int id in ids) {
      final MediaSummary? item = byId['$id'];
      if (item != null) {
        ordered.add(item);
      }
    }
    return ordered;
  }

  @override
  Future<SearchResponse> search(
    String query, {
    CatalogFilter filter = CatalogFilter.all,
    int page = 1,
  }) async {
    _requireToken();
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const SearchResponse(items: []);
    }
    const String searchQuery = '''
query (\$query: String!, \$page: Int!) {
  search(query: \$query, query_type: "Book", per_page: 24, page: \$page) {
    ids
    error
  }
}
''';
    final Map<String, dynamic> data = await _client.postGraphQL(
      token: _token,
      query: searchQuery,
      variables: {'query': trimmed, 'page': page < 1 ? 1 : page},
    );
    final Map<String, dynamic>? result = _asMap(data['search']);
    final String? error = _cleanNullable(result?['error']);
    if (error != null) {
      throw AppNetworkException(error);
    }
    final List<int> ids = _asIntList(result?['ids']);
    if (ids.isEmpty) {
      return const SearchResponse(items: []);
    }
    const String booksQuery =
        '''
query (\$ids: [Int!]!) {
  books(
    where: {id: {_in: \$ids}, book_status_id: {_eq: 1}}
    limit: 24
  ) {
    $_summaryFields
  }
}
''';
    final Map<String, dynamic> booksData = await _client.postGraphQL(
      token: _token,
      query: booksQuery,
      variables: {'ids': ids},
    );
    final Map<String, MediaSummary> byId = {};
    for (final MediaSummary item in _parseBookList(booksData['books'])) {
      byId[item.id] = item;
    }
    final List<MediaSummary> items = [];
    for (final int id in ids) {
      final MediaSummary? item = byId['$id'];
      if (item != null) {
        items.add(item);
      }
    }
    return SearchResponse(items: items, hasMore: ids.length >= 24);
  }

  @override
  Future<MediaDetail> fetchDetail(String id, {String? mediaTypeTag}) async {
    _requireToken();
    final int? bookId = int.tryParse(id);
    if (bookId == null) {
      throw const AppNetworkException('Could not load details: invalid ID');
    }
    const String query = '''
query (\$id: Int!) {
  books_by_pk(id: \$id) {
    id
    title
    subtitle
    description
    image {
      url
    }
    release_year
    release_date
    pages
    rating
    ratings_count
    users_count
    users_read_count
    reviews_count
    book_category_id
    slug
    contributions(limit: 10) {
      author {
        name
      }
      contribution
    }
    taggings(limit: 20) {
      spoiler
      tag {
        tag
        tag_category {
          category
        }
      }
    }
  }
}
''';
    final Map<String, dynamic> data = await _client.postGraphQL(
      token: _token,
      query: query,
      variables: {'id': bookId},
    );
    final Map<String, dynamic>? book = _asMap(data['books_by_pk']);
    if (book == null) {
      throw const AppNetworkException('Could not load details: item not found');
    }
    final MediaSummary summary = hardcoverSummaryFromJson(book);
    final String description = HtmlText.clean(book['description']?.toString());
    final double? rating = _asDouble(book['rating']);
    final int? ratingsCount = _asInt(book['ratings_count']);
    final int? usersCount = _asInt(book['users_count']);
    final int? usersReadCount = _asInt(book['users_read_count']);
    final int? reviewsCount = _asInt(book['reviews_count']);
    final int? pages = _asInt(book['pages']);
    final String? slug = _cleanNullable(book['slug']);
    final List<MediaTag> tags = _parseTags(book['taggings']);
    final List<String> genres = [];
    for (final MediaTag tag in tags) {
      final String category = (tag.category ?? '').toLowerCase();
      if (category.contains('genre') && !genres.contains(tag.name)) {
        genres.add(tag.name);
      }
    }
    final List<String> authors = hardcoverAuthorNames(book);
    final List<String> seriesNames = [];
    final dynamic rawSeries = book['book_series'];
    if (rawSeries is List) {
      for (final dynamic raw in rawSeries) {
        final Map<String, dynamic>? entry = _asMap(raw);
        final String? name = _cleanNullable(_asMap(entry?['series'])?['name']);
        if (name != null && !seriesNames.contains(name)) {
          seriesNames.add(name);
        }
      }
    }
    final String? releaseDate = _cleanNullable(book['release_date']);
    final List<MediaStat> stats = [
      if (ratingsCount != null && ratingsCount > 0)
        MediaStat(
          label: 'Ratings',
          value: AppFormatters.compactCount(ratingsCount),
        ),
      if (usersCount != null && usersCount > 0)
        MediaStat(
          label: 'Readers',
          value: AppFormatters.compactCount(usersCount),
        ),
      if (usersReadCount != null && usersReadCount > 0)
        MediaStat(
          label: 'Read',
          value: AppFormatters.compactCount(usersReadCount),
        ),
      if (reviewsCount != null && reviewsCount > 0)
        MediaStat(
          label: 'Reviews',
          value: AppFormatters.compactCount(reviewsCount),
        ),
      if (pages != null && pages > 0)
        MediaStat(label: 'Pages', value: '$pages'),
    ];
    final List<RatingEntry> ratings = [
      if (rating != null && rating > 0)
        RatingEntry(
          source: 'Hardcover',
          score: rating * 2,
          votes: ratingsCount,
        ),
    ];
    final List<ExternalLinkInfo> links = [
      ExternalLinkInfo(
        label: 'Hardcover',
        url: 'https://hardcover.app/books/${slug ?? bookId}',
        siteType: 'INFO',
      ),
    ];
    return MediaDetail(
      summary: summary,
      description: description.isEmpty ? null : description,
      format: summary.format,
      startDate: releaseDate,
      chapterCount: null,
      genres: genres.isNotEmpty ? genres : summary.genres,
      tags: tags,
      stats: stats,
      ratings: ratings,
      externalLinks: links,
      externalIds: {'hardcover': '$bookId'},
      studios: authors,
    );
  }

  List<MediaSummary> _parseBookList(dynamic raw) {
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
      final MediaSummary summary = hardcoverSummaryFromJson(map);
      if (summary.id.isEmpty || !seen.add(summary.id)) {
        continue;
      }
      items.add(summary);
    }
    return items;
  }

  List<MediaSummary> _pickFeatured(List<MediaSummary> source) {
    if (source.isEmpty) {
      return const [];
    }
    final List<MediaSummary> withCover = source
        .where((item) => item.coverUrl != null && item.coverUrl!.isNotEmpty)
        .toList();
    final List<MediaSummary> withoutCover = source
        .where((item) => item.coverUrl == null || item.coverUrl!.isEmpty)
        .toList();
    return [...withCover, ...withoutCover].take(6).toList();
  }

  List<MediaTag> _parseTags(dynamic raw) {
    if (raw is! List) {
      return const [];
    }
    final Set<String> seen = {};
    final List<MediaTag> tags = [];
    for (final dynamic entry in raw) {
      final Map<String, dynamic>? map = _asMap(entry);
      final Map<String, dynamic>? tag = _asMap(map?['tag']);
      final String? name = _cleanNullable(tag?['tag']);
      if (map == null || name == null || !seen.add(name)) {
        continue;
      }
      tags.add(
        MediaTag(
          name: name,
          category: _cleanNullable(_asMap(tag?['tag_category'])?['category']),
          isSpoiler: map['spoiler'] == true,
        ),
      );
    }
    return tags;
  }

  void _requireToken() {
    if (_token.trim().isEmpty) {
      throw const HardcoverAuthException('Authentication required');
    }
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
  if (raw is double) {
    return raw;
  }
  if (raw is num) {
    return raw.toDouble();
  }
  if (raw is String) {
    return double.tryParse(raw);
  }
  return null;
}

List<int> _asIntList(Object? raw) {
  if (raw is! List) {
    return const [];
  }
  final List<int> values = [];
  for (final dynamic item in raw) {
    final int? value = _asInt(item);
    if (value != null) {
      values.add(value);
    }
  }
  return values;
}

String? _cleanNullable(Object? raw) {
  final String? text = raw?.toString().trim();
  if (text == null || text.isEmpty) {
    return null;
  }
  return text;
}
