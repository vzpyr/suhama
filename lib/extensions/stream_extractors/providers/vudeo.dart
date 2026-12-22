import 'package:html/dom.dart';

import '../extractor_support.dart';

class VudeoExtractor implements StreamExtractor {
  const VudeoExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(
        url,
        headers: options.headers,
      );
      final Document document = parseHtml(response.body);
      final String script = findScript(document, const ['sources: [']);
      if (script.isEmpty) {
        return ExtractorResult.empty;
      }
      final String list = substringBefore(
        substringAfter(script, 'sources: ['),
        ']',
      );
      final Uri? uri = Uri.tryParse(url);
      final String referer = options.referer.isNotEmpty
          ? options.referer
          : uri != null && uri.host.isNotEmpty
          ? 'https://${uri.host}/'
          : '';
      final Map<String, String> headers = referer.isEmpty
          ? options.headers
          : withHeader(options.headers, 'Referer', referer);
      final List<ExtractorSource> sources = [];
      for (final String item in list.replaceAll('"', '').split(',')) {
        final String source = item.trim();
        if (!source.startsWith('https')) {
          continue;
        }
        sources.add(
          ExtractorSource(
            url: source,
            label: label(options.prefix, 'Vudeo'),
            hoster: 'Vudeo',
            headers: headers,
          ),
        );
      }
      return ExtractorResult(sources: sources);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
