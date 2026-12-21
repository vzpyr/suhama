import 'enums.dart';
import 'models.dart';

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
