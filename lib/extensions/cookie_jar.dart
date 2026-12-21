import 'dart:convert';
import 'dart:io';

class StoredCookie {
  const StoredCookie({
    required this.name,
    required this.value,
    required this.domain,
    required this.path,
    required this.hostOnly,
    this.expires,
    this.secure = false,
    this.httpOnly = false,
  });

  final String name;
  final String value;
  final String domain;
  final String path;
  final bool hostOnly;
  final DateTime? expires;
  final bool secure;
  final bool httpOnly;

  Map<String, Object?> toJson() => {
    'name': name,
    'value': value,
    'domain': domain,
    'path': path,
    'hostOnly': hostOnly,
    if (expires != null) 'expires': expires!.toUtc().millisecondsSinceEpoch,
    'secure': secure,
    'httpOnly': httpOnly,
  };

  static StoredCookie? fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final Object? name = raw['name'];
    final Object? value = raw['value'];
    final Object? domain = raw['domain'];
    final Object? path = raw['path'];
    final Object? hostOnly = raw['hostOnly'];
    final Object? expiresRaw = raw['expires'];
    final Object? secure = raw['secure'];
    final Object? httpOnly = raw['httpOnly'];
    if (name is! String ||
        value is! String ||
        domain is! String ||
        path is! String ||
        hostOnly is! bool) {
      return null;
    }
    final DateTime? expires = expiresRaw is int
        ? DateTime.fromMillisecondsSinceEpoch(expiresRaw, isUtc: true)
        : null;
    return StoredCookie(
      name: name,
      value: value,
      domain: domain,
      path: path,
      hostOnly: hostOnly,
      expires: expires,
      secure: secure is bool ? secure : false,
      httpOnly: httpOnly is bool ? httpOnly : false,
    );
  }
}

class CookieJar {
  CookieJar({this.storagePath});

  final String? storagePath;
  final List<StoredCookie> _cookies = [];

  List<StoredCookie> get cookies => List<StoredCookie>.unmodifiable(_cookies);

  Future<void> load() async {
    _cookies.clear();
    final String? path = storagePath;
    if (path == null) {
      return;
    }
    final File file = File(path);
    if (!await file.exists()) {
      return;
    }
    try {
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) {
        return;
      }
      for (final Object? raw in decoded) {
        final StoredCookie? cookie = StoredCookie.fromJson(raw);
        if (cookie != null) {
          _cookies.add(cookie);
        }
      }
    } catch (_) {
      _cookies.clear();
    }
  }

  Future<void> save() async {
    final String? path = storagePath;
    if (path == null) {
      return;
    }
    final File file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode([for (final StoredCookie cookie in _cookies) cookie.toJson()]),
      flush: true,
    );
  }

  String headerFor(Uri uri) {
    final DateTime now = DateTime.now().toUtc();
    _cookies.removeWhere(
      (StoredCookie cookie) =>
          cookie.expires != null && !cookie.expires!.isAfter(now),
    );
    final String host = uri.host.toLowerCase();
    final String requestPath = uri.path.isEmpty ? '/' : uri.path;
    final bool isSecure = uri.scheme.toLowerCase() == 'https';
    final List<StoredCookie> matching = _cookies.where((StoredCookie cookie) {
      if (cookie.secure && !isSecure) {
        return false;
      }
      if (!_domainMatches(cookie, host)) {
        return false;
      }
      return _pathMatches(cookie.path, requestPath);
    }).toList();
    matching.sort(
      (StoredCookie a, StoredCookie b) =>
          b.path.length.compareTo(a.path.length),
    );
    return matching
        .map((StoredCookie cookie) => '${cookie.name}=${cookie.value}')
        .join('; ');
  }

  void storeFromResponse(Uri requestUri, Iterable<String> setCookieHeaders) {
    final DateTime now = DateTime.now().toUtc();
    for (final String header in setCookieHeaders) {
      final StoredCookie? parsed = _parseSetCookie(header, requestUri, now);
      if (parsed == null) {
        continue;
      }
      _cookies.removeWhere(
        (StoredCookie cookie) =>
            cookie.name == parsed.name &&
            cookie.domain == parsed.domain &&
            cookie.path == parsed.path,
      );
      final DateTime? expires = parsed.expires;
      if (expires == null || expires.isAfter(now)) {
        _cookies.add(parsed);
      }
    }
    _cookies.removeWhere(
      (StoredCookie cookie) =>
          cookie.expires != null && !cookie.expires!.isAfter(now),
    );
  }

  StoredCookie? _parseSetCookie(String header, Uri requestUri, DateTime now) {
    final List<String> segments = header.split(';');
    if (segments.isEmpty) {
      return null;
    }
    final String pair = segments.first.trim();
    final int equalsIndex = pair.indexOf('=');
    if (equalsIndex <= 0) {
      return null;
    }
    final String name = pair.substring(0, equalsIndex).trim();
    String value = pair.substring(equalsIndex + 1).trim();
    if (name.isEmpty) {
      return null;
    }
    if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
      value = value.substring(1, value.length - 1);
    }

    String? domainAttr;
    String? pathAttr;
    DateTime? expires;
    int? maxAge;
    bool secure = false;
    bool httpOnly = false;

    for (final String segment in segments.skip(1)) {
      final String trimmed = segment.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final int attrEquals = trimmed.indexOf('=');
      final String attrName =
          (attrEquals >= 0 ? trimmed.substring(0, attrEquals) : trimmed)
              .trim()
              .toLowerCase();
      final String attrValue = attrEquals >= 0
          ? trimmed.substring(attrEquals + 1).trim()
          : '';
      switch (attrName) {
        case 'domain':
          if (attrValue.isNotEmpty) {
            domainAttr = attrValue.startsWith('.')
                ? attrValue.substring(1).toLowerCase()
                : attrValue.toLowerCase();
          }
        case 'path':
          if (attrValue.startsWith('/')) {
            pathAttr = attrValue;
          }
        case 'expires':
          try {
            expires = HttpDate.parse(attrValue).toUtc();
          } catch (_) {}
        case 'max-age':
          final int? parsed = int.tryParse(attrValue);
          if (parsed != null) {
            maxAge = parsed;
          }
        case 'secure':
          secure = true;
        case 'httponly':
          httpOnly = true;
      }
    }

    final String requestHost = requestUri.host.toLowerCase();
    final bool hostOnly = domainAttr == null || domainAttr.isEmpty;
    final String domain = hostOnly ? requestHost : domainAttr;
    if (domain.isEmpty) {
      return null;
    }
    if (!hostOnly &&
        requestHost != domain &&
        !requestHost.endsWith('.$domain')) {
      return null;
    }

    final String path = pathAttr ?? _defaultPath(requestUri.path);
    DateTime? effectiveExpires;
    if (maxAge != null) {
      effectiveExpires = maxAge <= 0
          ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
          : now.add(Duration(seconds: maxAge));
    } else if (expires != null) {
      effectiveExpires = expires;
    }

    return StoredCookie(
      name: name,
      value: value,
      domain: domain,
      path: path,
      hostOnly: hostOnly,
      expires: effectiveExpires,
      secure: secure,
      httpOnly: httpOnly,
    );
  }

  bool _domainMatches(StoredCookie cookie, String host) {
    if (cookie.hostOnly) {
      return host == cookie.domain;
    }
    return host == cookie.domain || host.endsWith('.${cookie.domain}');
  }

  bool _pathMatches(String cookiePath, String requestPath) {
    if (cookiePath.isEmpty || cookiePath == requestPath) {
      return true;
    }
    if (!requestPath.startsWith(cookiePath)) {
      return false;
    }
    if (cookiePath.endsWith('/')) {
      return true;
    }
    return requestPath.length > cookiePath.length &&
        requestPath[cookiePath.length] == '/';
  }

  String _defaultPath(String requestPath) {
    if (requestPath.isEmpty || !requestPath.startsWith('/')) {
      return '/';
    }
    final int lastSlash = requestPath.lastIndexOf('/');
    if (lastSlash <= 0) {
      return '/';
    }
    return requestPath.substring(0, lastSlash);
  }
}
