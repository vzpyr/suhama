import 'dart:convert';

import '../extractor_support.dart';

class DailymotionExtractor implements StreamExtractor {
  const DailymotionExtractor(this.network);

  static const String _dailymotionUrl = 'https://www.dailymotion.com';
  static const String _graphqlUrl = 'https://graphql.api.dailymotion.com';

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String prefix = options.prefix;
      final String password = options.string('password');
      final String baseUrl = options.string('baseUrl');
      final Map<String, String> baseHeaders = options.headers;
      final ExtractorResponse page = await network.get(url);
      final String html = page.body;
      final String internalData = substringBefore(
        substringAfter(html, '"dmInternalData":'),
        '</script>',
      );
      final String ts = substringBefore(
        substringAfter(internalData, '"ts":'),
        ',',
      );
      final String v1st = substringBefore(
        substringAfter(internalData, '"v1st":"'),
        '",',
      );
      final Uri? uri = Uri.tryParse(url);
      final String videoQuery =
          uri?.queryParameters['video'] ??
          (uri != null && uri.pathSegments.isNotEmpty
              ? uri.pathSegments.last
              : '');
      final String jsonUrl =
          '$_dailymotionUrl/player/metadata/video/$videoQuery'
          '?locale=en-US&dmV1st=$v1st&dmTs=$ts&is_native_app=0';
      final ExtractorResponse metadata = await network.get(jsonUrl);
      final Map<String, dynamic>? parsed = _asMap(tryJsonDecode(metadata.body));
      if (parsed == null) {
        return ExtractorResult.empty;
      }
      final Map<String, dynamic>? error = _asMap(parsed['error']);
      if (parsed['qualities'] is Map && error == null) {
        return await _videosFromDailyResponse(
          parsed,
          prefix,
          baseHeaders,
          null,
        );
      }
      final Object? id = parsed['id'];
      if (error?['type'] == 'password_protected' && id is String) {
        return await _videosFromProtectedUrl(
          url,
          prefix,
          id,
          html,
          ts,
          v1st,
          baseUrl,
          password,
          baseHeaders,
        );
      }
      return ExtractorResult.empty;
    } catch (_) {
      return ExtractorResult.empty;
    }
  }

  Map<String, String> _headers(
    Map<String, String> base, [
    Map<String, String> extra = const {},
  ]) {
    return {
      ...base,
      'Accept': '*/*',
      'Referer': '$_dailymotionUrl/',
      'Origin': _dailymotionUrl,
      ...extra,
    };
  }

  Future<ExtractorResult> _videosFromProtectedUrl(
    String url,
    String prefix,
    String videoId,
    String html,
    String ts,
    String v1st,
    String baseUrl,
    String password,
    Map<String, String> baseHeaders,
  ) async {
    final String clientId = substringBefore(
      substringAfter(html, 'client_id":"'),
      '"',
    );
    final String clientSecret = substringBefore(
      substringAfter(html, 'client_secret":"'),
      '"',
    );
    final String scope = substringBefore(
      substringAfter(html, 'client_scope":"'),
      '"',
    );
    final ExtractorResponse tokenResponse = await network.post(
      '$_graphqlUrl/oauth/token',
      headers: _headers(baseHeaders),
      form: {
        'client_id': clientId,
        'client_secret': clientSecret,
        'traffic_segment': ts,
        'visitor_id': v1st,
        'grant_type': 'client_credentials',
        'scope': scope,
      },
    );
    final Map<String, dynamic>? tokenParsed = _asMap(
      tryJsonDecode(tokenResponse.body),
    );
    final Object? accessTokenValue = tokenParsed?['access_token'];
    final Object? tokenTypeValue = tokenParsed?['token_type'];
    if (accessTokenValue is! String || tokenTypeValue is! String) {
      return ExtractorResult.empty;
    }
    final String accessToken = accessTokenValue;
    final String tokenType = tokenTypeValue;
    final Map<String, String> idHeaders = _headers(baseHeaders, {
      'Accept': 'application/json, text/plain, */*',
      'Authorization': '$tokenType $accessToken',
      'Content-Type': 'application/json',
    });
    const String query =
        r'query playerPasswordQuery($videoId:String!,$password:String!)'
        r'{video(xid:$videoId,password:$password){id xid}}';
    final String idBody = jsonEncode({
      'query': query,
      'variables': {'videoId': videoId, 'password': password},
    });
    final ExtractorResponse idResponse = await network.post(
      '$_graphqlUrl/',
      headers: idHeaders,
      body: idBody,
    );
    final Map<String, dynamic>? idRoot = _asMap(tryJsonDecode(idResponse.body));
    final Map<String, dynamic>? data = _asMap(idRoot?['data']);
    final Map<String, dynamic>? video = _asMap(data?['video']);
    final Object? xid = video?['xid'];
    if (xid is! String) {
      return ExtractorResult.empty;
    }
    final String dmvk = substringBefore(substringAfter(html, '"dmvk":"'), '"');
    final String getVideoIdUrl =
        '$_dailymotionUrl/player/metadata/video/$xid'
        '?embedder=$baseUrl/&locale=en-US&dmV1st=$v1st&dmTs=$ts'
        '&is_native_app=0';
    final Map<String, String> getVideoIdHeaders = _headers(baseHeaders, {
      'Cookie':
          'dmvk=$dmvk; ts=$ts; v1st=$v1st; usprivacy=1---; '
          'client_token=$accessToken',
      'Referer': url,
    });
    final ExtractorResponse metadata = await network.get(
      getVideoIdUrl,
      headers: getVideoIdHeaders,
    );
    final Map<String, dynamic>? parsed = _asMap(tryJsonDecode(metadata.body));
    if (parsed == null) {
      return ExtractorResult.empty;
    }
    return await _videosFromDailyResponse(
      parsed,
      prefix,
      baseHeaders,
      getVideoIdHeaders,
    );
  }

  Future<ExtractorResult> _videosFromDailyResponse(
    Map<String, dynamic> parsed,
    String prefix,
    Map<String, String> baseHeaders,
    Map<String, String>? playlistHeaders,
  ) async {
    final Map<String, dynamic>? qualities = _asMap(parsed['qualities']);
    final Object? autoRaw = qualities?['auto'];
    String masterUrl = '';
    if (autoRaw is List) {
      for (final Object? item in autoRaw) {
        final Map<String, dynamic>? entry = _asMap(item);
        final Object? urlValue = entry?['url'];
        if (urlValue is String && urlValue.isNotEmpty) {
          masterUrl = urlValue;
          break;
        }
      }
    }
    if (masterUrl.isEmpty) {
      return ExtractorResult.empty;
    }
    final List<ExtractorTrack> subtitles = [];
    final Map<String, dynamic>? subtitleData = _asMap(parsed['subtitles']);
    final Object? data = subtitleData?['data'];
    final Iterable<Object?> entries = switch (data) {
      List<Object?>() => data,
      Map<Object?, Object?>() => data.values,
      _ => const [],
    };
    for (final Object? item in entries) {
      final Map<String, dynamic>? entry = _asMap(item);
      final Object? urls = entry?['urls'];
      if (entry == null || urls is! List || urls.isEmpty) {
        continue;
      }
      final Object? first = urls.first;
      if (first is! String || first.isEmpty) {
        continue;
      }
      subtitles.add(
        ExtractorTrack(
          url: first,
          label: entry['label'] is String
              ? entry['label'] as String
              : 'Subtitle',
        ),
      );
    }
    final Map<String, String> masterHeaders =
        playlistHeaders ?? _headers(baseHeaders);
    return await extractHls(
      network,
      masterUrl,
      baseHeaders: masterHeaders,
      hoster: 'Dailymotion',
      subtitles: subtitles,
      labelFor: (String quality) => label(prefix, 'Dailymotion', quality),
    );
  }

  Map<String, dynamic>? _asMap(Object? value) {
    if (value is! Map) {
      return null;
    }
    return {
      for (final MapEntry<Object?, Object?> entry in value.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  }
}
