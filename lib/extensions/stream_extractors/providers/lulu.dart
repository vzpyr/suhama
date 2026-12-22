import '../extractor_support.dart';

class LuluExtractor implements StreamExtractor {
  const LuluExtractor(this.network);

  static const String _baseUrl = 'https://luluvdo.com';

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Map<String, String> headers = {
        ...options.headers,
        'Referer': '$_baseUrl/',
        'Origin': _baseUrl,
      };
      final ExtractorResponse response = await network.get(
        url,
        headers: headers,
      );
      final String? m3u8Url = _extractM3u8Url(response.body);
      if (m3u8Url == null) {
        return ExtractorResult.empty;
      }
      final String fixedUrl = _fixM3u8Link(m3u8Url);
      final String quality = await _getResolution(fixedUrl, headers);
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: fixedUrl,
            label: label(options.prefix, 'Lulu', quality),
            hoster: 'Lulu',
            quality: quality == 'Unknown' ? null : quality,
            headers: headers,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }

  String? _extractM3u8Url(String html) {
    if (html.contains('eval(function(p,a,c,k,e')) {
      final String unpacked = unpackJs(html);
      final RegExpMatch? match = RegExp(r'sources:\[\{file:"([^"]+)"')
          .firstMatch(unpacked);
      return match?.group(1);
    }
    final RegExpMatch? match = RegExp(r'sources: \[\{file:"(https?://[^"]+)"')
        .firstMatch(html);
    return match?.group(1);
  }

  String _fixM3u8Link(String link) {
    const List<String> paramOrder = ['t', 's', 'e', 'f'];
    final List<MapEntry<String, String>> params = [];
    for (final RegExpMatch match in RegExp(
      r'[?&]([^=]*)=([^&]*)',
    ).allMatches(link)) {
      params.add(MapEntry(match.group(1)!, match.group(2)!));
    }
    final Map<String, String> paramDict = {};
    final Map<String, String> extraParams = {};
    for (int index = 0; index < params.length; index++) {
      final String key = params[index].key;
      final String value = params[index].value;
      if (key.isEmpty) {
        if (index < paramOrder.length) {
          paramDict[paramOrder[index]] = value;
        }
      } else {
        extraParams[key] = value;
      }
    }
    extraParams['i'] = '0.3';
    extraParams['sp'] = '0';
    final String baseUrl = link.split('?')[0];
    final Map<String, String> query = {};
    for (final String key in paramOrder) {
      if (paramDict.containsKey(key)) {
        query[key] = paramDict[key]!;
      }
    }
    query.addAll(extraParams);
    return Uri.parse(baseUrl).replace(queryParameters: query).toString();
  }

  Future<String> _getResolution(
    String m3u8Url,
    Map<String, String> headers,
  ) async {
    try {
      final ExtractorResponse response = await network.get(
        m3u8Url,
        headers: headers,
      );
      final RegExpMatch? match = RegExp(r'RESOLUTION=\d+x(\d+)')
          .firstMatch(response.body);
      if (match != null) {
        return '${match.group(1)}p';
      }
      return 'Unknown';
    } catch (_) {
      return 'Unknown';
    }
  }
}
