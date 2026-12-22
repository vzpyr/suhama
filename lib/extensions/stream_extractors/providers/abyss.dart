import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;

import '../extractor_support.dart';

part 'abyss_decoder.dart';
part 'abyss_support.dart';

class AbyssExtractor implements StreamExtractor {
  const AbyssExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String prefix = options.prefix;
      final Map<String, String> baseHeaders = options.headers;
      final String normalized = _normalizeUrl(url);
      final ExtractorResponse response = await network.get(
        normalized,
        headers: {
          ...baseHeaders,
          'Referer': url,
          'Accept':
              'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        },
      );
      final String playerUrl = response.url.isNotEmpty
          ? response.url
          : normalized;
      final String html = response.body;
      final Map<String, String> streamHeaders = {
        ...baseHeaders,
        'Referer': playerUrl,
      };
      final RegExpMatch? datasMatch = _datasRegex.firstMatch(html);
      if (datasMatch != null) {
        final Map<String, dynamic>? datas = _decodeDatas(datasMatch.group(1)!);
        if (datas != null) {
          final Object? rawMedia = datas['media'];
          Map<String, dynamic>? media;
          if (rawMedia is Map) {
            media = _asMap(rawMedia);
          } else if (rawMedia is String) {
            media = _decryptMedia(rawMedia, datas);
          }
          if (media != null) {
            return await _mediaToVideos(
              network,
              media,
              datas,
              playerUrl,
              streamHeaders,
              prefix,
            );
          }
        }
      }
      final String? legacy = _legacyVideoUrl(html);
      if (legacy != null) {
        return ExtractorResult(
          sources: [
            ExtractorSource(
              url: legacy,
              label: label(prefix, 'Abyss', 'Video'),
              hoster: 'Abyss',
              headers: streamHeaders,
            ),
          ],
        );
      }
      return ExtractorResult.empty;
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
