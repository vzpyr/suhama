import 'package:xml/xml.dart';

import 'extractor_models.dart';
import 'extractor_network.dart';

Map<String, String> streamHeaders(Map<String, String> base, String referer) {
  final Map<String, String> headers = {...base, 'Accept': '*/*'};
  if (referer.isNotEmpty) {
    final Uri? uri = Uri.tryParse(referer);
    if (uri != null) {
      headers['Origin'] = '${uri.scheme}://${uri.host}';
      headers['Referer'] = referer;
    }
  }
  return headers;
}

Future<ExtractorResult> extractHls(
  ExtractorNetwork network,
  String playlistUrl, {
  String referer = '',
  Map<String, String> baseHeaders = const {},
  required String Function(String quality) labelFor,
  String? hoster,
  List<ExtractorTrack> subtitles = const [],
}) async {
  final Map<String, String> masterHeaders = streamHeaders(baseHeaders, referer);
  final ExtractorResponse response = await network.get(
    playlistUrl,
    headers: masterHeaders,
  );
  final String master = response.body;
  if (!master.contains('#EXT-X-STREAM-INF')) {
    return ExtractorResult(
      sources: [
        ExtractorSource(
          url: playlistUrl,
          label: labelFor('Video'),
          hoster: hoster,
          headers: masterHeaders,
        ),
      ],
      subtitles: subtitles,
    );
  }
  final String base = response.url.isNotEmpty ? response.url : playlistUrl;
  final List<ExtractorTrack> tracks = List<ExtractorTrack>.from(subtitles);
  final List<String> lines = master.split(RegExp(r'\r?\n'));
  bool hasSeparateAudio = false;
  for (final String rawLine in lines) {
    final String line = rawLine.trim();
    if (!line.startsWith('#EXT-X-MEDIA:')) {
      continue;
    }
    final Map<String, String> attrs = _playlistAttributes(
      line.substring('#EXT-X-MEDIA:'.length),
    );
    final String? type = attrs['TYPE']?.toUpperCase();
    final String? uri = attrs['URI'];
    if (type == 'AUDIO' && uri != null && uri.isNotEmpty) {
      hasSeparateAudio = true;
      continue;
    }
    if (type != 'SUBTITLES') {
      continue;
    }
    if (uri == null || uri.isEmpty) {
      continue;
    }
    final String? absolute = absoluteUrl(uri, base);
    if (absolute == null) {
      continue;
    }
    tracks.add(
      ExtractorTrack(
        url: absolute,
        label: attrs['NAME'] ?? attrs['LANGUAGE'] ?? 'Subtitles',
        language: attrs['LANGUAGE'],
      ),
    );
  }
  final List<ExtractorSource> sources = [];
  final Set<String> seen = {};
  final Map<String, String> videoHeaders = streamHeaders(baseHeaders, referer);
  for (int i = 0; i < lines.length; i++) {
    final String line = lines[i].trim();
    if (!line.startsWith('#EXT-X-STREAM-INF:')) {
      continue;
    }
    int next = i + 1;
    while (next < lines.length &&
        (lines[next].trim().isEmpty || lines[next].trim().startsWith('#'))) {
      next++;
    }
    if (next >= lines.length) {
      continue;
    }
    final String? absolute = absoluteUrl(lines[next].trim(), base);
    if (absolute == null || !seen.add(absolute)) {
      continue;
    }
    final Map<String, String> attrs = _playlistAttributes(
      line.substring('#EXT-X-STREAM-INF:'.length),
    );
    final String quality = _resolutionQuality(attrs['RESOLUTION']);
    sources.add(
      ExtractorSource(
        url: absolute,
        label: labelFor(quality),
        hoster: hoster,
        quality: quality == 'Video' ? null : quality,
        headers: videoHeaders,
      ),
    );
  }
  if (hasSeparateAudio) {
    final String? singleQuality = sources.length == 1
        ? sources.first.quality
        : null;
    final String label = sources.length == 1
        ? sources.first.label
        : labelFor('Auto');
    return ExtractorResult(
      sources: [
        ExtractorSource(
          url: playlistUrl,
          label: label,
          hoster: hoster,
          quality: singleQuality,
          headers: masterHeaders,
        ),
      ],
      subtitles: tracks,
    );
  }
  if (sources.isEmpty) {
    sources.add(
      ExtractorSource(
        url: playlistUrl,
        label: labelFor('Video'),
        hoster: hoster,
        headers: masterHeaders,
      ),
    );
  }
  return ExtractorResult(sources: sources, subtitles: tracks);
}

Future<ExtractorResult> extractDash(
  ExtractorNetwork network,
  String mpdUrl, {
  String referer = '',
  Map<String, String> baseHeaders = const {},
  required String Function(String quality) labelFor,
  String? hoster,
}) async {
  final Map<String, String> mpdHeaders = streamHeaders(baseHeaders, referer);
  final ExtractorResponse response = await network.get(
    mpdUrl,
    headers: mpdHeaders,
  );
  final String base = response.url.isNotEmpty ? response.url : mpdUrl;
  final List<ExtractorSource> sources = [];
  try {
    final XmlDocument document = XmlDocument.parse(response.body);
    for (final XmlElement representation in document.findAllElements(
      'Representation',
    )) {
      final Map<String, String> attrs = {
        for (final XmlAttribute attribute in representation.attributes)
          attribute.name.local.toLowerCase(): attribute.value,
      };
      String mime = (attrs['mimetype'] ?? '').toLowerCase();
      if (mime.isEmpty && representation.parent is XmlElement) {
        final XmlElement parent = representation.parent! as XmlElement;
        final Map<String, String> parentAttrs = {
          for (final XmlAttribute attribute in parent.attributes)
            attribute.name.local.toLowerCase(): attribute.value,
        };
        mime = (parentAttrs['mimetype'] ?? '').toLowerCase();
        if (mime.isEmpty) {
          final String contentType = (parentAttrs['contenttype'] ?? '')
              .toLowerCase();
          if (contentType == 'video') {
            mime = 'video/';
          }
        }
      }
      if (!mime.startsWith('video/')) {
        continue;
      }
      final String? baseUrl = _representationUrl(representation);
      if (baseUrl == null || baseUrl.isEmpty) {
        continue;
      }
      final String? absolute = absoluteUrl(baseUrl, base);
      if (absolute == null) {
        continue;
      }
      final int? height = int.tryParse(attrs['height'] ?? '');
      final String quality = height != null ? '${height}p' : 'Video';
      sources.add(
        ExtractorSource(
          url: absolute,
          label: labelFor(quality),
          hoster: hoster,
          quality: quality == 'Video' ? null : quality,
          headers: mpdHeaders,
        ),
      );
    }
  } catch (_) {
    return ExtractorResult.empty;
  }
  return ExtractorResult(sources: sources);
}

String? _representationUrl(XmlElement representation) {
  for (final XmlElement child in representation.childElements) {
    if (child.name.local.toLowerCase() == 'baseurl') {
      final String text = child.innerText.trim();
      if (text.isNotEmpty) {
        return text;
      }
    }
  }
  for (final XmlElement descendant
      in representation.descendants.whereType<XmlElement>()) {
    if (descendant.name.local.toLowerCase() == 'baseurl') {
      final String text = descendant.innerText.trim();
      if (text.isNotEmpty) {
        return text;
      }
    }
  }
  return null;
}

Map<String, String> _playlistAttributes(String source) {
  final Map<String, String> attributes = {};
  final RegExp pattern = RegExp(
    r'([A-Z0-9-]+)=("[^"]*"|[^,]*)',
    caseSensitive: false,
  );
  for (final RegExpMatch match in pattern.allMatches(source)) {
    String value = match.group(2)!.trim();
    if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
      value = value.substring(1, value.length - 1);
    }
    attributes[match.group(1)!.toUpperCase()] = value;
  }
  return attributes;
}

String _resolutionQuality(String? resolution) {
  if (resolution == null) {
    return 'Video';
  }
  final RegExpMatch? match = RegExp(r'^\d+x(\d+)$').firstMatch(resolution);
  if (match == null) {
    return 'Video';
  }
  return '${match.group(1)}p';
}

String? absoluteUrl(String url, String base) {
  final String trimmed = url.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  if (trimmed.startsWith('//')) {
    final Uri? baseUri = Uri.tryParse(base);
    return baseUri == null ? 'https:$trimmed' : '${baseUri.scheme}:$trimmed';
  }
  final Uri? baseUri = Uri.tryParse(base);
  if (baseUri == null) {
    return null;
  }
  return baseUri.resolve(trimmed).toString();
}
