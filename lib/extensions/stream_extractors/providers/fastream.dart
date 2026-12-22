import 'package:html/dom.dart';

import '../extractor_support.dart';

class FastreamExtractor implements StreamExtractor {
  const FastreamExtractor(this.network);

  final ExtractorNetwork network;

  static const String _baseUrl = 'https://fastream.to';

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Map<String, String> videoHeaders = withHeader(
        withHeader(options.headers, 'Referer', '$_baseUrl/'),
        'Origin',
        _baseUrl,
      );
      final ExtractorResponse firstResponse = await network.get(
        url,
        headers: videoHeaders,
      );
      final Document firstDocument = parseHtml(firstResponse.body);
      if (options.boolean('needsSleep', true)) {
        await Future<void>.delayed(const Duration(milliseconds: 5100));
      }
      final List<Element> inputs = firstDocument.querySelectorAll(
        'input[name]',
      );
      Document document = firstDocument;
      if (inputs.isNotEmpty) {
        final Map<String, String> form = {
          for (final Element input in inputs)
            input.attributes['name']!: input.attributes['value'] ?? '',
        };
        final ExtractorResponse postResponse = await network.post(
          url,
          headers: videoHeaders,
          form: form,
        );
        document = parseHtml(postResponse.body);
      }
      final String script = findScript(document, const ['jwplayer', 'vplayer']);
      if (script.isEmpty) {
        return ExtractorResult.empty;
      }
      final String data = script.contains('eval(function(')
          ? unpackJs(script)
          : script;
      if (data.isEmpty) {
        return ExtractorResult.empty;
      }
      final String videoUrl = substringBefore(
        substringAfter(data, 'file:"'),
        '"',
      ).trim();
      if (videoUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      if (videoUrl.contains('.m3u8')) {
        return await extractHls(
          network,
          videoUrl,
          referer: options.referer.isNotEmpty ? options.referer : '$_baseUrl/',
          baseHeaders: videoHeaders,
          hoster: 'Fastream',
          labelFor: (String quality) =>
              label(options.prefix, 'Fastream', quality),
        );
      }
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: videoUrl,
            label: label(options.prefix, 'Fastream'),
            headers: videoHeaders,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
