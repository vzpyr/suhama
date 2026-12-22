import 'package:html/dom.dart';

import '../extractor_support.dart';

class MixDropExtractor implements StreamExtractor {
  const MixDropExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String referer = options.referer.isNotEmpty
          ? options.referer
          : 'https://mixdrop.co/';
      final Map<String, String> headers = {
        'Referer': referer,
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/129.0.0.0 Safari/537.36',
      };
      final ExtractorResponse response = await network.get(
        url,
        headers: headers,
      );
      final Document document = parseHtml(response.body);
      String script = '';
      for (final Element element in document.querySelectorAll('script')) {
        final String text = element.text;
        if (text.contains('eval') && text.contains('MDCore')) {
          script = text;
          break;
        }
      }
      if (script.isEmpty) {
        return ExtractorResult.empty;
      }
      final String packed = _firstPackedCall(script);
      String unpacked = unpackJs(packed).replaceAll(r"\'", '"');
      if (unpacked.isEmpty) {
        return ExtractorResult.empty;
      }
      String videoUrl = substringAfter(unpacked, 'Core.wurl="');
      videoUrl = substringBefore(videoUrl, '"');
      if (videoUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      if (videoUrl.startsWith('//')) {
        videoUrl = 'https:$videoUrl';
      }
      final Uri? uri = Uri.tryParse(videoUrl);
      if (uri == null ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          uri.host.isEmpty) {
        return ExtractorResult.empty;
      }
      final List<ExtractorTrack> subtitles = [];
      final String remoteSub = substringBefore(
        substringAfter(unpacked, 'Core.remotesub="'),
        '"',
      );
      if (remoteSub.isNotEmpty) {
        String decoded = remoteSub;
        try {
          decoded = Uri.decodeComponent(remoteSub.replaceAll('+', ' '));
        } catch (_) {}
        if (decoded.isNotEmpty) {
          subtitles.add(ExtractorTrack(url: decoded, label: 'sub'));
        }
      }
      final String lang = options.string('lang', options.quality);
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: videoUrl,
            label: label(options.prefix, 'MixDrop', lang),
            hoster: 'MixDrop',
            quality: lang.isEmpty ? null : lang,
            headers: headers,
          ),
        ],
        subtitles: subtitles,
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}

String _firstPackedCall(String script) {
  const String startMarker = 'eval(function(p,a,c,k,e,';
  const String endMarker = ".split('|'),0,{}))";
  final int start = script.indexOf(startMarker);
  if (start < 0) {
    return script;
  }
  final int end = script.indexOf(endMarker, start);
  if (end < 0) {
    return script;
  }
  return script.substring(start, end + endMarker.length);
}
