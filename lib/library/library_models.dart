import '../core/enums.dart';
import '../core/models.dart';

enum LibraryTrackingStatus {
  planned,
  inProgress,
  paused,
  completed,
  dropped,
  repeating;

  String get jsonValue => switch (this) {
    LibraryTrackingStatus.inProgress => 'in_progress',
    _ => name,
  };

  static LibraryTrackingStatus fromJson(String value) {
    for (final LibraryTrackingStatus status in LibraryTrackingStatus.values) {
      if (status.jsonValue == value || status.name == value) {
        return status;
      }
    }
    throw FormatException('Invalid library status: $value');
  }

  bool get isAllowedForMovie =>
      this == LibraryTrackingStatus.planned ||
      this == LibraryTrackingStatus.completed ||
      this == LibraryTrackingStatus.dropped;

  String labelFor(MediaDomain domain) {
    final bool reading = domain.medium != MediaMedium.video;
    return switch (this) {
      LibraryTrackingStatus.planned =>
        reading ? 'Plan to read' : 'Plan to watch',
      LibraryTrackingStatus.inProgress => reading ? 'Reading' : 'Watching',
      LibraryTrackingStatus.paused => 'Paused',
      LibraryTrackingStatus.completed => 'Completed',
      LibraryTrackingStatus.dropped => 'Dropped',
      LibraryTrackingStatus.repeating => reading ? 'Rereading' : 'Rewatching',
    };
  }
}

abstract final class LibraryFieldRules {
  static List<LibraryTrackingStatus> allowedStatuses({required bool isMovie}) {
    if (!isMovie) {
      return LibraryTrackingStatus.values;
    }
    return const [
      LibraryTrackingStatus.planned,
      LibraryTrackingStatus.completed,
      LibraryTrackingStatus.dropped,
    ];
  }

  static bool showProgress({required bool isMovie}) => !isMovie;

  static bool showProgressVolumes(MediaDomain domain, {required bool isMovie}) {
    return !isMovie &&
        (domain == MediaDomain.manga || domain == MediaDomain.books);
  }

  static bool showStartedAt({required bool isMovie}) => !isMovie;

  static bool showCompletedAt() => true;

  static bool showRepeatCount({required bool isMovie}) => !isMovie;
}

const int libraryMinRating = 1;
const int libraryMaxRating = 10;
const int libraryMaxRepeatCount = 9999;
const int libraryMaxNotesLength = 2000;
const int libraryMinYear = 1;
const int libraryMaxYear = 9999;

final RegExp _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

bool isValidLibraryDate(String value) {
  if (!_datePattern.hasMatch(value)) {
    return false;
  }
  final int year = int.parse(value.substring(0, 4));
  final int month = int.parse(value.substring(5, 7));
  final int day = int.parse(value.substring(8, 10));
  if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) {
    return false;
  }
  final DateTime parsed = DateTime.utc(year, month, day);
  return parsed.year == year && parsed.month == month && parsed.day == day;
}

String? validateLibraryDate(String? value) {
  if (value == null) {
    return null;
  }
  if (!_datePattern.hasMatch(value)) {
    return 'Date must use YYYY-MM-DD';
  }
  if (!isValidLibraryDate(value)) {
    return 'Date is not valid';
  }
  return null;
}

String formatLibraryDate(DateTime date) {
  final String year = date.year.toString().padLeft(4, '0');
  final String month = date.month.toString().padLeft(2, '0');
  final String day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

DateTime? parseLibraryDate(String? value) {
  if (value == null || !isValidLibraryDate(value)) {
    return null;
  }
  return DateTime(
    int.parse(value.substring(0, 4)),
    int.parse(value.substring(5, 7)),
    int.parse(value.substring(8, 10)),
  );
}

String libraryEntryKey({
  required MediaDomain domain,
  required String provider,
  required String catalogId,
}) {
  return '${domain.name}|$provider|$catalogId';
}

class LibraryTracking {
  const LibraryTracking({
    this.status = LibraryTrackingStatus.planned,
    this.rating,
    this.progress = 0,
    this.progressVolumes,
    this.startedAt,
    this.completedAt,
    this.repeatCount = 0,
    this.notes,
  });

  final LibraryTrackingStatus status;
  final int? rating;
  final int progress;
  final int? progressVolumes;
  final String? startedAt;
  final String? completedAt;
  final int repeatCount;
  final String? notes;

  Map<String, Object?> toJson() => {
    'status': status.jsonValue,
    'rating': rating,
    'progress': progress,
    'progressVolumes': progressVolumes,
    'startedAt': startedAt,
    'completedAt': completedAt,
    'repeatCount': repeatCount,
    'notes': notes,
  };

  static LibraryTracking fromJson(Map<String, Object?> json) {
    final Object? rawStatus = json['status'];
    final Object? rawRating = json['rating'];
    final Object? rawProgress = json['progress'];
    final Object? rawProgressVolumes = json['progressVolumes'];
    final Object? rawStartedAt = json['startedAt'];
    final Object? rawCompletedAt = json['completedAt'];
    final Object? rawRepeatCount = json['repeatCount'];
    final Object? rawNotes = json['notes'];

    final LibraryTrackingStatus status = rawStatus == null
        ? LibraryTrackingStatus.planned
        : rawStatus is String
        ? LibraryTrackingStatus.fromJson(rawStatus)
        : throw const FormatException('Invalid library status');

    if (rawRating != null && rawRating is! int) {
      throw const FormatException('Invalid library rating');
    }
    if (rawProgress != null && rawProgress is! int) {
      throw const FormatException('Invalid library progress');
    }
    if (rawProgressVolumes != null && rawProgressVolumes is! int) {
      throw const FormatException('Invalid library progress volumes');
    }
    if (rawStartedAt != null && rawStartedAt is! String) {
      throw const FormatException('Invalid library start date');
    }
    if (rawCompletedAt != null && rawCompletedAt is! String) {
      throw const FormatException('Invalid library completion date');
    }
    if (rawRepeatCount != null && rawRepeatCount is! int) {
      throw const FormatException('Invalid library repeat count');
    }
    if (rawNotes != null && rawNotes is! String) {
      throw const FormatException('Invalid library notes');
    }

    final String? notes = rawNotes as String?;
    return LibraryTracking(
      status: status,
      rating: rawRating as int?,
      progress: rawProgress as int? ?? 0,
      progressVolumes: rawProgressVolumes as int?,
      startedAt: rawStartedAt as String?,
      completedAt: rawCompletedAt as String?,
      repeatCount: rawRepeatCount as int? ?? 0,
      notes: notes == null || notes.trim().isEmpty ? null : notes,
    );
  }
}

class LibraryEntry {
  const LibraryEntry({
    required this.domain,
    required this.provider,
    required this.catalogId,
    required this.title,
    this.coverUrl,
    this.bannerUrl,
    this.overview,
    this.genres = const [],
    this.format,
    this.catalogStatus,
    this.catalogScore,
    this.year,
    this.isMovie = false,
    this.mediaTypeTag,
    required this.createdAt,
    required this.updatedAt,
    this.tracking = const LibraryTracking(),
  });

  final MediaDomain domain;
  final String provider;
  final String catalogId;
  final String title;
  final String? coverUrl;
  final String? bannerUrl;
  final String? overview;
  final List<String> genres;
  final String? format;
  final String? catalogStatus;
  final double? catalogScore;
  final int? year;
  final bool isMovie;
  final String? mediaTypeTag;
  final DateTime createdAt;
  final DateTime updatedAt;
  final LibraryTracking tracking;

  String get key =>
      libraryEntryKey(domain: domain, provider: provider, catalogId: catalogId);

  bool get showProgress => LibraryFieldRules.showProgress(isMovie: isMovie);

  bool get showProgressVolumes =>
      LibraryFieldRules.showProgressVolumes(domain, isMovie: isMovie);

  bool get showStartedAt => LibraryFieldRules.showStartedAt(isMovie: isMovie);

  bool get showCompletedAt => LibraryFieldRules.showCompletedAt();

  bool get showRepeatCount =>
      LibraryFieldRules.showRepeatCount(isMovie: isMovie);

  List<LibraryTrackingStatus> get allowedStatuses =>
      LibraryFieldRules.allowedStatuses(isMovie: isMovie);

  String get progressLabel => switch (domain.medium) {
    MediaMedium.video => 'Episodes watched',
    MediaMedium.image => 'Chapters read',
    MediaMedium.text => 'Pages read',
  };

  String get repeatCountLabel =>
      domain.medium == MediaMedium.video ? 'Rewatches' : 'Rereads';

  String get startedAtLabel => 'Start date';

  String get completedAtLabel => isMovie ? 'Watched date' : 'Finish date';

  LibraryEntry copyWith({
    LibraryTracking? tracking,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return LibraryEntry(
      domain: domain,
      provider: provider,
      catalogId: catalogId,
      title: title,
      coverUrl: coverUrl,
      bannerUrl: bannerUrl,
      overview: overview,
      genres: genres,
      format: format,
      catalogStatus: catalogStatus,
      catalogScore: catalogScore,
      year: year,
      isMovie: isMovie,
      mediaTypeTag: mediaTypeTag,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      tracking: tracking ?? this.tracking,
    );
  }

  MediaSummary toMediaSummary() {
    return MediaSummary(
      id: catalogId,
      domain: domain,
      provider: provider,
      title: title,
      coverUrl: coverUrl,
      bannerUrl: bannerUrl,
      format: format,
      status: catalogStatus,
      score: catalogScore,
      year: year,
      genres: genres,
      overview: overview,
      isMovie: isMovie,
      mediaTypeTag: mediaTypeTag,
    );
  }

  Map<String, Object?> toJson() => {
    'domain': domain.name,
    'provider': provider,
    'catalogId': catalogId,
    'title': title,
    'coverUrl': coverUrl,
    'bannerUrl': bannerUrl,
    'overview': overview,
    'genres': genres,
    'format': format,
    'catalogStatus': catalogStatus,
    'catalogScore': catalogScore,
    'year': year,
    'isMovie': isMovie,
    'mediaTypeTag': mediaTypeTag,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'tracking': tracking.toJson(),
  };

  static LibraryEntry fromJson(Map<String, Object?> json) {
    final Object? rawDomain = json['domain'];
    final Object? rawProvider = json['provider'];
    final Object? rawCatalogId = json['catalogId'];
    final Object? rawTitle = json['title'];
    final Object? rawCoverUrl = json['coverUrl'];
    final Object? rawBannerUrl = json['bannerUrl'];
    final Object? rawOverview = json['overview'];
    final Object? rawGenres = json['genres'];
    final Object? rawFormat = json['format'];
    final Object? rawCatalogStatus = json['catalogStatus'];
    final Object? rawCatalogScore = json['catalogScore'];
    final Object? rawYear = json['year'];
    final Object? rawIsMovie = json['isMovie'];
    final Object? rawMediaTypeTag = json['mediaTypeTag'];
    final Object? rawCreatedAt = json['createdAt'];
    final Object? rawUpdatedAt = json['updatedAt'];
    final Object? rawTracking = json['tracking'];

    MediaDomain? domain;
    if (rawDomain is String) {
      for (final MediaDomain value in MediaDomain.values) {
        if (value.name == rawDomain) {
          domain = value;
          break;
        }
      }
    }
    if (domain == null) {
      throw const FormatException('Invalid library domain');
    }
    if (rawProvider is! String ||
        rawProvider.trim().isEmpty ||
        rawCatalogId is! String ||
        rawCatalogId.trim().isEmpty ||
        rawTitle is! String ||
        rawTitle.trim().isEmpty) {
      throw const FormatException('Invalid library identity');
    }
    if (rawCoverUrl != null && rawCoverUrl is! String) {
      throw const FormatException('Invalid library cover URL');
    }
    if (rawBannerUrl != null && rawBannerUrl is! String) {
      throw const FormatException('Invalid library banner URL');
    }
    if (rawOverview != null && rawOverview is! String) {
      throw const FormatException('Invalid library overview');
    }
    final List<String> genres = [];
    if (rawGenres != null) {
      if (rawGenres is! List) {
        throw const FormatException('Invalid library genres');
      }
      for (final Object? item in rawGenres) {
        if (item is! String) {
          throw const FormatException('Invalid library genre');
        }
        genres.add(item);
      }
    }
    if (rawFormat != null && rawFormat is! String) {
      throw const FormatException('Invalid library format');
    }
    if (rawCatalogStatus != null && rawCatalogStatus is! String) {
      throw const FormatException('Invalid library catalog status');
    }
    if (rawCatalogScore != null && rawCatalogScore is! num) {
      throw const FormatException('Invalid library catalog score');
    }
    if (rawYear != null && rawYear is! int) {
      throw const FormatException('Invalid library year');
    }
    if (rawIsMovie != null && rawIsMovie is! bool) {
      throw const FormatException('Invalid library movie flag');
    }
    if (rawMediaTypeTag != null && rawMediaTypeTag is! String) {
      throw const FormatException('Invalid library media type tag');
    }
    if (rawCreatedAt is! String || rawUpdatedAt is! String) {
      throw const FormatException('Invalid library timestamps');
    }
    final DateTime? createdAt = DateTime.tryParse(rawCreatedAt);
    final DateTime? updatedAt = DateTime.tryParse(rawUpdatedAt);
    if (createdAt == null || updatedAt == null) {
      throw const FormatException('Invalid library timestamps');
    }
    if (rawTracking is! Map) {
      throw const FormatException('Invalid library tracking');
    }
    final LibraryTracking tracking = LibraryTracking.fromJson(
      rawTracking.map((Object? key, Object? value) => MapEntry('$key', value)),
    );
    final LibraryEntry entry = LibraryEntry(
      domain: domain,
      provider: rawProvider,
      catalogId: rawCatalogId,
      title: rawTitle,
      coverUrl: rawCoverUrl as String?,
      bannerUrl: rawBannerUrl as String?,
      overview: rawOverview as String?,
      genres: List<String>.unmodifiable(genres),
      format: rawFormat as String?,
      catalogStatus: rawCatalogStatus as String?,
      catalogScore: (rawCatalogScore as num?)?.toDouble(),
      year: rawYear as int?,
      isMovie: rawIsMovie as bool? ?? false,
      mediaTypeTag: rawMediaTypeTag as String?,
      createdAt: createdAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
      tracking: tracking,
    );
    final String? error = validateLibraryEntry(entry);
    if (error != null) {
      throw FormatException(error);
    }
    return entry;
  }
}

String? validateLibraryEntry(LibraryEntry entry) {
  if (entry.provider.trim().isEmpty) {
    return 'Provider is required';
  }
  if (entry.catalogId.trim().isEmpty) {
    return 'Catalog ID is required';
  }
  if (entry.title.trim().isEmpty) {
    return 'Title is required';
  }
  if (entry.isMovie && entry.domain != MediaDomain.tv) {
    return 'Movies must belong to the TV domain';
  }
  if (entry.isMovie && !entry.tracking.status.isAllowedForMovie) {
    return 'Movies only allow planned, completed, or dropped';
  }
  if (entry.year != null &&
      (entry.year! < libraryMinYear || entry.year! > libraryMaxYear)) {
    return 'Year is not valid';
  }
  final LibraryTracking tracking = entry.tracking;
  if (tracking.rating != null &&
      (tracking.rating! < libraryMinRating ||
          tracking.rating! > libraryMaxRating)) {
    return 'Rating must be from 1 to 10';
  }
  if (tracking.progress < 0) {
    return 'Progress must be 0 or more';
  }
  if (tracking.progressVolumes != null && tracking.progressVolumes! < 0) {
    return 'Volumes read must be 0 or more';
  }
  if (tracking.repeatCount < 0 ||
      tracking.repeatCount > libraryMaxRepeatCount) {
    return 'Repeat count must be from 0 to 9999';
  }
  final String? startedAtError = validateLibraryDate(tracking.startedAt);
  if (startedAtError != null) {
    return startedAtError;
  }
  final String? completedAtError = validateLibraryDate(tracking.completedAt);
  if (completedAtError != null) {
    return completedAtError;
  }
  if (tracking.notes != null &&
      tracking.notes!.length > libraryMaxNotesLength) {
    return 'Notes must be 2000 characters or fewer';
  }
  if (!entry.showProgress && tracking.progress != 0) {
    return 'Progress is not available for movies';
  }
  if (!entry.showProgressVolumes && tracking.progressVolumes != null) {
    return 'Volumes read are only available for manga and books';
  }
  if (!entry.showStartedAt && tracking.startedAt != null) {
    return 'Start date is not available for movies';
  }
  if (!entry.showRepeatCount && tracking.repeatCount != 0) {
    return 'Repeat count is not available for movies';
  }
  return null;
}
