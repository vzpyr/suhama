part of 'vidhide.dart';

List<ExtractorTrack> _extractSubtitles(String script, String baseUrl) {
  if (!script.contains('tracks')) {
    return [];
  }
  try {
    final String afterTracks = substringAfter(script, 'tracks');
    if (!afterTracks.contains('[')) {
      return [];
    }
    final String afterBracket = substringAfter(afterTracks, '[');
    if (!afterBracket.contains(']')) {
      return [];
    }
    final String subtitleStr = substringBefore(afterBracket, ']');
    final String fixed = subtitleStr.replaceAllMapped(
      RegExp(r'([,{])\s*(file|kind|label)\s*:'),
      (Match match) => '${match.group(1)}"${match.group(2)}":',
    );
    final Object? parsed = tryJsonDecode('[$fixed]');
    if (parsed is! List) {
      return [];
    }
    final List<ExtractorTrack> tracks = [];
    for (final Object? item in parsed) {
      if (item is! Map) {
        continue;
      }
      final String kind = item['kind']?.toString().toLowerCase() ?? '';
      final Object? file = item['file'];
      if (kind != 'captions' || file is! String || file.isEmpty) {
        continue;
      }
      final String? fixedUrl = absoluteUrl(file, baseUrl);
      if (fixedUrl == null) {
        continue;
      }
      tracks.add(
        ExtractorTrack(url: fixedUrl, label: item['label']?.toString() ?? ''),
      );
    }
    return tracks;
  } catch (_) {
    return [];
  }
}

Future<ExtractorResult> _videosFromPlayerApi(
  ExtractorNetwork network,
  Uri playerUrl,
  ExtractorOptions options,
) async {
  try {
    final List<String> segments = playerUrl.pathSegments
        .where((String segment) => segment.isNotEmpty)
        .toList();
    if (segments.isEmpty) {
      return ExtractorResult.empty;
    }
    final String slug = segments.last;
    final String host = playerUrl.host;
    final String origin = '${playerUrl.scheme}://$host';
    final Map<String, String> apiHeaders = {
      ...options.headers,
      'Accept': 'application/json, text/plain, */*',
      'Referer': playerUrl.toString(),
    };
    final List<int> key = hexToBytes(_keyHex);
    final List<int> iv = _deriveIv(host);
    final List<int> encryptedSlug = _aesCbcEncrypt(key, iv, utf8.encode(slug));
    final String token = bytesToHex(encryptedSlug);
    final ExtractorResponse trackingResponse = await network.get(
      '$origin/api/stream/tracking?c=$token&transport=body',
      headers: apiHeaders,
    );
    if (trackingResponse.status < 200 || trackingResponse.status >= 300) {
      return ExtractorResult.empty;
    }
    final String tracking = headerValue(trackingResponse.headers, 'x-tracking');
    if (tracking.isEmpty) {
      return ExtractorResult.empty;
    }
    final List<int> decrypted = _aesCbcDecrypt(key, iv, hexToBytes(tracking));
    final Object? parsedTracking = tryJsonDecode(
      utf8.decode(decrypted, allowMalformed: true),
    );
    if (parsedTracking is! Map || parsedTracking['stream'] is! Map) {
      return ExtractorResult.empty;
    }
    final Map<Object?, Object?> stream =
        parsedTracking['stream'] as Map<Object?, Object?>;
    final String hlsUrl = stream['hls']?.toString().trim() ?? '';
    String directUrl = stream['direct']?.toString() ?? '';
    final Uri? directUri = Uri.tryParse(directUrl);
    if (directUri == null ||
        (directUri.scheme != 'http' && directUri.scheme != 'https') ||
        directUri.host.isEmpty ||
        directUrl == hlsUrl) {
      directUrl = '';
    }
    if (hlsUrl.isEmpty && directUrl.isEmpty) {
      return ExtractorResult.empty;
    }
    final List<ExtractorTrack> subtitles = await _apiSubtitles(
      network,
      origin,
      slug,
      apiHeaders,
    );
    final String referer = '$origin/';
    final List<ExtractorSource> sources = [];
    List<ExtractorTrack> tracks = subtitles;
    if (hlsUrl.isNotEmpty) {
      try {
        final ExtractorResult hls = await extractHls(
          network,
          hlsUrl,
          referer: referer,
          baseHeaders: options.headers,
          hoster: 'VidHide',
          subtitles: subtitles,
          labelFor: (String quality) =>
              label(options.prefix, 'VidHide', '$quality (hls)'),
        );
        sources.addAll(hls.sources);
        if (hls.subtitles.isNotEmpty) {
          tracks = hls.subtitles;
        }
      } catch (_) {}
    }
    if (directUrl.isNotEmpty) {
      sources.add(
        ExtractorSource(
          url: directUrl,
          label: label(options.prefix, 'VidHide', 'Direct'),
          hoster: 'VidHide',
          headers: streamHeaders(options.headers, referer),
        ),
      );
    }
    return ExtractorResult(sources: sources, subtitles: tracks);
  } catch (_) {
    return ExtractorResult.empty;
  }
}

Future<List<ExtractorTrack>> _apiSubtitles(
  ExtractorNetwork network,
  String origin,
  String slug,
  Map<String, String> apiHeaders,
) async {
  try {
    final ExtractorResponse response = await network.get(
      '$origin/api/stream?s=$slug',
      headers: apiHeaders,
    );
    if (response.status < 200 || response.status >= 300) {
      return [];
    }
    final Object? parsed = tryJsonDecode(response.body);
    if (parsed is! Map) {
      return [];
    }
    final Object? data = parsed['data'];
    if (data is! Map || data['subtitles'] is! List) {
      return [];
    }
    final List<ExtractorTrack> tracks = [];
    for (final Object? item in data['subtitles'] as List) {
      if (item is! Map) {
        continue;
      }
      final Object? url = item['url'];
      if (url is! String || url.isEmpty) {
        continue;
      }
      final String? fixed = absoluteUrl(url, origin);
      if (fixed == null) {
        continue;
      }
      final Object? labelValue = item['label'];
      final Object? langValue = item['lang'];
      final String name = labelValue is String
          ? labelValue
          : langValue is String
          ? langValue
          : '';
      tracks.add(ExtractorTrack(url: fixed, label: name));
    }
    return tracks;
  } catch (_) {
    return [];
  }
}

List<int> _deriveIv(String host) {
  String ivHex = _ivPrefix + bytesToHex(utf8.encode(host));
  if (ivHex.length > 32) {
    ivHex = ivHex.substring(0, 32);
  }
  if (ivHex.length < 32) {
    ivHex = ivHex.padRight(32, '0');
  }
  return hexToBytes(ivHex);
}

enc.Encrypter _aes(List<int> key) {
  return enc.Encrypter(
    enc.AES(
      enc.Key(Uint8List.fromList(key)),
      mode: enc.AESMode.cbc,
      padding: 'PKCS7',
    ),
  );
}

List<int> _aesCbcEncrypt(List<int> key, List<int> iv, List<int> data) {
  return _aes(key)
      .encryptBytes(
        Uint8List.fromList(data),
        iv: enc.IV(Uint8List.fromList(iv)),
      )
      .bytes;
}

List<int> _aesCbcDecrypt(List<int> key, List<int> iv, List<int> data) {
  return _aes(key).decryptBytes(
    enc.Encrypted(Uint8List.fromList(data)),
    iv: enc.IV(Uint8List.fromList(iv)),
  );
}
