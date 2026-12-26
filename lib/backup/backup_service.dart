import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../extensions/extension_models.dart';
import '../extensions/extension_repo_models.dart';
import '../extensions/extension_repo_storage.dart';
import '../extensions/extension_storage.dart';
import '../history/history_models.dart';
import '../history/history_storage.dart';
import '../library/library_models.dart';
import '../library/library_storage.dart';

enum BackupCategory {
  library,
  history,
  settings,
  extensions;

  String get title => switch (this) {
    BackupCategory.library => 'Library',
    BackupCategory.history => 'History',
    BackupCategory.settings => 'Settings',
    BackupCategory.extensions => 'Extensions',
  };

  String get description => switch (this) {
    BackupCategory.library => 'Saved titles, ratings, progress, and notes',
    BackupCategory.history => 'Titles opened in the app',
    BackupCategory.settings =>
      'Theme, playback, reader, network, and filter preferences',
    BackupCategory.extensions => 'Installed extensions and repositories',
  };
}

enum BackupImportMode { merge, replace }

const String backupFormat = 'suhama-backup';
const int backupVersion = 1;

const Set<String> excludedPreferenceKeys = {
  'app_lock_enabled',
  'app_lock_biometrics_enabled',
  'upscaler_cache_chapter',
  'upscaler_cache_model',
  'text_ai_cache',
};

bool isBackupPreferenceKey(String key) {
  return !excludedPreferenceKeys.contains(key) &&
      !key.startsWith('anime4k_tier_');
}

class BackupInstalledExtension {
  const BackupInstalledExtension({
    required this.metadata,
    required this.source,
  });

  final ExtensionMetadata metadata;
  final String source;

  Map<String, Object?> toJson() => {
    'metadata': metadata.toJson(),
    'source': source,
  };

  static BackupInstalledExtension fromJson(Map<String, Object?> json) {
    final Object? rawMetadata = json['metadata'];
    final Object? rawSource = json['source'];
    if (rawMetadata is! Map ||
        rawSource is! String ||
        rawSource.trim().isEmpty) {
      throw const FormatException('Invalid installed extension');
    }
    return BackupInstalledExtension(
      metadata: ExtensionMetadata.fromJson(
        rawMetadata.map(
          (Object? key, Object? value) => MapEntry('$key', value),
        ),
      ),
      source: rawSource,
    );
  }
}

class BackupExtensions {
  const BackupExtensions({required this.installed, required this.repositories});

  final List<BackupInstalledExtension> installed;
  final List<ExtensionRepoRecord> repositories;

  Map<String, Object?> toJson() => {
    'installed': [
      for (final BackupInstalledExtension extension in installed)
        extension.toJson(),
    ],
    'repositories': [
      for (final ExtensionRepoRecord repository in repositories)
        repository.toJson(),
    ],
  };

  static BackupExtensions fromJson(Map<String, Object?> json) {
    final Object? rawInstalled = json['installed'];
    final Object? rawRepositories = json['repositories'];
    if (rawInstalled is! List || rawRepositories is! List) {
      throw const FormatException('Invalid extensions backup');
    }
    final List<BackupInstalledExtension> installed = [];
    for (final Object? item in rawInstalled) {
      if (item is! Map) {
        throw const FormatException('Invalid installed extension');
      }
      installed.add(
        BackupInstalledExtension.fromJson(
          item.map((Object? key, Object? value) => MapEntry('$key', value)),
        ),
      );
    }
    final List<ExtensionRepoRecord> repositories = [];
    for (final Object? item in rawRepositories) {
      if (item is! Map) {
        throw const FormatException('Invalid extension repository');
      }
      repositories.add(
        ExtensionRepoRecord.fromJson(
          item.map((Object? key, Object? value) => MapEntry('$key', value)),
        ),
      );
    }
    return BackupExtensions(
      installed: List<BackupInstalledExtension>.unmodifiable(installed),
      repositories: List<ExtensionRepoRecord>.unmodifiable(repositories),
    );
  }
}

class BackupPayload {
  const BackupPayload({
    this.library,
    this.history,
    this.settings,
    this.extensions,
  });

  final List<LibraryEntry>? library;
  final List<HistoryEntry>? history;
  final Map<String, Object?>? settings;
  final BackupExtensions? extensions;

  Set<BackupCategory> get presentCategories => {
    if (library != null) BackupCategory.library,
    if (history != null) BackupCategory.history,
    if (settings != null) BackupCategory.settings,
    if (extensions != null) BackupCategory.extensions,
  };

  Map<String, Object?> toJson({DateTime? now}) => {
    'format': backupFormat,
    'version': backupVersion,
    'exportedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
    if (library != null)
      'library': {
        'entries': [for (final LibraryEntry entry in library!) entry.toJson()],
      },
    if (history != null)
      'history': {
        'entries': [for (final HistoryEntry entry in history!) entry.toJson()],
      },
    if (settings != null) 'settings': {'preferences': settings},
    if (extensions != null) 'extensions': extensions!.toJson(),
  };

  static BackupPayload parse(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Backup file is not a JSON object');
    }
    final Map<String, Object?> json = raw.map(
      (Object? key, Object? value) => MapEntry('$key', value),
    );
    if (json['format'] != backupFormat) {
      throw const FormatException('Not a Suhama backup file');
    }
    final Object? rawVersion = json['version'];
    if (rawVersion is! int) {
      throw const FormatException('Invalid backup version');
    }
    if (rawVersion != backupVersion) {
      throw FormatException('Unsupported backup version: $rawVersion');
    }
    final Object? rawExportedAt = json['exportedAt'];
    if (rawExportedAt != null) {
      if (rawExportedAt is! String ||
          DateTime.tryParse(rawExportedAt) == null) {
        throw const FormatException('Invalid backup timestamp');
      }
    }

    List<LibraryEntry>? library;
    if (json.containsKey('library')) {
      final Object? rawLibrary = json['library'];
      if (rawLibrary is! Map) {
        throw const FormatException('Invalid library backup');
      }
      final Object? rawEntries = rawLibrary['entries'];
      if (rawEntries is! List) {
        throw const FormatException('Invalid library backup');
      }
      library = [];
      for (final Object? item in rawEntries) {
        if (item is! Map) {
          throw const FormatException('Invalid library entry');
        }
        library.add(
          LibraryEntry.fromJson(
            item.map((Object? key, Object? value) => MapEntry('$key', value)),
          ),
        );
      }
    }

    List<HistoryEntry>? history;
    if (json.containsKey('history')) {
      final Object? rawHistory = json['history'];
      if (rawHistory is! Map) {
        throw const FormatException('Invalid history backup');
      }
      final Object? rawEntries = rawHistory['entries'];
      if (rawEntries is! List) {
        throw const FormatException('Invalid history backup');
      }
      history = [];
      for (final Object? item in rawEntries) {
        if (item is! Map) {
          throw const FormatException('Invalid history entry');
        }
        history.add(
          HistoryEntry.fromJson(
            item.map((Object? key, Object? value) => MapEntry('$key', value)),
          ),
        );
      }
    }

    Map<String, Object?>? settings;
    if (json.containsKey('settings')) {
      final Object? rawSettings = json['settings'];
      if (rawSettings is! Map) {
        throw const FormatException('Invalid settings backup');
      }
      final Object? rawPreferences = rawSettings['preferences'];
      if (rawPreferences is! Map) {
        throw const FormatException('Invalid settings backup');
      }
      settings = {};
      for (final MapEntry<Object?, Object?> entry in rawPreferences.entries) {
        final Object? key = entry.key;
        final Object? value = entry.value;
        if (key is! String || !isBackupPreferenceKey(key)) {
          continue;
        }
        if (value is bool ||
            value is int ||
            value is double ||
            value is String) {
          settings[key] = value;
        } else if (value is List &&
            value.every((Object? item) => item is String)) {
          settings[key] = List<String>.from(value);
        } else {
          throw FormatException('Invalid setting value for $key');
        }
      }
    }

    BackupExtensions? extensions;
    if (json.containsKey('extensions')) {
      final Object? rawExtensions = json['extensions'];
      if (rawExtensions is! Map) {
        throw const FormatException('Invalid extensions backup');
      }
      extensions = BackupExtensions.fromJson(
        rawExtensions.map(
          (Object? key, Object? value) => MapEntry('$key', value),
        ),
      );
    }

    final BackupPayload payload = BackupPayload(
      library: library == null
          ? null
          : List<LibraryEntry>.unmodifiable(library),
      history: history == null
          ? null
          : List<HistoryEntry>.unmodifiable(history),
      settings: settings == null
          ? null
          : Map<String, Object?>.unmodifiable(settings),
      extensions: extensions,
    );
    if (payload.presentCategories.isEmpty) {
      throw const FormatException('Backup file contains no data');
    }
    return payload;
  }
}

class BackupService {
  const BackupService({
    required this.libraryStorage,
    required this.historyStorage,
    required this.extensionStorage,
    required this.extensionRepoStorage,
    required this.preferences,
  });

  final LibraryStorage libraryStorage;
  final HistoryStorage historyStorage;
  final ExtensionStorage extensionStorage;
  final ExtensionRepoStorage extensionRepoStorage;
  final SharedPreferences preferences;

  Future<BackupPayload> collect(Set<BackupCategory> categories) async {
    List<LibraryEntry>? library;
    if (categories.contains(BackupCategory.library)) {
      library = await libraryStorage.load();
    }
    List<HistoryEntry>? history;
    if (categories.contains(BackupCategory.history)) {
      history = await historyStorage.load();
    }
    Map<String, Object?>? settings;
    if (categories.contains(BackupCategory.settings)) {
      final List<String> keys =
          preferences.getKeys().where(isBackupPreferenceKey).toList()..sort();
      settings = {for (final String key in keys) key: preferences.get(key)};
    }
    BackupExtensions? extensions;
    if (categories.contains(BackupCategory.extensions)) {
      final List<BackupInstalledExtension> installed = [];
      for (final ExtensionRecord record
          in await extensionStorage.loadInstalled()) {
        final String? source = await extensionStorage.readSource(
          record.metadata.id,
        );
        if (source == null) {
          continue;
        }
        installed.add(
          BackupInstalledExtension(metadata: record.metadata, source: source),
        );
      }
      extensions = BackupExtensions(
        installed: List<BackupInstalledExtension>.unmodifiable(installed),
        repositories: List<ExtensionRepoRecord>.unmodifiable(
          await extensionRepoStorage.load(),
        ),
      );
    }
    return BackupPayload(
      library: library == null
          ? null
          : List<LibraryEntry>.unmodifiable(library),
      history: history == null
          ? null
          : List<HistoryEntry>.unmodifiable(history),
      settings: settings,
      extensions: extensions,
    );
  }

  Future<String> encode(Set<BackupCategory> categories, {DateTime? now}) async {
    final BackupPayload payload = await collect(categories);
    return jsonEncode(payload.toJson(now: now));
  }

  BackupPayload decode(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const FormatException('File is not valid JSON');
    }
    return BackupPayload.parse(decoded);
  }

  Future<void> import(
    BackupPayload payload, {
    required Set<BackupCategory> categories,
    required BackupImportMode mode,
  }) async {
    if (categories.contains(BackupCategory.library) &&
        payload.library != null) {
      await _importLibrary(payload.library!, mode);
    }
    if (categories.contains(BackupCategory.history) &&
        payload.history != null) {
      await _importHistory(payload.history!, mode);
    }
    if (categories.contains(BackupCategory.settings) &&
        payload.settings != null) {
      await _importSettings(payload.settings!, mode);
    }
    if (categories.contains(BackupCategory.extensions) &&
        payload.extensions != null) {
      await _importExtensions(payload.extensions!, mode);
    }
  }

  Future<void> _importLibrary(
    List<LibraryEntry> entries,
    BackupImportMode mode,
  ) async {
    if (mode == BackupImportMode.replace) {
      await libraryStorage.write(entries);
      return;
    }
    final Map<String, LibraryEntry> byKey = {
      for (final LibraryEntry entry in await libraryStorage.load())
        entry.key: entry,
    };
    for (final LibraryEntry entry in entries) {
      final LibraryEntry? existing = byKey[entry.key];
      if (existing == null || entry.updatedAt.isAfter(existing.updatedAt)) {
        byKey[entry.key] = entry;
      }
    }
    await libraryStorage.write(byKey.values.toList(growable: false));
  }

  Future<void> _importHistory(
    List<HistoryEntry> entries,
    BackupImportMode mode,
  ) async {
    if (mode == BackupImportMode.replace) {
      await historyStorage.write(entries);
      return;
    }
    final Map<String, HistoryEntry> byKey = {
      for (final HistoryEntry entry in await historyStorage.load())
        entry.key: entry,
    };
    for (final HistoryEntry entry in entries) {
      final HistoryEntry? existing = byKey[entry.key];
      if (existing == null || entry.openedAt.isAfter(existing.openedAt)) {
        byKey[entry.key] = entry;
      }
    }
    final List<HistoryEntry> merged = byKey.values.toList(growable: false)
      ..sort(
        (HistoryEntry a, HistoryEntry b) => b.openedAt.compareTo(a.openedAt),
      );
    await historyStorage.write(merged);
  }

  Future<void> _importSettings(
    Map<String, Object?> settings,
    BackupImportMode mode,
  ) async {
    if (mode == BackupImportMode.replace) {
      final List<String> existingKeys = preferences
          .getKeys()
          .where(isBackupPreferenceKey)
          .toList(growable: false);
      for (final String key in existingKeys) {
        await preferences.remove(key);
      }
    }
    for (final MapEntry<String, Object?> entry in settings.entries) {
      if (!isBackupPreferenceKey(entry.key)) {
        continue;
      }
      await _writePreference(entry.key, entry.value);
    }
  }

  Future<void> _writePreference(String key, Object? value) async {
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

  Future<void> _importExtensions(
    BackupExtensions extensions,
    BackupImportMode mode,
  ) async {
    final List<ExtensionRecord> existingRecords = await extensionStorage
        .loadInstalled();
    final Map<String, ExtensionRecord> existingInstalled = {
      for (final ExtensionRecord record in existingRecords)
        record.metadata.id: record,
    };
    final Map<String, BackupInstalledExtension> importedInstalled = {
      for (final BackupInstalledExtension extension in extensions.installed)
        extension.metadata.id: extension,
    };
    if (mode == BackupImportMode.replace) {
      for (final ExtensionRecord record in existingRecords) {
        if (!importedInstalled.containsKey(record.metadata.id)) {
          await extensionStorage.delete(record.metadata.id);
        }
      }
    }
    for (final BackupInstalledExtension extension in extensions.installed) {
      final ExtensionRecord? existing =
          existingInstalled[extension.metadata.id];
      if (mode == BackupImportMode.merge &&
          existing != null &&
          existing.metadata.versionCode >= extension.metadata.versionCode) {
        continue;
      }
      await extensionStorage.save(
        ExtensionRecord(metadata: extension.metadata),
        extension.source,
      );
    }

    final List<ExtensionRepoRecord> existingRepositories =
        await extensionRepoStorage.load();
    if (mode == BackupImportMode.replace) {
      await extensionRepoStorage.save(extensions.repositories);
      return;
    }
    final Map<String, ExtensionRepoRecord> byUrl = {
      for (final ExtensionRepoRecord repository in existingRepositories)
        repository.url: repository,
    };
    for (final ExtensionRepoRecord repository in extensions.repositories) {
      final ExtensionRepoRecord? existing = byUrl[repository.url];
      if (existing == null) {
        byUrl[repository.url] = repository;
        continue;
      }
      final DateTime? existingFetched = existing.lastFetchedAt;
      final DateTime? importedFetched = repository.lastFetchedAt;
      if (importedFetched != null &&
          (existingFetched == null ||
              importedFetched.isAfter(existingFetched))) {
        byUrl[repository.url] = repository;
      }
    }
    await extensionRepoStorage.save(byUrl.values.toList(growable: false));
  }
}
