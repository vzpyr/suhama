import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/models.dart';

enum AniListScoreFormat {
  point100('POINT_100', '100-point', 100),
  point10Decimal('POINT_10_DECIMAL', '10-point decimal', 10),
  point10('POINT_10', '10-point', 10),
  point5('POINT_5', '5-star', 5),
  point3('POINT_3', '3-point', 3);

  const AniListScoreFormat(this.apiValue, this.label, this.maxScore);

  final String apiValue;
  final String label;
  final double maxScore;

  static AniListScoreFormat fromApi(String? raw) {
    for (final AniListScoreFormat format in AniListScoreFormat.values) {
      if (format.apiValue == raw) {
        return format;
      }
    }
    return AniListScoreFormat.point10;
  }

  String formatScore(double score) {
    if (score <= 0) {
      return '';
    }
    return switch (this) {
      AniListScoreFormat.point10Decimal => score.toStringAsFixed(1),
      _ => score.round().toString(),
    };
  }

  String formatScoreBadge(double score) {
    if (score <= 0) {
      return '';
    }
    return switch (this) {
      AniListScoreFormat.point100 => '${score.round()}/100',
      AniListScoreFormat.point10Decimal => '${score.toStringAsFixed(1)}/10',
      AniListScoreFormat.point10 => '${score.round()}/10',
      AniListScoreFormat.point5 => '${score.round()}/5',
      AniListScoreFormat.point3 => switch (score.round()) {
        1 => 'Dislike',
        2 => 'Neutral',
        3 => 'Like',
        _ => '',
      },
    };
  }
}

enum AniListListStatus {
  current('CURRENT'),
  planning('PLANNING'),
  completed('COMPLETED'),
  dropped('DROPPED'),
  paused('PAUSED'),
  repeating('REPEATING');

  const AniListListStatus(this.apiValue);

  final String apiValue;

  static AniListListStatus fromApi(String? raw) {
    for (final AniListListStatus status in AniListListStatus.values) {
      if (status.apiValue == raw) {
        return status;
      }
    }
    return AniListListStatus.planning;
  }

  String labelFor(MediaDomain domain) {
    final bool reading = domain.medium != MediaMedium.video;
    return switch (this) {
      AniListListStatus.current => reading ? 'Reading' : 'Watching',
      AniListListStatus.planning => reading ? 'Plan to read' : 'Plan to watch',
      AniListListStatus.completed => 'Completed',
      AniListListStatus.dropped => 'Dropped',
      AniListListStatus.paused => 'Paused',
      AniListListStatus.repeating => reading ? 'Rereading' : 'Rewatching',
    };
  }
}

class AniListFuzzyDate {
  const AniListFuzzyDate({this.year, this.month, this.day});

  static const AniListFuzzyDate empty = AniListFuzzyDate();

  final int? year;
  final int? month;
  final int? day;

  bool get isEmpty => year == null && month == null && day == null;

  bool get isComplete => year != null && month != null && day != null;

  int? get sortKey {
    if (isEmpty) {
      return null;
    }
    return (year ?? 0) * 10000 + (month ?? 0) * 100 + (day ?? 0);
  }

  Map<String, int?> toJson() => {'year': year, 'month': month, 'day': day};

  static AniListFuzzyDate fromJson(Object? raw) {
    if (raw is! Map) {
      return AniListFuzzyDate.empty;
    }
    return AniListFuzzyDate(
      year: _asPositiveInt(raw['year']),
      month: _asPositiveInt(raw['month']),
      day: _asPositiveInt(raw['day']),
    );
  }

  static AniListFuzzyDate fromDateTime(DateTime date) {
    return AniListFuzzyDate(year: date.year, month: date.month, day: date.day);
  }

  DateTime? toDateTime() {
    if (!isComplete) {
      return null;
    }
    final DateTime parsed = DateTime(year!, month!, day!);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  String display() {
    if (isEmpty) {
      return '';
    }
    if (year != null) {
      return AppFormatters.fuzzyDate(year: year, month: month, day: day);
    }
    if (month != null && day != null) {
      final String monthLabel = month.toString().padLeft(2, '0');
      final String dayLabel = day.toString().padLeft(2, '0');
      return '$monthLabel-$dayLabel';
    }
    if (month != null) {
      return 'Month $month';
    }
    return 'Day $day';
  }

  String? validate() =>
      validateAniListFuzzyDateParts(year: year, month: month, day: day);

  @override
  bool operator ==(Object other) {
    return other is AniListFuzzyDate &&
        other.year == year &&
        other.month == month &&
        other.day == day;
  }

  @override
  int get hashCode => Object.hash(year, month, day);
}

String? validateAniListFuzzyDateParts({int? year, int? month, int? day}) {
  if (year != null && (year < 1 || year > 9999)) {
    return 'Enter a year from 1 to 9999';
  }
  if (month != null && (month < 1 || month > 12)) {
    return 'Enter a month from 1 to 12';
  }
  if (day != null && (day < 1 || day > 31)) {
    return 'Enter a day from 1 to 31';
  }
  if (month != null && day != null) {
    final int checkYear = year ?? 2000;
    final DateTime parsed = DateTime.utc(checkYear, month, day);
    if (parsed.year != checkYear ||
        parsed.month != month ||
        parsed.day != day) {
      return 'Enter a valid calendar day';
    }
  }
  return null;
}

class AniListListTypeOptions {
  const AniListListTypeOptions({
    this.sectionOrder = const [],
    this.splitCompletedSectionByFormat = false,
    this.customLists = const [],
    this.advancedScoring = const [],
    this.advancedScoringEnabled = false,
  });

  final List<String> sectionOrder;
  final bool splitCompletedSectionByFormat;
  final List<String> customLists;
  final List<String> advancedScoring;
  final bool advancedScoringEnabled;

  bool get hasAdvancedScoring =>
      advancedScoringEnabled && advancedScoring.isNotEmpty;

  static AniListListTypeOptions fromJson(Object? raw) {
    if (raw is! Map) {
      return const AniListListTypeOptions();
    }
    return AniListListTypeOptions(
      sectionOrder: _asStringList(raw['sectionOrder']),
      splitCompletedSectionByFormat:
          raw['splitCompletedSectionByFormat'] == true,
      customLists: _asStringList(raw['customLists']),
      advancedScoring: _asStringList(raw['advancedScoring']),
      advancedScoringEnabled: raw['advancedScoringEnabled'] == true,
    );
  }
}

class AniListMediaListOptions {
  const AniListMediaListOptions({
    this.scoreFormat = AniListScoreFormat.point10,
    this.rowOrder,
    this.animeList = const AniListListTypeOptions(),
    this.mangaList = const AniListListTypeOptions(),
  });

  final AniListScoreFormat scoreFormat;
  final String? rowOrder;
  final AniListListTypeOptions animeList;
  final AniListListTypeOptions mangaList;

  AniListListTypeOptions optionsFor({required bool isManga}) =>
      isManga ? mangaList : animeList;

  static AniListMediaListOptions fromJson(Object? raw) {
    if (raw is! Map) {
      return const AniListMediaListOptions();
    }
    return AniListMediaListOptions(
      scoreFormat: AniListScoreFormat.fromApi(raw['scoreFormat']?.toString()),
      rowOrder: _asNullableString(raw['rowOrder']),
      animeList: AniListListTypeOptions.fromJson(raw['animeList']),
      mangaList: AniListListTypeOptions.fromJson(raw['mangaList']),
    );
  }
}

class AniListViewer {
  const AniListViewer({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.mediaListOptions = const AniListMediaListOptions(),
  });

  final int id;
  final String name;
  final String? avatarUrl;
  final AniListMediaListOptions mediaListOptions;

  static AniListViewer fromJson(Map<String, dynamic> json) {
    final int? id = _asInt(json['id']);
    final String? name = _asNullableString(json['name']);
    if (id == null || name == null) {
      throw const FormatException('Invalid AniList viewer response');
    }
    final Object? avatar = json['avatar'];
    final String? avatarUrl = avatar is Map
        ? _asNullableString(avatar['medium']) ??
              _asNullableString(avatar['large'])
        : null;
    return AniListViewer(
      id: id,
      name: name,
      avatarUrl: avatarUrl,
      mediaListOptions: AniListMediaListOptions.fromJson(
        json['mediaListOptions'],
      ),
    );
  }
}

class AniListMediaListEntry {
  const AniListMediaListEntry({
    required this.id,
    required this.userId,
    required this.mediaId,
    required this.status,
    this.score = 0,
    this.progress = 0,
    this.progressVolumes,
    this.repeat = 0,
    this.priority = 0,
    this.isPrivate = false,
    this.hiddenFromStatusLists = false,
    this.customLists = const {},
    this.advancedScores = const {},
    this.startedAt = AniListFuzzyDate.empty,
    this.completedAt = AniListFuzzyDate.empty,
    this.notes,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final int userId;
  final int mediaId;
  final AniListListStatus status;
  final double score;
  final int progress;
  final int? progressVolumes;
  final int repeat;
  final int priority;
  final bool isPrivate;
  final bool hiddenFromStatusLists;
  final Map<String, bool> customLists;
  final Map<String, double> advancedScores;
  final AniListFuzzyDate startedAt;
  final AniListFuzzyDate completedAt;
  final String? notes;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  static AniListMediaListEntry fromJson(Map<String, dynamic> json) {
    final int? id = _asInt(json['id']);
    final int? userId = _asInt(json['userId']);
    final int? mediaId = _asInt(json['mediaId']);
    if (id == null || userId == null || mediaId == null) {
      throw const FormatException('Invalid AniList list entry response');
    }
    return AniListMediaListEntry(
      id: id,
      userId: userId,
      mediaId: mediaId,
      status: AniListListStatus.fromApi(json['status']?.toString()),
      score: _asDouble(json['score']) ?? 0,
      progress: _asInt(json['progress']) ?? 0,
      progressVolumes: _asInt(json['progressVolumes']),
      repeat: _asInt(json['repeat']) ?? 0,
      priority: _asInt(json['priority']) ?? 0,
      isPrivate: json['private'] == true,
      hiddenFromStatusLists: json['hiddenFromStatusLists'] == true,
      customLists: _asCustomListsMap(json['customLists']),
      advancedScores: _asAdvancedScoresMap(json['advancedScores']),
      startedAt: AniListFuzzyDate.fromJson(json['startedAt']),
      completedAt: AniListFuzzyDate.fromJson(json['completedAt']),
      notes: _asNullableString(json['notes']),
      createdAt: _asUnixDateTime(json['createdAt']),
      updatedAt: _asUnixDateTime(json['updatedAt']),
    );
  }
}

class AniListMediaListDraft {
  const AniListMediaListDraft({
    this.id,
    required this.mediaId,
    required this.status,
    this.score = 0,
    this.progress = 0,
    this.progressVolumes,
    this.repeat = 0,
    this.priority = 0,
    this.isPrivate = false,
    this.hiddenFromStatusLists = false,
    this.customLists,
    this.advancedScores,
    this.startedAt = AniListFuzzyDate.empty,
    this.completedAt = AniListFuzzyDate.empty,
    this.notes,
  });

  final int? id;
  final int mediaId;
  final AniListListStatus status;
  final double score;
  final int progress;
  final int? progressVolumes;
  final int repeat;
  final int priority;
  final bool isPrivate;
  final bool hiddenFromStatusLists;
  final List<String>? customLists;
  final List<double>? advancedScores;
  final AniListFuzzyDate startedAt;
  final AniListFuzzyDate completedAt;
  final String? notes;

  Map<String, dynamic> toVariables({required bool isManga}) {
    final Map<String, dynamic> variables = {
      if (id != null) 'id': id,
      'mediaId': mediaId,
      'status': status.apiValue,
      'score': score,
      'progress': progress,
      'repeat': repeat,
      'priority': priority,
      'private': isPrivate,
      'hiddenFromStatusLists': hiddenFromStatusLists,
      'startedAt': startedAt.toJson(),
      'completedAt': completedAt.toJson(),
      'notes': notes ?? '',
    };
    if (isManga) {
      variables['progressVolumes'] = progressVolumes ?? 0;
    }
    if (customLists != null) {
      variables['customLists'] = customLists;
    }
    if (advancedScores != null) {
      variables['advancedScores'] = advancedScores;
    }
    return variables;
  }
}

class AniListMediaTrackingInfo {
  const AniListMediaTrackingInfo({
    required this.mediaId,
    required this.isManga,
    this.episodes,
    this.chapters,
    this.volumes,
    this.entry,
  });

  final int mediaId;
  final bool isManga;
  final int? episodes;
  final int? chapters;
  final int? volumes;
  final AniListMediaListEntry? entry;

  int? get totalProgress => isManga ? chapters : episodes;

  AniListMediaTrackingInfo copyWithEntry(AniListMediaListEntry? nextEntry) {
    return AniListMediaTrackingInfo(
      mediaId: mediaId,
      isManga: isManga,
      episodes: episodes,
      chapters: chapters,
      volumes: volumes,
      entry: nextEntry,
    );
  }
}

class AniListCollectionItem {
  const AniListCollectionItem({
    required this.entry,
    required this.summary,
    this.episodes,
    this.chapters,
    this.volumes,
  });

  final AniListMediaListEntry entry;
  final MediaSummary summary;
  final int? episodes;
  final int? chapters;
  final int? volumes;

  int? get totalProgress =>
      summary.domain.medium == MediaMedium.video ? episodes : chapters;
}

class AniListAuthState {
  const AniListAuthState({this.token, this.viewer, this.errorMessage});

  static const AniListAuthState loggedOut = AniListAuthState();

  final String? token;
  final AniListViewer? viewer;
  final String? errorMessage;

  bool get hasToken => token != null && token!.isNotEmpty;

  bool get isLoggedIn => hasToken;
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

int? _asPositiveInt(Object? raw) {
  final int? value = _asInt(raw);
  if (value == null || value <= 0) {
    return null;
  }
  return value;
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

String? _asNullableString(Object? raw) {
  if (raw == null) {
    return null;
  }
  final String text = raw.toString().trim();
  return text.isEmpty ? null : text;
}

List<String> _asStringList(Object? raw) {
  if (raw is! List) {
    return const [];
  }
  final List<String> values = [];
  for (final Object? item in raw) {
    final String? text = _asNullableString(item);
    if (text != null) {
      values.add(text);
    }
  }
  return List<String>.unmodifiable(values);
}

Map<String, bool> _asCustomListsMap(Object? raw) {
  if (raw is! Map) {
    return const {};
  }
  final Map<String, bool> result = {};
  for (final MapEntry<Object?, Object?> entry in raw.entries) {
    final String key = entry.key.toString();
    result[key] = entry.value == true;
  }
  return Map<String, bool>.unmodifiable(result);
}

Map<String, double> _asAdvancedScoresMap(Object? raw) {
  if (raw is! Map) {
    return const {};
  }
  final Map<String, double> result = {};
  for (final MapEntry<Object?, Object?> entry in raw.entries) {
    final double? value = _asDouble(entry.value);
    if (value != null) {
      result[entry.key.toString()] = value;
    }
  }
  return Map<String, double>.unmodifiable(result);
}

DateTime? _asUnixDateTime(Object? raw) {
  final int? seconds = _asInt(raw);
  if (seconds == null || seconds <= 0) {
    return null;
  }
  return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
}
