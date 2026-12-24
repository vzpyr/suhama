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

class LibraryStatusOption {
  const LibraryStatusOption({required this.key, required this.label});

  final String key;
  final String label;
}

List<LibraryStatusOption> libraryStatusOptionsFor(
  LibrarySource source,
  MediaDomain domain,
) {
  return switch (source) {
    LibrarySource.local => [
      for (final LibraryTrackingStatus status
          in LibraryFieldRules.allowedStatuses(isMovie: false))
        LibraryStatusOption(key: status.name, label: status.labelFor(domain)),
    ],
    LibrarySource.native =>
      domain == MediaDomain.tv
          ? [
              for (final SimklListStatus status in SimklListStatus.values)
                LibraryStatusOption(key: status.name, label: status.label),
            ]
          : [
              for (final AniListListStatus status in AniListListStatus.values)
                LibraryStatusOption(
                  key: status.name,
                  label: status.labelFor(domain),
                ),
            ],
    LibrarySource.hardcover => [
      for (final HardcoverListStatus status in HardcoverListStatus.values)
        LibraryStatusOption(key: status.name, label: status.label),
    ],
    LibrarySource.yamtrack => [
      for (final YamtrackListStatus status in YamtrackListStatus.values)
        LibraryStatusOption(key: status.name, label: status.label),
    ],
  };
}

enum _LibraryStatusKind {
  planned,
  inProgress,
  paused,
  completed,
  dropped,
  repeating,
}

String? mapLibraryStatusFilterKey({
  required String? key,
  required LibrarySource fromSource,
  required MediaDomain fromDomain,
  required LibrarySource toSource,
  required MediaDomain toDomain,
}) {
  if (key == null) {
    return null;
  }
  final _LibraryStatusKind? kind = switch (fromSource) {
    LibrarySource.local => _localStatusKind(key),
    LibrarySource.native =>
      fromDomain == MediaDomain.tv
          ? _simklStatusKind(key)
          : _anilistStatusKind(key),
    LibrarySource.hardcover => _hardcoverStatusKind(key),
    LibrarySource.yamtrack => _yamtrackStatusKind(key),
  };
  if (kind == null) {
    return null;
  }
  return _statusKeyForKind(kind, toSource, toDomain) ??
      (kind == _LibraryStatusKind.repeating
          ? _statusKeyForKind(_LibraryStatusKind.inProgress, toSource, toDomain)
          : null);
}

_LibraryStatusKind? _localStatusKind(String key) {
  for (final LibraryTrackingStatus status in LibraryTrackingStatus.values) {
    if (status.name == key) {
      return switch (status) {
        LibraryTrackingStatus.planned => _LibraryStatusKind.planned,
        LibraryTrackingStatus.inProgress => _LibraryStatusKind.inProgress,
        LibraryTrackingStatus.paused => _LibraryStatusKind.paused,
        LibraryTrackingStatus.completed => _LibraryStatusKind.completed,
        LibraryTrackingStatus.dropped => _LibraryStatusKind.dropped,
        LibraryTrackingStatus.repeating => _LibraryStatusKind.repeating,
      };
    }
  }
  return null;
}

_LibraryStatusKind? _anilistStatusKind(String key) {
  for (final AniListListStatus status in AniListListStatus.values) {
    if (status.name == key) {
      return switch (status) {
        AniListListStatus.planning => _LibraryStatusKind.planned,
        AniListListStatus.current => _LibraryStatusKind.inProgress,
        AniListListStatus.paused => _LibraryStatusKind.paused,
        AniListListStatus.completed => _LibraryStatusKind.completed,
        AniListListStatus.dropped => _LibraryStatusKind.dropped,
        AniListListStatus.repeating => _LibraryStatusKind.repeating,
      };
    }
  }
  return null;
}

_LibraryStatusKind? _simklStatusKind(String key) {
  for (final SimklListStatus status in SimklListStatus.values) {
    if (status.name == key) {
      return switch (status) {
        SimklListStatus.plantowatch => _LibraryStatusKind.planned,
        SimklListStatus.watching => _LibraryStatusKind.inProgress,
        SimklListStatus.hold => _LibraryStatusKind.paused,
        SimklListStatus.completed => _LibraryStatusKind.completed,
        SimklListStatus.dropped => _LibraryStatusKind.dropped,
      };
    }
  }
  return null;
}

_LibraryStatusKind? _hardcoverStatusKind(String key) {
  for (final HardcoverListStatus status in HardcoverListStatus.values) {
    if (status.name == key) {
      return switch (status) {
        HardcoverListStatus.wantToRead => _LibraryStatusKind.planned,
        HardcoverListStatus.currentlyReading => _LibraryStatusKind.inProgress,
        HardcoverListStatus.read => _LibraryStatusKind.completed,
        HardcoverListStatus.paused => _LibraryStatusKind.paused,
        HardcoverListStatus.didNotFinish => _LibraryStatusKind.dropped,
        HardcoverListStatus.ignored => _LibraryStatusKind.dropped,
      };
    }
  }
  return null;
}

_LibraryStatusKind? _yamtrackStatusKind(String key) {
  for (final YamtrackListStatus status in YamtrackListStatus.values) {
    if (status.name == key) {
      return switch (status) {
        YamtrackListStatus.planning => _LibraryStatusKind.planned,
        YamtrackListStatus.inProgress => _LibraryStatusKind.inProgress,
        YamtrackListStatus.paused => _LibraryStatusKind.paused,
        YamtrackListStatus.completed => _LibraryStatusKind.completed,
        YamtrackListStatus.dropped => _LibraryStatusKind.dropped,
      };
    }
  }
  return null;
}

String? _statusKeyForKind(
  _LibraryStatusKind kind,
  LibrarySource source,
  MediaDomain domain,
) {
  switch (source) {
    case LibrarySource.local:
      final LibraryTrackingStatus status = switch (kind) {
        _LibraryStatusKind.planned => LibraryTrackingStatus.planned,
        _LibraryStatusKind.inProgress => LibraryTrackingStatus.inProgress,
        _LibraryStatusKind.paused => LibraryTrackingStatus.paused,
        _LibraryStatusKind.completed => LibraryTrackingStatus.completed,
        _LibraryStatusKind.dropped => LibraryTrackingStatus.dropped,
        _LibraryStatusKind.repeating => LibraryTrackingStatus.repeating,
      };
      return status.name;
    case LibrarySource.native:
      if (domain == MediaDomain.tv) {
        final SimklListStatus? status = switch (kind) {
          _LibraryStatusKind.planned => SimklListStatus.plantowatch,
          _LibraryStatusKind.inProgress => SimklListStatus.watching,
          _LibraryStatusKind.paused => SimklListStatus.hold,
          _LibraryStatusKind.completed => SimklListStatus.completed,
          _LibraryStatusKind.dropped => SimklListStatus.dropped,
          _LibraryStatusKind.repeating => null,
        };
        return status?.name;
      }
      final AniListListStatus status = switch (kind) {
        _LibraryStatusKind.planned => AniListListStatus.planning,
        _LibraryStatusKind.inProgress => AniListListStatus.current,
        _LibraryStatusKind.paused => AniListListStatus.paused,
        _LibraryStatusKind.completed => AniListListStatus.completed,
        _LibraryStatusKind.dropped => AniListListStatus.dropped,
        _LibraryStatusKind.repeating => AniListListStatus.repeating,
      };
      return status.name;
    case LibrarySource.hardcover:
      final HardcoverListStatus? status = switch (kind) {
        _LibraryStatusKind.planned => HardcoverListStatus.wantToRead,
        _LibraryStatusKind.inProgress => HardcoverListStatus.currentlyReading,
        _LibraryStatusKind.paused => HardcoverListStatus.paused,
        _LibraryStatusKind.completed => HardcoverListStatus.read,
        _LibraryStatusKind.dropped => HardcoverListStatus.didNotFinish,
        _LibraryStatusKind.repeating => null,
      };
      return status?.name;
    case LibrarySource.yamtrack:
      final YamtrackListStatus? status = switch (kind) {
        _LibraryStatusKind.planned => YamtrackListStatus.planning,
        _LibraryStatusKind.inProgress => YamtrackListStatus.inProgress,
        _LibraryStatusKind.paused => YamtrackListStatus.paused,
        _LibraryStatusKind.completed => YamtrackListStatus.completed,
        _LibraryStatusKind.dropped => YamtrackListStatus.dropped,
        _LibraryStatusKind.repeating => null,
      };
      return status?.name;
  }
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
  AniListListStatus? status,
  LibrarySort sort = LibrarySort.updated,
}) {
  final List<AniListCollectionItem> results = [
    for (final AniListCollectionItem item in items)
      if (item.summary.domain == domain &&
          (status == null || item.entry.status == status))
        item,
  ];
  results.sort(
    (AniListCollectionItem a, AniListCollectionItem b) =>
        _compareRemoteItems(a, b, sort),
  );
  return results;
}

Map<AniListListStatus, List<AniListCollectionItem>> groupRemoteItemsByStatus(
  Iterable<AniListCollectionItem> items,
) {
  final Map<AniListListStatus, List<AniListCollectionItem>> grouped = {
    for (final AniListListStatus status in AniListListStatus.values)
      status: <AniListCollectionItem>[],
  };
  for (final AniListCollectionItem item in items) {
    grouped[item.entry.status]!.add(item);
  }
  return {
    for (final AniListListStatus status in AniListListStatus.values)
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
  SimklListStatus? status,
  LibrarySort sort = LibrarySort.updated,
}) {
  final List<SimklCollectionItem> results = [
    for (final SimklCollectionItem item in items)
      if (status == null || item.entry.status == status) item,
  ];
  results.sort(
    (SimklCollectionItem a, SimklCollectionItem b) =>
        _compareSimklItems(a, b, sort),
  );
  return results;
}

Map<SimklListStatus, List<SimklCollectionItem>> groupSimklItemsByStatus(
  Iterable<SimklCollectionItem> items,
) {
  final Map<SimklListStatus, List<SimklCollectionItem>> grouped = {
    for (final SimklListStatus status in SimklListStatus.values)
      status: <SimklCollectionItem>[],
  };
  for (final SimklCollectionItem item in items) {
    grouped[item.entry.status]!.add(item);
  }
  return {
    for (final SimklListStatus status in SimklListStatus.values)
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
  HardcoverListStatus? status,
  LibrarySort sort = LibrarySort.updated,
}) {
  final List<HardcoverCollectionItem> results = [
    for (final HardcoverCollectionItem item in items)
      if (status == null || item.entry.status == status) item,
  ];
  results.sort(
    (HardcoverCollectionItem a, HardcoverCollectionItem b) =>
        _compareHardcoverItems(a, b, sort),
  );
  return results;
}

Map<HardcoverListStatus, List<HardcoverCollectionItem>>
groupHardcoverItemsByStatus(Iterable<HardcoverCollectionItem> items) {
  final Map<HardcoverListStatus, List<HardcoverCollectionItem>> grouped = {
    for (final HardcoverListStatus status in HardcoverListStatus.values)
      status: <HardcoverCollectionItem>[],
  };
  for (final HardcoverCollectionItem item in items) {
    grouped[item.entry.status]!.add(item);
  }
  return {
    for (final HardcoverListStatus status in HardcoverListStatus.values)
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
  YamtrackListStatus? status,
  LibrarySort sort = LibrarySort.updated,
}) {
  final List<YamtrackMediaEntry> results = [
    for (final YamtrackMediaEntry item in items)
      if (status == null || item.status == status) item,
  ];
  results.sort(
    (YamtrackMediaEntry a, YamtrackMediaEntry b) =>
        _compareYamtrackItems(a, b, sort),
  );
  return results;
}

Map<YamtrackListStatus, List<YamtrackMediaEntry>> groupYamtrackItemsByStatus(
  Iterable<YamtrackMediaEntry> items,
) {
  final Map<YamtrackListStatus, List<YamtrackMediaEntry>> grouped = {
    for (final YamtrackListStatus status in YamtrackListStatus.values)
      status: <YamtrackMediaEntry>[],
  };
  for (final YamtrackMediaEntry item in items) {
    grouped[item.status]!.add(item);
  }
  return {
    for (final YamtrackListStatus status in YamtrackListStatus.values)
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
