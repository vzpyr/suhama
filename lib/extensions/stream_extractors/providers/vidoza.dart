import 'package:html/dom.dart';

import '../extractor_support.dart';

class VidozaExtractor implements StreamExtractor {
  const VidozaExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(url);
      final Document document = parseHtml(response.body);
      String script = '';
      for (final Element element in document.querySelectorAll('script')) {
        if (element.text.contains('window.pData = {')) {
          script = element.text;
          break;
        }
      }
      const String marker = 'sourcesCode: [{ src: "';
      final int index = script.indexOf(marker);
      if (index < 0) {
        return ExtractorResult.empty;
      }
      final String rest = script.substring(index + marker.length);
      String videoUrl = substringBefore(rest, '", type:');
      if (videoUrl.isEmpty) {
        videoUrl = substringBefore(rest, '"');
      }
      if (videoUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      final String quality = options.quality.trim();
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: videoUrl,
            label: label(
              options.prefix,
              quality.isNotEmpty ? quality : 'Vidoza',
            ),
            hoster: 'Vidoza',
            quality: quality.isNotEmpty ? quality : null,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
