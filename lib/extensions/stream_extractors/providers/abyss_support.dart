part of 'abyss.dart';

const List<String> _normalizedHosts = [
  'abyssplayer.com',
  'abysscdn.com',
  'short.icu',
  'embedplayabyss.top',
  'playhydrax.com',
];
const String _playerHost = 'player.abyssplayer.com';
const String _customAlphabet =
    'RB0fpH8ZEyVLkv7c2i6MAJ5u3IKFDxlS1NTsnGaqmXYdUrtzjwObCgQP94hoeW+/=';
const String _standardAlphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
final RegExp _idRegex = RegExp(r'^[\w-]+$');
final RegExp _resolutionRegex = RegExp(r'(\d{3,4})p');
final RegExp _datasRegex = RegExp(r'(?:const|var)\s+datas\s*=\s*"([^"]+)"');
final RegExp _legacyRegex = RegExp(
  r"""(?<![\w$])[\w$]+='([A-Za-z0-9+/=]{30,})_'""",
);
final RegExp _domainRegex = RegExp(
  r"""['"]domain['"]\s*:\s*['"]([^'"]+)['"]""",
);
final RegExp _idFieldRegex = RegExp(r"""['"]id['"]\s*:\s*['"]([^'"]+)['"]""");

String _normalizeUrl(String url) {
  final Uri? httpUrl = Uri.tryParse(url);
  if (httpUrl == null) {
    return url;
  }
  final String host = httpUrl.host;
  final bool normalizedHost = _normalizedHosts.any(
    (String value) => host == value || host.endsWith('.$value'),
  );
  if (!normalizedHost) {
    return url;
  }
  String? id = httpUrl.queryParameters['v'];
  if (id == null) {
    for (final String segment in httpUrl.pathSegments.reversed) {
      if (segment.isNotEmpty) {
        id = segment;
        break;
      }
    }
  }
  if (id == null || !_idRegex.hasMatch(id)) {
    return url;
  }
  final String playerHost = host.endsWith('.abyssplayer.com')
      ? host
      : _playerHost;
  return 'https://$playerHost/?v=$id';
}

ExtractorTrack? _subtitleTrack(Object? raw, String playerUrl) {
  final Map<String, dynamic>? source = _asMap(raw);
  if (source == null) {
    return null;
  }
  final String? rawUrl = _firstStringIn(source, ['src', 'file', 'url']);
  if (rawUrl == null) {
    return null;
  }
  final String? resolved = _resolveUrl(playerUrl, rawUrl);
  if (resolved == null) {
    return null;
  }
  String? labelText = source['label'] is String
      ? source['label'] as String
      : null;
  labelText ??= source['title'] is String ? source['title'] as String : null;
  if (labelText == null || labelText.isEmpty) {
    labelText = 'Sub';
  }
  return ExtractorTrack(url: resolved, label: labelText);
}

String? _resolveUrl(String base, String url) {
  if (url.isEmpty) {
    return null;
  }
  final Uri? baseUri = Uri.tryParse(base);
  if (baseUri == null) {
    return null;
  }
  try {
    return baseUri.resolve(url).toString();
  } catch (_) {
    return null;
  }
}

String? _directUrl(Map<String, dynamic> source) {
  final Object? baseValue = source['url'];
  if (baseValue is! String ||
      baseValue.isEmpty ||
      baseValue.contains('sssrr.org')) {
    return null;
  }
  final Object? pathValue = source['path'];
  if (pathValue is! String || pathValue.isEmpty) {
    return null;
  }
  final String base = baseValue.replaceFirst(RegExp(r'/+$'), '');
  final String path = pathValue.replaceFirst(RegExp(r'^/+'), '');
  return '$base/$path';
}

int _sizeValue(Map<String, dynamic> source) {
  return int.tryParse(_primitiveString(source['size']) ?? '') ?? 0;
}

String? _primitiveString(Object? value) {
  if (value is String) {
    return value;
  }
  if (value is num || value is bool) {
    return value.toString();
  }
  return null;
}

String? _firstString(List<Object?> values) {
  for (final Object? value in values) {
    if (value is String) {
      return value;
    }
  }
  return null;
}

String? _firstStringIn(Map<String, dynamic> source, List<String> keys) {
  return _firstString([for (final String key in keys) source[key]]);
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is! Map) {
    return null;
  }
  return {
    for (final MapEntry<Object?, Object?> entry in value.entries)
      if (entry.key is String) entry.key as String: entry.value,
  };
}
