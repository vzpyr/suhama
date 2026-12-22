import '../extractor_support.dart';

class StreamZExtractor implements StreamExtractor {
  const StreamZExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(url);
      final String link = response.url.isNotEmpty ? response.url : url;
      String dllPart = '';
      if (url.contains('streamcrypt.net')) {
        final String href = substringBefore(
          substringAfter(response.body, 'o.href = "'),
          '"',
        );
        dllPart = substringAfter(href, 'download');
      } else if (link.contains('/x')) {
        dllPart = substringAfter(link, '/x');
      } else if (link.contains('/y')) {
        dllPart = substringAfter(link, '/y');
      }
      if (dllPart.isEmpty) {
        return ExtractorResult.empty;
      }
      final Map<String, String> headers = {
        'referer': 'https://streamz.ws/',
        'accept': 'video/webm,video/ogg,video/*;q=0.9,application/ogg;q=0.7,audio/*;q=0.6,*/*;q=0.5',
        'range': 'bytes=0-',
      };
      final String getLinkUrl = 'https://get.streamz.tw/getlink-$dllPart.dll';
      final ExtractorResponse mediaResponse = await network.get(
        getLinkUrl,
        headers: headers,
      );
      final String videoUrl = mediaResponse.url.isNotEmpty
          ? mediaResponse.url
          : getLinkUrl;
      final String quality = options.quality.trim();
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: videoUrl,
            label: label(
              options.prefix,
              quality.isNotEmpty ? quality : 'StreamZ',
            ),
            hoster: 'StreamZ',
            quality: quality.isNotEmpty ? quality : null,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
