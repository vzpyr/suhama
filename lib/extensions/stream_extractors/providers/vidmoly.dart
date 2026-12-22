import '../extractor_support.dart';

class VidMolyExtractor implements StreamExtractor {
  const VidMolyExtractor(this.network);

  static const String _baseUrl = 'https://vidmoly.biz';
  static final RegExp _hostPattern = RegExp(r'^https?://(?:www\.)?[^/]+/');
  static final RegExp _sourcesPattern = RegExp(r'sources\s*:\s*(.+?]),');
  static final RegExp _urlsPattern = RegExp(r'''file\s*:\s*["'](.+?)["']''');

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String prefix = options.prefix;
      final Map<String, String> headers = {
        ...options.headers,
        'Origin': _baseUrl,
        'Referer': '$_baseUrl/',
      };
      final String fixedUrl = url.toLowerCase().startsWith(_baseUrl)
          ? url
          : url.replaceFirst(_hostPattern, '$_baseUrl/');
      final ExtractorResponse response = await network.get(
        fixedUrl,
        headers: headers,
      );
      final String script = findScript(parseHtml(response.body), ['sources']);
      if (script.isEmpty) {
        return ExtractorResult.empty;
      }
      final RegExpMatch? sourcesMatch = _sourcesPattern.firstMatch(script);
      if (sourcesMatch == null) {
        return ExtractorResult.empty;
      }
      final String sources = sourcesMatch.group(1)!;
      final List<String> urls = [];
      for (final RegExpMatch match in _urlsPattern.allMatches(sources)) {
        final String videoUrl = match.group(1)!;
        if (videoUrl.trim().isNotEmpty) {
          urls.add(videoUrl);
        }
      }
      final List<ExtractorSource> sourcesOut = [];
      final List<ExtractorTrack> subtitles = [];
      final Set<String> seenSubtitles = {};
      for (final String videoUrl in urls) {
        try {
          final ExtractorResult result = await extractHls(
            network,
            videoUrl,
            referer: '$_baseUrl/',
            baseHeaders: headers,
            hoster: 'VidMoly',
            labelFor: (String quality) => label(prefix, 'VidMoly', quality),
          );
          sourcesOut.addAll(result.sources);
          for (final ExtractorTrack track in result.subtitles) {
            if (seenSubtitles.add('${track.url}|${track.label}')) {
              subtitles.add(track);
            }
          }
        } catch (_) {
          continue;
        }
      }
      return ExtractorResult(sources: sourcesOut, subtitles: subtitles);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
