import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'data_manifest.dart';
import 'data_paths.dart';
import 'data_scopes.dart';
import 'tombstone.dart';

String generateDeviceId() {
  final Random random = Random.secure();
  final List<int> bytes = List<int>.generate(16, (_) => random.nextInt(256));
  final StringBuffer buffer = StringBuffer();
  for (final int byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

class SyncState {
  const SyncState({
    required this.deviceId,
    required this.enabled,
    required this.enabledScopes,
    this.lastSyncAt,
    this.lastError,
    this.lastSyncedSlices = const {},
    this.settingMeta = const {},
  });

  final String deviceId;
  final bool enabled;
  final Set<DataScope> enabledScopes;
  final DateTime? lastSyncAt;
  final String? lastError;
  final Map<String, String> lastSyncedSlices;
  final Map<String, SettingMeta> settingMeta;

  SyncState copyWith({
    String? deviceId,
    bool? enabled,
    Set<DataScope>? enabledScopes,
    DateTime? lastSyncAt,
    String? lastError,
    bool clearError = false,
    Map<String, String>? lastSyncedSlices,
    Map<String, SettingMeta>? settingMeta,
  }) {
    return SyncState(
      deviceId: deviceId ?? this.deviceId,
      enabled: enabled ?? this.enabled,
      enabledScopes: enabledScopes ?? this.enabledScopes,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
      lastSyncedSlices: lastSyncedSlices ?? this.lastSyncedSlices,
      settingMeta: settingMeta ?? this.settingMeta,
    );
  }

  Map<String, Object?> toJson() {
    final List<String> scopeIds =
        enabledScopes.map((DataScope s) => s.id).toList()..sort();
    final List<String> sliceKeys = lastSyncedSlices.keys.toList()..sort();
    final List<String> metaKeys = settingMeta.keys.toList()..sort();
    return {
      'deviceId': deviceId,
      'enabled': enabled,
      'enabledScopes': scopeIds,
      if (lastSyncAt != null)
        'lastSyncAt': lastSyncAt!.toUtc().toIso8601String(),
      if (lastError != null) 'lastError': lastError,
      'lastSyncedSlices': {
        for (final String key in sliceKeys) key: lastSyncedSlices[key],
      },
      'settingMeta': {
        for (final String key in metaKeys) key: settingMeta[key]!.toJson(),
      },
    };
  }

  static SyncState createDefault() {
    return SyncState(
      deviceId: generateDeviceId(),
      enabled: false,
      enabledScopes: Set<DataScope>.unmodifiable(DataScope.values),
    );
  }

  static SyncState fromJson(Object? raw) {
    if (raw is! Map) {
      return createDefault();
    }
    final Object? rawDeviceId = raw['deviceId'];
    final String deviceId =
        rawDeviceId is String && rawDeviceId.trim().isNotEmpty
        ? rawDeviceId
        : generateDeviceId();
    final bool enabled = raw['enabled'] is bool
        ? raw['enabled'] as bool
        : false;
    final Set<DataScope> enabledScopes = {};
    final Object? rawScopes = raw['enabledScopes'];
    if (rawScopes is List) {
      for (final Object? item in rawScopes) {
        if (item is String) {
          final DataScope? scope = DataScope.fromId(item);
          if (scope != null) {
            enabledScopes.add(scope);
          }
        }
      }
    } else {
      enabledScopes.addAll(DataScope.values);
    }
    DateTime? lastSyncAt;
    final Object? rawLastSyncAt = raw['lastSyncAt'];
    if (rawLastSyncAt is String) {
      lastSyncAt = DateTime.tryParse(rawLastSyncAt)?.toUtc();
    }
    final Map<String, String> lastSyncedSlices = {};
    final Object? rawSlices = raw['lastSyncedSlices'];
    if (rawSlices is Map) {
      for (final MapEntry<Object?, Object?> entry in rawSlices.entries) {
        if (entry.key is String && entry.value is String) {
          lastSyncedSlices[entry.key as String] = entry.value as String;
        }
      }
    }
    final Map<String, SettingMeta> settingMeta = {};
    final Object? rawMeta = raw['settingMeta'];
    if (rawMeta is Map) {
      for (final MapEntry<Object?, Object?> entry in rawMeta.entries) {
        if (entry.key is String && entry.value is Map) {
          try {
            settingMeta[entry.key as String] = SettingMeta.fromJson(
              (entry.value as Map).map(
                (Object? k, Object? v) => MapEntry('$k', v),
              ),
            );
          } catch (_) {}
        }
      }
    }
    return SyncState(
      deviceId: deviceId,
      enabled: enabled,
      enabledScopes: Set<DataScope>.unmodifiable(enabledScopes),
      lastSyncAt: lastSyncAt,
      lastError: raw['lastError'] is String ? raw['lastError'] as String : null,
      lastSyncedSlices: Map<String, String>.unmodifiable(lastSyncedSlices),
      settingMeta: Map<String, SettingMeta>.unmodifiable(settingMeta),
    );
  }
}

class DataStore {
  DataStore({
    required this.dataDir,
    required this.deviceDir,
    required this.preferences,
  });

  final Directory dataDir;
  final Directory deviceDir;
  final SharedPreferences preferences;

  File get syncStateFile => SuhamaPaths.syncStateFile(deviceDir);

  Future<SyncState> loadSyncState() async {
    try {
      if (!await syncStateFile.exists()) {
        final SyncState created = SyncState.createDefault();
        await saveSyncState(created);
        return created;
      }
      final Object? decoded = jsonDecode(await syncStateFile.readAsString());
      return SyncState.fromJson(decoded);
    } catch (_) {
      final SyncState created = SyncState.createDefault();
      await saveSyncState(created);
      return created;
    }
  }

  Future<void> saveSyncState(SyncState state) async {
    await syncStateFile.parent.create(recursive: true);
    await syncStateFile.writeAsString(jsonEncode(state.toJson()), flush: true);
  }

  Future<SettingsDocument> readSettingsSlice(DataScope scope) async {
    if (!scope.isPreferenceScope) {
      throw ArgumentError('Scope ${scope.id} is not a preference scope');
    }
    final File file = SuhamaPaths.dataFile(dataDir, scope.relativePath);
    if (!await file.exists()) {
      return const SettingsDocument(values: {}, meta: {});
    }
    final Object? decoded = jsonDecode(await file.readAsString());
    return SettingsDocument.parse(
      decoded,
      allowedKeys: scope.preferenceKeys.toSet(),
    );
  }

  Future<void> writeSettingsSlice(
    DataScope scope,
    SettingsDocument document,
  ) async {
    if (!scope.isPreferenceScope) {
      throw ArgumentError('Scope ${scope.id} is not a preference scope');
    }
    final File file = SuhamaPaths.dataFile(dataDir, scope.relativePath);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(document.toJson()), flush: true);
  }

  Future<SyncState> flushPreferenceScopes(
    Set<DataScope> scopes, {
    DateTime? now,
  }) async {
    final SyncState state = await loadSyncState();
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    final Map<String, SettingMeta> nextMeta = Map.of(state.settingMeta);
    bool metaChanged = false;

    for (final DataScope scope in scopes) {
      if (!scope.isPreferenceScope) {
        continue;
      }
      final SettingsDocument previous = await readSettingsSlice(scope);
      final Map<String, Object?> values = {};
      final Map<String, SettingMeta> sliceMeta = {};
      for (final String key in scope.preferenceKeys) {
        final Object? currentValue = preferences.get(key);
        if (currentValue != null && isValidPreferenceValue(currentValue)) {
          values[key] = clonePreferenceValue(currentValue);
        }
        final Object? prevValue = previous.values[key];
        final bool hadPrev = previous.values.containsKey(key);
        final bool hasCurr = values.containsKey(key);
        final bool changed =
            hadPrev != hasCurr ||
            (hasCurr && !preferenceValuesEqual(prevValue, values[key]));
        final SettingMeta? existingMeta = nextMeta[key] ?? previous.meta[key];
        if (changed) {
          final bool isUntrackedBaseline =
              existingMeta == null &&
              !hadPrev &&
              hasCurr &&
              state.lastSyncAt == null;
          final SettingMeta updated = SettingMeta(
            updatedAt: isUntrackedBaseline
                ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
                : timestamp,
            deviceId: state.deviceId,
          );
          nextMeta[key] = updated;
          sliceMeta[key] = updated;
          metaChanged = true;
        } else if (existingMeta != null) {
          nextMeta[key] = existingMeta;
          sliceMeta[key] = existingMeta;
        } else if (hasCurr) {
          final SettingMeta initial = SettingMeta(
            updatedAt: state.lastSyncAt == null
                ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
                : timestamp,
            deviceId: state.deviceId,
          );
          nextMeta[key] = initial;
          sliceMeta[key] = initial;
          metaChanged = true;
        }
      }
      await writeSettingsSlice(
        scope,
        SettingsDocument(values: values, meta: sliceMeta),
      );
    }

    if (!metaChanged) {
      return state;
    }
    final SyncState updated = state.copyWith(settingMeta: nextMeta);
    await saveSyncState(updated);
    return updated;
  }

  Future<void> applySettingsDocument(
    DataScope scope,
    SettingsDocument document, {
    required bool removeMissingKeys,
  }) async {
    if (!scope.isPreferenceScope) {
      throw ArgumentError('Scope ${scope.id} is not a preference scope');
    }
    if (removeMissingKeys) {
      for (final String key in scope.preferenceKeys) {
        if (!document.values.containsKey(key) && preferences.containsKey(key)) {
          await preferences.remove(key);
        }
      }
    }
    for (final String key in scope.preferenceKeys) {
      if (!document.values.containsKey(key)) {
        continue;
      }
      await writePreferenceValue(preferences, key, document.values[key]);
    }
    await writeSettingsSlice(scope, document);
    final SyncState state = await loadSyncState();
    final Map<String, SettingMeta> nextMeta = Map.of(state.settingMeta);
    for (final String key in scope.preferenceKeys) {
      final SettingMeta? meta = document.meta[key];
      if (meta != null) {
        nextMeta[key] = meta;
      } else if (removeMissingKeys) {
        nextMeta.remove(key);
      }
    }
    await saveSyncState(state.copyWith(settingMeta: nextMeta));
  }

  Future<Map<String, List<int>>> readAllDataFiles({
    Set<DataScope>? scopes,
  }) async {
    final Map<String, List<int>> files = {};
    if (!await dataDir.exists()) {
      return files;
    }
    final String rootPath = dataDir.path;
    await for (final FileSystemEntity entity in dataDir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) {
        continue;
      }
      String relative = entity.path;
      if (!relative.startsWith(rootPath)) {
        continue;
      }
      relative = relative.substring(rootPath.length);
      if (relative.startsWith(Platform.pathSeparator)) {
        relative = relative.substring(1);
      }
      relative = relative.replaceAll(Platform.pathSeparator, '/');
      if (relative == SuhamaPaths.manifestRelativePath) {
        continue;
      }
      if (scopes != null) {
        final DataScope? scope = DataScope.fromRelativePath(relative);
        if (scope == null || !scopes.contains(scope)) {
          continue;
        }
      }
      files[relative] = await entity.readAsBytes();
    }
    return files;
  }

  Future<DataManifest> rebuildManifest({
    Set<DataScope>? scopes,
    DateTime? now,
    bool writeToDisk = true,
  }) async {
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    final Map<String, List<int>> files = await readAllDataFiles(scopes: scopes);
    final Map<String, SliceInfo> slices = {};
    for (final MapEntry<String, List<int>> entry in files.entries) {
      slices[entry.key] = SliceInfo(
        sha256: sha256Hex(entry.value),
        bytes: entry.value.length,
        updatedAt: timestamp,
      );
    }
    final DataManifest manifest = DataManifest(
      updatedAt: timestamp,
      slices: slices,
    );
    if (writeToDisk && scopes == null) {
      final File target = SuhamaPaths.manifestFile(dataDir);
      await target.parent.create(recursive: true);
      await target.writeAsString(jsonEncode(manifest.toJson()), flush: true);
    }
    return manifest;
  }
}

Future<void> writePreferenceValue(
  SharedPreferences preferences,
  String key,
  Object? value,
) async {
  if (value is bool) {
    await preferences.setBool(key, value);
  } else if (value is int) {
    await preferences.setInt(key, value);
  } else if (value is double) {
    await preferences.setDouble(key, value);
  } else if (value is String) {
    await preferences.setString(key, value);
  } else if (value is List) {
    final List<String> strings = value.whereType<String>().toList(
      growable: false,
    );
    if (strings.length != value.length) {
      throw FormatException('Invalid setting value for $key');
    }
    await preferences.setStringList(key, strings);
  } else {
    throw FormatException('Invalid setting value for $key');
  }
}
