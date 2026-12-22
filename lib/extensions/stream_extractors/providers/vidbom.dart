import 'package:html/dom.dart';

import '../extractor_support.dart';

class VidBomExtractor implements StreamExtractor {
  const VidBomExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(
        url,
        headers: options.headers,
      );
      final Document document = parseHtml(response.body);
      final String script = findScript(document, const ['sources']);
      if (script.isEmpty) {
        return ExtractorResult.empty;
      }
      final String after = substringAfter(script, 'sources: [', script);
      final String data = substringBefore(after, '],', after);
      final List<ExtractorSource> sources = [];
      for (final String part in data.split('file:"').skip(1)) {
        final String source = substringBefore(part, '"');
        if (source.isEmpty) {
          continue;
        }
        final String parsed =
            'Vidbom: ${substringBefore(substringAfter(part, 'label:"'), '"')}';
        final String quality = parsed.length > 15 ? 'Vidshare: 480p' : parsed;
        sources.add(
          ExtractorSource(
            url: source,
            label: label(options.prefix, quality),
            hoster: 'VidBom',
            headers: options.headers,
          ),
        );
      }
      return ExtractorResult(sources: sources);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
