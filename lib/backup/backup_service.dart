import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../extensions/extension_models.dart';
import '../extensions/extension_repo_models.dart';
import '../extensions/extension_repo_storage.dart';
import '../extensions/extension_storage.dart';
import '../history/history_models.dart';
import '../history/history_storage.dart';
import '../library/library_models.dart';
import '../library/library_storage.dart';
import '../progress/playback_progress_models.dart';
import '../progress/playback_progress_storage.dart';
import '../storage/data_manifest.dart';
import '../storage/data_paths.dart';
import '../storage/data_scopes.dart';
import '../storage/data_store.dart';
import '../storage/tombstone.dart';

enum BackupImportMode { merge, replace }

class BackupArchive {
  const BackupArchive({required this.manifest, required this.files});

  final DataManifest manifest;
  final Map<String, Uint8List> files;

  Set<DataScope> get presentScopes {
    final Set<DataScope> scopes = {};
    for (final String path in files.keys) {
      final DataScope? scope = DataScope.fromRelativePath(path);
      if (scope != null && !path.startsWith(SuhamaPaths.extensionBlobsPrefix)) {
        scopes.add(scope);
      }
    }
    return scopes;
  }

  Uint8List encodeZip() {
    final Archive archive = Archive();
    final List<String> paths = files.keys.toList()..sort();
    final Uint8List manifestBytes = Uint8List.fromList(
      utf8.encode(jsonEncode(manifest.toJson())),
    );
    archive.addFile(
      ArchiveFile(
        SuhamaPaths.manifestRelativePath,
        manifestBytes.length,
        manifestBytes,
      ),
    );
    for (final String path in paths) {
      final Uint8List bytes = files[path]!;
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }
    final List<int> encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static BackupArchive decodeZip(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FormatException('File is not a valid backup archive');
    }
    final Map<String, Uint8List> files = {};
    Uint8List? manifestBytes;
    for (final ArchiveFile file in archive.files) {
      if (!file.isFile) {
        continue;
      }
      final String name = file.name.replaceAll('\\', '/');
      if (name.startsWith('/') || name.contains('..')) {
        throw FormatException('Invalid archive path: $name');
      }
      final Uint8List content = Uint8List.fromList(file.content);
      if (name == SuhamaPaths.manifestRelativePath) {
        manifestBytes = content;
      } else {
        files[name] = content;
      }
    }
    if (manifestBytes == null) {
      throw const FormatException('Backup archive is missing manifest.json');
    }
    final Object? decodedManifest;
    try {
      decodedManifest = jsonDecode(utf8.decode(manifestBytes));
    } on FormatException {
      throw const FormatException('Backup manifest is not valid JSON');
    }
    final DataManifest manifest = DataManifest.fromJson(decodedManifest);
    for (final MapEntry<String, SliceInfo> entry in manifest.slices.entries) {
      final Uint8List? fileBytes = files[entry.key];
      if (fileBytes == null) {
        throw FormatException('Backup archive is missing ${entry.key}');
      }
      if (sha256Hex(fileBytes) != entry.value.sha256) {
        throw FormatException('Backup checksum mismatch for ${entry.key}');
      }
    }
    final BackupArchive result = BackupArchive(
      manifest: manifest,
      files: Map<String, Uint8List>.unmodifiable(files),
    );
    if (result.presentScopes.isEmpty) {
      throw const FormatException('Backup archive contains no data');
    }
    return result;
  }
}

class BackupService {
  const BackupService({
    required this.dataStore,
    required this.libraryStorage,
    required this.historyStorage,
    required this.progressStorage,
    required this.extensionStorage,
    required this.extensionRepoStorage,
  });

  final DataStore dataStore;
  final LibraryStorage libraryStorage;
  final HistoryStorage historyStorage;
  final PlaybackProgressStorage progressStorage;
  final ExtensionStorage extensionStorage;
  final ExtensionRepoStorage extensionRepoStorage;

  Future<BackupArchive> collect(Set<DataScope> scopes, {DateTime? now}) async {
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    final Set<DataScope> prefScopes = scopes
        .where((DataScope s) => s.isPreferenceScope)
        .toSet();
    if (prefScopes.isNotEmpty) {
      await dataStore.flushPreferenceScopes(prefScopes, now: timestamp);
    }

    final Map<String, Uint8List> files = {};
    final Map<String, SliceInfo> slices = {};

    void put(String path, List<int> bytes) {
      final Uint8List data = Uint8List.fromList(bytes);
      files[path] = data;
      slices[path] = SliceInfo(
        sha256: sha256Hex(data),
        bytes: data.length,
        updatedAt: timestamp,
      );
    }

    if (scopes.contains(DataScope.library)) {
      final CollectionDocument<LibraryEntry> doc = await libraryStorage
          .loadDocument();
      put(
        SuhamaPaths.libraryRelativePath,
        utf8.encode(jsonEncode(doc.toJson((LibraryEntry e) => e.toJson()))),
      );
    }
    if (scopes.contains(DataScope.history)) {
      final CollectionDocument<HistoryEntry> doc = await historyStorage
          .loadDocument();
      put(
        SuhamaPaths.historyRelativePath,
        utf8.encode(jsonEncode(doc.toJson((HistoryEntry e) => e.toJson()))),
      );
    }
    if (scopes.contains(DataScope.progress)) {
      final CollectionDocument<PlaybackProgress> doc = await progressStorage
          .loadDocument();
      put(
        SuhamaPaths.progressRelativePath,
        utf8.encode(jsonEncode(doc.toJson((PlaybackProgress e) => e.toJson()))),
      );
    }
    if (scopes.contains(DataScope.extensionRepos)) {
      final CollectionDocument<ExtensionRepoRecord> doc =
          await extensionRepoStorage.loadDocument();
      put(
        SuhamaPaths.extensionReposRelativePath,
        utf8.encode(
          jsonEncode(doc.toJson((ExtensionRepoRecord e) => e.toJson())),
        ),
      );
    }
    if (scopes.contains(DataScope.extensions)) {
      final CollectionDocument<ExtensionRecord> doc = await extensionStorage
          .loadDocument();
      put(
        SuhamaPaths.extensionsRelativePath,
        utf8.encode(jsonEncode(doc.toJson((ExtensionRecord e) => e.toJson()))),
      );
      for (final ExtensionRecord record in doc.entries) {
        final String? hash = record.blobSha256;
        if (hash == null) {
          continue;
        }
        final List<int>? blob = await extensionStorage.readBlobBytes(hash);
        if (blob != null) {
          put(SuhamaPaths.extensionBlobRelativePath(hash), blob);
        }
      }
    }
    for (final DataScope scope in prefScopes) {
      final SettingsDocument doc = await dataStore.readSettingsSlice(scope);
      put(scope.relativePath, utf8.encode(jsonEncode(doc.toJson())));
    }

    return BackupArchive(
      manifest: DataManifest(updatedAt: timestamp, slices: slices),
      files: Map<String, Uint8List>.unmodifiable(files),
    );
  }

  Future<Uint8List> encode(Set<DataScope> scopes, {DateTime? now}) async {
    final BackupArchive archive = await collect(scopes, now: now);
    return archive.encodeZip();
  }

  BackupArchive decode(Uint8List bytes) => BackupArchive.decodeZip(bytes);

  Future<void> import(
    BackupArchive archive, {
    required Set<DataScope> scopes,
    required BackupImportMode mode,
    DateTime? now,
  }) async {
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    if (scopes.contains(DataScope.library)) {
      await _importCollection<LibraryEntry>(
        archive: archive,
        path: SuhamaPaths.libraryRelativePath,
        decode: LibraryEntry.fromJson,
        loadLocal: libraryStorage.loadDocument,
        writeLocal: (doc) => libraryStorage.writeDocument(doc, now: timestamp),
        keyOf: (LibraryEntry e) => e.key,
        updatedAtOf: (LibraryEntry e) => e.updatedAt,
        mode: mode,
        now: timestamp,
      );
    }
    if (scopes.contains(DataScope.history)) {
      await _importCollection<HistoryEntry>(
        archive: archive,
        path: SuhamaPaths.historyRelativePath,
        decode: HistoryEntry.fromJson,
        loadLocal: historyStorage.loadDocument,
        writeLocal: (doc) => historyStorage.writeDocument(doc, now: timestamp),
        keyOf: (HistoryEntry e) => e.key,
        updatedAtOf: (HistoryEntry e) => e.openedAt,
        mode: mode,
        now: timestamp,
      );
    }
    if (scopes.contains(DataScope.progress)) {
      await _importCollection<PlaybackProgress>(
        archive: archive,
        path: SuhamaPaths.progressRelativePath,
        decode: PlaybackProgress.fromJson,
        loadLocal: progressStorage.loadDocument,
        writeLocal: (doc) => progressStorage.writeDocument(doc, now: timestamp),
        keyOf: (PlaybackProgress e) => e.mediaKey,
        updatedAtOf: (PlaybackProgress e) => e.updatedAt,
        mode: mode,
        now: timestamp,
      );
    }
    if (scopes.contains(DataScope.extensionRepos)) {
      await _importCollection<ExtensionRepoRecord>(
        archive: archive,
        path: SuhamaPaths.extensionReposRelativePath,
        decode: ExtensionRepoRecord.fromJson,
        loadLocal: extensionRepoStorage.loadDocument,
        writeLocal: (doc) =>
            extensionRepoStorage.writeDocument(doc, now: timestamp),
        keyOf: (ExtensionRepoRecord e) => e.url,
        updatedAtOf: (ExtensionRepoRecord e) => e.effectiveUpdatedAt,
        mode: mode,
        now: timestamp,
      );
    }
    if (scopes.contains(DataScope.extensions)) {
      await _importExtensions(archive, mode, timestamp);
    }
    for (final DataScope scope in scopes) {
      if (!scope.isPreferenceScope) {
        continue;
      }
      final Uint8List? raw = archive.files[scope.relativePath];
      if (raw == null) {
        continue;
      }
      final SettingsDocument remote = SettingsDocument.parse(
        jsonDecode(utf8.decode(raw)),
        allowedKeys: scope.preferenceKeys.toSet(),
      );
      if (mode == BackupImportMode.replace) {
        await dataStore.applySettingsDocument(
          scope,
          remote,
          removeMissingKeys: true,
        );
      } else {
        await dataStore.flushPreferenceScopes({scope}, now: timestamp);
        final SettingsDocument local = await dataStore.readSettingsSlice(scope);
        final SettingsDocument merged = mergeSettings(
          local: local,
          remote: remote,
          allowedKeys: scope.preferenceKeys.toSet(),
        );
        await dataStore.applySettingsDocument(
          scope,
          merged,
          removeMissingKeys: false,
        );
      }
    }
    await dataStore.rebuildManifest(now: timestamp);
  }

  Future<void> _importCollection<T>({
    required BackupArchive archive,
    required String path,
    required T Function(Map<String, Object?> json) decode,
    required Future<CollectionDocument<T>> Function() loadLocal,
    required Future<void> Function(CollectionDocument<T> doc) writeLocal,
    required String Function(T entry) keyOf,
    required DateTime Function(T entry) updatedAtOf,
    required BackupImportMode mode,
    required DateTime now,
  }) async {
    final Uint8List? raw = archive.files[path];
    if (raw == null) {
      return;
    }
    final CollectionDocument<T> remote = CollectionDocument.parse(
      jsonDecode(utf8.decode(raw)),
      decode: decode,
    );
    if (mode == BackupImportMode.replace) {
      await writeLocal(remote);
      return;
    }
    final CollectionDocument<T> local = await loadLocal();
    final CollectionDocument<T> merged = mergeCollections<T>(
      local: local,
      remote: remote,
      keyOf: keyOf,
      updatedAtOf: updatedAtOf,
      now: now,
    );
    await writeLocal(merged);
  }

  Future<void> _importExtensions(
    BackupArchive archive,
    BackupImportMode mode,
    DateTime now,
  ) async {
    final Uint8List? rawIndex =
        archive.files[SuhamaPaths.extensionsRelativePath];
    if (rawIndex == null) {
      return;
    }
    final CollectionDocument<ExtensionRecord> remote = CollectionDocument.parse(
      jsonDecode(utf8.decode(rawIndex)),
      decode: ExtensionRecord.fromJson,
    );
    for (final ExtensionRecord record in remote.entries) {
      final String? hash = record.blobSha256;
      if (hash == null) {
        continue;
      }
      final String blobPath = SuhamaPaths.extensionBlobRelativePath(hash);
      final Uint8List? blobBytes = archive.files[blobPath];
      if (blobBytes == null) {
        throw FormatException('Backup archive is missing $blobPath');
      }
      if (sha256Hex(blobBytes) != hash) {
        throw FormatException('Backup checksum mismatch for $blobPath');
      }
      await extensionStorage.writeBlob(hash, blobBytes);
    }
    final CollectionDocument<ExtensionRecord> local = await extensionStorage
        .loadDocument();
    final CollectionDocument<ExtensionRecord> next;
    if (mode == BackupImportMode.replace) {
      next = remote;
    } else {
      next = mergeCollections<ExtensionRecord>(
        local: local,
        remote: remote,
        keyOf: (ExtensionRecord e) => e.metadata.id,
        updatedAtOf: (ExtensionRecord e) => e.effectiveUpdatedAt,
        now: now,
      );
    }
    await extensionStorage.writeDocument(next, now: now, pruneBlobs: true);
    if (mode == BackupImportMode.replace) {
      final Set<String> keepIds = {
        for (final ExtensionRecord record in next.entries) record.metadata.id,
      };
      for (final ExtensionRecord record in local.entries) {
        if (!keepIds.contains(record.metadata.id)) {
          final File cookie = extensionStorage.cookiesFile(record.metadata.id);
          if (await cookie.exists()) {
            await cookie.delete();
          }
        }
      }
    }
  }
}
