import '../extractor_support.dart';

class VidoExtractor implements StreamExtractor {
  const VidoExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(url);
      final RegExpMatch? match = RegExp(r'master\|(.*?)\|')
          .firstMatch(response.body);
      final String? id = match?.group(1);
      if (id == null || id.isEmpty) {
        return ExtractorResult.empty;
      }
      const String base = 'https://pink.vido.lol';
      final String masterUrl = '$base/hls/$id/master.m3u8';
      return await extractHls(
        network,
        masterUrl,
        referer: '$base/',
        hoster: 'Vido',
        labelFor: (String quality) => label(options.prefix, 'Vido', quality),
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
