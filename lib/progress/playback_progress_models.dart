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

class PlaybackProgress {
  const PlaybackProgress({
    required this.mediaKey,
    required this.episodeKey,
    required this.position,
    this.total,
    required this.updatedAt,
  });

  final String mediaKey;
  final String episodeKey;
  final int position;
  final int? total;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'mediaKey': mediaKey,
    'episodeKey': episodeKey,
    'position': position,
    'total': total,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static PlaybackProgress fromJson(Map<String, Object?> json) {
    final Object? rawMediaKey = json['mediaKey'];
    final Object? rawEpisodeKey = json['episodeKey'];
    final Object? rawPosition = json['position'];
    final Object? rawTotal = json['total'];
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
    final DateTime? updatedAt = DateTime.tryParse(rawUpdatedAt);
    if (updatedAt == null) {
      throw const FormatException('Invalid playback progress timestamp');
    }
    return PlaybackProgress(
      mediaKey: rawMediaKey,
      episodeKey: rawEpisodeKey,
      position: rawPosition,
      total: rawTotal as int?,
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
