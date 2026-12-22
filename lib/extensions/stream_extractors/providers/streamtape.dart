import 'package:html/dom.dart';

import '../extractor_support.dart';

class StreamTapeExtractor implements StreamExtractor {
  const StreamTapeExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      const String baseUrl = 'https://streamtape.com/e/';
      final String newUrl = url.startsWith(baseUrl)
          ? url
          : () {
              final List<String> parts = url.split('/');
              if (parts.length <= 4 || parts[4].isEmpty) {
                return '';
              }
              return '$baseUrl${parts[4]}';
            }();
      if (newUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      final ExtractorResponse response = await network.get(newUrl);
      final Document document = parseHtml(response.body);
      const String targetLine = "document.getElementById('robotlink')";
      String script = '';
      for (final Element element in document.querySelectorAll('script')) {
        if (element.text.contains(targetLine)) {
          script = element.text;
          break;
        }
      }
      if (script.isEmpty) {
        return ExtractorResult.empty;
      }
      final String after = substringAfter(
        script,
        "$targetLine.innerHTML = '",
        script,
      );
      final String before = substringBefore(after, "'");
      final String second = substringAfter(after, "+ ('xcd", after);
      final String videoUrl = 'https:$before${substringBefore(second, "'")}';
      final String quality = options.quality.trim();
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: videoUrl,
            label: label(options.prefix, 'StreamTape', quality),
            hoster: 'StreamTape',
            quality: quality.isNotEmpty ? quality : null,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
