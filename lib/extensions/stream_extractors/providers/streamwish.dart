import 'package:html/dom.dart';

import '../extractor_support.dart';

const List<String> _domains = [
  'streamwish.com',
  'niramirus.com',
  'medixiru.com',
];

class StreamWishExtractor implements StreamExtractor {
  const StreamWishExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String embedUrl = url.contains('/f/')
          ? 'https://streamwish.com/${substringAfter(url, '/f/')}'
          : url;
      final Uri embedUri = Uri.parse(embedUrl);
      final String id = _getEmbedId(url);
      final bool isAbsoluteId =
          id.startsWith('https://') || id.startsWith('http://');
      final List<String> urlsToTry;
      if (isAbsoluteId) {
        final String? fixed = absoluteUrl(id, 'https://');
        urlsToTry = fixed == null ? const [] : [fixed];
      } else {
        final bool isEmbedId = RegExp(r'^[a-zA-Z0-9]+$').hasMatch(id);
        final List<String> bare = [];
        for (final String domain in _domains) {
          final String path = id.startsWith('/') ? id : '/$id';
          bare.add('https://$domain$path');
        }
        final List<String> embedPaths = isEmbedId
            ? [for (final String domain in _domains) 'https://$domain/e/$id']
            : const [];
        urlsToTry = [...bare, ...embedPaths];
      }
      attempts:
      for (final String fullUrl in urlsToTry) {
        try {
          final ExtractorResponse response = await network.get(
            fullUrl,
            headers: options.headers,
          );
          if (response.status < 200 || response.status >= 400) {
            continue;
          }
          final String body = response.body;
          if (body.trim().isEmpty) {
            continue;
          }
          Document document = parseHtml(body);
          for (final Element element in document.querySelectorAll(
            'script[src]',
          )) {
            final String src = element.attributes['src'] ?? '';
            if (!src.contains('/main.js')) {
              continue;
            }
            final String? scriptUrl = absoluteUrl(src, fullUrl);
            if (scriptUrl == null) {
              continue attempts;
            }
            final ExtractorResponse scriptResponse = await network.get(
              scriptUrl,
              headers: options.headers,
            );
            if (scriptResponse.status < 200 || scriptResponse.status >= 400) {
              continue attempts;
            }
            final Map<String, List<String>>? servers = await _extractServers(
              scriptResponse.body,
            );
            if (servers == null) {
              continue attempts;
            }
            final List<String> candidates =
                servers['rules']!.contains(embedUri.host)
                ? servers['main']!
                : servers['dmca']!;
            if (candidates.isEmpty) {
              continue attempts;
            }
            final String destination = candidates.first;
            final String redirectedUrl = embedUri
                .replace(host: destination)
                .toString();
            final ExtractorResponse redirectResponse = await network.get(
              redirectedUrl.contains('/f/')
                  ? 'https://streamwish.com/${substringAfter(redirectedUrl, '/f/')}'
                  : redirectedUrl,
              headers: options.headers,
            );
            if (redirectResponse.status < 200 ||
                redirectResponse.status >= 400) {
              continue attempts;
            }
            document = parseHtml(redirectResponse.body);
            break;
          }
          String scriptBody = '';
          for (final Element element in document.querySelectorAll('script')) {
            if (element.text.contains('m3u8')) {
              scriptBody = element.text;
              break;
            }
          }
          if (scriptBody.isEmpty) {
            continue attempts;
          }
          if (scriptBody.contains('eval(function(p,a,c')) {
            scriptBody = unpackJs(scriptBody);
          }
          final RegExpMatch? masterMatch = RegExp(r'https[^"]*m3u8[^"]*')
              .firstMatch(scriptBody);
          if (masterMatch == null) {
            continue attempts;
          }
          final String masterUrl = masterMatch.group(0)!;
          final List<ExtractorTrack> subtitles = _extractSubtitles(
            scriptBody,
            fullUrl,
          );
          final Uri? masterUri = Uri.tryParse(masterUrl);
          final String referer = masterUri != null && masterUri.host.isNotEmpty
              ? '${masterUri.scheme}://${masterUri.host}/'
              : 'https://${Uri.parse(url).host}/';
          return await extractHls(
            network,
            masterUrl,
            referer: referer,
            baseHeaders: options.headers,
            hoster: 'StreamWish',
            subtitles: subtitles,
            labelFor: (String quality) =>
                label(options.prefix, 'StreamWish', quality),
          );
        } catch (_) {
          if (isAbsoluteId) {
            return ExtractorResult.empty;
          }
        }
      }
      return ExtractorResult.empty;
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}

String _getEmbedId(String url) {
  final RegExpMatch? match = RegExp(r'.*/[efd]/([a-zA-Z0-9]+)').firstMatch(url);
  final String? id = match?.group(1);
  if (id == null) {
    return url;
  }
  return id;
}

Future<Map<String, List<String>>?> _extractServers(String source) async {
  try {
    final String code =
        '''
try { globalThis.window = globalThis; } catch (_) {}
try { globalThis.self = globalThis; } catch (_) {}
try { globalThis.navigator = { userAgent: 'Mozilla/5.0' }; } catch (_) {}
try {
  globalThis.document = {
    addEventListener: function() {},
    removeEventListener: function() {},
    querySelector: function() { return null; },
    querySelectorAll: function() { return []; },
    getElementById: function() { return null; },
    createElement: function() { return { style: {}, setAttribute: function() {}, appendChild: function() {}, addEventListener: function() {} }; },
    body: { style: {}, appendChild: function() {} },
    documentElement: { style: {}, appendChild: function() {} },
    head: { appendChild: function() {} }
  };
} catch (_) {}
try {
  globalThis.console = { log: function() {}, warn: function() {}, error: function() {}, debug: function() {} };
} catch (_) {}
try {
  globalThis.addEventListener = function() {};
  globalThis.removeEventListener = function() {};
  globalThis.setTimeout = function() { return 0; };
  globalThis.clearTimeout = function() {};
  globalThis.location = { href: 'https://streamwish.com/', host: 'streamwish.com', hostname: 'streamwish.com', protocol: 'https:', pathname: '/' };
  globalThis.localStorage = { getItem: function() { return null; }, setItem: function() {}, removeItem: function() {} };
  globalThis.sessionStorage = { getItem: function() { return null; }, setItem: function() {}, removeItem: function() {} };
} catch (_) {}
var __extractServers = function() {
$source
  globalThis.__result = {
    dmca: typeof dmca === 'undefined' ? null : dmca,
    main: typeof main === 'undefined' ? null : main,
    rules: typeof rules === 'undefined' ? null : rules
  };
};
try { __extractServers(); } catch (_) {}
JSON.stringify(globalThis.__result || null);
''';
    final Object? raw = runJs(code, timeout: const Duration(seconds: 8));
    final Object? decoded = raw is String ? tryJsonDecode(raw) : raw;
    if (decoded is Map) {
      final Map<String, List<String>> result = {
        'dmca': _stringList(decoded['dmca']),
        'main': _stringList(decoded['main']),
        'rules': _stringList(decoded['rules']),
      };
      if (result.values.any((List<String> list) => list.isNotEmpty)) {
        return result;
      }
    }
  } catch (_) {}
  final Map<String, List<String>> fallback = {
    'dmca': _regexServers(source, 'dmca'),
    'main': _regexServers(source, 'main'),
    'rules': _regexServers(source, 'rules'),
  };
  if (fallback.values.any((List<String> list) => list.isNotEmpty)) {
    return fallback;
  }
  return null;
}

List<String> _stringList(Object? value) {
  if (value is! List) {
    return [];
  }
  return [
    for (final Object? item in value)
      if (item != null && item.toString().trim().isNotEmpty)
        item.toString().trim(),
  ];
}

List<String> _regexServers(String source, String name) {
  final RegExpMatch? match = RegExp(
    '$name\\s*=\\s*\\[(.*?)]',
    dotAll: true,
  ).firstMatch(source);
  if (match == null) {
    return [];
  }
  final List<String> result = [];
  for (String part in match.group(1)!.split(',')) {
    part = part.trim();
    if (part.length >= 2 &&
        ((part.startsWith('"') && part.endsWith('"')) ||
            (part.startsWith("'") && part.endsWith("'")))) {
      part = part.substring(1, part.length - 1);
    }
    if (part.isNotEmpty) {
      result.add(part);
    }
  }
  return result;
}

List<ExtractorTrack> _extractSubtitles(String script, String baseUrl) {
  if (!script.contains('tracks')) {
    return [];
  }
  final String afterTracks = substringAfter(script, 'tracks');
  if (!afterTracks.contains('[')) {
    return [];
  }
  final String afterBracket = substringAfter(afterTracks, '[');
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
    final String url = absoluteUrl(file, baseUrl) ?? file;
    tracks.add(
      ExtractorTrack(url: url, label: item['label']?.toString() ?? ''),
    );
  }
  return tracks;
}
