import 'package:html/dom.dart';

import '../extractor_support.dart';

class BurstCloudExtractor implements StreamExtractor {
  const BurstCloudExtractor(this.network);

  final ExtractorNetwork network;

  static const String _baseUrl = 'https://www.burstcloud.co';

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Map<String, String> headers = withHeader(
        options.headers,
        'Referer',
        _baseUrl,
      );
      final ExtractorResponse page = await network.get(url, headers: headers);
      final Document document = parseHtml(page.body);
      final String videoId =
          document.querySelector('div#player')?.attributes['data-file-id'] ??
          '';
      if (videoId.isEmpty) {
        return ExtractorResult.empty;
      }
      final Map<String, String> jsonHeaders = withHeader(
        options.headers,
        'Referer',
        page.url,
      );
      final ExtractorResponse play = await network.post(
        '$_baseUrl/file/play-request/',
        headers: jsonHeaders,
        form: {'fileId': videoId},
      );
      final Object? parsed = tryJsonDecode(play.body);
      final Object? purchase = parsed is Map ? parsed['purchase'] : null;
      final String videoUrl = purchase is Map
          ? (purchase['cdnUrl']?.toString() ?? '')
          : '';
      if (videoUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      final String name = options.string('name', 'BurstCloud');
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: videoUrl,
            label: label(options.prefix, name),
            hoster: 'BurstCloud',
            headers: headers,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
