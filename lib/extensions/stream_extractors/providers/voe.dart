import 'dart:convert';

import 'package:html/dom.dart';

import '../extractor_support.dart';

class VoeExtractor implements StreamExtractor {
  const VoeExtractor(this.network);

  final ExtractorNetwork network;

  static const String defaultUserAgent =
      'Mozilla/5.0 (Linux; Android 13; 22081212UG Build/TKQ1.220829.002; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/114.0.5735.131 Mobile Safari/537.36';

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Map<String, String> headers = {...options.headers};
      final bool hasUserAgent = headers.entries.any(
        (MapEntry<String, String> entry) =>
            entry.key.toLowerCase() == 'user-agent' &&
            entry.value.trim().isNotEmpty,
      );
      if (!hasUserAgent) {
        headers.removeWhere(
          (String key, String value) => key.toLowerCase() == 'user-agent',
        );
        headers['User-Agent'] = defaultUserAgent;
      }
      ExtractorResponse response = await network.get(url, headers: headers);
      String baseUrl = url;
      String scriptData = '';
      final Document document = parseHtml(response.body);
      final Element? firstScript = document.querySelector('script');
      if (firstScript != null) {
        scriptData = firstScript.text;
      }
      final RegExpMatch? redirectMatch = RegExp(
        r"window\.location\.href\s*=\s*'([^']+)';",
      ).firstMatch(scriptData);
      if (redirectMatch != null) {
        final String originalUrl = redirectMatch.group(1)!;
        baseUrl = originalUrl;
        response = await network.get(originalUrl, headers: headers);
      }
      final updatedDocument = parseHtml(response.body);
      final Element? scriptElement = updatedDocument.querySelector(
        'script[type="application/json"]',
      );
      String encoded = scriptElement?.text.trim() ?? '';
      if (encoded.isEmpty || !encoded.contains('["')) {
        return ExtractorResult.empty;
      }
      encoded = substringAfter(encoded, '["');
      encoded = substringBeforeLast(encoded, '"]', encoded);
      final String decrypted = _decryptF7(encoded);
      if (decrypted.isEmpty) {
        return ExtractorResult.empty;
      }
      final Object? parsed = tryJsonDecode(decrypted);
      if (parsed is! Map) {
        return ExtractorResult.empty;
      }
      final Map<Object?, Object?> data = parsed;
      final String m3u8 = data['source']?.toString() ?? '';
      final String mp4 = data['direct_access_url']?.toString() ?? '';
      final List<ExtractorTrack> tracks = [];
      if (data['captions'] is List) {
        for (final Object? caption in data['captions'] as List) {
          if (caption is! Map) {
            continue;
          }
          final Object? file = caption['file'];
          if (file is! String || file.isEmpty) {
            continue;
          }
          final String? absolute = absoluteUrl(file, baseUrl);
          if (absolute == null) {
            continue;
          }
          tracks.add(
            ExtractorTrack(
              url: absolute,
              label: caption['label']?.toString() ?? 'Subtitle',
            ),
          );
        }
      }
      String cleanPrefix = options.prefix.trim();
      if (cleanPrefix.startsWith('(') && cleanPrefix.endsWith(')')) {
        cleanPrefix = cleanPrefix.substring(1, cleanPrefix.length - 1).trim();
      }
      if (cleanPrefix.endsWith('-')) {
        cleanPrefix = cleanPrefix.substring(0, cleanPrefix.length - 1).trim();
      }
      final String displayPrefix = cleanPrefix.isNotEmpty ? cleanPrefix : 'VOE';
      final String subHint = tracks.isNotEmpty ? ' [CC ${tracks.length}]' : '';
      String mp4Title(String resolution) {
        final String base = displayPrefix == 'VOE'
            ? 'VOE:MP4 - $resolution'
            : '$displayPrefix - VOE MP4 - $resolution';
        return '$base$subHint';
      }

      final Map<String, String> videoHeaders = {...headers, 'Referer': baseUrl};
      final List<ExtractorSource> sources = [];
      if (data['fallback'] is List) {
        for (final Object? entry in data['fallback'] as List) {
          if (entry is! Map) {
            continue;
          }
          final Object? file = entry['file'];
          if (file is! String || file.trim().isEmpty) {
            continue;
          }
          if (entry['type']?.toString().toLowerCase() != 'mp4') {
            continue;
          }
          final int? height = int.tryParse(entry['label']?.toString() ?? '');
          final String resolution = height != null
              ? _standardQuality(height)
              : 'Unknown quality';
          sources.add(
            ExtractorSource(
              url: file,
              label: mp4Title(resolution),
              hoster: 'VOE',
              quality: height != null ? '$height' : null,
              headers: videoHeaders,
            ),
          );
        }
      }
      List<ExtractorTrack> subtitles = tracks;
      if (m3u8.isNotEmpty) {
        try {
          final ExtractorResult hls = await extractHls(
            network,
            m3u8,
            referer: _defaultReferer(m3u8),
            baseHeaders: headers,
            hoster: 'VOE',
            subtitles: tracks,
            labelFor: (String quality) {
              final String base = displayPrefix == 'VOE'
                  ? 'VOE:$quality'
                  : '$displayPrefix - VOE $quality';
              return '$base$subHint';
            },
          );
          sources.addAll(hls.sources);
          if (hls.subtitles.isNotEmpty) {
            subtitles = hls.subtitles;
          }
        } catch (_) {
          if (sources.isEmpty && mp4.trim().isEmpty) {
            return ExtractorResult.empty;
          }
        }
      }
      if (sources.isNotEmpty) {
        return ExtractorResult(sources: sources, subtitles: subtitles);
      }
      if (mp4.trim().isNotEmpty) {
        sources.add(
          ExtractorSource(
            url: mp4,
            label: mp4Title('Unknown quality'),
            hoster: 'VOE',
            headers: videoHeaders,
          ),
        );
      }
      return ExtractorResult(sources: sources, subtitles: subtitles);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}

String _defaultReferer(String url) {
  final Uri? uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) {
    return '';
  }
  return '${uri.scheme}://${uri.host}/';
}

String _standardQuality(int height) {
  const List<int> standard = [144, 240, 360, 480, 720, 1080, 1440, 2160];
  int best = standard.first;
  int bestDiff = (best - height).abs();
  for (final int value in standard) {
    final int diff = (value - height).abs();
    if (diff < bestDiff) {
      best = value;
      bestDiff = diff;
    }
  }
  return '${best}p';
}

String _decryptF7(String input) {
  try {
    String value = _rot13(input);
    value = value.replaceAll(RegExp(r'@\$|\^\^|~@|%\?|\*~|!!|#&'), '_');
    value = value.replaceAll('_', '');
    final List<int> first = base64.decode(base64.normalize(value));
    final String latin = latin1.decode(first);
    final String shifted = String.fromCharCodes(
      latin.codeUnits.map((int code) => (code - 3) & 0xffff),
    );
    final String reversed = String.fromCharCodes(shifted.codeUnits.reversed);
    final List<int> second = base64.decode(base64.normalize(reversed));
    return utf8.decode(second);
  } catch (_) {
    return '';
  }
}

String _rot13(String input) {
  final StringBuffer buffer = StringBuffer();
  for (final int code in input.codeUnits) {
    if (code >= 65 && code <= 90) {
      buffer.writeCharCode(((code - 65 + 13) % 26) + 65);
    } else if (code >= 97 && code <= 122) {
      buffer.writeCharCode(((code - 97 + 13) % 26) + 97);
    } else {
      buffer.writeCharCode(code);
    }
  }
  return buffer.toString();
}
