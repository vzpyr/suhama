import 'package:html/dom.dart';

import '../extractor_support.dart';

class FourSharedExtractor implements StreamExtractor {
  const FourSharedExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(
        url,
        headers: options.headers,
      );
      final Document document = parseHtml(response.body);
      final String error =
          document.querySelector('div.error4shared')?.text ?? '';
      if (error.contains('This file is not available any more')) {
        return ExtractorResult.empty;
      }
      final String raw =
          document.querySelector('source')?.attributes['src'] ?? '';
      if (raw.isEmpty) {
        return ExtractorResult.empty;
      }
      final String videoUrl = absoluteUrl(raw, response.url) ?? raw;
      final String quality = options.quality.isEmpty
          ? 'mirror'
          : options.quality;
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: videoUrl,
            label: label(options.prefix, '4Shared', quality),
            hoster: '4Shared',
            quality: quality,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
