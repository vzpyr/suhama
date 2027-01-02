const String dataManifestFormat = 'suhama-data';
const int dataSchemaVersion = 2;

class SliceInfo {
  const SliceInfo({
    required this.sha256,
    required this.bytes,
    required this.updatedAt,
  });

  final String sha256;
  final int bytes;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'sha256': sha256,
    'bytes': bytes,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static SliceInfo fromJson(Map<String, Object?> json) {
    final Object? rawSha = json['sha256'];
    final Object? rawBytes = json['bytes'];
    final Object? rawUpdatedAt = json['updatedAt'];
    if (rawSha is! String ||
        rawSha.length != 64 ||
        rawBytes is! int ||
        rawBytes < 0 ||
        rawUpdatedAt is! String) {
      throw const FormatException('Invalid manifest slice info');
    }
    final DateTime? updatedAt = DateTime.tryParse(rawUpdatedAt);
    if (updatedAt == null) {
      throw const FormatException('Invalid manifest slice timestamp');
    }
    return SliceInfo(
      sha256: rawSha.toLowerCase(),
      bytes: rawBytes,
      updatedAt: updatedAt.toUtc(),
    );
  }
}

class DataManifest {
  const DataManifest({required this.updatedAt, required this.slices});

  final DateTime updatedAt;
  final Map<String, SliceInfo> slices;

  Map<String, Object?> toJson() {
    final List<String> paths = slices.keys.toList()..sort();
    return {
      'format': dataManifestFormat,
      'schemaVersion': dataSchemaVersion,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'slices': {for (final String path in paths) path: slices[path]!.toJson()},
    };
  }

  static DataManifest fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Manifest must be a JSON object');
    }
    if (raw['format'] != dataManifestFormat) {
      throw const FormatException('Not a Suhama data manifest');
    }
    final Object? version = raw['schemaVersion'];
    if (version is! int || version != dataSchemaVersion) {
      throw FormatException('Unsupported data schema version: $version');
    }
    final Object? rawUpdatedAt = raw['updatedAt'];
    if (rawUpdatedAt is! String) {
      throw const FormatException('Invalid manifest timestamp');
    }
    final DateTime? updatedAt = DateTime.tryParse(rawUpdatedAt);
    if (updatedAt == null) {
      throw const FormatException('Invalid manifest timestamp');
    }
    final Object? rawSlices = raw['slices'];
    if (rawSlices is! Map) {
      throw const FormatException('Invalid manifest slices');
    }
    final Map<String, SliceInfo> slices = {};
    for (final MapEntry<Object?, Object?> entry in rawSlices.entries) {
      final Object? key = entry.key;
      final Object? value = entry.value;
      if (key is! String || value is! Map) {
        throw const FormatException('Invalid manifest slice entry');
      }
      slices[key] = SliceInfo.fromJson(
        value.map((Object? k, Object? v) => MapEntry('$k', v)),
      );
    }
    return DataManifest(
      updatedAt: updatedAt.toUtc(),
      slices: Map<String, SliceInfo>.unmodifiable(slices),
    );
  }
}
