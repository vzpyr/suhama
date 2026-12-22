import 'package:html/dom.dart';

import '../extractor_support.dart';

class UpstreamExtractor implements StreamExtractor {
  const UpstreamExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(
        url,
        headers: options.headers,
      );
      final Document document = parseHtml(response.body);
      final String script = findScript(document, const ['eval']);
      if (script.isEmpty) {
        return ExtractorResult.empty;
      }
      final String unpacked = unpackJs(script);
      final String masterUrl = substringBefore(
        substringAfter(unpacked, '{file:"'),
        '"',
      );
      if (masterUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      return await extractHls(
        network,
        masterUrl,
        referer: options.referer,
        baseHeaders: options.headers,
        hoster: 'Upstream',
        labelFor: (String quality) =>
            label(options.prefix, 'Upstream', quality),
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
