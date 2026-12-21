import '../core/enums.dart';
import 'library_models.dart';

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
