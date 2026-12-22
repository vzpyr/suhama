import '../extractor_support.dart';

class DoodstreamExtractor implements StreamExtractor {
  const DoodstreamExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(url);
      final bool redirect = options.redirect;
      final String newUrl = redirect && response.url.isNotEmpty
          ? response.url
          : url;
      final Uri parsed = Uri.parse(newUrl);
      final String doodHost = '${parsed.scheme}://${parsed.host}';
      final String content = response.body;
      if (!content.contains("'/pass_md5/")) {
        return ExtractorResult.empty;
      }
      String extractedQuality = '';
      final RegExpMatch? titleMatch = RegExp(
        r'<title>([\s\S]*?)</title>',
        caseSensitive: false,
      ).firstMatch(content);
      if (titleMatch != null) {
        final RegExpMatch? qualityMatch = RegExp(r'\d{3,4}p')
            .firstMatch(titleMatch.group(1)!);
        if (qualityMatch != null) {
          extractedQuality = qualityMatch.group(0)!;
        }
      }
      final RegExpMatch? pathMatch = RegExp(r"/pass_md5/[^']*")
          .firstMatch(content);
      if (pathMatch == null) {
        return ExtractorResult.empty;
      }
      final String md5 = doodHost + pathMatch.group(0)!;
      final String token = substringAfterLast(md5, '/');
      final String randomString = randomAlphaNum(10);
      final int expiry = DateTime.now().millisecondsSinceEpoch;
      final ExtractorResponse videoResponse = await network.get(
        md5,
        headers: {'referer': newUrl},
      );
      final String videoUrl =
          '${videoResponse.body}$randomString?token=$token&expiry=$expiry';
      final Map<String, String> videoHeaders = withHeader(
        options.headers,
        'Referer',
        '$doodHost/',
      );
      if (headerValue(videoHeaders, 'user-agent').isEmpty) {
        videoHeaders['User-Agent'] = 'Mozilla/5.0';
      }
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: videoUrl,
            label: label(options.prefix, 'Doodstream', extractedQuality),
            hoster: 'Doodstream',
            headers: videoHeaders,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
