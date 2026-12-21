enum MediaDomain {
  anime,
  tv,
  manga,
  novels;

  String get label => switch (this) {
    MediaDomain.anime => 'Anime',
    MediaDomain.tv => 'TV',
    MediaDomain.manga => 'Manga',
    MediaDomain.novels => 'Novels',
  };

  MediaMedium get medium => switch (this) {
    MediaDomain.anime || MediaDomain.tv => MediaMedium.video,
    MediaDomain.manga => MediaMedium.image,
    MediaDomain.novels => MediaMedium.text,
  };

  String get actionLabel => switch (medium) {
    MediaMedium.video => 'Watch',
    MediaMedium.image || MediaMedium.text => 'Read',
  };

  String get unitPlural => switch (medium) {
    MediaMedium.video => 'Episodes',
    MediaMedium.image || MediaMedium.text => 'Chapters',
  };

  String get emptyExtensionsMessage => switch (this) {
    MediaDomain.anime => 'Anime extensions appear here',
    MediaDomain.tv => 'TV extensions appear here',
    MediaDomain.manga => 'Manga extensions appear here',
    MediaDomain.novels => 'Novel extensions appear here',
  };

  String get catalogAttribution => switch (this) {
    MediaDomain.anime || MediaDomain.manga || MediaDomain.novels => 'AniList',
    MediaDomain.tv => 'Simkl',
  };

  String get searchHint => switch (this) {
    MediaDomain.anime => 'Search anime',
    MediaDomain.tv => 'Search TV and movies',
    MediaDomain.manga => 'Search manga',
    MediaDomain.novels => 'Search light novels',
  };
}

enum MediaMedium { video, image, text }

enum CatalogFilter {
  all,
  series,
  movies,
  trending,
  topRated,
  newest;

  String get label => switch (this) {
    CatalogFilter.all => 'All',
    CatalogFilter.series => 'TV series',
    CatalogFilter.movies => 'Movies',
    CatalogFilter.trending => 'Trending',
    CatalogFilter.topRated => 'Top rated',
    CatalogFilter.newest => 'New',
  };
}
