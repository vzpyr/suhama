import '../extractor_support.dart';

class SibnetExtractor implements StreamExtractor {
  const SibnetExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(url);
      final String script = findScript(parseHtml(response.body), [
        'player.src',
      ]);
      if (script.isEmpty) {
        return ExtractorResult.empty;
      }
      final String slug = substringBefore(
        substringAfter(
          substringAfter(substringAfter(script, 'player.src'), 'src:'),
          '"',
        ),
        '"',
      );
      final String videoUrl = slug.contains('http')
          ? slug
          : 'https://${Uri.tryParse(url)?.host ?? ''}$slug';
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: videoUrl,
            label: label(options.prefix, 'Sibnet'),
            hoster: 'Sibnet',
            headers: {'Referer': url},
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
