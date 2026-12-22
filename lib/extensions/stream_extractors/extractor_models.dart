abstract interface class StreamExtractor {
  Future<ExtractorResult> extract(String url, ExtractorOptions options);
}

class ExtractorTrack {
  const ExtractorTrack({required this.url, required this.label, this.language});

  final String url;
  final String label;
  final String? language;

  Map<String, Object?> toJson() => {
    'url': url,
    'label': label,
    if (language != null) 'language': language,
  };
}

class ExtractorSource {
  const ExtractorSource({
    required this.url,
    required this.label,
    this.hoster,
    this.quality,
    this.headers = const {},
  });

  final String url;
  final String label;
  final String? hoster;
  final String? quality;
  final Map<String, String> headers;

  Map<String, Object?> toJson() => {
    'url': url,
    'label': label,
    if (hoster != null) 'hoster': hoster,
    if (quality != null) 'quality': quality,
    if (headers.isNotEmpty) 'headers': headers,
  };
}

class ExtractorResult {
  const ExtractorResult({this.sources = const [], this.subtitles = const []});

  final List<ExtractorSource> sources;
  final List<ExtractorTrack> subtitles;

  static const ExtractorResult empty = ExtractorResult();

  Map<String, Object?> toJson() => {
    'sources': [for (final ExtractorSource source in sources) source.toJson()],
    'subtitles': [for (final ExtractorTrack track in subtitles) track.toJson()],
  };
}

class ExtractorResponse {
  const ExtractorResponse({
    required this.status,
    required this.body,
    required this.url,
    this.headers = const {},
  });

  final int status;
  final String body;
  final String url;
  final Map<String, String> headers;
}

class ExtractorOptions {
  const ExtractorOptions([this.values = const {}]);

  final Map<String, Object?> values;

  factory ExtractorOptions.fromJson(Object? raw) {
    if (raw is! Map) {
      return const ExtractorOptions();
    }
    return ExtractorOptions({
      for (final MapEntry<Object?, Object?> entry in raw.entries)
        if (entry.key is String) entry.key as String: entry.value,
    });
  }

  String string(String key, [String fallback = '']) {
    final Object? value = values[key];
    return value is String ? value : fallback;
  }

  bool boolean(String key, bool fallback) {
    final Object? value = values[key];
    return value is bool ? value : fallback;
  }

  String get prefix => string('prefix');
  String get quality => string('quality');
  bool get redirect => boolean('redirect', true);
  bool get fixQualities => boolean('fixQualities', true);

  Map<String, String> get headers {
    final Object? raw = values['headers'];
    if (raw is! Map) {
      return const {};
    }
    return {
      for (final MapEntry<Object?, Object?> entry in raw.entries)
        if (entry.key is String && entry.value is String)
          entry.key as String: entry.value as String,
    };
  }

  String get referer {
    final String direct = string('referer');
    if (direct.isNotEmpty) {
      return direct;
    }
    for (final MapEntry<String, String> entry in headers.entries) {
      if (entry.key.toLowerCase() == 'referer') {
        return entry.value;
      }
    }
    return '';
  }
}
