enum MediaDomain {
  anime,
  tv,
  manga,
  books;

  String get label => switch (this) {
    MediaDomain.anime => 'Anime',
    MediaDomain.tv => 'TV and movies',
    MediaDomain.manga => 'Manga',
    MediaDomain.books => 'Books',
  };

  MediaMedium get medium => switch (this) {
    MediaDomain.anime || MediaDomain.tv => MediaMedium.video,
    MediaDomain.manga => MediaMedium.image,
    MediaDomain.books => MediaMedium.text,
  };

  String get actionLabel => switch (medium) {
    MediaMedium.video => 'Watch',
    MediaMedium.image || MediaMedium.text => 'Read',
  };

  String get unitPlural => switch (medium) {
    MediaMedium.video => 'Episodes',
    MediaMedium.image || MediaMedium.text => 'Chapters',
  };

  String unitShortFor(String provider) => switch (medium) {
    MediaMedium.video => 'ep',
    MediaMedium.image => 'ch',
    MediaMedium.text =>
      provider.trim().toLowerCase() == 'hardcover' ? 'pages' : 'ch',
  };

  String get emptyExtensionsMessage => switch (this) {
    MediaDomain.anime => 'Anime extensions appear here',
    MediaDomain.tv => 'TV and movie extensions appear here',
    MediaDomain.manga => 'Manga extensions appear here',
    MediaDomain.books => 'Book extensions appear here',
  };

  String get catalogAttribution => switch (this) {
    MediaDomain.anime || MediaDomain.manga => 'AniList',
    MediaDomain.tv => 'Simkl',
    MediaDomain.books => 'AniList and Hardcover',
  };

  String get searchHint => switch (this) {
    MediaDomain.anime => 'Search anime',
    MediaDomain.tv => 'Search TV shows and movies',
    MediaDomain.manga => 'Search manga',
    MediaDomain.books => 'Search books',
  };
}

enum MediaMedium { video, image, text }

enum CatalogFilter {
  all,
  series,
  movies;

  String get label => switch (this) {
    CatalogFilter.all => 'All',
    CatalogFilter.series => 'TV shows',
    CatalogFilter.movies => 'Movies',
  };
}
