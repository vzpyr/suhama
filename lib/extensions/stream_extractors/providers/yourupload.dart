import 'package:html/dom.dart';

import '../extractor_support.dart';

class YourUploadExtractor implements StreamExtractor {
  const YourUploadExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Map<String, String> headers = {
        ...options.headers,
        'referer': 'https://www.yourupload.com/',
      };
      final ExtractorResponse response = await network.get(
        url,
        headers: headers,
      );
      final Document document = parseHtml(response.body);
      String baseData = '';
      for (final Element element in document.querySelectorAll('script')) {
        if (element.text.contains('jwplayerOptions')) {
          baseData = element.text;
          break;
        }
      }
      if (baseData.isEmpty || !baseData.contains("file: '")) {
        return ExtractorResult.empty;
      }
      final String afterFile = substringAfter(baseData, "file: '");
      final String basicUrl = substringBefore(afterFile, "',");
      if (basicUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      final String? absolute = absoluteUrl(
        basicUrl,
        response.url.isNotEmpty ? response.url : url,
      );
      if (absolute == null) {
        return ExtractorResult.empty;
      }
      final String nameValue = options.string('name').trim();
      final String name = nameValue.isNotEmpty ? nameValue : 'YourUpload';
      final String quality = options.quality.trim();
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: absolute,
            label: label(options.prefix, name, quality),
            hoster: 'YourUpload',
            quality: quality.isEmpty ? null : quality,
            headers: headers,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
