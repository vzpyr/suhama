import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../extractor_support.dart';

class VkExtractor implements StreamExtractor {
  const VkExtractor(this.network);

  static const String _vkUrl = 'https://vk.com';
  static const String _vkApiUrl = 'https://vk.com/al_video.php?act=show';

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String prefix = options.prefix;
      final Map<String, String> documentHeaders = {
        ...options.headers,
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,'
            'image/avif,image/webp,*/*;q=0.8',
        'Accept-Language': 'en-US,en;q=0.9',
      };
      final Map<String, String> videoHeaders = {
        ...options.headers,
        'Accept':
            'video/webm,video/ogg,video/*;q=0.9,application/ogg;q=0.7,'
            'audio/*;q=0.6,*/*;q=0.5',
        'Origin': _vkUrl,
        'Referer': '$_vkUrl/',
      };
      final String? videoId = _extractVideoId(url);
      if (videoId == null) {
        return ExtractorResult.empty;
      }
      final List<_RawVideo> apiVideos = await _getVideosViaApi(
        videoId,
        documentHeaders,
      );
      if (apiVideos.isNotEmpty) {
        return ExtractorResult(
          sources: [
            for (final _RawVideo video in apiVideos)
              ExtractorSource(
                url: video.url,
                label: label(prefix, 'VK', video.quality),
                hoster: 'VK',
                quality: video.quality,
                headers: videoHeaders,
              ),
          ],
        );
      }
      final String embedUrl = url.contains('video_ext.php')
          ? url
          : _embedUrlFor(videoId, url);
      final String html = await _handleWafChallenge(embedUrl, documentHeaders);
      final List<_RawVideo> videos = _parseVideoUrls(html);
      return ExtractorResult(
        sources: [
          for (final _RawVideo video in videos)
            ExtractorSource(
              url: video.url,
              label: label(prefix, 'VK', video.quality),
              hoster: 'VK',
              quality: video.quality,
              headers: videoHeaders,
            ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }

  String _embedUrlFor(String videoId, String url) {
    final List<String> parts = videoId.split('_');
    if (parts.length == 2) {
      return '$_vkUrl/video_ext.php?oid=${parts[0]}&id=${parts[1]}&autoplay=0';
    }
    return url;
  }

  Future<String> _handleWafChallenge(
    String url,
    Map<String, String> documentHeaders,
  ) async {
    final ExtractorResponse response = await network.get(
      url,
      headers: documentHeaders,
    );
    if (response.url.contains('429.html') || response.status == 429) {
      final String cookieHeader = network.cookieHeader(response.url);
      String? hash429Cookie;
      for (final String rawCookie in cookieHeader.split(';')) {
        final String cookie = rawCookie.trim();
        final int separator = cookie.indexOf('=');
        if (separator < 0) {
          continue;
        }
        if (cookie.substring(0, separator) == 'hash429') {
          hash429Cookie = cookie.substring(separator + 1);
          break;
        }
      }
      if (hash429Cookie == null) {
        return '';
      }
      final String hash = md5.convert(utf8.encode(hash429Cookie)).toString();
      final Uri original = Uri.parse(response.url);
      final String challengeUrl = original
          .replace(queryParameters: {...original.queryParameters, 'key': hash})
          .toString();
      await network.get(challengeUrl, headers: documentHeaders);
      final ExtractorResponse retry = await network.get(
        url,
        headers: documentHeaders,
      );
      return retry.body;
    }
    return response.body;
  }

  Future<List<_RawVideo>> _getVideosViaApi(
    String videoId,
    Map<String, String> documentHeaders,
  ) async {
    try {
      final ExtractorResponse response = await network.post(
        _vkApiUrl,
        headers: {
          ...documentHeaders,
          'X-Requested-With': 'XMLHttpRequest',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        form: {'act': 'show', 'al': '1', 'video': videoId},
      );
      final String raw = response.body;
      final int commentIndex = raw.indexOf('<!--');
      final String cleanJson = commentIndex >= 0
          ? raw.substring(commentIndex + 4)
          : raw;
      return _parseVideoUrls(cleanJson);
    } catch (_) {
      return [];
    }
  }

  List<_RawVideo> _parseVideoUrls(String text) {
    final List<_RawVideo> videos = [];
    final List<RegExp> patterns = [
      RegExp(r'"url(\d+)":"(.*?)"'),
      RegExp(r'"mp4_(\d+)":"(.*?)"'),
    ];
    for (final RegExp pattern in patterns) {
      for (final RegExpMatch match in pattern.allMatches(text)) {
        final String quality = '${match.group(1)}p';
        final String url = match.group(2)!.replaceAll(r'\/', '/');
        if (url.startsWith('http')) {
          videos.add(_RawVideo(url, quality));
        }
      }
    }
    final Map<String, _RawVideo> byQuality = {};
    for (final _RawVideo video in videos) {
      byQuality.putIfAbsent(video.quality, () => video);
    }
    final List<_RawVideo> result = byQuality.values.toList();
    result.sort(
      (_RawVideo a, _RawVideo b) =>
          _qualityValue(b.quality).compareTo(_qualityValue(a.quality)),
    );
    return result;
  }

  int _qualityValue(String quality) {
    return int.tryParse(quality.replaceAll('p', '')) ?? 0;
  }

  String? _extractVideoId(String url) {
    final List<RegExp> patterns = [
      RegExp(r'oid=(-?\d+).*?id=(\d+)'),
      RegExp(r'video(-?\d+_\d+)'),
      RegExp(r'clip(-?\d+_\d+)'),
    ];
    for (final RegExp pattern in patterns) {
      final RegExpMatch? match = pattern.firstMatch(url);
      if (match == null) {
        continue;
      }
      if (match.groupCount == 2) {
        return '${match.group(1)}_${match.group(2)}';
      }
      return match.group(1);
    }
    return null;
  }
}

class _RawVideo {
  const _RawVideo(this.url, this.quality);

  final String url;
  final String quality;
}
