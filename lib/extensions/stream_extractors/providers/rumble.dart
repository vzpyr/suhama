import '../extractor_support.dart';

class RumbleExtractor implements StreamExtractor {
  const RumbleExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final RegExpMatch? match = RegExp(r'rumble\.com/embed/v([a-zA-Z0-9]+)')
          .firstMatch(url);
      final String id = match?.group(1) ?? '';
      if (id.isEmpty) {
        return ExtractorResult.empty;
      }
      final String sourceUrl = 'https://rumble.com/hls-vod/$id/playlist.m3u8';
      return await extractHls(
        network,
        sourceUrl,
        referer: options.referer.isNotEmpty ? options.referer : url,
        baseHeaders: options.headers,
        hoster: 'Rumble',
        labelFor: (String quality) => label(options.prefix, 'Rumble', quality),
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
