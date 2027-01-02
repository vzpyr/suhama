import '../core/enums.dart';
import 'extension_models.dart';
import 'mangayomi_translator.dart';

enum ExtensionFormat {
  suhama,
  mangayomi;

  static ExtensionFormat? fromName(String? value) {
    for (final ExtensionFormat format in ExtensionFormat.values) {
      if (format.name == value) {
        return format;
      }
    }
    return null;
  }
}

enum ExtensionRepoKind {
  suhama,
  mangayomi;

  static ExtensionRepoKind? fromName(String? value) {
    for (final ExtensionRepoKind kind in ExtensionRepoKind.values) {
      if (kind.name == value) {
        return kind;
      }
    }
    return null;
  }
}

final RegExp _sha256Pattern = RegExp(r'^[0-9a-fA-F]{64}$');

bool isMangayomiExtensionId(String id) => id.startsWith('mangayomi.');

String validateRepoUrl(String raw) {
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const FormatException('Enter a repository URL');
  }
  final Uri? uri = Uri.tryParse(trimmed);
  if (uri == null ||
      !uri.isAbsolute ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    throw const FormatException('Enter a valid http or https URL');
  }
  return trimmed;
}

String resolveRepoAssetUrl(
  String raw, {
  required Uri baseUri,
  required bool allowEmpty,
  required String fieldName,
}) {
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) {
    if (allowEmpty) {
      return '';
    }
    throw FormatException('$fieldName is required');
  }
  final Uri? parsed = Uri.tryParse(trimmed);
  if (parsed == null) {
    throw FormatException('Invalid $fieldName');
  }
  final Uri resolved = parsed.isAbsolute ? parsed : baseUri.resolveUri(parsed);
  if (!resolved.isAbsolute ||
      (resolved.scheme != 'http' && resolved.scheme != 'https') ||
      resolved.host.isEmpty) {
    throw FormatException('$fieldName must resolve to an http or https URL');
  }
  return resolved.toString();
}

String deriveMangayomiRepoName(Uri uri) {
  final String host = uri.host.toLowerCase();
  final List<String> segments = uri.pathSegments
      .where((String s) => s.trim().isNotEmpty)
      .toList(growable: false);
  if ((host == 'raw.githubusercontent.com' || host == 'github.com') &&
      segments.length >= 2) {
    return '${segments[0]}/${segments[1]}';
  }
  if (segments.length >= 2) {
    return '${segments[0]}/${segments[1]}';
  }
  return uri.host;
}

class ExtensionRepoEntry {
  const ExtensionRepoEntry({
    required this.apiVersion,
    required this.id,
    this.rawId,
    required this.title,
    required this.version,
    required this.versionCode,
    required this.domain,
    required this.format,
    required this.url,
    required this.iconUrl,
    required this.language,
    required this.description,
    required this.nsfw,
    this.sha256,
    required this.repoUrl,
    required this.repoName,
  });

  final int apiVersion;
  final String id;
  final String? rawId;
  final String title;
  final String version;
  final int versionCode;
  final MediaDomain domain;
  final ExtensionFormat format;
  final String url;
  final String iconUrl;
  final String language;
  final String description;
  final bool nsfw;
  final String? sha256;
  final String repoUrl;
  final String repoName;

  bool get isMangayomi => format == ExtensionFormat.mangayomi;

  Map<String, Object?> toJson() => {
    'apiVersion': apiVersion,
    'id': id,
    if (rawId != null) 'rawId': rawId,
    'title': title,
    'version': version,
    'versionCode': versionCode,
    'domain': domain.name,
    'format': format.name,
    'url': url,
    'iconUrl': iconUrl,
    'language': language,
    'description': description,
    'nsfw': nsfw,
    if (sha256 != null) 'sha256': sha256,
    'repoUrl': repoUrl,
    'repoName': repoName,
  };

  static ExtensionRepoEntry fromJson(Map<String, Object?> json) {
    final Object? apiVersion = json['apiVersion'];
    final Object? id = json['id'];
    final Object? rawId = json['rawId'];
    final Object? title = json['title'];
    final Object? version = json['version'];
    final Object? versionCode = json['versionCode'];
    final MediaDomain? domain = mediaDomainFromName(json['domain'] as String?);
    final ExtensionFormat? format = ExtensionFormat.fromName(
      json['format'] as String?,
    );
    final Object? url = json['url'];
    final Object? iconUrl = json['iconUrl'];
    final Object? language = json['language'];
    final Object? description = json['description'];
    final Object? nsfw = json['nsfw'];
    final Object? sha256 = json['sha256'];
    final Object? repoUrl = json['repoUrl'];
    final Object? repoName = json['repoName'];

    if (apiVersion is! int ||
        apiVersion < 1 ||
        id is! String ||
        id.trim().isEmpty ||
        title is! String ||
        title.trim().isEmpty ||
        version is! String ||
        version.trim().isEmpty ||
        versionCode is! int ||
        versionCode <= 0 ||
        domain == null ||
        format == null ||
        url is! String ||
        url.trim().isEmpty ||
        iconUrl is! String ||
        language is! String ||
        description is! String ||
        nsfw is! bool ||
        repoUrl is! String ||
        repoUrl.trim().isEmpty ||
        repoName is! String ||
        repoName.trim().isEmpty) {
      throw const FormatException('Invalid cached extension entry');
    }
    if (rawId != null && rawId is! String) {
      throw const FormatException('Invalid cached extension rawId');
    }
    String? normalizedSha;
    if (sha256 != null) {
      if (sha256 is! String) {
        throw const FormatException('Invalid cached extension sha256');
      }
      final String trimmed = sha256.trim().toLowerCase();
      if (trimmed.isNotEmpty) {
        if (!_sha256Pattern.hasMatch(trimmed)) {
          throw const FormatException('Invalid cached extension sha256');
        }
        normalizedSha = trimmed;
      }
    }
    return ExtensionRepoEntry(
      apiVersion: apiVersion,
      id: id,
      rawId: rawId as String?,
      title: title,
      version: version,
      versionCode: versionCode,
      domain: domain,
      format: format,
      url: url,
      iconUrl: iconUrl,
      language: language,
      description: description,
      nsfw: nsfw,
      sha256: normalizedSha,
      repoUrl: repoUrl,
      repoName: repoName,
    );
  }
}

class ExtensionRepoManifest {
  const ExtensionRepoManifest({
    required this.kind,
    required this.name,
    required this.description,
    required this.iconUrl,
    required this.entries,
  });

  final ExtensionRepoKind kind;
  final String name;
  final String description;
  final String iconUrl;
  final List<ExtensionRepoEntry> entries;

  static ExtensionRepoManifest parse(
    Object? raw, {
    required String repoUrl,
    required Uri baseUri,
  }) {
    if (raw is Map) {
      return _parseSuhamaManifest(
        raw.map((Object? k, Object? v) => MapEntry('$k', v)),
        repoUrl: repoUrl,
        baseUri: baseUri,
      );
    }
    if (raw is List) {
      return _parseMangayomiManifest(raw, repoUrl: repoUrl, baseUri: baseUri);
    }
    throw const FormatException('Repository JSON must be an object or array');
  }

  static ExtensionRepoManifest _parseSuhamaManifest(
    Map<String, Object?> json, {
    required String repoUrl,
    required Uri baseUri,
  }) {
    final Object? schemaVersion = json['schemaVersion'];
    if (schemaVersion is! int || schemaVersion != 1) {
      throw const FormatException('schemaVersion must be 1');
    }
    final String name = _requireNonEmptyString(json, 'name');
    final String description = _requireString(json, 'description');
    final String iconUrlRaw = _requireString(json, 'iconUrl');
    final String iconUrl = resolveRepoAssetUrl(
      iconUrlRaw,
      baseUri: baseUri,
      allowEmpty: true,
      fieldName: 'iconUrl',
    );
    final Object? extensionsRaw = json['extensions'];
    if (extensionsRaw is! Map) {
      throw const FormatException('extensions must be an object');
    }
    final Map<String, Object?> extensionsMap = extensionsRaw.map(
      (Object? k, Object? v) => MapEntry('$k', v),
    );
    final List<ExtensionRepoEntry> entries = [];
    for (final MediaDomain domain in MediaDomain.values) {
      if (!extensionsMap.containsKey(domain.name)) {
        throw FormatException('extensions.${domain.name} is required');
      }
      final Object? listRaw = extensionsMap[domain.name];
      if (listRaw is! List) {
        throw FormatException('extensions.${domain.name} must be an array');
      }
      for (final Object? item in listRaw) {
        if (item is! Map) {
          throw FormatException(
            'entries in extensions.${domain.name} must be objects',
          );
        }
        entries.add(
          _parseSuhamaEntry(
            item.map((Object? k, Object? v) => MapEntry('$k', v)),
            domain: domain,
            repoUrl: repoUrl,
            repoName: name,
            baseUri: baseUri,
          ),
        );
      }
    }
    return ExtensionRepoManifest(
      kind: ExtensionRepoKind.suhama,
      name: name,
      description: description,
      iconUrl: iconUrl,
      entries: List<ExtensionRepoEntry>.unmodifiable(entries),
    );
  }

  static ExtensionRepoEntry _parseSuhamaEntry(
    Map<String, Object?> json, {
    required MediaDomain domain,
    required String repoUrl,
    required String repoName,
    required Uri baseUri,
  }) {
    final Object? apiVersion = json['apiVersion'];
    if (apiVersion is! int || apiVersion < 1) {
      throw const FormatException('apiVersion must be a positive integer');
    }
    final String id = _requireNonEmptyString(json, 'id');
    final String title = _requireNonEmptyString(json, 'title');
    final String version = _requireNonEmptyString(json, 'version');
    final Object? versionCode = json['versionCode'];
    if (versionCode is! int || versionCode <= 0) {
      throw const FormatException('versionCode must be a positive integer');
    }
    final String formatRaw = _requireNonEmptyString(json, 'format');
    final ExtensionFormat? format = ExtensionFormat.fromName(formatRaw);
    if (format == null) {
      throw const FormatException('format must be suhama or mangayomi');
    }
    final String urlRaw = _requireNonEmptyString(json, 'url');
    final String url = resolveRepoAssetUrl(
      urlRaw,
      baseUri: baseUri,
      allowEmpty: false,
      fieldName: 'url',
    );
    final String iconUrlRaw = _requireString(json, 'iconUrl');
    final String iconUrl = resolveRepoAssetUrl(
      iconUrlRaw,
      baseUri: baseUri,
      allowEmpty: true,
      fieldName: 'iconUrl',
    );
    final String language = _requireString(json, 'language').trim();
    final String description = _requireString(json, 'description');
    final Object? nsfw = json['nsfw'];
    if (nsfw is! bool) {
      throw const FormatException('nsfw must be a boolean');
    }
    String? sha256;
    if (json.containsKey('sha256') && json['sha256'] != null) {
      final Object? shaRaw = json['sha256'];
      if (shaRaw is! String) {
        throw const FormatException('sha256 must be a string');
      }
      final String trimmed = shaRaw.trim().toLowerCase();
      if (trimmed.isNotEmpty) {
        if (!_sha256Pattern.hasMatch(trimmed)) {
          throw const FormatException(
            'sha256 must be a 64-character hex digest',
          );
        }
        sha256 = trimmed;
      }
    }
    return ExtensionRepoEntry(
      apiVersion: apiVersion,
      id: id,
      rawId: null,
      title: title,
      version: version,
      versionCode: versionCode,
      domain: domain,
      format: format,
      url: url,
      iconUrl: iconUrl,
      language: language,
      description: description,
      nsfw: nsfw,
      sha256: sha256,
      repoUrl: repoUrl,
      repoName: repoName,
    );
  }

  static ExtensionRepoManifest _parseMangayomiManifest(
    List<Object?> items, {
    required String repoUrl,
    required Uri baseUri,
  }) {
    final String name = deriveMangayomiRepoName(baseUri);
    final List<ExtensionRepoEntry> entries = [];
    for (int i = 0; i < items.length; i++) {
      final Object? rawItem = items[i];
      if (rawItem is! Map) {
        continue;
      }
      final Map<String, Object?> item = rawItem.map(
        (Object? k, Object? v) => MapEntry('$k', v),
      );
      final Object? codeLang = item['sourceCodeLanguage'];
      final Object? urlRawObj = item['sourceCodeUrl'];
      if (urlRawObj is! String || urlRawObj.trim().isEmpty) {
        continue;
      }
      final String urlRaw = urlRawObj.trim();
      if (codeLang is num) {
        if (codeLang.toInt() != 1) {
          continue;
        }
      } else {
        final Uri? parsedUrl = Uri.tryParse(urlRaw);
        final String path = (parsedUrl?.path ?? urlRaw).toLowerCase();
        if (!path.endsWith('.js')) {
          continue;
        }
      }
      final String resolvedUrl;
      try {
        resolvedUrl = resolveRepoAssetUrl(
          urlRaw,
          baseUri: baseUri,
          allowEmpty: false,
          fieldName: 'sourceCodeUrl',
        );
      } catch (_) {
        continue;
      }
      final MediaDomain? domain = _domainFromMangayomiRepoItem(item);
      if (domain == null) {
        continue;
      }
      final Object? titleRaw = item['name'];
      if (titleRaw is! String || titleRaw.trim().isEmpty) {
        continue;
      }
      final String title = titleRaw.trim();
      final String? rawId = _readMangayomiId(item['id']);
      final String id = rawId != null && rawId.isNotEmpty
          ? 'mangayomi.$rawId'
          : 'mangayomi.${_slugify(title, 'source_$i')}';
      final Object? versionRaw = item['version'];
      final String version =
          versionRaw is String && versionRaw.trim().isNotEmpty
          ? versionRaw.trim()
          : '0.1.0';
      final int versionCode = parseMangayomiVersionCode(version);
      String iconUrl = '';
      final Object? iconRaw = item['iconUrl'];
      if (iconRaw is String && iconRaw.trim().isNotEmpty) {
        try {
          iconUrl = resolveRepoAssetUrl(
            iconRaw,
            baseUri: baseUri,
            allowEmpty: true,
            fieldName: 'iconUrl',
          );
        } catch (_) {
          iconUrl = '';
        }
      }
      final Object? langRaw = item['lang'];
      final String language = langRaw is String ? langRaw.trim() : '';
      final Object? notesRaw = item['notes'];
      final String description = notesRaw is String ? notesRaw.trim() : '';
      final bool nsfw = item['isNsfw'] == true;
      entries.add(
        ExtensionRepoEntry(
          apiVersion: 1,
          id: id,
          rawId: rawId,
          title: title,
          version: version,
          versionCode: versionCode,
          domain: domain,
          format: ExtensionFormat.mangayomi,
          url: resolvedUrl,
          iconUrl: iconUrl,
          language: language,
          description: description,
          nsfw: nsfw,
          sha256: null,
          repoUrl: repoUrl,
          repoName: name,
        ),
      );
    }
    if (entries.isEmpty) {
      throw const FormatException(
        'No supported JavaScript extensions found in Mangayomi repository',
      );
    }
    return ExtensionRepoManifest(
      kind: ExtensionRepoKind.mangayomi,
      name: name,
      description: '',
      iconUrl: '',
      entries: List<ExtensionRepoEntry>.unmodifiable(entries),
    );
  }
}

class ExtensionRepoRecord {
  const ExtensionRepoRecord({
    required this.url,
    required this.kind,
    required this.name,
    required this.description,
    required this.iconUrl,
    required this.entries,
    this.lastFetchedAt,
    this.lastError,
    this.updatedAt,
  });

  final String url;
  final ExtensionRepoKind kind;
  final String name;
  final String description;
  final String iconUrl;
  final List<ExtensionRepoEntry> entries;
  final DateTime? lastFetchedAt;
  final String? lastError;
  final DateTime? updatedAt;

  DateTime get effectiveUpdatedAt =>
      (updatedAt ??
              lastFetchedAt ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
          .toUtc();

  bool get isMangayomi => kind == ExtensionRepoKind.mangayomi;

  ExtensionRepoRecord copyWith({
    String? url,
    ExtensionRepoKind? kind,
    String? name,
    String? description,
    String? iconUrl,
    List<ExtensionRepoEntry>? entries,
    DateTime? lastFetchedAt,
    String? lastError,
    DateTime? updatedAt,
    bool clearError = false,
  }) {
    return ExtensionRepoRecord(
      url: url ?? this.url,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      description: description ?? this.description,
      iconUrl: iconUrl ?? this.iconUrl,
      entries: entries ?? this.entries,
      lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() => {
    'url': url,
    'kind': kind.name,
    'name': name,
    'description': description,
    'iconUrl': iconUrl,
    'entries': [for (final ExtensionRepoEntry entry in entries) entry.toJson()],
    if (lastFetchedAt != null)
      'lastFetchedAt': lastFetchedAt!.toUtc().toIso8601String(),
    if (lastError != null) 'lastError': lastError,
    'updatedAt': effectiveUpdatedAt.toIso8601String(),
  };

  static ExtensionRepoRecord fromJson(Map<String, Object?> json) {
    final Object? url = json['url'];
    final ExtensionRepoKind? kind = ExtensionRepoKind.fromName(
      json['kind'] as String?,
    );
    final Object? name = json['name'];
    final Object? description = json['description'];
    final Object? iconUrl = json['iconUrl'];
    final Object? entriesRaw = json['entries'];
    final Object? lastFetchedAtRaw = json['lastFetchedAt'];
    final Object? lastError = json['lastError'];
    if (url is! String ||
        url.trim().isEmpty ||
        kind == null ||
        name is! String ||
        name.trim().isEmpty ||
        description is! String ||
        iconUrl is! String ||
        entriesRaw is! List) {
      throw const FormatException('Invalid cached repository record');
    }
    final List<ExtensionRepoEntry> entries = [];
    for (final Object? rawEntry in entriesRaw) {
      if (rawEntry is Map) {
        entries.add(
          ExtensionRepoEntry.fromJson(
            rawEntry.map((Object? k, Object? v) => MapEntry('$k', v)),
          ),
        );
      }
    }
    DateTime? lastFetchedAt;
    if (lastFetchedAtRaw is String) {
      lastFetchedAt = DateTime.tryParse(lastFetchedAtRaw)?.toUtc();
    }
    DateTime? updatedAt;
    final Object? updatedAtRaw = json['updatedAt'];
    if (updatedAtRaw is String) {
      updatedAt = DateTime.tryParse(updatedAtRaw)?.toUtc();
    }
    return ExtensionRepoRecord(
      url: url,
      kind: kind,
      name: name,
      description: description,
      iconUrl: iconUrl,
      entries: List<ExtensionRepoEntry>.unmodifiable(entries),
      lastFetchedAt: lastFetchedAt,
      lastError: lastError is String ? lastError : null,
      updatedAt: updatedAt,
    );
  }
}

List<ExtensionRepoEntry> aggregateRepoEntries(List<ExtensionRepoRecord> repos) {
  final Map<String, ExtensionRepoEntry> bestById = {};
  for (final ExtensionRepoRecord repo in repos) {
    for (final ExtensionRepoEntry entry in repo.entries) {
      final ExtensionRepoEntry? existing = bestById[entry.id];
      if (existing == null || _shouldReplaceEntry(existing, entry)) {
        bestById[entry.id] = entry;
      }
    }
  }
  final List<ExtensionRepoEntry> entries = bestById.values.toList();
  entries.sort((ExtensionRepoEntry a, ExtensionRepoEntry b) {
    final int domainCompare = a.domain.index.compareTo(b.domain.index);
    if (domainCompare != 0) {
      return domainCompare;
    }
    final int titleCompare = a.title.toLowerCase().compareTo(
      b.title.toLowerCase(),
    );
    if (titleCompare != 0) {
      return titleCompare;
    }
    return a.id.compareTo(b.id);
  });
  return entries;
}

bool _shouldReplaceEntry(
  ExtensionRepoEntry existing,
  ExtensionRepoEntry candidate,
) {
  if (candidate.versionCode != existing.versionCode) {
    return candidate.versionCode > existing.versionCode;
  }
  if (existing.format != candidate.format) {
    return candidate.format == ExtensionFormat.suhama;
  }
  return false;
}

Map<String, ExtensionRepoEntry> computeAvailableUpdates({
  required List<ExtensionRecord> installed,
  required List<ExtensionRepoEntry> downloadable,
}) {
  final Map<String, ExtensionRepoEntry> remoteById = {
    for (final ExtensionRepoEntry entry in downloadable) entry.id: entry,
  };
  final Map<String, ExtensionRepoEntry> updates = {};
  for (final ExtensionRecord record in installed) {
    final ExtensionRepoEntry? remote = remoteById[record.metadata.id];
    if (remote != null &&
        remote.apiVersion == 1 &&
        remote.versionCode > record.metadata.versionCode) {
      updates[record.metadata.id] = remote;
    }
  }
  return updates;
}

String _requireNonEmptyString(Map<String, Object?> json, String key) {
  if (!json.containsKey(key)) {
    throw FormatException('$key is required');
  }
  final Object? value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$key must be a non-empty string');
  }
  return value.trim();
}

String _requireString(Map<String, Object?> json, String key) {
  if (!json.containsKey(key)) {
    throw FormatException('$key is required');
  }
  final Object? value = json[key];
  if (value is! String) {
    throw FormatException('$key must be a string');
  }
  return value;
}

MediaDomain? _domainFromMangayomiRepoItem(Map<String, Object?> item) {
  final Object? itemType = item['itemType'];
  if (itemType is num) {
    return switch (itemType.toInt()) {
      0 => MediaDomain.manga,
      1 => MediaDomain.anime,
      2 => MediaDomain.books,
      _ => null,
    };
  }
  if (item['isManga'] == true) {
    return MediaDomain.manga;
  }
  return null;
}

String? _readMangayomiId(Object? value) {
  if (value is int || value is num) {
    return value.toString();
  }
  if (value is String) {
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  return null;
}

String _slugify(String value, String fallback) {
  final String slug = value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return slug.isNotEmpty ? slug : fallback;
}
