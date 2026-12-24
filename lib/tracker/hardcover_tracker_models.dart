import '../core/enums.dart';
import '../core/html_text.dart';
import '../core/models.dart';

enum HardcoverListStatus {
  wantToRead(1, 'Want to read'),
  currentlyReading(2, 'Currently reading'),
  read(3, 'Read'),
  paused(4, 'Paused'),
  didNotFinish(5, 'Did not finish'),
  ignored(6, 'Ignored');

  const HardcoverListStatus(this.id, this.label);

  final int id;
  final String label;

  static HardcoverListStatus fromId(int? id) {
    for (final HardcoverListStatus status in HardcoverListStatus.values) {
      if (status.id == id) {
        return status;
      }
    }
    return HardcoverListStatus.wantToRead;
  }
}

enum HardcoverPrivacySetting {
  public(1, 'Public'),
  followers(2, 'Followers'),
  private(3, 'Private');

  const HardcoverPrivacySetting(this.id, this.label);

  final int id;
  final String label;

  static HardcoverPrivacySetting fromId(int? id) {
    for (final HardcoverPrivacySetting setting
        in HardcoverPrivacySetting.values) {
      if (setting.id == id) {
        return setting;
      }
    }
    return HardcoverPrivacySetting.public;
  }
}

class HardcoverViewer {
  const HardcoverViewer({required this.id, required this.username, this.name});

  final int id;
  final String username;
  final String? name;

  String get displayName {
    final String? trimmed = name?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      return trimmed;
    }
    return username;
  }

  static HardcoverViewer fromJson(Map<String, dynamic> json) {
    final int? id = _asInt(json['id']);
    final String? username = _asNullableString(json['username']);
    if (id == null || username == null) {
      throw const FormatException('Invalid Hardcover viewer response');
    }
    return HardcoverViewer(
      id: id,
      username: username,
      name: _asNullableString(json['name']),
    );
  }
}

class HardcoverAuthState {
  const HardcoverAuthState({this.token, this.viewer, this.errorMessage});

  static const HardcoverAuthState loggedOut = HardcoverAuthState();

  final String? token;
  final HardcoverViewer? viewer;
  final String? errorMessage;

  bool get hasToken => token != null && token!.isNotEmpty;

  bool get isLoggedIn => hasToken;
}

class HardcoverMediaListEntry {
  const HardcoverMediaListEntry({
    required this.id,
    required this.bookId,
    required this.status,
    this.rating,
    this.privateNotes,
    this.review,
    this.reviewHasSpoilers = false,
    this.privacySetting = HardcoverPrivacySetting.public,
    this.progressPages,
    this.readId,
    this.startedAt,
    this.finishedAt,
    this.dateAdded,
    this.updatedAt,
    this.readCount = 0,
  });

  final int id;
  final int bookId;
  final HardcoverListStatus status;
  final double? rating;
  final String? privateNotes;
  final String? review;
  final bool reviewHasSpoilers;
  final HardcoverPrivacySetting privacySetting;
  final int? progressPages;
  final int? readId;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final DateTime? dateAdded;
  final DateTime? updatedAt;
  final int readCount;

  static HardcoverMediaListEntry fromJson(Map<String, dynamic> json) {
    final int? id = _asInt(json['id']);
    final int? bookId = _asInt(json['book_id']);
    if (id == null || bookId == null) {
      throw const FormatException('Invalid Hardcover library entry response');
    }
    final dynamic rawReads = json['user_book_reads'];
    Map<String, dynamic>? latestRead;
    if (rawReads is List && rawReads.isNotEmpty) {
      latestRead = _asMap(rawReads.first);
    }
    return HardcoverMediaListEntry(
      id: id,
      bookId: bookId,
      status: HardcoverListStatus.fromId(_asInt(json['status_id'])),
      rating: _asDouble(json['rating']),
      privateNotes: _asNullableString(json['private_notes']),
      review:
          _asNullableString(json['review_markdown']) ??
          _asNullableString(json['review']),
      reviewHasSpoilers: json['review_has_spoilers'] == true,
      privacySetting: HardcoverPrivacySetting.fromId(
        _asInt(json['privacy_setting_id']),
      ),
      progressPages: _asInt(latestRead?['progress_pages']),
      readId: _asInt(latestRead?['id']),
      startedAt: _asDate(latestRead?['started_at']),
      finishedAt: _asDate(latestRead?['finished_at']),
      dateAdded: _asDate(json['date_added']),
      updatedAt: _asDateTime(json['updated_at']),
      readCount: _asInt(json['read_count']) ?? 0,
    );
  }
}

class HardcoverMediaTrackingInfo {
  const HardcoverMediaTrackingInfo({
    required this.bookId,
    this.pages,
    this.entry,
  });

  final int bookId;
  final int? pages;
  final HardcoverMediaListEntry? entry;

  int? get totalProgress => pages;
}

class HardcoverCollectionItem {
  const HardcoverCollectionItem({
    required this.entry,
    required this.summary,
    this.pages,
  });

  final HardcoverMediaListEntry entry;
  final MediaSummary summary;
  final int? pages;

  int? get totalPages => pages ?? summary.unitCount;
}

class HardcoverEntryDraft {
  const HardcoverEntryDraft({
    this.id,
    required this.bookId,
    required this.status,
    this.rating,
    this.notes,
    this.review,
    this.reviewHasSpoilers = false,
    this.privacySetting = HardcoverPrivacySetting.public,
    this.progressPages,
    this.readId,
    this.startedAt,
    this.finishedAt,
    this.readCount = 0,
  });

  final int? id;
  final int bookId;
  final HardcoverListStatus status;
  final double? rating;
  final String? notes;
  final String? review;
  final bool reviewHasSpoilers;
  final HardcoverPrivacySetting privacySetting;
  final int? progressPages;
  final int? readId;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final int readCount;

  Map<String, dynamic> toCreateInput() {
    return {
      'book_id': bookId,
      'status_id': status.id,
      'rating': rating,
      'private_notes': notes,
      'review_markdown': review,
      'review_has_spoilers': reviewHasSpoilers,
      'privacy_setting_id': privacySetting.id,
      'read_count': readCount,
    };
  }

  Map<String, dynamic> toUpdateInput() {
    return {
      'status_id': status.id,
      'rating': rating,
      'private_notes': notes,
      'review_markdown': review,
      'review_has_spoilers': reviewHasSpoilers,
      'privacy_setting_id': privacySetting.id,
      'read_count': readCount,
    };
  }

  Map<String, dynamic> toReadInput() {
    final int? pages = progressPages;
    final bool hasProgress = pages != null && pages > 0;
    final bool hasDates = startedAt != null || finishedAt != null;
    if (!hasProgress && !hasDates && readId == null) {
      return const {};
    }
    return {
      if (readId != null) 'id': readId,
      if (hasProgress || readId != null) 'progress_pages': pages ?? 0,
      if (readId != null || startedAt != null)
        'started_at': startedAt == null ? null : hardcoverDateString(startedAt),
      if (readId != null || finishedAt != null)
        'finished_at': finishedAt == null
            ? null
            : hardcoverDateString(finishedAt),
    };
  }
}

MediaSummary hardcoverSummaryFromJson(Map<String, dynamic> json) {
  final int? id = _asInt(json['id']);
  final String title = _asNullableString(json['title']) ?? 'Untitled';
  final List<String> authors = hardcoverAuthorNames(json);
  final String? bookSubtitle = _asNullableString(json['subtitle']);
  final String authorLine = authors.join(', ');
  final String? subtitle = authorLine.isNotEmpty ? authorLine : bookSubtitle;
  final Map<String, dynamic>? image = _asMap(json['image']);
  final String? coverUrl = _asNullableString(image?['url']);
  final double? rating = _asDouble(json['rating']);
  final int? pages = _asInt(json['pages']);
  final int? year = _asInt(json['release_year']);
  final int? categoryId = _asInt(json['book_category_id']);
  final String description = HtmlText.clean(json['description']?.toString());
  final List<String> genres = hardcoverGenresFromJson(json);
  return MediaSummary(
    id: id?.toString() ?? '',
    domain: MediaDomain.books,
    provider: 'Hardcover',
    title: title,
    subtitle: subtitle,
    coverUrl: coverUrl,
    format: hardcoverFormatLabel(categoryId),
    score: rating != null && rating > 0 ? rating * 2 : null,
    year: year,
    unitCount: pages,
    genres: genres,
    overview: description.isEmpty ? null : description,
    mediaTypeTag: 'book',
  );
}

List<String> hardcoverAuthorNames(Map<String, dynamic> json) {
  final List<String> names = [];
  final dynamic rawContributions = json['contributions'];
  if (rawContributions is List) {
    for (final dynamic raw in rawContributions) {
      final Map<String, dynamic>? contribution = _asMap(raw);
      final Map<String, dynamic>? author = _asMap(contribution?['author']);
      final String? name = _asNullableString(author?['name']);
      if (name != null && !names.contains(name)) {
        names.add(name);
      }
    }
  }
  return names;
}

List<String> hardcoverGenresFromJson(Map<String, dynamic> json) {
  final List<String> genreTags = [];
  final List<String> fallbackTags = [];
  final dynamic rawTaggings = json['taggings'];
  if (rawTaggings is List) {
    for (final dynamic raw in rawTaggings) {
      final Map<String, dynamic>? tagging = _asMap(raw);
      final Map<String, dynamic>? tag = _asMap(tagging?['tag']);
      final String? name = _asNullableString(tag?['tag']);
      if (name == null) {
        continue;
      }
      final Map<String, dynamic>? category = _asMap(tag?['tag_category']);
      final String categoryName = (category?['category']?.toString() ?? '')
          .trim()
          .toLowerCase();
      if (categoryName.contains('genre')) {
        if (!genreTags.contains(name)) {
          genreTags.add(name);
        }
      } else if (!fallbackTags.contains(name)) {
        fallbackTags.add(name);
      }
    }
  }
  return (genreTags.isNotEmpty ? genreTags : fallbackTags).take(6).toList();
}

String? hardcoverFormatLabel(int? categoryId) {
  return switch (categoryId) {
    1 => 'Book',
    2 => 'Novella',
    3 => 'Short story',
    4 => 'Graphic novel',
    5 => 'Fan fiction',
    6 => 'Research paper',
    7 => 'Poetry',
    8 => 'Collection',
    9 => 'Web novel',
    10 => 'Light novel',
    _ => null,
  };
}

String hardcoverDateString(DateTime? date) {
  if (date == null) {
    return '';
  }
  final String year = date.year.toString().padLeft(4, '0');
  final String month = date.month.toString().padLeft(2, '0');
  final String day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

String? validateHardcoverDate(String? value) {
  final String trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return null;
  }
  final RegExpMatch? match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$')
      .firstMatch(trimmed);
  if (match == null) {
    return 'Date must use YYYY-MM-DD';
  }
  final int year = int.parse(match.group(1)!);
  final int month = int.parse(match.group(2)!);
  final int day = int.parse(match.group(3)!);
  if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) {
    return 'Date is not valid';
  }
  final DateTime parsed = DateTime.utc(year, month, day);
  if (parsed.year != year || parsed.month != month || parsed.day != day) {
    return 'Date is not valid';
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

String? _asNullableString(Object? raw) {
  if (raw == null) {
    return null;
  }
  final String text = raw.toString().trim();
  return text.isEmpty ? null : text;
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

DateTime? _asDate(Object? raw) {
  final String? text = _asNullableString(raw);
  if (text == null) {
    return null;
  }
  final DateTime? date = DateTime.tryParse(text);
  if (date == null) {
    return null;
  }
  return DateTime(date.year, date.month, date.day);
}

DateTime? _asDateTime(Object? raw) {
  final String? text = _asNullableString(raw);
  if (text == null) {
    return null;
  }
  return DateTime.tryParse(text)?.toLocal();
}
