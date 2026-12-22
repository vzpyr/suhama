import 'package:html/dom.dart';

import '../extractor_support.dart';

class Mp4UploadExtractor implements StreamExtractor {
  const Mp4UploadExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      const String baseUrl = 'https://www.mp4upload.com';
      final RegExpMatch? codeMatch = RegExp(
        r'mp4upload\.com/(?:embed-)?([a-z0-9]{8,})',
        caseSensitive: false,
      ).firstMatch(url);
      if (codeMatch == null) {
        return ExtractorResult.empty;
      }
      final String code = codeMatch.group(1)!;
      final Map<String, String> headers = {
        ...options.headers,
        'Referer': '$baseUrl/',
      };
      final ExtractorResponse response = await network.get(
        '$baseUrl/embed-$code.html',
        headers: headers,
      );
      final Document document = parseHtml(response.body);
      String videoUrl = '';
      for (final Element video in document.querySelectorAll('video')) {
        final String src = video.attributes['src'] ?? '';
        if (src.isNotEmpty) {
          videoUrl = src;
          break;
        }
        final source = video.querySelector('source[src]');
        final String sourceSrc = source?.attributes['src'] ?? '';
        if (sourceSrc.isNotEmpty) {
          videoUrl = sourceSrc;
          break;
        }
      }
      if (videoUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      final String? absolute = absoluteUrl(
        videoUrl,
        response.url.isNotEmpty ? response.url : '$baseUrl/',
      );
      if (absolute == null) {
        return ExtractorResult.empty;
      }
      final String suffix = options.string('suffix', options.quality);
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: absolute,
            label: label(options.prefix, 'Mp4Upload', suffix),
            hoster: 'Mp4Upload',
            quality: suffix.isEmpty ? null : suffix,
            headers: headers,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
