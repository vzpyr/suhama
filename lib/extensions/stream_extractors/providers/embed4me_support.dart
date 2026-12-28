part of 'embed4me.dart';

const String _defaultOrigin = 'https://lpayer.embed4me.com';
const String _key = 'kiemtienmua911ca';
const String _iv = '1234567890oiuytr';

String _extractId(String url) {
  final String fragment = substringAfter(url, '#');
  if (fragment.trim().isEmpty) {
    return '';
  }
  final String beforeAmp = substringBefore(fragment, '&', fragment);
  final String beforeQuery = substringBefore(beforeAmp, '?', beforeAmp);
  return substringBefore(beforeQuery, '/', beforeQuery).trim();
}

String _extractOrigin(String url) {
  final String withoutFragment = substringBefore(url, '#', url);
  try {
    final Uri uri = Uri.parse(withoutFragment);
    if ((uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      return uri.origin;
    }
  } catch (_) {}
  final String base = substringBefore(
    withoutFragment,
    '?',
  ).replaceFirst(RegExp(r'/+$'), '');
  if (base.startsWith('http')) {
    final String withoutPath = substringAfter(base, '://');
    final String hostPart = substringBefore(withoutPath, '/', withoutPath);
    final String scheme = base.startsWith('https') ? 'https' : 'http';
    if (hostPart.isNotEmpty) {
      return '$scheme://$hostPart';
    }
  }
  return _defaultOrigin;
}

String _extractRefererHost(String referer, String embedOrigin) {
  final Uri? refererUri = Uri.tryParse(referer);
  if (refererUri != null && refererUri.host.isNotEmpty) {
    return refererUri.host;
  }
  return Uri.tryParse(embedOrigin)?.host ?? '';
}

String _buildApiUrl(String origin, String id, String refererHost) {
  try {
    final Uri base = Uri.parse(origin);
    if (base.host.isNotEmpty) {
      return base
          .replace(
            path: '/api/v1/video',
            queryParameters: {
              'id': id,
              'w': '1920',
              'h': '1080',
              if (refererHost.isNotEmpty) 'r': refererHost,
            },
          )
          .toString();
    }
  } catch (_) {}
  final String refererParam = refererHost.isNotEmpty
      ? '&r=${Uri.encodeQueryComponent(refererHost)}'
      : '';
  return '$origin/api/v1/video?id=${Uri.encodeQueryComponent(id)}'
      '&w=1920&h=1080$refererParam';
}

String? _decryptIfNeeded(String raw) {
  String trimmed = raw.trim();
  if (trimmed.length >= 2 && trimmed.startsWith('"') && trimmed.endsWith('"')) {
    trimmed = trimmed.substring(1, trimmed.length - 1);
  }
  if (trimmed.startsWith('{')) {
    return trimmed;
  }
  try {
    if (RegExp(r'^[0-9a-fA-F]+$').hasMatch(trimmed) && trimmed.length.isEven) {
      return _decryptHex(trimmed);
    }
    final Object? element = tryJsonDecode(trimmed);
    if (element is Map) {
      for (final String key in const ['data', 'payload', 'result']) {
        final String? hexField = _primitiveString(element[key])?.trim();
        if (hexField != null &&
            hexField.isNotEmpty &&
            RegExp(r'^[0-9a-fA-F]+$').hasMatch(hexField)) {
          return _decryptHex(hexField);
        }
      }
    }
  } catch (_) {
    return null;
  }
  return null;
}

String _decryptHex(String hex) {
  try {
    return aesCbcDecryptBase64(
      base64.encode(hexToBytes(hex)),
      utf8.encode(_key),
      utf8.encode(_iv),
    );
  } catch (_) {
    return '';
  }
}

List<String> _buildCandidates(String jsonStr, String embedOrigin) {
  final Object? parsed = tryJsonDecode(jsonStr);
  if (parsed is! Map) {
    return const [];
  }
  final Map<Object?, Object?> root = parsed.cast<Object?, Object?>();
  final Map<Object?, Object?>? streamingConfig = _toJsonObject(
    root['streamingConfig'],
  );
  final List<String> order = [];
  final Object? orderRaw = streamingConfig?['order'];
  if (orderRaw is List) {
    for (final Object? item in orderRaw) {
      final String? value = _primitiveString(item);
      if (value != null) {
        order.add(value);
      }
    }
  }
  final Map<String, _Adjust> adjustMap = {};
  final Object? adjustRaw = streamingConfig?['adjust'];
  if (adjustRaw is Map) {
    for (final MapEntry<Object?, Object?> entry in adjustRaw.entries) {
      if (entry.key == null) {
        continue;
      }
      final Map<Object?, Object?>? obj = _toJsonObject(entry.value);
      if (obj == null) {
        continue;
      }
      bool disabled = false;
      final Object? disabledRaw = obj['disabled'];
      if (disabledRaw is bool) {
        disabled = disabledRaw;
      }
      final String? domain = _primitiveString(obj['domain']);
      final Map<String, String> params = {};
      final Object? paramsRaw = obj['params'];
      if (paramsRaw is Map) {
        for (final MapEntry<Object?, Object?> p in paramsRaw.entries) {
          if (p.key == null) {
            continue;
          }
          final String value = _primitiveString(p.value) ?? '';
          if (value.isNotEmpty) {
            params[p.key.toString()] = value;
          }
        }
      }
      adjustMap[entry.key.toString()] = _Adjust(
        disabled: disabled,
        domain: domain,
        params: params,
      );
    }
  }
  _Pk? pk;
  final Map<Object?, Object?>? pkObj = _toJsonObject(root['pk'] ?? root['PK']);
  if (pkObj != null) {
    pk = _Pk(
      k: _primitiveString(pkObj['k']),
      kx: _primitiveString(pkObj['kx']),
    );
  }
  final Map<String, String> sourceMap = {};
  for (final String key in const [
    'cf',
    'cfNative',
    'hlsVideoTiktok',
    'hlsVideoGoogle',
    'source',
  ]) {
    final String? value = _primitiveString(root[key]);
    if (value != null && value.trim().isNotEmpty) {
      sourceMap[key] = value;
    }
  }
  final List<String> namesInOrder = order.isNotEmpty
      ? order
      : sourceMap.keys.toList();
  if (namesInOrder.isEmpty && sourceMap.isEmpty) {
    final Map<String, String> fallback = {};
    for (final MapEntry<Object?, Object?> entry in root.entries) {
      if (entry.key == null) {
        continue;
      }
      final String? value = _primitiveString(entry.value);
      if (value == null || !value.startsWith('http')) {
        continue;
      }
      if (value.contains('/hls/') ||
          value.contains('.m3u8') ||
          value.contains('/v4/')) {
        fallback[entry.key.toString()] = value;
      }
    }
    if (fallback.isEmpty) {
      return const [];
    }
    return _buildUrlsFromMap(
      fallback,
      adjustMap,
      pk,
      embedOrigin,
      fallback.keys.toList(),
    );
  }
  return _buildUrlsFromMap(sourceMap, adjustMap, pk, embedOrigin, namesInOrder);
}

List<String> _buildUrlsFromMap(
  Map<String, String> sourceMap,
  Map<String, _Adjust> adjustMap,
  _Pk? pk,
  String embedOrigin,
  List<String> order,
) {
  final List<String> result = [];
  for (final String name in order) {
    final String? rawUrl = sourceMap[name];
    if (rawUrl == null || rawUrl.trim().isEmpty) {
      continue;
    }
    final _Adjust? adj = adjustMap[name];
    if (adj != null && adj.disabled) {
      continue;
    }
    String url = rawUrl;
    if (adj != null && adj.params.isNotEmpty) {
      url = _appendParams(url, adj.params);
    }
    final String? domain = adj?.domain;
    if (domain != null && url.contains('/hls/')) {
      url = url.replaceAll('/hls/', '/hlsmod/$domain/');
    }
    if (!url.startsWith('http')) {
      final String? resolved = absoluteUrl(url, embedOrigin);
      if (resolved == null) {
        continue;
      }
      url = resolved;
    }
    final _Pk? token = pk;
    if (url.contains('/v4/') &&
        token != null &&
        token.k != null &&
        token.k!.trim().isNotEmpty &&
        token.kx != null &&
        token.kx!.trim().isNotEmpty) {
      url = _appendParams(url, {'k': token.k!, 'kx': token.kx!});
    }
    final Uri? fixed = Uri.tryParse(url);
    if (fixed == null ||
        (fixed.scheme != 'http' && fixed.scheme != 'https') ||
        fixed.host.isEmpty) {
      continue;
    }
    result.add(fixed.toString());
  }
  return result.toSet().toList();
}

String _appendParams(String url, Map<String, String> params) {
  if (params.isEmpty) {
    return url;
  }
  try {
    final Uri? uri = Uri.tryParse(url);
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      final Map<String, dynamic> query = {
        for (final MapEntry<String, List<String>> entry
            in uri.queryParametersAll.entries)
          entry.key: List<String>.from(entry.value),
      };
      for (final MapEntry<String, String> entry in params.entries) {
        final dynamic existing = query[entry.key];
        if (existing == null) {
          query[entry.key] = entry.value;
        } else if (existing is List<String>) {
          existing.add(entry.value);
        } else {
          query[entry.key] = [existing.toString(), entry.value];
        }
      }
      return uri.replace(queryParameters: query).toString();
    }
  } catch (_) {}
  final String separator = url.contains('?') ? '&' : '?';
  final String suffix = params.entries
      .map((MapEntry<String, String> entry) => '${entry.key}=${entry.value}')
      .join('&');
  return '$url$separator$suffix';
}

Map<Object?, Object?>? _toJsonObject(Object? value) {
  if (value is Map) {
    return value.cast<Object?, Object?>();
  }
  if (value is String && value.startsWith('{')) {
    final Object? parsed = tryJsonDecode(value);
    if (parsed is Map) {
      return parsed.cast<Object?, Object?>();
    }
  }
  return null;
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

class _Adjust {
  const _Adjust({required this.disabled, this.domain, required this.params});

  final bool disabled;
  final String? domain;
  final Map<String, String> params;
}

class _Pk {
  const _Pk({this.k, this.kx});

  final String? k;
  final String? kx;
}
