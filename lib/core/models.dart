import 'enums.dart';

class MediaSummary {
  const MediaSummary({
    required this.id,
    required this.domain,
    required this.provider,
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
  });

  final String id;
  final MediaDomain domain;
  final String provider;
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

  String get heroTag => '${provider}_${domain.name}_$id';
}

class MediaSection {
  const MediaSection({
    required this.id,
    required this.title,
    required this.items,
  });

  final String id;
  final String title;
  final List<MediaSummary> items;
}

class MediaTag {
  const MediaTag({
    required this.name,
    this.description,
    this.category,
    this.rank,
    this.isSpoiler = false,
    this.isAdult = false,
  });

  final String name;
  final String? description;
  final String? category;
  final int? rank;
  final bool isSpoiler;
  final bool isAdult;
}

class VoiceActorInfo {
  const VoiceActorInfo({
    required this.id,
    required this.name,
    this.imageUrl,
    this.language,
  });

  final String id;
  final String name;
  final String? imageUrl;
  final String? language;
}

class CharacterRole {
  const CharacterRole({
    required this.id,
    required this.name,
    this.role,
    this.imageUrl,
    this.voiceActors = const [],
  });

  final String id;
  final String name;
  final String? role;
  final String? imageUrl;
  final List<VoiceActorInfo> voiceActors;
}

class StaffCredit {
  const StaffCredit({
    required this.id,
    required this.name,
    this.role,
    this.imageUrl,
  });

  final String id;
  final String name;
  final String? role;
  final String? imageUrl;
}

class ExternalLinkInfo {
  const ExternalLinkInfo({
    required this.label,
    required this.url,
    this.siteType,
  });

  final String label;
  final String url;
  final String? siteType;
}

class MediaRelation {
  const MediaRelation({required this.relationType, required this.summary});

  final String relationType;
  final MediaSummary summary;
}

class EpisodeInfo {
  const EpisodeInfo({
    required this.number,
    required this.title,
    this.season,
    this.description,
    this.thumbnailUrl,
    this.airDate,
    this.runtimeMinutes,
    this.rating,
    this.isAired = true,
  });

  final int number;
  final String title;
  final int? season;
  final String? description;
  final String? thumbnailUrl;
  final DateTime? airDate;
  final int? runtimeMinutes;
  final double? rating;
  final bool isAired;
}

class RatingEntry {
  const RatingEntry({required this.source, required this.score, this.votes});

  final String source;
  final double score;
  final int? votes;
}

class AiringScheduleInfo {
  const AiringScheduleInfo({required this.episode, required this.airingAt});

  final int episode;
  final DateTime airingAt;
}

class MediaRanking {
  const MediaRanking({
    required this.rank,
    required this.context,
    this.year,
    this.season,
    this.allTime = false,
  });

  final int rank;
  final String context;
  final int? year;
  final String? season;
  final bool allTime;
}

class MediaStat {
  const MediaStat({required this.label, required this.value});

  final String label;
  final String value;
}

class MediaDetail {
  const MediaDetail({
    required this.summary,
    this.nativeTitle,
    this.englishTitle,
    this.romajiTitle,
    this.synonyms = const [],
    this.description,
    this.format,
    this.status,
    this.sourceMaterial,
    this.seasonLabel,
    this.startDate,
    this.startDateTime,
    this.endDate,
    this.runtimeMinutes,
    this.episodeCount,
    this.chapterCount,
    this.volumeCount,
    this.countryOfOrigin,
    this.certification,
    this.studios = const [],
    this.network,
    this.genres = const [],
    this.tags = const [],
    this.stats = const [],
    this.ratings = const [],
    this.rankings = const [],
    this.characters = const [],
    this.staff = const [],
    this.relations = const [],
    this.recommendations = const [],
    this.externalLinks = const [],
    this.episodes = const [],
    this.trailerUrl,
    this.nextAiring,
    this.dropRate,
    this.externalIds = const {},
    this.statusCounts = const {},
  });

  final MediaSummary summary;
  final String? nativeTitle;
  final String? englishTitle;
  final String? romajiTitle;
  final List<String> synonyms;
  final String? description;
  final String? format;
  final String? status;
  final String? sourceMaterial;
  final String? seasonLabel;
  final String? startDate;
  final DateTime? startDateTime;
  final String? endDate;
  final int? runtimeMinutes;
  final int? episodeCount;
  final int? chapterCount;
  final int? volumeCount;
  final String? countryOfOrigin;
  final String? certification;
  final List<String> studios;
  final String? network;
  final List<String> genres;
  final List<MediaTag> tags;
  final List<MediaStat> stats;
  final List<RatingEntry> ratings;
  final List<MediaRanking> rankings;
  final List<CharacterRole> characters;
  final List<StaffCredit> staff;
  final List<MediaRelation> relations;
  final List<MediaSummary> recommendations;
  final List<ExternalLinkInfo> externalLinks;
  final List<EpisodeInfo> episodes;
  final String? trailerUrl;
  final AiringScheduleInfo? nextAiring;
  final String? dropRate;
  final Map<String, String> externalIds;
  final Map<String, int> statusCounts;
}

class SearchResponse {
  const SearchResponse({
    required this.items,
    this.notice,
    this.hasMore = false,
  });

  final List<MediaSummary> items;
  final String? notice;
  final bool hasMore;
}

class ExternalSubtitle {
  const ExternalSubtitle({
    required this.label,
    required this.url,
    this.language,
  });

  final String label;
  final String url;
  final String? language;
}

class StreamOption {
  const StreamOption({
    required this.label,
    required this.url,
    this.headers = const {},
    this.hoster,
    this.quality,
    this.subtitles = const [],
  });

  final String label;
  final String url;
  final Map<String, String> headers;
  final String? hoster;
  final String? quality;
  final List<ExternalSubtitle> subtitles;
}

typedef PlayerEpisodeSourcesLoader = Future<List<StreamOption>> Function();

class PlayerEpisodeItem {
  const PlayerEpisodeItem({
    required this.number,
    required this.title,
    this.subtitle,
    this.sources = const [],
    this.loadSources,
  });

  final int number;
  final String title;
  final String? subtitle;
  final List<StreamOption> sources;
  final PlayerEpisodeSourcesLoader? loadSources;

  bool get isLoaded => sources.isNotEmpty || loadSources == null;
}
