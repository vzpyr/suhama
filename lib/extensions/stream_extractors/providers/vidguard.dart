import 'dart:convert';

import '../extractor_support.dart';

class VidGuardExtractor implements StreamExtractor {
  const VidGuardExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String prefix = options.prefix;
      final Map<String, String> headers = options.headers;
      final ExtractorResponse page = await network.get(url, headers: headers);
      final String script = findScript(parseHtml(page.body), ['eval']);
      if (script.isEmpty) {
        return ExtractorResult.empty;
      }
      final Object? svg = runJs(
        '$script\n;typeof svg !== "undefined" ? svg : window.svg',
        json: true,
      );
      if (svg is! Map) {
        return ExtractorResult.empty;
      }
      final Object? stream = svg['stream'];
      if (stream is! String || stream.isEmpty) {
        return ExtractorResult.empty;
      }
      final String playlistUrl = _sigDecode(stream);
      return await extractHls(
        network,
        playlistUrl,
        referer: url,
        baseHeaders: headers,
        hoster: 'VidGuard',
        labelFor: (String quality) => label(prefix, 'VidGuard', quality),
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }

  String _sigDecode(String url) {
    final String sig = substringBefore(substringAfter(url, 'sig='), '&');
    if (sig.isEmpty) {
      return url;
    }
    final String xor = String.fromCharCodes(
      hexToBytes(sig).map((int byte) => (byte & 0xff) ^ 2),
    );
    final String padded = switch (xor.length % 4) {
      2 => '$xor==',
      3 => '$xor=',
      _ => xor,
    };
    String decoded = utf8.decode(base64.decode(base64.normalize(padded)));
    if (decoded.length < 5) {
      return url;
    }
    decoded = decoded.substring(0, decoded.length - 5);
    final List<int> chars = decoded.codeUnits.reversed.toList();
    for (int i = 0; i < chars.length; i += 2) {
      if (i + 1 < chars.length) {
        final int swap = chars[i];
        chars[i] = chars[i + 1];
        chars[i + 1] = swap;
      }
    }
    String result = String.fromCharCodes(chars);
    if (result.length < 5) {
      return url;
    }
    result = result.substring(0, result.length - 5);
    return url.replaceAll(sig, result);
  }
}
