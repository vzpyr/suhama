import 'package:html/dom.dart';

import '../extractor_support.dart';

class SolidFilesExtractor implements StreamExtractor {
  const SolidFilesExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(url);
      final Document document = parseHtml(response.body);
      final List<ExtractorSource> sources = [];
      final Set<String> seen = {};
      for (final Element script in document.querySelectorAll('script')) {
        final String text = script.text;
        if (!text.contains('"downloadUrl":')) {
          continue;
        }
        final String data = substringAfter(text, '"downloadUrl":').trim();
        final String raw = substringBefore(
          data,
          ',',
          data,
        ).replaceAll('"', '').trim();
        if (raw.isEmpty || !seen.add(raw)) {
          continue;
        }
        final String base = response.url.isNotEmpty ? response.url : url;
        final String videoUrl = absoluteUrl(raw, base) ?? raw;
        sources.add(
          ExtractorSource(
            url: videoUrl,
            label: label(options.prefix, 'SolidFiles'),
            hoster: 'SolidFiles',
          ),
        );
      }
      return ExtractorResult(sources: sources);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
