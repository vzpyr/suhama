import 'enums.dart';
import 'models.dart';

abstract final class CatalogSections {
  static const String trendingId = 'trending';
  static const String trendingTitle = 'Trending now';
  static const String popularId = 'popular';
  static const String popularTitle = 'Popular now';
  static const String topRatedId = 'top_rated';
  static const String topRatedTitle = 'Top rated';
}

class BrowseFeed {
  const BrowseFeed({required this.featured, required this.sections});

  final List<MediaSummary> featured;
  final List<MediaSection> sections;
}

abstract interface class CatalogProvider {
  MediaDomain get domain;
  String get providerName;
  List<CatalogFilter> get supportedFilters;

  Future<BrowseFeed> fetchHomeFeed({CatalogFilter filter = CatalogFilter.all});

  Future<SearchResponse> search(
    String query, {
    CatalogFilter filter = CatalogFilter.all,
    int page = 1,
  });

  Future<MediaDetail> fetchDetail(String id, {String? mediaTypeTag});
}
