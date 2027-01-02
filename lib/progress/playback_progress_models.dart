String playbackEpisodeKey({
  int? season,
  required int number,
  required bool isMovie,
}) {
  if (isMovie) {
    return 'movie';
  }
  return 's${season ?? 0}_e$number';
}

class PlaybackSource {
  const PlaybackSource({required this.label, this.hoster, this.quality});

  final String label;
  final String? hoster;
  final String? quality;

  Map<String, Object?> toJson() => {
    'label': label,
    if (hoster != null) 'hoster': hoster,
    if (quality != null) 'quality': quality,
  };

  static PlaybackSource fromJson(Map<String, Object?> json) {
    final Object? rawLabel = json['label'];
    final Object? rawHoster = json['hoster'];
    final Object? rawQuality = json['quality'];
    if (rawLabel is! String) {
      throw const FormatException('Invalid playback source label');
    }
    if (rawHoster != null && rawHoster is! String) {
      throw const FormatException('Invalid playback source hoster');
    }
    if (rawQuality != null && rawQuality is! String) {
      throw const FormatException('Invalid playback source quality');
    }
    return PlaybackSource(
      label: rawLabel,
      hoster: rawHoster as String?,
      quality: rawQuality as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PlaybackSource &&
        other.label == label &&
        other.hoster == hoster &&
        other.quality == quality;
  }

  @override
  int get hashCode => Object.hash(label, hoster, quality);
}

class PlaybackProgress {
  const PlaybackProgress({
    required this.mediaKey,
    required this.episodeKey,
    required this.position,
    this.total,
    this.sources = const [],
    this.activeSourceIndex,
    required this.updatedAt,
  });

  final String mediaKey;
  final String episodeKey;
  final int position;
  final int? total;
  final List<PlaybackSource> sources;
  final int? activeSourceIndex;
  final DateTime updatedAt;

  int? resolveSourceIndex(List<PlaybackSource> currentSources) {
    final int? savedIndex = activeSourceIndex;
    if (savedIndex == null ||
        sources.isEmpty ||
        savedIndex < 0 ||
        savedIndex >= sources.length ||
        sources.length != currentSources.length) {
      return null;
    }
    for (int i = 0; i < sources.length; i++) {
      if (sources[i] != currentSources[i]) {
        return null;
      }
    }
    return savedIndex;
  }

  Map<String, Object?> toJson() => {
    'mediaKey': mediaKey,
    'episodeKey': episodeKey,
    'position': position,
    'total': total,
    if (sources.isNotEmpty)
      'sources': [for (final PlaybackSource source in sources) source.toJson()],
    if (activeSourceIndex != null) 'activeSourceIndex': activeSourceIndex,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static PlaybackProgress fromJson(Map<String, Object?> json) {
    final Object? rawMediaKey = json['mediaKey'];
    final Object? rawEpisodeKey = json['episodeKey'];
    final Object? rawPosition = json['position'];
    final Object? rawTotal = json['total'];
    final Object? rawSources = json['sources'];
    final Object? rawActiveSourceIndex = json['activeSourceIndex'];
    final Object? rawUpdatedAt = json['updatedAt'];
    if (rawMediaKey is! String ||
        rawMediaKey.trim().isEmpty ||
        rawEpisodeKey is! String ||
        rawEpisodeKey.trim().isEmpty ||
        rawPosition is! int ||
        rawPosition < 0 ||
        rawUpdatedAt is! String) {
      throw const FormatException('Invalid playback progress entry');
    }
    if (rawTotal != null && (rawTotal is! int || rawTotal < 0)) {
      throw const FormatException('Invalid playback progress total');
    }
    final List<PlaybackSource> sources = [];
    if (rawSources != null) {
      if (rawSources is! List) {
        throw const FormatException('Invalid playback progress sources');
      }
      for (final Object? item in rawSources) {
        if (item is! Map) {
          throw const FormatException('Invalid playback progress source');
        }
        sources.add(
          PlaybackSource.fromJson(
            item.map((Object? key, Object? value) => MapEntry('$key', value)),
          ),
        );
      }
    }
    if (rawActiveSourceIndex != null &&
        (rawActiveSourceIndex is! int ||
            rawActiveSourceIndex < 0 ||
            rawActiveSourceIndex >= sources.length)) {
      throw const FormatException('Invalid playback progress source index');
    }
    final DateTime? updatedAt = DateTime.tryParse(rawUpdatedAt);
    if (updatedAt == null) {
      throw const FormatException('Invalid playback progress timestamp');
    }
    return PlaybackProgress(
      mediaKey: rawMediaKey,
      episodeKey: rawEpisodeKey,
      position: rawPosition,
      total: rawTotal as int?,
      sources: List<PlaybackSource>.unmodifiable(sources),
      activeSourceIndex: rawActiveSourceIndex as int?,
      updatedAt: updatedAt.toUtc(),
    );
  }
}

String formatPlaybackTimestamp(int positionMs) {
  final int totalSeconds = (positionMs ~/ 1000).clamp(0, 359999);
  final int hours = totalSeconds ~/ 3600;
  final int minutes = (totalSeconds % 3600) ~/ 60;
  final int seconds = totalSeconds % 60;
  final String mm = hours > 0 ? minutes.toString().padLeft(2, '0') : '$minutes';
  final String ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:$mm:$ss';
  }
  return '$mm:$ss';
}
