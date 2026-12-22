import 'package:html/dom.dart';

import '../extractor_support.dart';

class GoodStreamExtractor implements StreamExtractor {
  const GoodStreamExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(
        url,
        headers: options.headers,
      );
      final Document document = parseHtml(response.body);
      final String nameValue = options.string('name').trim();
      final String name = nameValue.isNotEmpty ? nameValue : 'GoodStream';
      final RegExp urlRegex = RegExp(r'file: "(https://[a-z0-9./_?=&-]+)",');
      final RegExp scriptFilter = RegExp('file|player');
      final List<ExtractorSource> sources = [];
      final Set<String> seen = {};
      for (final Element script in document.querySelectorAll('script')) {
        final String text = script.text;
        if (!scriptFilter.hasMatch(text)) {
          continue;
        }
        final RegExpMatch? match = urlRegex.firstMatch(text);
        if (match == null) {
          continue;
        }
        final String link = match.group(1)!;
        if (!seen.add(link)) {
          continue;
        }
        sources.add(
          ExtractorSource(
            url: link,
            label: label(options.prefix, name),
            hoster: 'GoodStream',
            headers: options.headers,
          ),
        );
      }
      return ExtractorResult(sources: sources);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
