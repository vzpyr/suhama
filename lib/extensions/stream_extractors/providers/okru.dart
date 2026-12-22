import 'package:html/dom.dart';

import '../extractor_support.dart';

class OkruExtractor implements StreamExtractor {
  const OkruExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final ExtractorResponse response = await network.get(
        url,
        headers: options.headers,
      );
      final Document document = parseHtml(response.body);
      final String videoString =
          document
              .querySelector('div[data-options]')
              ?.attributes['data-options'] ??
          '';
      if (videoString.isEmpty) {
        return ExtractorResult.empty;
      }
      final String prefix = options.prefix;
      if (videoString.contains('ondemandHls')) {
        final String playlistUrl = _extractLink(videoString, 'ondemandHls');
        if (playlistUrl.isEmpty) {
          return ExtractorResult.empty;
        }
        return await extractHls(
          network,
          playlistUrl,
          referer: _defaultReferer(playlistUrl),
          hoster: 'Okru',
          labelFor: (String quality) => label(prefix, 'Okru', quality),
        );
      }
      if (videoString.contains('ondemandDash')) {
        final String playlistUrl = _extractLink(videoString, 'ondemandDash');
        if (playlistUrl.isEmpty) {
          return ExtractorResult.empty;
        }
        return await extractDash(
          network,
          playlistUrl,
          referer: _defaultReferer(playlistUrl),
          hoster: 'Okru',
          labelFor: (String quality) => label(prefix, 'Okru', quality),
        );
      }
      return _videosFromJson(videoString, prefix, options.fixQualities);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}

ExtractorResult _videosFromJson(
  String videoString,
  String prefix,
  bool fixQualities,
) {
  final RegExpMatch? match = RegExp(r'videos\\*"\s*:\s*\\*\[(.*?)(?:\]|$)')
      .firstMatch(videoString);
  if (match == null) {
    return ExtractorResult.empty;
  }
  final String arrayData = match.group(1)!;
  final RegExp nameRegex = RegExp(r'\{\s*\\*"name\\*"\s*:\s*\\*"');
  final List<String> chunks = arrayData.split(nameRegex).reversed.toList();
  final List<ExtractorSource> sources = [];
  for (final String data in chunks) {
    final String videoUrl = _extractLink(data, 'url');
    String quality = substringBefore(
      data,
      '"',
    ).replaceFirst(RegExp(r'\\+$'), '');
    if (fixQualities) {
      quality = _fixQuality(quality);
    }
    if (!videoUrl.startsWith('https://')) {
      continue;
    }
    sources.add(
      ExtractorSource(
        url: videoUrl,
        label: label(prefix, 'Okru', quality),
        hoster: 'Okru',
        quality: quality,
      ),
    );
  }
  return ExtractorResult(sources: sources);
}

String _extractLink(String source, String attribute) {
  final RegExp pattern = RegExp(
    '${RegExp.escape(attribute)}'
    r'(\\*")\s*:\s*\1(.*?)\1',
  );
  final RegExpMatch? match = pattern.firstMatch(source);
  if (match == null) {
    return '';
  }
  return match.group(2)!.replaceAll(RegExp(r'\\+u0026'), '&');
}

String _fixQuality(String quality) {
  const Map<String, String> qualities = {
    'ultra': '2160p',
    'quad': '1440p',
    'full': '1080p',
    'hd': '720p',
    'sd': '480p',
    'low': '360p',
    'lowest': '240p',
    'mobile': '144p',
  };
  return qualities[quality] ?? quality;
}

String _defaultReferer(String url) {
  final Uri? uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) {
    return '';
  }
  return '${uri.scheme}://${uri.host}/';
}
