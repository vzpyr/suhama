import 'package:html/dom.dart';

import '../extractor_support.dart';

class MaxStreamExtractor implements StreamExtractor {
  const MaxStreamExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(
        url,
        headers: options.headers,
      );
      final String location = response.url.isNotEmpty ? response.url : url;
      if (location.contains('/dd/')) {
        return await _extractCast(
          location.replaceFirst('/dd/', '/cast3/'),
          options,
        );
      }
      final Document document = parseHtml(response.body);
      final List<Element> scripts = document.querySelectorAll('script');
      final List<String> playlists = [];
      for (final Element script in scripts) {
        final String text = script.text;
        final bool toonitaliaStyle =
            text.contains('eval') && text.contains('m3u8');
        final bool javguruStyle = text.contains('function(p,a,c,k,e,d)');
        if (!toonitaliaStyle && !javguruStyle) {
          continue;
        }
        final String unpacked = unpackJs(text);
        String link = _between(unpacked, 'src:"', '"');
        if (link.isEmpty) {
          link = _between(unpacked, 'file:"', '"');
        }
        if (link.isNotEmpty) {
          playlists.add(link);
        }
      }
      if (playlists.isEmpty) {
        return ExtractorResult.empty;
      }
      final List<ExtractorSource> sources = [];
      final List<ExtractorTrack> subtitles = [];
      final Set<String> seen = {};
      for (final String link in playlists) {
        if (!seen.add(link)) {
          continue;
        }
        final ExtractorResult result = await extractHls(
          network,
          link,
          referer: location,
          baseHeaders: options.headers,
          hoster: 'MaxStream',
          labelFor: (String quality) =>
              label(options.prefix, 'MaxStream', quality),
        );
        sources.addAll(result.sources);
        subtitles.addAll(result.subtitles);
      }
      return ExtractorResult(sources: sources, subtitles: subtitles);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }

  Future<ExtractorResult> _extractCast(
    String url,
    ExtractorOptions options,
  ) async {
    final ExtractorResponse response = await network.get(
      url,
      headers: options.headers,
    );
    final Document document = parseHtml(response.body);
    String script = '';
    for (final Element element in document.querySelectorAll('script')) {
      if (element.text.contains('document.write')) {
        script = element.text;
        break;
      }
    }
    if (script.isEmpty) {
      return ExtractorResult.empty;
    }
    final RegExpMatch? match = RegExp(r'\[(.*)\]').firstMatch(script);
    if (match == null) {
      return ExtractorResult.empty;
    }
    final List<int> numbers = [];
    for (final String part in match.group(1)!.split(', ')) {
      final int? value = int.tryParse(part.trim());
      if (value != null) {
        numbers.add(value);
      }
    }
    if (numbers.isEmpty) {
      return ExtractorResult.empty;
    }
    final int offset = numbers.first - 32;
    final String decoded = numbers
        .map((int number) => String.fromCharCode(number - offset))
        .join()
        .trim();
    final String newUrl = _between(decoded, "get('", "'");
    if (newUrl.isEmpty) {
      return ExtractorResult.empty;
    }
    final Map<String, String> newHeaders = {...options.headers, 'Referer': url};
    final ExtractorResponse castResponse = await network.get(
      newUrl,
      headers: newHeaders,
    );
    final String videoUrl = _between(castResponse.body, ".cast('", "'");
    if (videoUrl.isEmpty) {
      return ExtractorResult.empty;
    }
    return ExtractorResult(
      sources: [
        ExtractorSource(
          url: videoUrl,
          label: label(options.prefix, 'MaxStream CAST Scarica'),
          hoster: 'MaxStream',
          headers: newHeaders,
        ),
      ],
    );
  }
}

String _between(String value, String start, String end) {
  final int startIndex = value.indexOf(start);
  if (startIndex < 0) {
    return '';
  }
  final int endIndex = value.indexOf(end, startIndex + start.length);
  if (endIndex < 0) {
    return '';
  }
  return value.substring(startIndex + start.length, endIndex);
}
