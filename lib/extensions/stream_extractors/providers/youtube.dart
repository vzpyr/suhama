import 'dart:convert';

import '../extractor_support.dart';

part 'youtube_support.dart';

class YouTubeExtractor implements StreamExtractor {
  const YouTubeExtractor(this.network);

  final ExtractorNetwork network;

  static const String _country = 'US';

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Uri uri = Uri.parse(url);
      String videoId = uri.queryParameters['v'] ?? '';
      if (videoId.isEmpty) {
        for (final String segment in uri.pathSegments.reversed) {
          if (segment.isNotEmpty) {
            videoId = segment;
            break;
          }
        }
      }
      if (videoId.isEmpty) {
        return ExtractorResult.empty;
      }
      final Map<String, String> youtubeHeaders = {
        ...options.headers,
        'Referer': 'https://www.youtube.com/',
        'X-Goog-Api-Format-Version': '2',
      };
      final Map<String, String> postHeaders = {
        ...youtubeHeaders,
        'Content-Type': 'application/json',
      };
      final Map<String, String> client = {
        'clientName': 'VISIONOS',
        'clientVersion': '1.04',
        'clientScreen': 'WATCH',
        'platform': 'MOBILE',
        'deviceMake': 'Apple',
        'deviceModel': 'RealityDevice17,1',
        'osName': 'visionOS',
        'osVersion': '26.6.0.23O770',
        'hl': 'en',
        'gl': _country,
      };
      final ExtractorResponse visitorResponse = await network.post(
        'https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false',
        headers: postHeaders,
        body: jsonEncode({
          'context': {'client': client},
        }),
      );
      final Object? visitorJson = tryJsonDecode(visitorResponse.body);
      final Object? visitorRaw = _prop(
        _prop(visitorJson, 'responseContext'),
        'visitorData',
      );
      final String visitorData = _asString(visitorRaw);
      if (visitorData.isEmpty) {
        return ExtractorResult.empty;
      }
      final Map<String, String> clientWithVisitor = {
        ...client,
        'visitorData': visitorData,
      };
      final Uri playerUri = Uri.https(
        'youtubei.googleapis.com',
        '/youtubei/v1/player',
        {'prettyPrint': 'false', 't': randomAlphaNum(12), 'id': videoId},
      );
      final ExtractorResponse playerResponse = await network.post(
        playerUri.toString(),
        headers: postHeaders,
        body: jsonEncode({
          'context': {'client': clientWithVisitor},
          'videoId': videoId,
          'cpn': randomAlphaNum(16),
          'contentCheckOk': true,
          'racyCheckOk': true,
        }),
      );
      final Object? player = tryJsonDecode(playerResponse.body);
      final String status = _asString(
        _prop(_prop(player, 'playabilityStatus'), 'status'),
      );
      if (status != 'OK') {
        return ExtractorResult.empty;
      }
      final Object? streamingData = _prop(player, 'streamingData');
      if (streamingData == null) {
        return ExtractorResult.empty;
      }
      final List<Object?> adaptiveFormats = _asList(
        _prop(streamingData, 'adaptiveFormats'),
      );
      final List<Object?> formats = _asList(_prop(streamingData, 'formats'));

      final List<Map<Object?, Object?>> audioFormats = [];
      for (final Object? raw in adaptiveFormats) {
        final Map<Object?, Object?>? format = _asMap(raw);
        if (format == null) {
          continue;
        }
        final String mimeType = _asString(format['mimeType']);
        if (_formatUrl(format) == null || !mimeType.startsWith('audio/')) {
          continue;
        }
        audioFormats.add(format);
      }
      audioFormats.sort((Map<Object?, Object?> a, Map<Object?, Object?> b) {
        final bool aDefault = _prop(a['audioTrack'], 'audioIsDefault') == true;
        final bool bDefault = _prop(b['audioTrack'], 'audioIsDefault') == true;
        if (aDefault != bDefault) {
          return aDefault ? -1 : 1;
        }
        return _intValue(b['bitrate']).compareTo(_intValue(a['bitrate']));
      });
      final List<Map<Object?, Object?>> sortedAudio = [];
      final Set<String> audioKeys = {};
      for (final Map<Object?, Object?> format in audioFormats) {
        final Object? trackId = _prop(format['audioTrack'], 'id');
        final String idKey = trackId == null ? 'null' : 'v:$trackId';
        final String key = '$idKey\u0000${_formatCodecs(format)}';
        if (audioKeys.add(key)) {
          sortedAudio.add(format);
        }
      }
      final bool hasAudioTracks = sortedAudio.isNotEmpty;

      final List<Map<Object?, Object?>> adaptiveVideo = [];
      if (hasAudioTracks) {
        for (final Object? raw in adaptiveFormats) {
          final Map<Object?, Object?>? format = _asMap(raw);
          if (format == null) {
            continue;
          }
          final String mimeType = _asString(format['mimeType']);
          if (mimeType.startsWith('video/') && _formatUrl(format) != null) {
            adaptiveVideo.add(format);
          }
        }
      }
      final List<Map<Object?, Object?>> progressiveVideo = [];
      for (final Object? raw in formats) {
        final Map<Object?, Object?>? format = _asMap(raw);
        if (format == null) {
          continue;
        }
        final String mimeType = _asString(format['mimeType']);
        if (mimeType.startsWith('video/') && _formatUrl(format) != null) {
          progressiveVideo.add(format);
        }
      }
      final String hlsManifestUrl = _asString(
        _prop(streamingData, 'hlsManifestUrl'),
      );
      final bool isAdaptive =
          progressiveVideo.isEmpty &&
          hlsManifestUrl.isEmpty &&
          adaptiveVideo.isNotEmpty;
      final List<Map<Object?, Object?>> selectedVideoFormats = [
        ...progressiveVideo.isNotEmpty
            ? progressiveVideo
            : hlsManifestUrl.isEmpty
            ? adaptiveVideo
            : const <Map<Object?, Object?>>[],
      ];
      selectedVideoFormats.sort((
        Map<Object?, Object?> a,
        Map<Object?, Object?> b,
      ) {
        final int aResolution = _formatResolution(a) ?? 0;
        final int bResolution = _formatResolution(b) ?? 0;
        if (aResolution != bResolution) {
          return bResolution.compareTo(aResolution);
        }
        return _intValue(b['bitrate']).compareTo(_intValue(a['bitrate']));
      });
      final List<Map<Object?, Object?>> distinctFormats = [];
      final Set<String> formatKeys = {};
      for (final Map<Object?, Object?> format in selectedVideoFormats) {
        final int? resolution = _formatResolution(format);
        final Object? qualityLabel = format['qualityLabel'];
        final String qualityKey = resolution != null
            ? 'int:$resolution'
            : qualityLabel is String
            ? 'str:$qualityLabel'
            : 'null';
        final Object? fps = format['fps'];
        final String fpsKey = fps == null ? 'null' : 'v:$fps';
        final String key =
            '$qualityKey\u0000${_formatCodecs(format)}\u0000$fpsKey';
        if (formatKeys.add(key)) {
          distinctFormats.add(format);
        }
      }

      final String rawPrefix = options.prefix.trim();
      final String prefix = rawPrefix.isEmpty ? 'YouTube' : rawPrefix;
      final List<ExtractorSource> sources = [];
      for (final Map<Object?, Object?> format in distinctFormats) {
        final String? formatUrl = _formatUrl(format);
        if (formatUrl == null) {
          continue;
        }
        final int? resolution = _formatResolution(format);
        final String qualityLabel = _asString(format['qualityLabel']);
        final String quality = resolution != null
            ? '${resolution}p'
            : qualityLabel.isNotEmpty
            ? qualityLabel
            : 'Video';
        final int? fps = _nullableInt(format['fps']);
        final String fpsSuffix = fps == null ? '' : ' - $fps fps';
        int? dataRate = _formatDataRate(format);
        if (dataRate != null && isAdaptive) {
          final int? audioRate = sortedAudio.isNotEmpty
              ? _formatDataRate(sortedAudio.first)
              : null;
          dataRate = audioRate == null ? null : dataRate + audioRate;
        }
        final String bandwidth = dataRate == null
            ? ''
            : ' ~${(dataRate / 1000000.0).toStringAsFixed(2)} Mbps';
        final String title =
            '$quality - ${_formatCodecs(format)}$fpsSuffix'
            '$bandwidth';
        sources.add(
          ExtractorSource(
            url: formatUrl,
            label: label(prefix, title),
            hoster: 'YouTube',
            quality: resolution != null ? quality : null,
            headers: youtubeHeaders,
          ),
        );
      }
      if (sources.isNotEmpty) {
        return ExtractorResult(sources: sources);
      }
      if (hlsManifestUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      return await extractHls(
        network,
        hlsManifestUrl,
        referer: 'https://www.youtube.com/',
        baseHeaders: youtubeHeaders,
        hoster: 'YouTube',
        labelFor: (String quality) => label(prefix, quality),
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
