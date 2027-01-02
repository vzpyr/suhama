import '../core/enums.dart';
import '../core/models.dart';

class ExtensionException implements Exception {
  const ExtensionException(this.message);

  final String message;

  @override
  String toString() => message;
}

String cleanExtensionError(Object error) {
  if (error is ExtensionException) {
    return _cleanMessage(error.message);
  }
  return _cleanMessage(error.toString());
}

String _cleanMessage(String raw) {
  String message = raw.trim();
  final int newline = message.indexOf('\n');
  if (newline >= 0) {
    message = message.substring(0, newline).trim();
  }
  message = message.replaceFirst(
    RegExp(
      r'^(?:Error|TypeError|RangeError|SyntaxError|ReferenceError|InternalError|Exception):\s*',
    ),
    '',
  );
  if (message.isEmpty) {
    return 'Extension failed';
  }
  return message;
}

MediaDomain? mediaDomainFromName(String? value) {
  for (final MediaDomain domain in MediaDomain.values) {
    if (domain.name == value) {
      return domain;
    }
  }
  return null;
}

class ExtensionListInfo {
  const ExtensionListInfo({required this.id, required this.title});

  final String id;
  final String title;

  Map<String, Object?> toJson() => {'id': id, 'title': title};

  static ExtensionListInfo fromJson(Map<String, Object?> json) {
    final Object? id = json['id'];
    final Object? title = json['title'];
    if (id is! String ||
        id.trim().isEmpty ||
        title is! String ||
        title.trim().isEmpty) {
      throw const FormatException('Invalid extension list metadata');
    }
    return ExtensionListInfo(id: id, title: title);
  }
}

class ExtensionMetadata {
  const ExtensionMetadata({
    required this.apiVersion,
    required this.id,
    required this.title,
    required this.version,
    required this.versionCode,
    required this.domain,
    this.iconUrl,
    this.language,
    this.description,
    this.nsfw = false,
    this.lists = const [],
  });

  final int apiVersion;
  final String id;
  final String title;
  final String version;
  final int versionCode;
  final MediaDomain domain;
  final String? iconUrl;
  final String? language;
  final String? description;
  final bool nsfw;
  final List<ExtensionListInfo> lists;

  Map<String, Object?> toJson() => {
    'apiVersion': apiVersion,
    'id': id,
    'title': title,
    'version': version,
    'versionCode': versionCode,
    'domain': domain.name,
    if (iconUrl != null) 'iconUrl': iconUrl,
    if (language != null) 'language': language,
    if (description != null) 'description': description,
    'nsfw': nsfw,
    if (lists.isNotEmpty)
      'lists': [for (final ExtensionListInfo list in lists) list.toJson()],
  };

  static ExtensionMetadata fromJson(Map<String, Object?> json) {
    final Object? apiVersion = json['apiVersion'];
    final Object? id = json['id'];
    final Object? title = json['title'];
    final Object? version = json['version'];
    final Object? versionCode = json['versionCode'];
    final Object? domainRaw = json['domain'];
    final Object? iconUrl = json['iconUrl'];
    final Object? language = json['language'];
    final Object? description = json['description'];
    final Object? nsfw = json['nsfw'];
    final Object? listsRaw = json['lists'];
    final MediaDomain? domain = mediaDomainFromName(
      domainRaw is String ? domainRaw : null,
    );
    if (apiVersion is! int ||
        apiVersion != 1 ||
        id is! String ||
        id.trim().isEmpty ||
        title is! String ||
        title.trim().isEmpty ||
        version is! String ||
        version.trim().isEmpty ||
        versionCode is! int ||
        versionCode <= 0 ||
        domain == null) {
      throw const FormatException('Invalid extension metadata');
    }
    if (iconUrl != null && iconUrl is! String) {
      throw const FormatException('Invalid extension icon URL');
    }
    if (language != null && language is! String) {
      throw const FormatException('Invalid extension language');
    }
    if (description != null && description is! String) {
      throw const FormatException('Invalid extension description');
    }
    if (nsfw != null && nsfw is! bool) {
      throw const FormatException('Invalid extension nsfw flag');
    }
    final List<ExtensionListInfo> lists = [];
    if (listsRaw != null) {
      if (listsRaw is! List) {
        throw const FormatException('Invalid extension lists');
      }
      for (final Object? item in listsRaw) {
        if (item is! Map) {
          throw const FormatException('Invalid extension list metadata');
        }
        lists.add(
          ExtensionListInfo.fromJson(
            item.map((Object? k, Object? v) => MapEntry('$k', v)),
          ),
        );
      }
    }
    return ExtensionMetadata(
      apiVersion: apiVersion,
      id: id,
      title: title,
      version: version,
      versionCode: versionCode,
      domain: domain,
      iconUrl: iconUrl as String?,
      language: language as String?,
      description: description as String?,
      nsfw: nsfw as bool? ?? false,
      lists: List<ExtensionListInfo>.unmodifiable(lists),
    );
  }
}

class ExtensionRecord {
  const ExtensionRecord({
    required this.metadata,
    this.blobSha256,
    this.updatedAt,
  });

  final ExtensionMetadata metadata;
  final String? blobSha256;
  final DateTime? updatedAt;

  DateTime get effectiveUpdatedAt =>
      (updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
          .toUtc();

  ExtensionRecord copyWith({
    ExtensionMetadata? metadata,
    String? blobSha256,
    DateTime? updatedAt,
  }) {
    return ExtensionRecord(
      metadata: metadata ?? this.metadata,
      blobSha256: blobSha256 ?? this.blobSha256,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() => {
    'metadata': metadata.toJson(),
    if (blobSha256 != null) 'blobSha256': blobSha256,
    'updatedAt': effectiveUpdatedAt.toIso8601String(),
  };

  static ExtensionRecord fromJson(Map<String, Object?> json) {
    final Object? rawMetadata = json['metadata'];
    final Object? rawBlobSha = json['blobSha256'];
    final Object? rawUpdatedAt = json['updatedAt'];
    if (rawMetadata is! Map) {
      throw const FormatException('Invalid extension record metadata');
    }
    if (rawBlobSha != null &&
        (rawBlobSha is! String || rawBlobSha.length != 64)) {
      throw const FormatException('Invalid extension blob hash');
    }
    DateTime? updatedAt;
    if (rawUpdatedAt != null) {
      if (rawUpdatedAt is! String) {
        throw const FormatException('Invalid extension record timestamp');
      }
      updatedAt = DateTime.tryParse(rawUpdatedAt)?.toUtc();
      if (updatedAt == null) {
        throw const FormatException('Invalid extension record timestamp');
      }
    }
    return ExtensionRecord(
      metadata: ExtensionMetadata.fromJson(
        rawMetadata.map((Object? k, Object? v) => MapEntry('$k', v)),
      ),
      blobSha256: (rawBlobSha as String?)?.toLowerCase(),
      updatedAt: updatedAt,
    );
  }
}

class ExtensionMediaItem {
  const ExtensionMediaItem({
    required this.id,
    required this.title,
    this.coverUrl,
    this.bannerUrl,
    this.description,
  });

  final String id;
  final String title;
  final String? coverUrl;
  final String? bannerUrl;
  final String? description;
}

class ExtensionPagedResult {
  const ExtensionPagedResult({required this.items, this.hasMore = false});

  final List<ExtensionMediaItem> items;
  final bool hasMore;
}

class ExtensionEntry {
  const ExtensionEntry({
    required this.id,
    required this.title,
    this.number,
    this.season,
    this.description,
    this.thumbnailUrl,
    this.airDate,
    this.isAired = true,
  });

  final String id;
  final String title;
  final int? number;
  final int? season;
  final String? description;
  final String? thumbnailUrl;
  final DateTime? airDate;
  final bool isAired;
}

class ExtensionDetail {
  const ExtensionDetail({
    required this.id,
    required this.title,
    this.coverUrl,
    this.bannerUrl,
    this.description,
    this.genres = const [],
    this.status,
    this.year,
    this.score,
    required this.entries,
  });

  final String id;
  final String title;
  final String? coverUrl;
  final String? bannerUrl;
  final String? description;
  final List<String> genres;
  final String? status;
  final int? year;
  final double? score;
  final List<ExtensionEntry> entries;
}

class ExtensionStreamSource {
  const ExtensionStreamSource({
    required this.url,
    this.label,
    this.hoster,
    this.quality,
    this.headers = const {},
  });

  final String url;
  final String? label;
  final String? hoster;
  final String? quality;
  final Map<String, String> headers;
}

class ExtensionVideoContent {
  const ExtensionVideoContent({
    required this.sources,
    this.subtitles = const [],
  });

  final List<ExtensionStreamSource> sources;
  final List<ExternalSubtitle> subtitles;
}

class ExtensionPage {
  const ExtensionPage({required this.url, this.headers = const {}});

  final String url;
  final Map<String, String> headers;
}

class ExtensionMangaContent {
  const ExtensionMangaContent({required this.pages});

  final List<ExtensionPage> pages;
}

class ExtensionChapterContent {
  const ExtensionChapterContent({required this.content, this.title});

  final String content;
  final String? title;
}
