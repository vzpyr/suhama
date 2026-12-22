import 'package:html/dom.dart';

import '../extractor_support.dart';

class UqloadExtractor implements StreamExtractor {
  const UqloadExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      const String baseUrl = 'https://uqload.is/';
      final String fixedUrl =
          url.toLowerCase().startsWith(baseUrl.toLowerCase())
          ? url
          : url.replaceAll(RegExp(r'https?://(?:www\.)?[^/]+/'), baseUrl);
      final ExtractorResponse response = await network.get(fixedUrl);
      if (response.status < 200 || response.status >= 300) {
        return ExtractorResult.empty;
      }
      final Document document = parseHtml(response.body);
      final String prefix = options.prefix.trim();
      final String quality = prefix.isNotEmpty ? '$prefix Uqload' : 'Uqload';
      final Map<String, String> videoHeaders = {'Referer': fixedUrl};
      String sourceScript = '';
      for (final Element element in document.querySelectorAll('script')) {
        if (element.text.contains('sources:')) {
          sourceScript = element.text;
          break;
        }
      }
      if (sourceScript.isNotEmpty && sourceScript.contains('sources: ["')) {
        final String after = substringAfter(sourceScript, 'sources: ["');
        final String videoUrl = substringBefore(after, '"');
        if (videoUrl.isNotEmpty && videoUrl.startsWith('http')) {
          final List<ExtractorSource> sources = await _videosFromSource(
            network,
            videoUrl,
            quality,
            fixedUrl,
            videoHeaders,
          );
          return ExtractorResult(sources: _distinctSources(sources));
        }
      }
      String packedScript = '';
      for (final Element element in document.querySelectorAll('script')) {
        if (element.text.contains('eval(function(p,a,c,k,e,d)')) {
          packedScript = unpackJs(element.text);
          break;
        }
      }
      if (packedScript.isEmpty) {
        return ExtractorResult.empty;
      }
      final List<String> links = [];
      final Set<String> seen = {};
      for (final RegExpMatch match in RegExp(
        r'"((?:https?:/)?/[^"]*(?:\.m3u8|\.mp4)[^"]*)"',
      ).allMatches(packedScript)) {
        final String raw = match.group(1)!;
        final String link = raw.startsWith('http')
            ? raw
            : raw.startsWith('//')
            ? 'https:$raw'
            : '${baseUrl.substring(0, baseUrl.length - 1)}$raw';
        final Uri? uri = Uri.tryParse(link);
        if (uri == null ||
            (uri.scheme != 'http' && uri.scheme != 'https') ||
            uri.host.isEmpty) {
          continue;
        }
        if (seen.add(link)) {
          links.add(link);
        }
      }
      final List<ExtractorSource> sources = [];
      for (final String link in links) {
        sources.addAll(
          await _videosFromSource(
            network,
            link,
            quality,
            fixedUrl,
            videoHeaders,
          ),
        );
      }
      return ExtractorResult(sources: _distinctSources(sources));
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}

Future<List<ExtractorSource>> _videosFromSource(
  ExtractorNetwork network,
  String videoUrl,
  String quality,
  String referer,
  Map<String, String> videoHeaders,
) async {
  if (!videoUrl.contains('.m3u8')) {
    return [
      ExtractorSource(
        url: videoUrl,
        label: quality,
        hoster: 'Uqload',
        headers: videoHeaders,
      ),
    ];
  }
  final ExtractorResult result = await extractHls(
    network,
    videoUrl,
    referer: referer,
    baseHeaders: const {},
    hoster: 'Uqload',
    labelFor: (String variant) =>
        variant == 'Video' ? quality : '$quality - $variant',
  );
  if (result.sources.isEmpty) {
    return [
      ExtractorSource(
        url: videoUrl,
        label: quality,
        hoster: 'Uqload',
        headers: videoHeaders,
      ),
    ];
  }
  return result.sources;
}

List<ExtractorSource> _distinctSources(List<ExtractorSource> sources) {
  final Set<String> seen = {};
  return [
    for (final ExtractorSource source in sources)
      if (seen.add(source.url)) source,
  ];
}
