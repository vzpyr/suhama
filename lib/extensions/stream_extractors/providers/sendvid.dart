import '../extractor_support.dart';

class SendvidExtractor implements StreamExtractor {
  const SendvidExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Map<String, String> headers = options.headers;
      final ExtractorResponse response = await network.get(
        url,
        headers: headers,
      );
      final String masterUrl =
          parseHtml(response.body)
              .querySelector('source#video_source')
              ?.attributes['src'] ??
          '';
      if (masterUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      if (masterUrl.contains('.m3u8')) {
        return await extractHls(
          network,
          masterUrl,
          referer: url,
          baseHeaders: headers,
          hoster: 'Sendvid',
          labelFor: (String quality) =>
              label(options.prefix, 'Sendvid', quality),
        );
      }
      final String httpUrl = 'https://${Uri.tryParse(url)?.host ?? ''}';
      final Map<String, String> newHeaders = {
        ...headers,
        'Origin': httpUrl,
        'Referer': '$httpUrl/',
      };
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: masterUrl,
            label: label(options.prefix, 'Sendvid', 'default'),
            hoster: 'Sendvid',
            headers: newHeaders,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
