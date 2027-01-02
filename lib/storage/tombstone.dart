const Duration tombstoneRetention = Duration(days: 90);

class Tombstone {
  const Tombstone({required this.key, required this.deletedAt});

  final String key;
  final DateTime deletedAt;

  Map<String, Object?> toJson() => {
    'key': key,
    'deletedAt': deletedAt.toUtc().toIso8601String(),
  };

  static Tombstone fromJson(Map<String, Object?> json) {
    final Object? rawKey = json['key'];
    final Object? rawDeletedAt = json['deletedAt'];
    if (rawKey is! String || rawKey.trim().isEmpty || rawDeletedAt is! String) {
      throw const FormatException('Invalid tombstone');
    }
    final DateTime? deletedAt = DateTime.tryParse(rawDeletedAt);
    if (deletedAt == null) {
      throw const FormatException('Invalid tombstone timestamp');
    }
    return Tombstone(key: rawKey, deletedAt: deletedAt.toUtc());
  }
}

class CollectionDocument<T> {
  const CollectionDocument({required this.entries, this.tombstones = const []});

  final List<T> entries;
  final List<Tombstone> tombstones;

  Map<String, Object?> toJson(Map<String, Object?> Function(T entry) encode) =>
      {
        'entries': [for (final T entry in entries) encode(entry)],
        'tombstones': [
          for (final Tombstone tombstone in tombstones) tombstone.toJson(),
        ],
      };

  static CollectionDocument<T> parse<T>(
    Object? raw, {
    required T Function(Map<String, Object?> json) decode,
    bool skipInvalid = false,
  }) {
    if (raw is! Map) {
      throw const FormatException('Collection must be a JSON object');
    }
    final Object? rawEntries = raw['entries'];
    final Object? rawTombstones = raw['tombstones'];
    if (rawEntries is! List) {
      throw const FormatException('Collection entries must be a list');
    }
    if (rawTombstones != null && rawTombstones is! List) {
      throw const FormatException('Collection tombstones must be a list');
    }
    final List<T> entries = [];
    for (final Object? item in rawEntries) {
      if (item is! Map) {
        if (skipInvalid) {
          continue;
        }
        throw const FormatException('Invalid collection entry');
      }
      try {
        entries.add(
          decode(item.map((Object? k, Object? v) => MapEntry('$k', v))),
        );
      } catch (_) {
        if (!skipInvalid) {
          rethrow;
        }
      }
    }
    final List<Tombstone> tombstones = [];
    if (rawTombstones is List) {
      for (final Object? item in rawTombstones) {
        if (item is! Map) {
          if (skipInvalid) {
            continue;
          }
          throw const FormatException('Invalid collection tombstone');
        }
        try {
          tombstones.add(
            Tombstone.fromJson(
              item.map((Object? k, Object? v) => MapEntry('$k', v)),
            ),
          );
        } catch (_) {
          if (!skipInvalid) {
            rethrow;
          }
        }
      }
    }
    return CollectionDocument<T>(
      entries: List<T>.unmodifiable(entries),
      tombstones: List<Tombstone>.unmodifiable(tombstones),
    );
  }
}

List<Tombstone> pruneTombstones(
  Iterable<Tombstone> tombstones, {
  DateTime? now,
}) {
  final DateTime cutoff = (now ?? DateTime.now()).toUtc().subtract(
    tombstoneRetention,
  );
  final Map<String, Tombstone> byKey = {};
  for (final Tombstone tombstone in tombstones) {
    if (tombstone.deletedAt.isBefore(cutoff)) {
      continue;
    }
    final Tombstone? existing = byKey[tombstone.key];
    if (existing == null || tombstone.deletedAt.isAfter(existing.deletedAt)) {
      byKey[tombstone.key] = tombstone;
    }
  }
  final List<Tombstone> result = byKey.values.toList(growable: false)
    ..sort((Tombstone a, Tombstone b) => a.key.compareTo(b.key));
  return result;
}

CollectionDocument<T> mergeCollections<T>({
  required CollectionDocument<T> local,
  required CollectionDocument<T> remote,
  required String Function(T entry) keyOf,
  required DateTime Function(T entry) updatedAtOf,
  DateTime? now,
}) {
  final Map<String, T> entries = {};
  final Map<String, Tombstone> tombstones = {};

  void considerEntry(T entry) {
    final String key = keyOf(entry);
    final DateTime time = updatedAtOf(entry).toUtc();
    final T? existing = entries[key];
    if (existing == null || time.isAfter(updatedAtOf(existing).toUtc())) {
      entries[key] = entry;
    }
  }

  void considerTombstone(Tombstone tombstone) {
    final Tombstone? existing = tombstones[tombstone.key];
    if (existing == null || tombstone.deletedAt.isAfter(existing.deletedAt)) {
      tombstones[tombstone.key] = tombstone;
    }
  }

  for (final T entry in local.entries) {
    considerEntry(entry);
  }
  for (final T entry in remote.entries) {
    considerEntry(entry);
  }
  for (final Tombstone tombstone in local.tombstones) {
    considerTombstone(tombstone);
  }
  for (final Tombstone tombstone in remote.tombstones) {
    considerTombstone(tombstone);
  }

  final Set<String> keys = {...entries.keys, ...tombstones.keys};
  final List<T> mergedEntries = [];
  final List<Tombstone> mergedTombstones = [];

  for (final String key in keys) {
    final T? entry = entries[key];
    final Tombstone? tombstone = tombstones[key];
    if (entry == null) {
      mergedTombstones.add(tombstone!);
      continue;
    }
    if (tombstone == null) {
      mergedEntries.add(entry);
      continue;
    }
    if (updatedAtOf(entry).toUtc().isAfter(tombstone.deletedAt.toUtc())) {
      mergedEntries.add(entry);
    } else {
      mergedTombstones.add(tombstone);
    }
  }

  return CollectionDocument<T>(
    entries: List<T>.unmodifiable(mergedEntries),
    tombstones: List<Tombstone>.unmodifiable(
      pruneTombstones(mergedTombstones, now: now),
    ),
  );
}

class SettingMeta {
  const SettingMeta({required this.updatedAt, required this.deviceId});

  final DateTime updatedAt;
  final String deviceId;

  Map<String, Object?> toJson() => {
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'deviceId': deviceId,
  };

  static SettingMeta fromJson(Map<String, Object?> json) {
    final Object? rawUpdatedAt = json['updatedAt'];
    final Object? rawDeviceId = json['deviceId'];
    if (rawUpdatedAt is! String || rawDeviceId is! String) {
      throw const FormatException('Invalid setting metadata');
    }
    final DateTime? updatedAt = DateTime.tryParse(rawUpdatedAt);
    if (updatedAt == null) {
      throw const FormatException('Invalid setting timestamp');
    }
    return SettingMeta(updatedAt: updatedAt.toUtc(), deviceId: rawDeviceId);
  }

  bool isNewerThan(SettingMeta other) {
    final int timeCompare = updatedAt.toUtc().compareTo(
      other.updatedAt.toUtc(),
    );
    if (timeCompare != 0) {
      return timeCompare > 0;
    }
    return deviceId.compareTo(other.deviceId) > 0;
  }
}

bool isValidPreferenceValue(Object? value) {
  if (value is bool || value is int || value is double || value is String) {
    return true;
  }
  return value is List && value.every((Object? item) => item is String);
}

Object? clonePreferenceValue(Object? value) {
  if (value is List) {
    return List<String>.from(value.cast<String>());
  }
  return value;
}

bool preferenceValuesEqual(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) {
      return false;
    }
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }
  return a == b;
}

class SettingsDocument {
  const SettingsDocument({required this.values, required this.meta});

  final Map<String, Object?> values;
  final Map<String, SettingMeta> meta;

  Map<String, Object?> toJson() {
    final List<String> valueKeys = values.keys.toList()..sort();
    final List<String> metaKeys = meta.keys.toList()..sort();
    return {
      'values': {for (final String key in valueKeys) key: values[key]},
      'meta': {for (final String key in metaKeys) key: meta[key]!.toJson()},
    };
  }

  static SettingsDocument parse(
    Object? raw, {
    required Set<String> allowedKeys,
  }) {
    if (raw is! Map) {
      throw const FormatException('Settings document must be a JSON object');
    }
    final Object? rawValues = raw['values'];
    final Object? rawMeta = raw['meta'];
    if (rawValues is! Map) {
      throw const FormatException('Settings values must be a JSON object');
    }
    if (rawMeta != null && rawMeta is! Map) {
      throw const FormatException('Settings meta must be a JSON object');
    }
    final Map<String, Object?> values = {};
    for (final MapEntry<Object?, Object?> entry in rawValues.entries) {
      final Object? key = entry.key;
      final Object? value = entry.value;
      if (key is! String || !allowedKeys.contains(key)) {
        continue;
      }
      if (!isValidPreferenceValue(value)) {
        throw FormatException('Invalid setting value for $key');
      }
      values[key] = clonePreferenceValue(value);
    }
    final Map<String, SettingMeta> meta = {};
    if (rawMeta is Map) {
      for (final MapEntry<Object?, Object?> entry in rawMeta.entries) {
        final Object? key = entry.key;
        final Object? value = entry.value;
        if (key is! String || !allowedKeys.contains(key) || value is! Map) {
          continue;
        }
        meta[key] = SettingMeta.fromJson(
          value.map((Object? k, Object? v) => MapEntry('$k', v)),
        );
      }
    }
    return SettingsDocument(
      values: Map<String, Object?>.unmodifiable(values),
      meta: Map<String, SettingMeta>.unmodifiable(meta),
    );
  }
}

SettingsDocument mergeSettings({
  required SettingsDocument local,
  required SettingsDocument remote,
  required Set<String> allowedKeys,
}) {
  final Set<String> keys = {
    ...local.values.keys,
    ...remote.values.keys,
    ...local.meta.keys,
    ...remote.meta.keys,
  }.where(allowedKeys.contains).toSet();

  final Map<String, Object?> values = {};
  final Map<String, SettingMeta> meta = {};

  for (final String key in keys) {
    final bool hasLocal =
        local.values.containsKey(key) || local.meta.containsKey(key);
    final bool hasRemote =
        remote.values.containsKey(key) || remote.meta.containsKey(key);
    if (!hasLocal && !hasRemote) {
      continue;
    }
    final SettingMeta? localMeta = local.meta[key];
    final SettingMeta? remoteMeta = remote.meta[key];

    final bool pickRemote;
    if (!hasLocal) {
      pickRemote = true;
    } else if (!hasRemote) {
      pickRemote = false;
    } else if (remoteMeta == null) {
      pickRemote = false;
    } else if (localMeta == null) {
      pickRemote = true;
    } else {
      pickRemote = remoteMeta.isNewerThan(localMeta);
    }

    final SettingsDocument winner = pickRemote ? remote : local;
    final SettingMeta? winnerMeta = pickRemote ? remoteMeta : localMeta;
    if (winner.values.containsKey(key)) {
      values[key] = clonePreferenceValue(winner.values[key]);
    }
    if (winnerMeta != null) {
      meta[key] = winnerMeta;
    }
  }

  return SettingsDocument(
    values: Map<String, Object?>.unmodifiable(values),
    meta: Map<String, SettingMeta>.unmodifiable(meta),
  );
}
