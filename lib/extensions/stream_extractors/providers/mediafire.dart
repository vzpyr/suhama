import 'package:html/dom.dart';

import '../extractor_support.dart';

class MediaFireExtractor implements StreamExtractor {
  const MediaFireExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(url);
      final Document document = parseHtml(response.body);
      final Element? button = document.querySelector('a#downloadButton');
      final String href = button?.attributes['href']?.trim() ?? '';
      if (href.isEmpty) {
        return ExtractorResult.empty;
      }
      final String base = response.url.isNotEmpty ? response.url : url;
      final String downloadUrl = absoluteUrl(href, base) ?? href;
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: downloadUrl,
            label: label(options.prefix, 'MediaFire'),
            hoster: 'MediaFire',
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
