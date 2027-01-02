import 'dart:convert';
import 'dart:typed_data';

import '../backup/backup_service.dart';
import '../extensions/extension_models.dart';
import '../storage/data_manifest.dart';
import '../storage/data_paths.dart';
import '../storage/data_scopes.dart';
import '../storage/data_store.dart';
import '../storage/tombstone.dart';
import 'nostr_client.dart';
import 'sync_crypto.dart';

class SyncResult {
  const SyncResult({
    required this.pulledSlices,
    required this.pushedSlices,
    required this.syncedAt,
    required this.changedScopes,
  });

  final int pulledSlices;
  final int pushedSlices;
  final DateTime syncedAt;
  final Set<DataScope> changedScopes;
}

class SyncService {
  const SyncService({
    required this.dataStore,
    required this.backupService,
    required this.keyStore,
    required this.transport,
  });

  final DataStore dataStore;
  final BackupService backupService;
  final SyncKeyStore keyStore;
  final NostrTransport transport;

  Future<SyncResult> sync({DateTime? now}) async {
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    final String? keyHex = await keyStore.read();
    if (keyHex == null) {
      throw const FormatException('No sync key configured');
    }
    final SyncState state = await dataStore.loadSyncState();
    final Set<DataScope> enabledScopes = state.enabledScopes;
    const List<String> relays = defaultNostrRelays;

    final DerivedSyncKeys keys = await DerivedSyncKeys.fromSyncKey(
      hexToBytes(keyHex),
    );
    final NostrBlobClient client = NostrBlobClient(transport: transport);

    final Set<DataScope> prefScopes = enabledScopes
        .where((DataScope s) => s.isPreferenceScope)
        .toSet();
    if (prefScopes.isNotEmpty) {
      await dataStore.flushPreferenceScopes(prefScopes, now: timestamp);
    }

    final BackupArchive localBefore = await backupService.collect(
      enabledScopes,
      now: timestamp,
    );

    DataManifest? remoteManifest;
    final NostrEvent? remoteManifestEvent = await client.fetchHeader(
      relays: relays,
      keys: keys,
      logicalPath: SuhamaPaths.manifestRelativePath,
    );
    final int baseEventTime = timestamp.millisecondsSinceEpoch ~/ 1000;
    final int publishCreatedAt =
        remoteManifestEvent != null &&
            remoteManifestEvent.createdAt >= baseEventTime
        ? remoteManifestEvent.createdAt + 1
        : baseEventTime;
    final Uint8List? remoteManifestBytes = remoteManifestEvent == null
        ? null
        : await client.getLogicalFile(
            relays: relays,
            keys: keys,
            logicalPath: SuhamaPaths.manifestRelativePath,
            headerEvent: remoteManifestEvent,
          );
    if (remoteManifestBytes != null) {
      remoteManifest = DataManifest.fromJson(
        jsonDecode(utf8.decode(remoteManifestBytes)),
      );
    }

    int pulled = 0;
    final Set<DataScope> changedScopes = {};
    final Map<String, Uint8List> downloadedFiles = {};

    if (remoteManifest != null) {
      final Set<String> pathsToFetch = {};
      for (final DataScope scope in enabledScopes) {
        final String path = scope.relativePath;
        final SliceInfo? remoteInfo = remoteManifest.slices[path];
        if (remoteInfo == null) {
          continue;
        }
        final SliceInfo? localInfo = localBefore.manifest.slices[path];
        if (localInfo != null && localInfo.sha256 == remoteInfo.sha256) {
          continue;
        }
        pathsToFetch.add(path);
      }

      if (pathsToFetch.isNotEmpty) {
        final Map<String, Uint8List> fetchedSlices = await client
            .getLogicalFiles(
              relays: relays,
              keys: keys,
              logicalPaths: pathsToFetch,
            );
        final Set<String> blobPathsToFetch = {};
        for (final DataScope scope in enabledScopes) {
          final String path = scope.relativePath;
          final Uint8List? remoteBytes = fetchedSlices[path];
          if (remoteBytes == null) {
            continue;
          }
          downloadedFiles[path] = remoteBytes;
          pulled++;
          changedScopes.add(scope);

          if (scope == DataScope.extensions) {
            final CollectionDocument<ExtensionRecord> doc =
                CollectionDocument.parse(
                  jsonDecode(utf8.decode(remoteBytes)),
                  decode: ExtensionRecord.fromJson,
                );
            for (final ExtensionRecord record in doc.entries) {
              final String? hash = record.blobSha256;
              if (hash == null) {
                continue;
              }
              final String blobPath = SuhamaPaths.extensionBlobRelativePath(
                hash,
              );
              if (localBefore.files.containsKey(blobPath)) {
                downloadedFiles[blobPath] = localBefore.files[blobPath]!;
                continue;
              }
              blobPathsToFetch.add(blobPath);
            }
          }
        }
        if (blobPathsToFetch.isNotEmpty) {
          final Map<String, Uint8List> fetchedBlobs = await client
              .getLogicalFiles(
                relays: relays,
                keys: keys,
                logicalPaths: blobPathsToFetch,
              );
          for (final String blobPath in blobPathsToFetch) {
            final Uint8List? blobBytes = fetchedBlobs[blobPath];
            if (blobBytes == null) {
              throw FormatException('Missing remote extension blob $blobPath');
            }
            final String expectedHash = blobPath
                .substring(SuhamaPaths.extensionBlobsPrefix.length)
                .replaceAll('.js', '');
            if (sha256Hex(blobBytes) != expectedHash) {
              throw FormatException('Checksum mismatch for blob $expectedHash');
            }
            downloadedFiles[blobPath] = blobBytes;
            pulled++;
          }
        }
      }
    }

    if (downloadedFiles.isNotEmpty) {
      final BackupArchive remoteArchive = BackupArchive(
        manifest: DataManifest(
          updatedAt: timestamp,
          slices: {
            for (final MapEntry<String, Uint8List> entry
                in downloadedFiles.entries)
              entry.key: SliceInfo(
                sha256: sha256Hex(entry.value),
                bytes: entry.value.length,
                updatedAt: timestamp,
              ),
          },
        ),
        files: downloadedFiles,
      );
      await backupService.import(
        remoteArchive,
        scopes: changedScopes,
        mode: BackupImportMode.merge,
        now: timestamp,
      );
    }

    final BackupArchive localAfter = await backupService.collect(
      enabledScopes,
      now: timestamp,
    );
    await dataStore.rebuildManifest(now: timestamp);

    int pushed = 0;
    final List<NostrEvent> eventsToPublish = [];
    final List<String> pathsToPush = localAfter.files.keys.toList()..sort();
    for (final String path in pathsToPush) {
      final Uint8List bytes = localAfter.files[path]!;
      final String localSha = sha256Hex(bytes);
      final SliceInfo? remoteInfo = remoteManifest?.slices[path];
      if (remoteInfo != null && remoteInfo.sha256 == localSha) {
        continue;
      }
      eventsToPublish.addAll(
        await client.encodeLogicalFileEvents(
          keys: keys,
          logicalPath: path,
          plaintext: bytes,
          createdAt: publishCreatedAt,
        ),
      );
      pushed++;
    }

    final Map<String, SliceInfo> nextRemoteSlices = {
      if (remoteManifest != null)
        for (final MapEntry<String, SliceInfo> entry
            in remoteManifest.slices.entries)
          if (!_isInScopes(entry.key, enabledScopes)) entry.key: entry.value,
      ...localAfter.manifest.slices,
    };

    final bool manifestChanged =
        remoteManifest == null ||
        pushed > 0 ||
        !_sliceMapsEqual(remoteManifest.slices, nextRemoteSlices);

    if (manifestChanged) {
      final DataManifest nextManifest = DataManifest(
        updatedAt: timestamp,
        slices: nextRemoteSlices,
      );
      eventsToPublish.addAll(
        await client.encodeLogicalFileEvents(
          keys: keys,
          logicalPath: SuhamaPaths.manifestRelativePath,
          plaintext: Uint8List.fromList(
            utf8.encode(jsonEncode(nextManifest.toJson())),
          ),
          createdAt: publishCreatedAt,
        ),
      );
    }

    if (eventsToPublish.isNotEmpty) {
      await transport.publish(relays: relays, events: eventsToPublish);
    }

    final SyncState refreshed = await dataStore.loadSyncState();
    final Map<String, String> lastSynced = {
      for (final MapEntry<String, SliceInfo> entry in nextRemoteSlices.entries)
        entry.key: entry.value.sha256,
    };
    await dataStore.saveSyncState(
      refreshed.copyWith(
        lastSyncAt: timestamp,
        clearError: true,
        lastSyncedSlices: lastSynced,
      ),
    );

    return SyncResult(
      pulledSlices: pulled,
      pushedSlices: pushed,
      syncedAt: timestamp,
      changedScopes: changedScopes,
    );
  }

  bool _isInScopes(String relativePath, Set<DataScope> scopes) {
    final DataScope? scope = DataScope.fromRelativePath(relativePath);
    return scope != null && scopes.contains(scope);
  }

  bool _sliceMapsEqual(Map<String, SliceInfo> a, Map<String, SliceInfo> b) {
    if (a.length != b.length) {
      return false;
    }
    for (final MapEntry<String, SliceInfo> entry in a.entries) {
      final SliceInfo? other = b[entry.key];
      if (other == null || other.sha256 != entry.value.sha256) {
        return false;
      }
    }
    return true;
  }
}
