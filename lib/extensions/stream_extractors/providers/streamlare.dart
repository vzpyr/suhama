import 'dart:convert';

import '../extractor_support.dart';

class StreamLareExtractor implements StreamExtractor {
  const StreamLareExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String id = substringAfterLast(url.trim(), '/');
      final Map<String, String> apiHeaders = withHeader(
        options.headers,
        'Content-Type',
        'application/json',
      );
      final ExtractorResponse response = await network.post(
        'https://slwatch.co/api/video/stream/get',
        headers: apiHeaders,
        body: jsonEncode({'id': id}),
      );
      final String playlist = response.body;
      final RegExpMatch? typeMatch = RegExp(r'"type"\s*:\s*"([^"]*)"')
          .firstMatch(playlist);
      final String type = typeMatch?.group(1) ?? '';
      if (type == 'hls') {
        final RegExpMatch? fileMatch = RegExp(
          r'"file"\s*:\s*"((?:\\.|[^"\\])*)"',
        ).firstMatch(playlist);
        final String masterUrl = _decodeJsonString(fileMatch?.group(1) ?? '');
        if (masterUrl.isEmpty) {
          return ExtractorResult.empty;
        }
        return await extractHls(
          network,
          masterUrl,
          referer: options.referer,
          baseHeaders: options.headers,
          hoster: 'StreamLare',
          labelFor: (String quality) => _label(options, quality),
        );
      }
      final RegExp pairPattern = RegExp(
        r'"label"\s*:\s*"((?:\\.|[^"\\])*)"[\s\S]*?"file"\s*:\s*"((?:\\.|[^"\\])*)"',
      );
      final List<ExtractorSource> sources = [];
      for (final RegExpMatch match in pairPattern.allMatches(playlist)) {
        final String quality = _decodeJsonString(match.group(1)!);
        final String apiUrl = _decodeJsonString(match.group(2)!);
        if (apiUrl.isEmpty) {
          continue;
        }
        final ExtractorResponse videoResponse = await network.post(
          apiUrl,
          headers: options.headers,
        );
        final String videoUrl = videoResponse.url.isNotEmpty
            ? videoResponse.url
            : apiUrl;
        sources.add(
          ExtractorSource(
            url: videoUrl,
            label: _label(options, quality),
            hoster: 'StreamLare',
          ),
        );
      }
      return ExtractorResult(sources: sources);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}

String _decodeJsonString(String raw) {
  try {
    final Object? decoded = jsonDecode('"$raw"');
    return decoded is String ? decoded : raw;
  } catch (_) {
    return raw.replaceAll(r'\/', '/').replaceAll('\\', '');
  }
}

String _label(ExtractorOptions options, String quality) {
  final String base = label(options.prefix, 'StreamLare', quality);
  final String suffix = options.string('suffix').trim();
  return suffix.isEmpty ? base : '$base $suffix';
}
