import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;

import '../extractor_support.dart';

part 'filemoon_support.dart';

const String _filemoonUserAgent =
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

class FilemoonExtractor implements StreamExtractor {
  const FilemoonExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Uri httpUrl = Uri.parse(url);
      final String mediaId = _extractMediaId(httpUrl);
      if (mediaId.isEmpty) {
        return ExtractorResult.empty;
      }
      final String extensionUserAgent = headerValue(
        options.headers,
        'user-agent',
      ).trim();
      final String userAgent = extensionUserAgent.isNotEmpty
          ? extensionUserAgent
          : _filemoonUserAgent;
      final Map<String, String> baseHeaders = _mergeHeaders(options.headers, {
        'User-Agent': userAgent,
        'Accept': '*/*',
        'Accept-Language': 'en-US,en;q=0.9',
        'Cache-Control': 'no-cache',
        'Pragma': 'no-cache',
      });
      final String embedUrl =
          await _getEmbedUrl(httpUrl, mediaId, baseHeaders) ?? url;
      final Uri embedUri = Uri.parse(embedUrl);
      final String pageReferer = options.referer.isNotEmpty
          ? options.referer
          : embedUrl;
      final String origin = embedUri.origin;
      final Map<String, String> apiHeaders = _mergeHeaders(baseHeaders, {
        'Referer': pageReferer,
        'Origin': origin,
      });
      final Map<Object?, Object?>? data = await _challengeFlow(
        mediaId,
        apiHeaders,
        origin,
        userAgent,
        url,
      );
      if (data == null) {
        return ExtractorResult.empty;
      }
      final List<Map<Object?, Object?>>? sources = _extractSources(data);
      if (sources == null || sources.isEmpty) {
        return ExtractorResult.empty;
      }
      final Map<String, String> videoHeaders = _mergeHeaders(baseHeaders, {
        'Referer': origin,
      });
      videoHeaders.removeWhere(
        (String key, String value) => key.toLowerCase() == 'origin',
      );
      final List<ExtractorSource> output = [];
      final List<ExtractorTrack> subtitles = [];
      for (final Map<Object?, Object?> source in sources) {
        final Object? urlValue = source['url'];
        final Object? fileValue = source['file'];
        final String streamUrl = urlValue is String && urlValue.isNotEmpty
            ? urlValue
            : fileValue is String
            ? fileValue
            : '';
        if (streamUrl.isEmpty) {
          continue;
        }
        final String quality = source['label']?.toString() ?? 'Unknown';
        try {
          final ExtractorResult result = await extractHls(
            network,
            streamUrl,
            referer: '',
            baseHeaders: videoHeaders,
            hoster: 'Filemoon',
            labelFor: (String variant) => label(
              options.prefix,
              'Filemoon',
              variant == 'Video' ? quality : variant,
            ),
          );
          output.addAll(result.sources);
          subtitles.addAll(result.subtitles);
        } catch (_) {}
      }
      return ExtractorResult(sources: output, subtitles: subtitles);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }

  String _extractMediaId(Uri uri) {
    final List<String> segments = uri.pathSegments;
    if (segments.length > 1) {
      final String first = segments[0];
      if (first == 'e' ||
          first == 'eyi' ||
          first == 'd' ||
          first == 'download' ||
          first.startsWith('j')) {
        return segments[1];
      }
    }
    for (int i = segments.length - 1; i >= 0; i--) {
      if (segments[i].isNotEmpty) {
        return segments[i];
      }
    }
    return '';
  }

  Future<String?> _getEmbedUrl(
    Uri source,
    String mediaId,
    Map<String, String> headers,
  ) async {
    try {
      final ExtractorResponse response = await network.get(
        '${source.origin}/api/videos/$mediaId/embed/details',
        headers: headers,
      );
      final String body = response.body;
      final Object? parsed = tryJsonDecode(body);
      if (parsed is Map) {
        final Object? value = parsed['embed_frame_url'];
        if (value is String && value.trim().isNotEmpty) {
          return value;
        }
        return null;
      }
      final String afterKey = substringAfter(body, 'embed_frame_url');
      if (afterKey.isEmpty) {
        return null;
      }
      final String afterColon = substringAfter(afterKey, ':');
      final String afterQuote = substringAfter(afterColon, '"');
      final String embed = substringBefore(afterQuote, '"');
      return embed.trim().isNotEmpty ? embed : null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<Object?, Object?>?> _challengeFlow(
    String mediaId,
    Map<String, String> apiHeaders,
    String origin,
    String userAgent,
    String pageUrl,
  ) async {
    final _JsonResult challengeResult = await _postJson(
      '$origin/api/videos/access/challenge',
      apiHeaders,
      const <String, Object?>{},
    );
    final Map<Object?, Object?>? challenge = challengeResult.json;
    if (!challengeResult.ok || challenge == null) {
      return null;
    }
    final Object? challengeIdValue = challenge['challenge_id'];
    final Object? nonceValue = challenge['nonce'];
    if (challengeIdValue is! String || nonceValue is! String) {
      return null;
    }
    final String challengeId = challengeIdValue;
    final String nonce = nonceValue;
    final BigInt privateKey = _randomScalar(_n);
    final _Point? publicPoint = _scalarMulBase(privateKey);
    if (publicPoint == null) {
      return null;
    }
    final String signature = _signNonce(privateKey, nonce);
    final Map<String, Object?> jwk = {
      'alg': 'ES256',
      'crv': 'P-256',
      'ext': true,
      'key_ops': ['verify'],
      'kty': 'EC',
      'x': _base64Url(_bigIntToFixed(publicPoint.$1, 32)),
      'y': _base64Url(_bigIntToFixed(publicPoint.$2, 32)),
    };
    final String storedCookies = network.cookieHeader(origin);
    final String existingViewer = _cookieValue(storedCookies, 'byse_viewer_id');
    final String existingDevice = _cookieValue(storedCookies, 'byse_device_id');
    final Map<String, Object?> client = _clientFingerprint(userAgent, nonce);
    final String storageKey =
        existingViewer.isNotEmpty || existingDevice.isNotEmpty
        ? '$existingViewer:$existingDevice'
        : '';
    final Map<String, Object?> storage = <String, Object?>{
      if (existingViewer.isNotEmpty) 'cookie': existingViewer,
      if (existingViewer.isNotEmpty) 'local_storage': existingViewer,
      if (storageKey.isNotEmpty) 'indexed_db': storageKey,
      if (storageKey.isNotEmpty) 'cache_storage': storageKey,
    };
    final _JsonResult attestResult = await _postJson(
      '$origin/api/videos/access/attest',
      apiHeaders,
      {
        'purpose': 'watch',
        'viewer_id': existingViewer,
        'device_id': existingDevice,
        'challenge_id': challengeId,
        'nonce': nonce,
        'signature': signature,
        'public_key': jwk,
        'client': client,
        'storage': storage,
        'attributes': {'entropy': _clientEntropy(client)},
      },
    );
    final Map<Object?, Object?>? attest = attestResult.json;
    if (!attestResult.ok || attest == null) {
      return null;
    }
    final Object? tokenValue = attest['token'];
    final Object? viewerValue = attest['viewer_id'];
    final Object? deviceValue = attest['device_id'];
    final Object? confidenceValue = attest['confidence'];
    if (tokenValue is! String ||
        viewerValue is! String ||
        deviceValue is! String ||
        confidenceValue is! num) {
      return null;
    }
    final Map<String, Object?> fingerprintData = {
      'token': tokenValue,
      'viewer_id': viewerValue,
      'device_id': deviceValue,
      'confidence': confidenceValue.toDouble(),
    };
    final Map<String, Object?> fingerprintPayload = {
      'fingerprint': fingerprintData,
    };
    final Uri refererUri =
        Uri.tryParse(apiHeaders['Referer'] ?? '') ?? Uri.parse(pageUrl);
    final String refererHost = refererUri.host;
    final String refererOrigin = '${refererUri.scheme}://$refererHost';
    final Map<String, String> captchaHeaders = _mergeHeaders(apiHeaders, {
      'X-Embed-Origin': refererHost,
      'X-Embed-Referer': '$refererOrigin/',
      'X-Embed-Parent': pageUrl,
      'Cookie': 'byse_viewer_id=$viewerValue; byse_device_id=$deviceValue',
    });
    _JsonResult playbackResult = await _postJson(
      '$origin/api/videos/$mediaId/embed/playback',
      captchaHeaders,
      fingerprintPayload,
    );
    if (!playbackResult.captchaRequired) {
      return playbackResult.ok ? playbackResult.json : null;
    }
    final _JsonResult captchaResult = await _postJson(
      '$origin/api/videos/$mediaId/embed/captcha',
      captchaHeaders,
      fingerprintPayload,
    );
    if (!captchaResult.ok) {
      return null;
    }
    final Map<Object?, Object?>? captcha = captchaResult.json;
    if (captcha == null || captcha['picture'] == true) {
      return null;
    }
    final Object? powNonceValue = captcha['pow_nonce'];
    final Object? powDifficultyValue = captcha['pow_difficulty'];
    final Object? powTokenValue = captcha['pow_token'];
    if (powNonceValue is! String ||
        powDifficultyValue is! num ||
        powTokenValue is! String) {
      return null;
    }
    final String solution = _solvePow(
      powNonceValue,
      powDifficultyValue.toInt(),
    );
    final _JsonResult verifyResult = await _postJson(
      '$origin/api/videos/$mediaId/embed/captcha/verify',
      captchaHeaders,
      {
        'pow_token': powTokenValue,
        'solution': solution,
        'fingerprint': fingerprintData,
      },
    );
    final Map<Object?, Object?>? verify = verifyResult.json;
    if (!verifyResult.ok ||
        verify == null ||
        verify['status']?.toString() != 'ok') {
      return null;
    }
    final Object? captchaTokenValue = verify['token'];
    if (captchaTokenValue is! String || captchaTokenValue.trim().isEmpty) {
      return null;
    }
    final Map<String, String> playbackHeaders = _mergeHeaders(captchaHeaders, {
      'X-Captcha-Token': captchaTokenValue,
    });
    playbackResult = await _postJson(
      '$origin/api/videos/$mediaId/embed/playback',
      playbackHeaders,
      fingerprintPayload,
    );
    return playbackResult.ok ? playbackResult.json : null;
  }

  Future<_JsonResult> _postJson(
    String url,
    Map<String, String> headers,
    Object payload,
  ) async {
    final ExtractorResponse response = await network.post(
      url,
      headers: _mergeHeaders(headers, {'Content-Type': 'application/json'}),
      body: jsonEncode(payload),
    );
    final Object? parsed = tryJsonDecode(response.body);
    return _JsonResult(
      response.status,
      parsed is Map ? parsed.cast<Object?, Object?>() : null,
    );
  }

  List<Map<Object?, Object?>>? _extractSources(Map<Object?, Object?> data) {
    final Object? directSources = data['sources'];
    if (directSources is List && directSources.isNotEmpty) {
      return _sourceList(directSources);
    }
    final Object? playback = data['playback'];
    if (playback is Map) {
      final String decrypted = _decryptPlayback(playback);
      if (decrypted.isEmpty) {
        return null;
      }
      final Object? parsed = tryJsonDecode(decrypted);
      if (parsed is Map && parsed['sources'] is List) {
        return _sourceList(parsed['sources'] as List);
      }
    }
    return null;
  }

  List<Map<Object?, Object?>> _sourceList(List<Object?> raw) {
    final List<Map<Object?, Object?>> result = [];
    for (final Object? item in raw) {
      if (item is Map) {
        result.add(item.cast<Object?, Object?>());
      }
    }
    return result;
  }

  String _decryptPlayback(Map<Object?, Object?> input) {
    try {
      final Object? keyPartsRaw = input['key_parts'];
      if (keyPartsRaw is! List) {
        return '';
      }
      final List<String> keyParts = [
        for (final Object? part in keyPartsRaw) part.toString(),
      ];
      final List<String> selectedParts = <String>[];
      final Object? versionValue = input['version'];
      final int? version = int.tryParse(versionValue?.toString().trim() ?? '');
      if (version != null && version >= 1 && version <= 20) {
        final int firstIndex = version - 1;
        final int secondIndex = 30 - version;
        if (firstIndex >= 0 &&
            firstIndex < keyParts.length &&
            secondIndex >= 0 &&
            secondIndex < keyParts.length) {
          selectedParts.add(keyParts[firstIndex]);
          selectedParts.add(keyParts[secondIndex]);
        }
      }
      if (selectedParts.isEmpty) {
        selectedParts.addAll(keyParts);
      }
      final List<int> keyBytes = [];
      for (final String part in selectedParts) {
        keyBytes.addAll(_decodeBase64Url(part));
      }
      final String ivValue = input['iv']?.toString() ?? '';
      final String payloadValue = input['payload']?.toString() ?? '';
      final List<int> ivBytes = _decodeBase64Url(ivValue);
      final List<int> payloadBytes = _decodeBase64Url(payloadValue);
      if (payloadBytes.length < 16) {
        return '';
      }
      final enc.Encrypter encrypter = enc.Encrypter(
        enc.AES(
          enc.Key(Uint8List.fromList(keyBytes)),
          mode: enc.AESMode.gcm,
          padding: 'PKCS7',
        ),
      );
      final List<int> plain = encrypter.decryptBytes(
        enc.Encrypted(Uint8List.fromList(payloadBytes)),
        iv: enc.IV(Uint8List.fromList(ivBytes)),
      );
      return utf8.decode(plain, allowMalformed: true);
    } catch (_) {
      return '';
    }
  }
}
