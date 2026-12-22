part of 'abyss.dart';

Map<String, dynamic>? _decodeDatas(String encoded) {
  try {
    final List<int> bytes = base64.decode(base64.normalize(encoded));
    final String text = latin1.decode(bytes);
    return _asMap(tryJsonDecode(text));
  } catch (_) {
    return null;
  }
}

Map<String, dynamic>? _decryptMedia(String media, Map<String, dynamic> datas) {
  final String? userId = _primitiveString(datas['user_id']);
  final String? md5Id = _primitiveString(datas['md5_id']);
  final Object? slugValue = datas['slug'];
  if (userId == null || md5Id == null || slugValue is! String) {
    return null;
  }
  final List<int> bytes = media.codeUnits
      .map((int code) => code & 0xff)
      .toList();
  final List<int>? decrypted = _aesCtr(bytes, '$userId:$slugValue:$md5Id');
  if (decrypted == null) {
    return null;
  }
  final String text = utf8.decode(decrypted, allowMalformed: true);
  return _asMap(tryJsonDecode(text));
}

Future<ExtractorResult> _mediaToVideos(
  ExtractorNetwork network,
  Map<String, dynamic> media,
  Map<String, dynamic> datas,
  String playerUrl,
  Map<String, String> streamHeaders,
  String prefix,
) async {
  final List<ExtractorSource> sources = [];
  final List<ExtractorTrack> subtitles = [];
  final Set<String> seenSubtitles = {};
  void addSubtitles(Iterable<ExtractorTrack> tracks) {
    for (final ExtractorTrack track in tracks) {
      if (seenSubtitles.add('${track.url}|${track.label}')) {
        subtitles.add(track);
      }
    }
  }

  final Object? rawSubtitles = media['subtitles'] ?? media['tracks'];
  if (rawSubtitles is List) {
    for (final Object? item in rawSubtitles) {
      final ExtractorTrack? track = _subtitleTrack(item, playerUrl);
      if (track != null) {
        addSubtitles([track]);
      }
    }
  }

  final Map<String, dynamic>? hls = _asMap(media['hls']);
  final List<Map<String, dynamic>> hlsSources = [];
  final Object? rawHlsSources = hls?['sources'];
  if (rawHlsSources is List) {
    for (final Object? item in rawHlsSources) {
      final Map<String, dynamic>? source = _asMap(item);
      if (source == null) {
        continue;
      }
      final Object? language = source['language'];
      if (language is String && language.isNotEmpty) {
        continue;
      }
      final String? rawUrl = _firstString([source['file'], source['url']]);
      if (rawUrl != null && rawUrl.contains('.m3u8')) {
        hlsSources.add(source);
      }
    }
  }
  Object? hlsError;
  if (hls != null) {
    final String? hlsLabelValue = hls['label'] is String
        ? hls['label'] as String
        : null;
    final String? hlsLabel = hlsLabelValue != null && hlsLabelValue.isNotEmpty
        ? hlsLabelValue
        : null;
    final List<({String url, String? label})> playlists = [];
    final String? mainUrl = _firstString([hls['file'], hls['url']]);
    if (mainUrl != null) {
      playlists.add((url: mainUrl, label: hlsLabel));
    }
    for (final Map<String, dynamic> source in hlsSources) {
      final String? sourceUrl = _firstString([source['file'], source['url']]);
      if (sourceUrl == null) {
        continue;
      }
      final String sourceLabel = source['label'] is String
          ? source['label'] as String
          : 'Video';
      playlists.add((url: sourceUrl, label: sourceLabel));
    }
    for (final ({String url, String? label}) playlist in playlists) {
      final String? playlistUrl = _resolveUrl(playerUrl, playlist.url);
      if (playlistUrl == null) {
        continue;
      }
      final String baseName = playlist.label != null
          ? '${prefix}Abyss - ${playlist.label}'
          : '${prefix}Abyss';
      try {
        final ExtractorResult result = await extractHls(
          network,
          playlistUrl,
          referer: playerUrl,
          baseHeaders: streamHeaders,
          hoster: 'Abyss',
          subtitles: subtitles,
          labelFor: (String quality) => '$baseName ($quality)',
        );
        sources.addAll(result.sources);
        addSubtitles(result.subtitles);
      } catch (error) {
        hlsError ??= error;
      }
    }
  }

  final Map<String, dynamic>? mp4 = _asMap(media['mp4']);
  if (mp4 != null) {
    final List<Map<String, dynamic>> mp4Sources = [];
    final Object? rawMp4Sources = mp4['sources'];
    if (rawMp4Sources is List) {
      for (final Object? item in rawMp4Sources) {
        final Map<String, dynamic>? source = _asMap(item);
        if (source != null) {
          mp4Sources.add(source);
        }
      }
    }
    mp4Sources.sort(
      (Map<String, dynamic> a, Map<String, dynamic> b) =>
          _sizeValue(b).compareTo(_sizeValue(a)),
    );
    final List<String> domains = [];
    final Object? rawDomains = mp4['domains'];
    if (rawDomains is List) {
      for (final Object? domain in rawDomains) {
        if (domain is String) {
          domains.add(domain);
        }
      }
    }
    for (final Map<String, dynamic> source in mp4Sources) {
      final String labelBase = source['label'] is String
          ? source['label'] as String
          : 'Video';
      final String codec = source['codec'] is String
          ? source['codec'] as String
          : '';
      final String labelPart = codec.isEmpty ? labelBase : '$labelBase $codec';
      String? videoUrl;
      final Object? file = source['file'];
      if (file is String) {
        final String? resolved = _resolveUrl(playerUrl, file);
        if (resolved != null) {
          final Uri? uri = Uri.tryParse(resolved);
          if (uri != null) {
            videoUrl = uri
                .replace(
                  queryParameters: {...uri.queryParameters, 'ext': '.mp4'},
                )
                .toString();
          }
        }
      }
      videoUrl ??= _directUrl(source);
      videoUrl ??= _soraUrl(source, domains, datas);
      if (videoUrl == null) {
        continue;
      }
      final String kind = videoUrl.contains('/sora/') ? 'Sora' : 'MP4';
      final RegExpMatch? resolutionMatch = _resolutionRegex.firstMatch(
        labelPart,
      );
      final int? resolution = resolutionMatch != null
          ? int.tryParse(resolutionMatch.group(1)!)
          : null;
      sources.add(
        ExtractorSource(
          url: videoUrl,
          label: label(prefix, 'Abyss', '$labelPart ($kind)'),
          hoster: 'Abyss',
          quality: resolution != null ? '${resolution}p' : null,
          headers: streamHeaders,
        ),
      );
    }
  }
  if (sources.isEmpty && hlsError != null) {
    throw hlsError;
  }
  return ExtractorResult(sources: sources, subtitles: subtitles);
}

String? _soraUrl(
  Map<String, dynamic> source,
  List<String> domains,
  Map<String, dynamic> datas,
) {
  final String? size = _primitiveString(source['size']);
  if (size == null || size.isEmpty) {
    return null;
  }
  final String? resId = _primitiveString(source['res_id']);
  if (resId == null || resId.isEmpty) {
    return null;
  }
  final Object? subValue = source['sub'];
  if (subValue is! String || subValue.isEmpty) {
    return null;
  }
  final String? md5Id = _primitiveString(datas['md5_id']);
  if (md5Id == null) {
    return null;
  }
  String? domain;
  for (final String value in domains) {
    if (value.contains(subValue)) {
      domain = value;
      break;
    }
  }
  if (domain == null) {
    return null;
  }
  final Object? slug = datas['slug'];
  final String path =
      '/mp4/$md5Id/$resId/$size?v=${slug is String ? slug : ''}';
  final List<int>? encrypted = _aesCtr(utf8.encode(path), size);
  if (encrypted == null) {
    return null;
  }
  final String first = base64.encode(encrypted).replaceAll('=', '');
  final String token = base64.encode(utf8.encode(first)).replaceAll('=', '');
  final String origin = domain.startsWith('http')
      ? domain.replaceFirst(RegExp(r'/+$'), '')
      : 'https://$domain';
  return '$origin/sora/$size/$token';
}

List<int> _deriveKey(String seed) {
  final int firstDot = seed.indexOf('.');
  String cleaned = firstDot == -1
      ? seed
      : '${seed.substring(0, firstDot)}${seed.substring(firstDot + 1)}';
  cleaned = cleaned.replaceAll(':', '').replaceAll('-', '');
  final bool allDigits =
      cleaned.isNotEmpty && RegExp(r'^\d+$').hasMatch(cleaned);
  final List<int> source;
  if (allDigits) {
    final List<int> values = [];
    for (final int code in seed.codeUnits) {
      if (code >= 0x30 && code <= 0x39) {
        values.add(code - 0x30);
      } else {
        values.add(code & 0xff);
      }
    }
    source = values;
  } else {
    source = utf8.encode(seed);
  }
  final List<int> digest = md5.convert(source).bytes;
  return utf8.encode(bytesToHex(digest));
}

List<int>? _aesCtr(List<int> data, String seed) {
  try {
    final List<int> key = _deriveKey(seed);
    final enc.Encrypter encrypter = enc.Encrypter(
      enc.AES(
        enc.Key(Uint8List.fromList(key)),
        mode: enc.AESMode.ctr,
        padding: null,
      ),
    );
    return encrypter.decryptBytes(
      enc.Encrypted(Uint8List.fromList(data)),
      iv: enc.IV(Uint8List.fromList(key.sublist(0, 16))),
    );
  } catch (_) {
    return null;
  }
}

String? _legacyVideoUrl(String html) {
  final RegExpMatch? legacyMatch = _legacyRegex.firstMatch(html);
  if (legacyMatch != null) {
    final String? decoded = _customDecode(legacyMatch.group(1)!);
    final Map<String, dynamic>? parsed = decoded == null
        ? null
        : _asMap(tryJsonDecode(decoded));
    if (parsed != null) {
      final Object? domain = parsed['domain'];
      final Object? id = parsed['id'];
      if (domain is String &&
          domain.isNotEmpty &&
          id is String &&
          id.isNotEmpty) {
        final String trimmed = domain
            .replaceFirst(RegExp(r'^/+'), '')
            .replaceFirst(RegExp(r'/+$'), '');
        return 'https://$trimmed/$id';
      }
    }
  }
  final RegExpMatch? domainMatch = _domainRegex.firstMatch(html);
  final RegExpMatch? idMatch = _idFieldRegex.firstMatch(html);
  if (domainMatch == null || idMatch == null) {
    return null;
  }
  final String domain = domainMatch
      .group(1)!
      .replaceFirst(RegExp(r'^/+'), '')
      .replaceFirst(RegExp(r'/+$'), '');
  return 'https://$domain/${idMatch.group(1)}';
}

String? _customDecode(String encoded) {
  try {
    final StringBuffer mapped = StringBuffer();
    for (final int code in encoded.codeUnits) {
      final int index = _customAlphabet.indexOf(String.fromCharCode(code));
      if (index >= 0 && index < 64) {
        mapped.write(_standardAlphabet[index]);
      } else {
        mapped.write('=');
      }
    }
    final List<int> bytes = base64.decode(base64.normalize(mapped.toString()));
    return utf8.decode(bytes);
  } catch (_) {
    return null;
  }
}
