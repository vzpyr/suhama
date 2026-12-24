import '../core/enums.dart';
import '../tracker/anilist_tracker_models.dart';
import '../tracker/hardcover_tracker_models.dart';
import '../tracker/simkl_tracker_models.dart';
import '../tracker/yamtrack_tracker_models.dart';
import 'library_models.dart';

enum LibrarySource {
  local,
  native,
  hardcover,
  yamtrack;

  String labelFor(MediaDomain domain) => switch (this) {
    LibrarySource.local => 'Local',
    LibrarySource.native => domain == MediaDomain.tv ? 'Simkl' : 'AniList',
    LibrarySource.hardcover => 'Hardcover',
    LibrarySource.yamtrack => 'Yamtrack',
  };
}

LibraryTrackingStatus libraryStatusFromAniList(AniListListStatus status) {
  return switch (status) {
    AniListListStatus.planning => LibraryTrackingStatus.planned,
    AniListListStatus.current => LibraryTrackingStatus.inProgress,
    AniListListStatus.paused => LibraryTrackingStatus.paused,
    AniListListStatus.completed => LibraryTrackingStatus.completed,
    AniListListStatus.dropped => LibraryTrackingStatus.dropped,
    AniListListStatus.repeating => LibraryTrackingStatus.repeating,
  };
}

LibraryTrackingStatus libraryStatusFromSimkl(SimklListStatus status) {
  return switch (status) {
    SimklListStatus.plantowatch => LibraryTrackingStatus.planned,
    SimklListStatus.watching => LibraryTrackingStatus.inProgress,
    SimklListStatus.hold => LibraryTrackingStatus.paused,
    SimklListStatus.completed => LibraryTrackingStatus.completed,
    SimklListStatus.dropped => LibraryTrackingStatus.dropped,
  };
}

LibraryTrackingStatus libraryStatusFromHardcover(HardcoverListStatus status) {
  return switch (status) {
    HardcoverListStatus.wantToRead => LibraryTrackingStatus.planned,
    HardcoverListStatus.currentlyReading => LibraryTrackingStatus.inProgress,
    HardcoverListStatus.read => LibraryTrackingStatus.completed,
    HardcoverListStatus.paused => LibraryTrackingStatus.paused,
    HardcoverListStatus.didNotFinish => LibraryTrackingStatus.dropped,
    HardcoverListStatus.ignored => LibraryTrackingStatus.dropped,
  };
}

LibraryTrackingStatus libraryStatusFromYamtrack(YamtrackListStatus status) {
  return switch (status) {
    YamtrackListStatus.planning => LibraryTrackingStatus.planned,
    YamtrackListStatus.inProgress => LibraryTrackingStatus.inProgress,
    YamtrackListStatus.paused => LibraryTrackingStatus.paused,
    YamtrackListStatus.completed => LibraryTrackingStatus.completed,
    YamtrackListStatus.dropped => LibraryTrackingStatus.dropped,
  };
}

enum LibrarySort {
  updated,
  added,
  started,
  completed,
  titleAsc,
  titleDesc,
  ratingHigh,
  ratingLow;

  String get label => switch (this) {
    LibrarySort.updated => 'Last updated',
    LibrarySort.added => 'Date added',
    LibrarySort.started => 'Start date',
    LibrarySort.completed => 'Completion date',
    LibrarySort.titleAsc => 'Title A-Z',
    LibrarySort.titleDesc => 'Title Z-A',
    LibrarySort.ratingHigh => 'Rating high to low',
    LibrarySort.ratingLow => 'Rating low to high',
  };
}

enum LibraryViewMode {
  grid,
  list,
  carousels;

  String get label => switch (this) {
    LibraryViewMode.grid => 'Grid',
    LibraryViewMode.list => 'List',
    LibraryViewMode.carousels => 'Carousels',
  };

  String get tooltip => switch (this) {
    LibraryViewMode.grid => 'Grid view',
    LibraryViewMode.list => 'List view',
    LibraryViewMode.carousels => 'Carousel view',
  };
}

List<LibraryEntry> queryLibraryEntries(
  Iterable<LibraryEntry> entries, {
  required MediaDomain domain,
  LibraryTrackingStatus? status,
  LibrarySort sort = LibrarySort.updated,
}) {
  final List<LibraryEntry> results = [
    for (final LibraryEntry entry in entries)
      if (entry.domain == domain &&
          (status == null || entry.tracking.status == status))
        entry,
  ];
  results.sort((LibraryEntry a, LibraryEntry b) => _compareEntries(a, b, sort));
  return results;
}

Map<LibraryTrackingStatus, List<LibraryEntry>> groupLibraryEntriesByStatus(
  Iterable<LibraryEntry> entries,
) {
  final Map<LibraryTrackingStatus, List<LibraryEntry>> grouped = {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values)
      status: <LibraryEntry>[],
  };
  for (final LibraryEntry entry in entries) {
    grouped[entry.tracking.status]!.add(entry);
  }
  return {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values)
      if (grouped[status]!.isNotEmpty) status: grouped[status]!,
  };
}

int _compareEntries(LibraryEntry a, LibraryEntry b, LibrarySort sort) {
  final int primary = switch (sort) {
    LibrarySort.updated => b.updatedAt.compareTo(a.updatedAt),
    LibrarySort.added => b.createdAt.compareTo(a.createdAt),
    LibrarySort.started => _compareNullableDate(
      a.tracking.startedAt,
      b.tracking.startedAt,
    ),
    LibrarySort.completed => _compareNullableDate(
      a.tracking.completedAt,
      b.tracking.completedAt,
    ),
    LibrarySort.titleAsc => _compareTitles(a, b),
    LibrarySort.titleDesc => _compareTitles(b, a),
    LibrarySort.ratingHigh => _compareNullableInt(
      a.tracking.rating,
      b.tracking.rating,
      descending: true,
    ),
    LibrarySort.ratingLow => _compareNullableInt(
      a.tracking.rating,
      b.tracking.rating,
      descending: false,
    ),
  };
  if (primary != 0) {
    return primary;
  }
  final int titleCompare = _compareTitles(a, b);
  if (titleCompare != 0) {
    return titleCompare;
  }
  return a.key.compareTo(b.key);
}

int _compareTitles(LibraryEntry a, LibraryEntry b) {
  final String left = a.title.toLowerCase();
  final String right = b.title.toLowerCase();
  final int compare = left.compareTo(right);
  if (compare != 0) {
    return compare;
  }
  return a.title.compareTo(b.title);
}

int _compareNullableDate(String? a, String? b) {
  if (a == null && b == null) {
    return 0;
  }
  if (a == null) {
    return 1;
  }
  if (b == null) {
    return -1;
  }
  return b.compareTo(a);
}

int _compareNullableInt(int? a, int? b, {required bool descending}) {
  if (a == null && b == null) {
    return 0;
  }
  if (a == null) {
    return 1;
  }
  if (b == null) {
    return -1;
  }
  return descending ? b.compareTo(a) : a.compareTo(b);
}

List<AniListCollectionItem> queryRemoteCollectionItems(
  Iterable<AniListCollectionItem> items, {
  required MediaDomain domain,
  LibraryTrackingStatus? status,
  LibrarySort sort = LibrarySort.updated,
}) {
  final List<AniListCollectionItem> results = [
    for (final AniListCollectionItem item in items)
      if (item.summary.domain == domain &&
          (status == null ||
              libraryStatusFromAniList(item.entry.status) == status))
        item,
  ];
  results.sort(
    (AniListCollectionItem a, AniListCollectionItem b) =>
        _compareRemoteItems(a, b, sort),
  );
  return results;
}

Map<LibraryTrackingStatus, List<AniListCollectionItem>>
groupRemoteItemsByStatus(Iterable<AniListCollectionItem> items) {
  final Map<LibraryTrackingStatus, List<AniListCollectionItem>> grouped = {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values)
      status: <AniListCollectionItem>[],
  };
  for (final AniListCollectionItem item in items) {
    grouped[libraryStatusFromAniList(item.entry.status)]!.add(item);
  }
  return {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values)
      if (grouped[status]!.isNotEmpty) status: grouped[status]!,
  };
}

int _compareRemoteItems(
  AniListCollectionItem a,
  AniListCollectionItem b,
  LibrarySort sort,
) {
  final int primary = switch (sort) {
    LibrarySort.updated => _compareNullableDateTime(
      a.entry.updatedAt,
      b.entry.updatedAt,
    ),
    LibrarySort.added => _compareNullableDateTime(
      a.entry.createdAt,
      b.entry.createdAt,
    ),
    LibrarySort.started => _compareNullableInt(
      a.entry.startedAt.sortKey,
      b.entry.startedAt.sortKey,
      descending: true,
    ),
    LibrarySort.completed => _compareNullableInt(
      a.entry.completedAt.sortKey,
      b.entry.completedAt.sortKey,
      descending: true,
    ),
    LibrarySort.titleAsc => _compareRawTitles(a.summary.title, b.summary.title),
    LibrarySort.titleDesc => _compareRawTitles(
      b.summary.title,
      a.summary.title,
    ),
    LibrarySort.ratingHigh => _compareNullableScore(
      a.entry.score,
      b.entry.score,
      descending: true,
    ),
    LibrarySort.ratingLow => _compareNullableScore(
      a.entry.score,
      b.entry.score,
      descending: false,
    ),
  };
  if (primary != 0) {
    return primary;
  }
  final int titleCompare = _compareRawTitles(a.summary.title, b.summary.title);
  if (titleCompare != 0) {
    return titleCompare;
  }
  return a.entry.mediaId.compareTo(b.entry.mediaId);
}

int _compareRawTitles(String a, String b) {
  final int compare = a.toLowerCase().compareTo(b.toLowerCase());
  if (compare != 0) {
    return compare;
  }
  return a.compareTo(b);
}

int _compareNullableDateTime(DateTime? a, DateTime? b) {
  if (a == null && b == null) {
    return 0;
  }
  if (a == null) {
    return 1;
  }
  if (b == null) {
    return -1;
  }
  return b.compareTo(a);
}

int _compareNullableScore(double a, double b, {required bool descending}) {
  final bool aEmpty = a <= 0;
  final bool bEmpty = b <= 0;
  if (aEmpty && bEmpty) {
    return 0;
  }
  if (aEmpty) {
    return 1;
  }
  if (bEmpty) {
    return -1;
  }
  return descending ? b.compareTo(a) : a.compareTo(b);
}

List<SimklCollectionItem> querySimklCollectionItems(
  Iterable<SimklCollectionItem> items, {
  LibraryTrackingStatus? status,
  LibrarySort sort = LibrarySort.updated,
}) {
  final List<SimklCollectionItem> results = [
    for (final SimklCollectionItem item in items)
      if (status == null || libraryStatusFromSimkl(item.entry.status) == status)
        item,
  ];
  results.sort(
    (SimklCollectionItem a, SimklCollectionItem b) =>
        _compareSimklItems(a, b, sort),
  );
  return results;
}

Map<LibraryTrackingStatus, List<SimklCollectionItem>> groupSimklItemsByStatus(
  Iterable<SimklCollectionItem> items,
) {
  final Map<LibraryTrackingStatus, List<SimklCollectionItem>> grouped = {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values)
      status: <SimklCollectionItem>[],
  };
  for (final SimklCollectionItem item in items) {
    grouped[libraryStatusFromSimkl(item.entry.status)]!.add(item);
  }
  return {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values)
      if (grouped[status]!.isNotEmpty) status: grouped[status]!,
  };
}

int _compareSimklItems(
  SimklCollectionItem a,
  SimklCollectionItem b,
  LibrarySort sort,
) {
  final DateTime? aDate = isSimklUnknownDate(a.entry.watchedAt)
      ? null
      : a.entry.watchedAt;
  final DateTime? bDate = isSimklUnknownDate(b.entry.watchedAt)
      ? null
      : b.entry.watchedAt;
  final int primary = switch (sort) {
    LibrarySort.updated => _compareNullableDateTime(aDate, bDate),
    LibrarySort.added => _compareNullableDateTime(
      a.entry.addedAt,
      b.entry.addedAt,
    ),
    LibrarySort.started => _compareNullableDateTime(aDate, bDate),
    LibrarySort.completed => _compareNullableDateTime(aDate, bDate),
    LibrarySort.titleAsc => _compareRawTitles(a.summary.title, b.summary.title),
    LibrarySort.titleDesc => _compareRawTitles(
      b.summary.title,
      a.summary.title,
    ),
    LibrarySort.ratingHigh => _compareNullableInt(
      a.entry.rating,
      b.entry.rating,
      descending: true,
    ),
    LibrarySort.ratingLow => _compareNullableInt(
      a.entry.rating,
      b.entry.rating,
      descending: false,
    ),
  };
  if (primary != 0) {
    return primary;
  }
  final int titleCompare = _compareRawTitles(a.summary.title, b.summary.title);
  if (titleCompare != 0) {
    return titleCompare;
  }
  return a.entry.simklId.compareTo(b.entry.simklId);
}

List<HardcoverCollectionItem> queryHardcoverCollectionItems(
  Iterable<HardcoverCollectionItem> items, {
  LibraryTrackingStatus? status,
  LibrarySort sort = LibrarySort.updated,
}) {
  final List<HardcoverCollectionItem> results = [
    for (final HardcoverCollectionItem item in items)
      if (status == null ||
          libraryStatusFromHardcover(item.entry.status) == status)
        item,
  ];
  results.sort(
    (HardcoverCollectionItem a, HardcoverCollectionItem b) =>
        _compareHardcoverItems(a, b, sort),
  );
  return results;
}

Map<LibraryTrackingStatus, List<HardcoverCollectionItem>>
groupHardcoverItemsByStatus(Iterable<HardcoverCollectionItem> items) {
  final Map<LibraryTrackingStatus, List<HardcoverCollectionItem>> grouped = {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values)
      status: <HardcoverCollectionItem>[],
  };
  for (final HardcoverCollectionItem item in items) {
    grouped[libraryStatusFromHardcover(item.entry.status)]!.add(item);
  }
  return {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values)
      if (grouped[status]!.isNotEmpty) status: grouped[status]!,
  };
}

int _compareHardcoverItems(
  HardcoverCollectionItem a,
  HardcoverCollectionItem b,
  LibrarySort sort,
) {
  final double aRating = (a.entry.rating ?? 0) * 2;
  final double bRating = (b.entry.rating ?? 0) * 2;
  final int primary = switch (sort) {
    LibrarySort.updated => _compareNullableDateTime(
      a.entry.updatedAt,
      b.entry.updatedAt,
    ),
    LibrarySort.added => _compareNullableDateTime(
      a.entry.dateAdded,
      b.entry.dateAdded,
    ),
    LibrarySort.started => _compareNullableDateTime(
      a.entry.startedAt,
      b.entry.startedAt,
    ),
    LibrarySort.completed => _compareNullableDateTime(
      a.entry.finishedAt,
      b.entry.finishedAt,
    ),
    LibrarySort.titleAsc => _compareRawTitles(a.summary.title, b.summary.title),
    LibrarySort.titleDesc => _compareRawTitles(
      b.summary.title,
      a.summary.title,
    ),
    LibrarySort.ratingHigh => _compareNullableScore(
      aRating,
      bRating,
      descending: true,
    ),
    LibrarySort.ratingLow => _compareNullableScore(
      aRating,
      bRating,
      descending: false,
    ),
  };
  if (primary != 0) {
    return primary;
  }
  final int titleCompare = _compareRawTitles(a.summary.title, b.summary.title);
  if (titleCompare != 0) {
    return titleCompare;
  }
  return a.entry.bookId.compareTo(b.entry.bookId);
}

List<YamtrackMediaEntry> queryYamtrackCollectionItems(
  Iterable<YamtrackMediaEntry> items, {
  LibraryTrackingStatus? status,
  LibrarySort sort = LibrarySort.updated,
}) {
  final List<YamtrackMediaEntry> results = [
    for (final YamtrackMediaEntry item in items)
      if (status == null || libraryStatusFromYamtrack(item.status) == status)
        item,
  ];
  results.sort(
    (YamtrackMediaEntry a, YamtrackMediaEntry b) =>
        _compareYamtrackItems(a, b, sort),
  );
  return results;
}

Map<LibraryTrackingStatus, List<YamtrackMediaEntry>> groupYamtrackItemsByStatus(
  Iterable<YamtrackMediaEntry> items,
) {
  final Map<LibraryTrackingStatus, List<YamtrackMediaEntry>> grouped = {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values)
      status: <YamtrackMediaEntry>[],
  };
  for (final YamtrackMediaEntry item in items) {
    grouped[libraryStatusFromYamtrack(item.status)]!.add(item);
  }
  return {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values)
      if (grouped[status]!.isNotEmpty) status: grouped[status]!,
  };
}

int _compareYamtrackItems(
  YamtrackMediaEntry a,
  YamtrackMediaEntry b,
  LibrarySort sort,
) {
  final int primary = switch (sort) {
    LibrarySort.updated => _compareNullableDateTime(
      a.progressedAt ?? a.createdAt,
      b.progressedAt ?? b.createdAt,
    ),
    LibrarySort.added => _compareNullableDateTime(a.createdAt, b.createdAt),
    LibrarySort.started => _compareNullableDateTime(a.startDate, b.startDate),
    LibrarySort.completed => _compareNullableDateTime(a.endDate, b.endDate),
    LibrarySort.titleAsc => _compareRawTitles(a.title, b.title),
    LibrarySort.titleDesc => _compareRawTitles(b.title, a.title),
    LibrarySort.ratingHigh => _compareNullableScore(
      a.score ?? 0,
      b.score ?? 0,
      descending: true,
    ),
    LibrarySort.ratingLow => _compareNullableScore(
      a.score ?? 0,
      b.score ?? 0,
      descending: false,
    ),
  };
  if (primary != 0) {
    return primary;
  }
  final int titleCompare = _compareRawTitles(a.title, b.title);
  if (titleCompare != 0) {
    return titleCompare;
  }
  return a.itemKey.compareTo(b.itemKey);
}
