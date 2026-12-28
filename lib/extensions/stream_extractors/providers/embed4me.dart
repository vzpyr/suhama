import 'dart:convert';

import '../extractor_support.dart';

part 'embed4me_support.dart';

class Embed4MeExtractor implements StreamExtractor {
  const Embed4MeExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String id = _extractId(url);
      if (id.isEmpty) {
        return ExtractorResult.empty;
      }
      final String embedOrigin = _extractOrigin(url);
      final String referer = options.referer.trim().isNotEmpty
          ? options.referer.trim()
          : '$embedOrigin/';
      final String refererHost = _extractRefererHost(referer, embedOrigin);
      final String apiUrl = _buildApiUrl(embedOrigin, id, refererHost);
      final Map<String, String> hlsHeaders = withHeader(
        withHeader(options.headers, 'Referer', referer),
        'Origin',
        embedOrigin,
      );
      final Map<String, String> apiHeaders = withHeader(
        hlsHeaders,
        'Accept',
        '*/*',
      );
      final ExtractorResponse response = await network.get(
        apiUrl,
        headers: apiHeaders,
      );
      final String raw = response.body.trim();
      if (raw.isEmpty) {
        return ExtractorResult.empty;
      }
      final String? jsonStr = _decryptIfNeeded(raw);
      if (jsonStr == null || jsonStr.trim().isEmpty) {
        return ExtractorResult.empty;
      }
      final List<String> candidates = _buildCandidates(jsonStr, embedOrigin);
      if (candidates.isEmpty) {
        return ExtractorResult.empty;
      }
      final String prefix = options.prefix.trim();
      final List<ExtractorSource> sources = [];
      final List<ExtractorTrack> subtitles = [];
      for (final String candidate in candidates) {
        try {
          final ExtractorResult result = await extractHls(
            network,
            candidate,
            referer: '',
            baseHeaders: hlsHeaders,
            hoster: 'Embed4Me',
            labelFor: (String quality) => label(prefix, 'Embed4Me', quality),
          );
          sources.addAll(result.sources);
          subtitles.addAll(result.subtitles);
        } catch (_) {}
      }
      return ExtractorResult(sources: sources, subtitles: subtitles);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
