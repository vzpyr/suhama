import '../core/enums.dart';
import '../core/models.dart';
import 'extension_models.dart';

ExtensionMetadata validateExtensionInspection(Object? rawDescriptor) {
  final Map<Object?, Object?> descriptor = _asMap(
    rawDescriptor,
    'extension metadata',
  );
  if (descriptor['validDefault'] != true) {
    throw const ExtensionException('default export must be an object');
  }
  final Map<Object?, Object?> fields = _asMap(
    descriptor['fields'],
    'extension metadata',
  );
  final int apiVersion = _requireNumberField(fields, 'apiVersion');
  if (apiVersion != 1) {
    throw const ExtensionException('apiVersion must be 1');
  }
  final String id = _requireStringField(fields, 'id');
  final String title = _requireStringField(fields, 'title').trim();
  final String version = _requireStringField(fields, 'version').trim();
  final int versionCode = _requireNumberField(fields, 'versionCode');
  if (versionCode <= 0) {
    throw const ExtensionException('versionCode must be a positive integer');
  }
  final String domainName = _requireStringField(fields, 'domain');
  final MediaDomain? domain = mediaDomainFromName(domainName);
  if (domain == null) {
    throw const ExtensionException(
      'domain must be anime, tv, manga, or novels',
    );
  }
  final String? iconUrl = _optionalStringField(fields, 'iconUrl');
  final String? language = _optionalStringField(fields, 'language');
  final String? description = _optionalStringField(fields, 'description');
  final bool nsfw = _optionalBoolField(fields, 'nsfw');
  final List<ExtensionListInfo> lists = _validateLists(descriptor['lists']);

  final Map<Object?, Object?> methods = _asMap(
    descriptor['methods'],
    'extension methods',
  );
  final List<String> required = switch (domain) {
    MediaDomain.anime ||
    MediaDomain.tv => const ['search', 'details', 'streams'],
    MediaDomain.manga => const ['search', 'details', 'pages'],
    MediaDomain.novels => const ['search', 'details', 'chapter'],
  };
  for (final String method in required) {
    if (methods[method] != true) {
      throw ExtensionException('missing required method $method');
    }
  }

  return ExtensionMetadata(
    apiVersion: apiVersion,
    id: id,
    title: title,
    version: version,
    versionCode: versionCode,
    domain: domain,
    iconUrl: iconUrl,
    language: language,
    description: description,
    nsfw: nsfw,
    lists: List<ExtensionListInfo>.unmodifiable(lists),
  );
}

int _requireNumberField(Map<Object?, Object?> fields, String name) {
  final Map<Object?, Object?> field = _asMap(
    fields[name],
    'metadata field $name',
  );
  if (field['present'] != true) {
    throw ExtensionException('$name is required');
  }
  final Object? value = field['value'];
  if (value is! int) {
    throw ExtensionException(
      name == 'versionCode'
          ? 'versionCode must be a positive integer'
          : '$name must be 1',
    );
  }
  return value;
}

String _requireStringField(Map<Object?, Object?> fields, String name) {
  final Map<Object?, Object?> field = _asMap(
    fields[name],
    'metadata field $name',
  );
  if (field['present'] != true) {
    throw ExtensionException('$name is required');
  }
  final Object? value = field['value'];
  if (value is! String || value.trim().isEmpty) {
    throw ExtensionException('$name must be a non-empty string');
  }
  return value;
}

String? _optionalStringField(Map<Object?, Object?> fields, String name) {
  final Object? rawField = fields[name];
  if (rawField == null) {
    return null;
  }
  final Map<Object?, Object?> field = _asMap(rawField, 'metadata field $name');
  if (field['present'] != true) {
    return null;
  }
  final Object? value = field['value'];
  if (value is! String) {
    throw ExtensionException('$name must be a string');
  }
  final String trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

bool _optionalBoolField(Map<Object?, Object?> fields, String name) {
  final Object? rawField = fields[name];
  if (rawField == null) {
    return false;
  }
  final Map<Object?, Object?> field = _asMap(rawField, 'metadata field $name');
  if (field['present'] != true) {
    return false;
  }
  final Object? value = field['value'];
  if (value is! bool) {
    throw ExtensionException('$name must be a boolean');
  }
  return value;
}

List<ExtensionListInfo> _validateLists(Object? rawLists) {
  if (rawLists == null) {
    return const [];
  }
  final Map<Object?, Object?> lists = _asMap(rawLists, 'extension lists');
  if (lists['present'] != true) {
    return const [];
  }
  if (lists['valid'] != true) {
    final Object? error = lists['error'];
    throw ExtensionException(
      error is String && error.trim().isNotEmpty
          ? error.trim()
          : 'lists must be an array',
    );
  }
  final Object? itemsRaw = lists['items'];
  if (itemsRaw is! List) {
    throw const ExtensionException('lists must be an array');
  }
  final List<ExtensionListInfo> result = [];
  final Set<String> seenIds = {};
  for (final Object? rawItem in itemsRaw) {
    final Map<Object?, Object?> item = _asMap(rawItem, 'list entry');
    if (item['ok'] != true) {
      throw const ExtensionException('list entry must be an object');
    }
    final Object? idRaw = item['id'];
    if (idRaw is! String || idRaw.trim().isEmpty) {
      throw const ExtensionException('list id must be a non-empty string');
    }
    final String id = idRaw.trim();
    if (!seenIds.add(id)) {
      throw ExtensionException('duplicate list id $id');
    }
    final Object? titleRaw = item['title'];
    if (titleRaw is! String || titleRaw.trim().isEmpty) {
      throw const ExtensionException('list title must be a non-empty string');
    }
    if (item['fetchFn'] != true) {
      throw const ExtensionException('list fetch must be a function');
    }
    result.add(ExtensionListInfo(id: id, title: titleRaw.trim()));
  }
  return result;
}

ExtensionPagedResult parsePagedResult(
  Object? raw, {
  String context = 'search',
}) {
  final Map<Object?, Object?> map = _asMap(raw, '$context result');
  final Object? itemsRaw = map['items'];
  if (itemsRaw is! List) {
    throw ExtensionException('invalid $context result: items must be an array');
  }
  final List<ExtensionMediaItem> items = [
    for (final Object? item in itemsRaw)
      _parseMediaItem(item, context: context),
  ];
  bool hasMore = false;
  if (map.containsKey('hasMore')) {
    final Object? rawHasMore = map['hasMore'];
    if (rawHasMore is! bool) {
      throw ExtensionException(
        'invalid $context result: hasMore must be a boolean',
      );
    }
    hasMore = rawHasMore;
  }
  return ExtensionPagedResult(items: items, hasMore: hasMore);
}

ExtensionMediaItem _parseMediaItem(Object? raw, {required String context}) {
  final Map<Object?, Object?> map = _asMap(raw, '$context item');
  final String id = _requireResultString(map, 'id', '$context item');
  final String title = _requireResultString(map, 'title', '$context item');
  return ExtensionMediaItem(
    id: id,
    title: title,
    coverUrl: _optionalResultString(map, 'coverUrl', '$context item'),
    bannerUrl: _optionalResultString(map, 'bannerUrl', '$context item'),
    description: _optionalResultString(map, 'description', '$context item'),
  );
}

ExtensionDetail parseDetailResult(Object? raw) {
  final Map<Object?, Object?> map = _asMap(raw, 'details result');
  final String id = _requireResultString(map, 'id', 'details result');
  final String title = _requireResultString(map, 'title', 'details result');
  final Object? entriesRaw = map['entries'];
  if (entriesRaw is! List) {
    throw const ExtensionException(
      'invalid details result: entries must be an array',
    );
  }
  final List<ExtensionEntry> entries = [
    for (final Object? entry in entriesRaw) _parseEntry(entry),
  ];
  final List<String> genres = [];
  final Object? genresRaw = map['genres'];
  if (genresRaw != null) {
    if (genresRaw is! List) {
      throw const ExtensionException(
        'invalid details result: genres must be an array',
      );
    }
    for (final Object? genre in genresRaw) {
      if (genre is! String) {
        throw const ExtensionException(
          'invalid details result: genres must contain strings',
        );
      }
      genres.add(genre);
    }
  }
  final Object? scoreRaw = map['score'];
  double? score;
  if (scoreRaw != null) {
    if (scoreRaw is! num || !scoreRaw.isFinite) {
      throw const ExtensionException(
        'invalid details result: score must be a number',
      );
    }
    score = scoreRaw.toDouble();
  }
  return ExtensionDetail(
    id: id,
    title: title,
    coverUrl: _optionalResultString(map, 'coverUrl', 'details result'),
    bannerUrl: _optionalResultString(map, 'bannerUrl', 'details result'),
    description: _optionalResultString(map, 'description', 'details result'),
    genres: genres,
    status: _optionalResultString(map, 'status', 'details result'),
    year: _optionalResultInt(map, 'year', 'details result'),
    score: score,
    entries: entries,
  );
}

ExtensionEntry _parseEntry(Object? raw) {
  final Map<Object?, Object?> map = _asMap(raw, 'entry');
  final String id = _requireResultString(map, 'id', 'entry');
  final String title = _requireResultString(map, 'title', 'entry');
  final Object? airDateRaw = map['airDate'];
  DateTime? airDate;
  if (airDateRaw != null) {
    if (airDateRaw is! String) {
      throw const ExtensionException('invalid entry: airDate must be a string');
    }
    airDate = DateTime.tryParse(airDateRaw.trim());
  }
  return ExtensionEntry(
    id: id,
    title: title,
    number: _optionalResultInt(map, 'number', 'entry'),
    season: _optionalResultInt(map, 'season', 'entry'),
    description: _optionalResultString(map, 'description', 'entry'),
    thumbnailUrl: _optionalResultString(map, 'thumbnailUrl', 'entry'),
    airDate: airDate,
    isAired: _optionalResultBool(map, 'isAired', 'entry', fallback: true),
  );
}

ExtensionVideoContent parseVideoContent(Object? raw) {
  final Map<Object?, Object?> map = _asMap(raw, 'streams result');
  final Object? sourcesRaw = map['sources'];
  if (sourcesRaw is! List) {
    throw const ExtensionException(
      'invalid streams result: sources must be an array',
    );
  }
  final List<ExtensionStreamSource> sources = [];
  for (final Object? sourceRaw in sourcesRaw) {
    final Map<Object?, Object?> source = _asMap(sourceRaw, 'stream source');
    final String url = _requireAbsoluteHttpUrl(source['url'], 'stream source');
    sources.add(
      ExtensionStreamSource(
        url: url,
        label: _optionalResultString(source, 'label', 'stream source'),
        hoster: _optionalResultString(source, 'hoster', 'stream source'),
        quality: _optionalResultString(source, 'quality', 'stream source'),
        headers: _parseHeaders(source['headers'], 'stream source'),
      ),
    );
  }
  final List<ExternalSubtitle> subtitles = [];
  final Object? subtitlesRaw = map['subtitles'];
  if (subtitlesRaw != null) {
    if (subtitlesRaw is! List) {
      throw const ExtensionException(
        'invalid streams result: subtitles must be an array',
      );
    }
    for (int i = 0; i < subtitlesRaw.length; i++) {
      final Map<Object?, Object?> subtitle = _asMap(
        subtitlesRaw[i],
        'subtitle',
      );
      final String url = _requireAbsoluteHttpUrl(subtitle['url'], 'subtitle');
      final String? language = _optionalResultString(
        subtitle,
        'language',
        'subtitle',
      );
      final String? label = _optionalResultString(
        subtitle,
        'label',
        'subtitle',
      );
      subtitles.add(
        ExternalSubtitle(
          label: label ?? language ?? 'Subtitle ${i + 1}',
          url: url,
          language: language,
        ),
      );
    }
  }
  return ExtensionVideoContent(sources: sources, subtitles: subtitles);
}

ExtensionMangaContent parseMangaContent(Object? raw) {
  final Map<Object?, Object?> map = _asMap(raw, 'pages result');
  final Object? pagesRaw = map['pages'];
  if (pagesRaw is! List) {
    throw const ExtensionException(
      'invalid pages result: pages must be an array',
    );
  }
  final List<ExtensionPage> pages = [];
  for (final Object? pageRaw in pagesRaw) {
    final Map<Object?, Object?> page = _asMap(pageRaw, 'manga page');
    pages.add(
      ExtensionPage(
        url: _requireAbsoluteHttpUrl(page['url'], 'manga page'),
        headers: _parseHeaders(page['headers'], 'manga page'),
      ),
    );
  }
  return ExtensionMangaContent(pages: pages);
}

ExtensionChapterContent parseChapterContent(Object? raw) {
  final Map<Object?, Object?> map = _asMap(raw, 'chapter result');
  final Object? content = map['content'];
  if (content is! String) {
    throw const ExtensionException(
      'invalid chapter result: content must be a string',
    );
  }
  return ExtensionChapterContent(
    content: content,
    title: _optionalResultString(map, 'title', 'chapter result'),
  );
}

Map<String, String> _parseHeaders(Object? raw, String context) {
  if (raw == null) {
    return const {};
  }
  final Map<Object?, Object?> map = _asMap(raw, '$context headers');
  final Map<String, String> headers = {};
  for (final MapEntry<Object?, Object?> entry in map.entries) {
    final Object? key = entry.key;
    final Object? value = entry.value;
    if (key is! String || key.trim().isEmpty || value is! String) {
      throw ExtensionException(
        'invalid $context: headers must map strings to strings',
      );
    }
    headers[key.trim()] = value;
  }
  return headers;
}

String _requireAbsoluteHttpUrl(Object? raw, String context) {
  if (raw is! String || raw.trim().isEmpty) {
    throw ExtensionException('invalid $context: url must be a string');
  }
  final String trimmed = raw.trim();
  final Uri? uri = Uri.tryParse(trimmed);
  if (uri == null ||
      !uri.isAbsolute ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    throw ExtensionException(
      'invalid $context: url must be an absolute http or https URL',
    );
  }
  return trimmed;
}

String _requireResultString(
  Map<Object?, Object?> map,
  String key,
  String context,
) {
  final Object? value = map[key];
  if (value is! String || value.trim().isEmpty) {
    throw ExtensionException(
      'invalid $context: $key must be a non-empty string',
    );
  }
  return value;
}

String? _optionalResultString(
  Map<Object?, Object?> map,
  String key,
  String context,
) {
  final Object? value = map[key];
  if (value == null) {
    return null;
  }
  if (value is! String) {
    throw ExtensionException('invalid $context: $key must be a string');
  }
  return value;
}

int? _optionalResultInt(Map<Object?, Object?> map, String key, String context) {
  final Object? value = map[key];
  if (value == null) {
    return null;
  }
  if (value is! int) {
    throw ExtensionException('invalid $context: $key must be an integer');
  }
  return value;
}

bool _optionalResultBool(
  Map<Object?, Object?> map,
  String key,
  String context, {
  required bool fallback,
}) {
  final Object? value = map[key];
  if (value == null) {
    return fallback;
  }
  if (value is! bool) {
    throw ExtensionException('invalid $context: $key must be a boolean');
  }
  return value;
}

Map<Object?, Object?> _asMap(Object? raw, String context) {
  if (raw is! Map) {
    throw ExtensionException('invalid $context: expected an object');
  }
  return raw;
}
