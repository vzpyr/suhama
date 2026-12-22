import 'dart:convert';

import '../extractor_support.dart';

class VidaraExtractor implements StreamExtractor {
  const VidaraExtractor(this.network);

  static const List<String> _mirrors = [
    'vidara.to',
    'vidara.so',
    'gasobni.com',
  ];
  static final RegExp _mirrorOriginPattern = RegExp(
    r'''MIRROR_ORIGIN\s*=\s*['"](https?://[^'"]+)''',
  );

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Uri? embedUrl = Uri.tryParse(url);
      if (embedUrl == null) {
        return ExtractorResult.empty;
      }
      final List<String> segments = embedUrl.pathSegments
          .where((String segment) => segment.isNotEmpty)
          .toList();
      final int prefixIndex = segments.indexWhere(
        (String segment) => segment == 'e' || segment == 'v',
      );
      final String? fileCode = prefixIndex >= 0
          ? (prefixIndex + 1 < segments.length
                ? segments[prefixIndex + 1]
                : null)
          : (segments.isNotEmpty ? segments.last : null);
      if (fileCode == null) {
        return ExtractorResult.empty;
      }
      final String body = jsonEncode({'filecode': fileCode, 'device': 'web'});
      final List<String> hosts = <String>{embedUrl.host, ..._mirrors}.toList();
      for (final String host in hosts) {
        final ExtractorResult result = await _videosFromOrigin(
          'https://$host',
          url,
          body,
          options,
        );
        if (result.sources.isNotEmpty) {
          return result;
        }
      }
      final String? mirrorOrigin = await _mirrorOrigin(url, options.headers);
      if (mirrorOrigin == null) {
        return ExtractorResult.empty;
      }
      final String? mirrorHost = Uri.tryParse(mirrorOrigin)?.host;
      if (mirrorHost != null && hosts.contains(mirrorHost)) {
        return ExtractorResult.empty;
      }
      return await _videosFromOrigin(mirrorOrigin, url, body, options);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }

  Future<ExtractorResult> _videosFromOrigin(
    String origin,
    String url,
    String body,
    ExtractorOptions options,
  ) async {
    try {
      final Map<String, String> apiHeaders = {
        ...options.headers,
        'Referer': url,
        'Origin': origin,
        'Content-Type': 'application/json',
      };
      final ExtractorResponse streamResponse = await network.post(
        '$origin/api/stream',
        headers: apiHeaders,
        body: body,
      );
      final Map<String, dynamic>? stream = _asMap(
        tryJsonDecode(streamResponse.body),
      );
      final Object? streamingUrl = stream?['streaming_url'];
      if (streamingUrl is! String || streamingUrl.trim().isEmpty) {
        return ExtractorResult.empty;
      }
      if (!await _isPlaylist(streamingUrl, origin, options.headers)) {
        return ExtractorResult.empty;
      }
      final List<ExtractorTrack> subtitles = [];
      final Object? rawSubtitles = stream?['subtitles'];
      if (rawSubtitles is List) {
        for (final Object? item in rawSubtitles) {
          final Map<String, dynamic>? subtitle = _asMap(item);
          if (subtitle == null) {
            continue;
          }
          final Object? filePath = subtitle['file_path'];
          if (filePath is! String || filePath.trim().isEmpty) {
            continue;
          }
          final Object? type = subtitle['type'];
          if (type != null && type != 0) {
            continue;
          }
          final Object? language = subtitle['language'];
          final String labelText =
              language is String && language.trim().isNotEmpty
              ? language
              : 'Subtitle';
          subtitles.add(ExtractorTrack(url: filePath, label: labelText));
        }
      }
      return await extractHls(
        network,
        streamingUrl,
        referer: '$origin/',
        baseHeaders: options.headers,
        hoster: 'Vidara',
        subtitles: subtitles,
        labelFor: (String quality) => label(options.prefix, 'Vidara', quality),
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }

  Future<bool> _isPlaylist(
    String playlistUrl,
    String origin,
    Map<String, String> baseHeaders,
  ) async {
    final ExtractorResponse response = await network.get(
      playlistUrl,
      headers: {...baseHeaders, 'Referer': '$origin/', 'Origin': origin},
    );
    return response.status >= 200 &&
        response.status < 300 &&
        response.body.trimLeft().startsWith('#EXTM3U');
  }

  Future<String?> _mirrorOrigin(String url, Map<String, String> headers) async {
    try {
      final ExtractorResponse response = await network.get(
        url,
        headers: headers,
      );
      final RegExpMatch? match = _mirrorOriginPattern.firstMatch(response.body);
      final String? origin = match?.group(1);
      if (origin == null) {
        return null;
      }
      return origin.replaceFirst(RegExp(r'/+$'), '');
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _asMap(Object? value) {
    if (value is! Map) {
      return null;
    }
    return {
      for (final MapEntry<Object?, Object?> entry in value.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  }
}
