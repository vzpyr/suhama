import '../../core/enums.dart';
import '../../core/models.dart';
import '../../library/library_models.dart';

class HistoryEntry {
  const HistoryEntry({
    required this.domain,
    required this.provider,
    required this.catalogId,
    required this.title,
    this.subtitle,
    this.coverUrl,
    this.bannerUrl,
    this.logoUrl,
    this.format,
    this.status,
    this.score,
    this.year,
    this.unitCount,
    this.genres = const [],
    this.overview,
    this.isMovie = false,
    this.mediaTypeTag,
    required this.openedAt,
  });

  final MediaDomain domain;
  final String provider;
  final String catalogId;
  final String title;
  final String? subtitle;
  final String? coverUrl;
  final String? bannerUrl;
  final String? logoUrl;
  final String? format;
  final String? status;
  final double? score;
  final int? year;
  final int? unitCount;
  final List<String> genres;
  final String? overview;
  final bool isMovie;
  final String? mediaTypeTag;
  final DateTime openedAt;

  String get key =>
      libraryEntryKey(domain: domain, provider: provider, catalogId: catalogId);

  MediaSummary toMediaSummary() {
    return MediaSummary(
      id: catalogId,
      domain: domain,
      provider: provider,
      title: title,
      subtitle: subtitle,
      coverUrl: coverUrl,
      bannerUrl: bannerUrl,
      logoUrl: logoUrl,
      format: format,
      status: status,
      score: score,
      year: year,
      unitCount: unitCount,
      genres: genres,
      overview: overview,
      isMovie: isMovie,
      mediaTypeTag: mediaTypeTag,
    );
  }

  static HistoryEntry fromSummary(
    MediaSummary summary, {
    required DateTime openedAt,
  }) {
    return HistoryEntry(
      domain: summary.domain,
      provider: summary.provider,
      catalogId: summary.id,
      title: summary.title,
      subtitle: summary.subtitle,
      coverUrl: summary.coverUrl,
      bannerUrl: summary.bannerUrl,
      logoUrl: summary.logoUrl,
      format: summary.format,
      status: summary.status,
      score: summary.score,
      year: summary.year,
      unitCount: summary.unitCount,
      genres: summary.genres,
      overview: summary.overview,
      isMovie: summary.isMovie,
      mediaTypeTag: summary.mediaTypeTag,
      openedAt: openedAt,
    );
  }

  Map<String, Object?> toJson() => {
    'domain': domain.name,
    'provider': provider,
    'catalogId': catalogId,
    'title': title,
    'subtitle': subtitle,
    'coverUrl': coverUrl,
    'bannerUrl': bannerUrl,
    'logoUrl': logoUrl,
    'format': format,
    'status': status,
    'score': score,
    'year': year,
    'unitCount': unitCount,
    'genres': genres,
    'overview': overview,
    'isMovie': isMovie,
    'mediaTypeTag': mediaTypeTag,
    'openedAt': openedAt.toUtc().toIso8601String(),
  };

  static HistoryEntry fromJson(Map<String, Object?> json) {
    final Object? rawDomain = json['domain'];
    final Object? rawProvider = json['provider'];
    final Object? rawCatalogId = json['catalogId'];
    final Object? rawTitle = json['title'];
    final Object? rawOpenedAt = json['openedAt'];
    if (rawDomain is! String ||
        rawProvider is! String ||
        rawCatalogId is! String ||
        rawTitle is! String ||
        rawOpenedAt is! String) {
      throw const FormatException('Invalid history entry');
    }
    final MediaDomain domain = MediaDomain.values.byName(rawDomain);
    final DateTime? openedAt = DateTime.tryParse(rawOpenedAt);
    if (openedAt == null) {
      throw const FormatException('Invalid history timestamp');
    }
    final Object? rawGenres = json['genres'];
    final List<String> genres = rawGenres is List
        ? rawGenres.whereType<String>().toList(growable: false)
        : const [];
    final Object? rawScore = json['score'];
    final Object? rawYear = json['year'];
    final Object? rawUnitCount = json['unitCount'];
    return HistoryEntry(
      domain: domain,
      provider: rawProvider,
      catalogId: rawCatalogId,
      title: rawTitle,
      subtitle: json['subtitle'] is String ? json['subtitle'] as String : null,
      coverUrl: json['coverUrl'] is String ? json['coverUrl'] as String : null,
      bannerUrl: json['bannerUrl'] is String
          ? json['bannerUrl'] as String
          : null,
      logoUrl: json['logoUrl'] is String ? json['logoUrl'] as String : null,
      format: json['format'] is String ? json['format'] as String : null,
      status: json['status'] is String ? json['status'] as String : null,
      score: rawScore is num ? rawScore.toDouble() : null,
      year: rawYear is int ? rawYear : null,
      unitCount: rawUnitCount is int ? rawUnitCount : null,
      genres: genres,
      overview: json['overview'] is String ? json['overview'] as String : null,
      isMovie: json['isMovie'] is bool ? json['isMovie'] as bool : false,
      mediaTypeTag: json['mediaTypeTag'] is String
          ? json['mediaTypeTag'] as String
          : null,
      openedAt: openedAt.toUtc(),
    );
  }
}
