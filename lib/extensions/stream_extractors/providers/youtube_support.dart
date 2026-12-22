part of 'youtube.dart';

const Map<String, String> _codecNames = {
  'avc1': 'H.264',
  'avc3': 'H.264',
  'hev1': 'HEVC',
  'hvc1': 'HEVC',
  'vp09': 'VP9',
  'vp9': 'VP9',
  'av01': 'AV1',
  'dvhe': 'Dolby Vision',
  'dvh1': 'Dolby Vision',
  'dvav': 'Dolby Vision',
  'dva1': 'Dolby Vision',
  'mp4a': 'AAC',
  'opus': 'Opus',
  'vorbis': 'Vorbis',
  'ac-3': 'AC-3',
  'ec-3': 'E-AC-3',
  'flac': 'FLAC',
  'alac': 'ALAC',
};

Map<Object?, Object?>? _asMap(Object? value) {
  return value is Map ? value.cast<Object?, Object?>() : null;
}

List<Object?> _asList(Object? value) {
  return value is List ? value.cast<Object?>() : const [];
}

String _asString(Object? value) {
  return value is String ? value : '';
}

Object? _prop(Object? value, String key) {
  return _asMap(value)?[key];
}

int? _nullableInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value);
  }
  return null;
}

int _intValue(Object? value) {
  return _nullableInt(value) ?? 0;
}

String? _formatUrl(Map<Object?, Object?> format) {
  final Object? value = format['url'];
  return value is String && value.isNotEmpty ? value : null;
}

int? _formatResolution(Map<Object?, Object?> format) {
  final int? height = _nullableInt(format['height']);
  if (height != null) {
    return height;
  }
  final String qualityLabel = _asString(format['qualityLabel']);
  if (qualityLabel.isEmpty) {
    return null;
  }
  return int.tryParse(substringBefore(qualityLabel, 'p', qualityLabel));
}

int? _formatDataRate(Map<Object?, Object?> format) {
  final int? average = _nullableInt(format['averageBitrate']);
  if (average != null && average > 0) {
    return average;
  }
  final int? bitrate = _nullableInt(format['bitrate']);
  if (bitrate != null && bitrate > 0) {
    return bitrate;
  }
  return null;
}

String _formatCodecs(Map<Object?, Object?> format) {
  final String mimeType = _asString(format['mimeType']);
  final String rawCodecs = substringAfter(mimeType, 'codecs="', '');
  final String codecPart = substringBefore(rawCodecs, '"', rawCodecs);
  final String formatted = _formatCodecsList(codecPart);
  if (formatted.isNotEmpty) {
    return formatted;
  }
  final String beforeSemicolon = substringBefore(mimeType, ';', mimeType);
  return substringAfter(beforeSemicolon, '/', beforeSemicolon);
}

String _formatCodecsList(String codecs) {
  final List<String> formatted = [];
  for (final String raw in codecs.split(',')) {
    final String codec = raw.trim();
    final String base = substringBefore(codec, '.', codec);
    final String mapped = _codecNames[base] ?? codec;
    if (!formatted.contains(mapped)) {
      formatted.add(mapped);
    }
  }
  return formatted.join(' + ');
}
