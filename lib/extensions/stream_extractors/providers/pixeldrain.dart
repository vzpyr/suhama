import '../extractor_support.dart';

class PixelDrainExtractor implements StreamExtractor {
  const PixelDrainExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String? id = RegExp(r'/u/(.*)').firstMatch(url)?.group(1);
      final String target = id == null || id.isEmpty
          ? url
          : 'https://pixeldrain.com/api/file/$id?download';
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: target,
            label: label(options.prefix, 'PixelDrain'),
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
