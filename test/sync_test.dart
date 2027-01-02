import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/backup/backup_service.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/extensions/extension_models.dart';
import 'package:suhama/extensions/extension_repo_models.dart';
import 'package:suhama/extensions/extension_repo_storage.dart';
import 'package:suhama/extensions/extension_storage.dart';
import 'package:suhama/history/history_models.dart';
import 'package:suhama/history/history_storage.dart';
import 'package:suhama/library/library_models.dart';
import 'package:suhama/library/library_storage.dart';
import 'package:suhama/progress/playback_progress_models.dart';
import 'package:suhama/progress/playback_progress_storage.dart';
import 'package:suhama/storage/data_paths.dart';
import 'package:suhama/storage/data_scopes.dart';
import 'package:suhama/storage/data_store.dart';
import 'package:suhama/sync/nostr_client.dart';
import 'package:suhama/sync/sync_crypto.dart';
import 'package:suhama/sync/sync_service.dart';

class _MemoryKeyStore implements SyncKeyStore {
  _MemoryKeyStore([this._value]);

  String? _value;

  @override
  Future<void> clear() async => _value = null;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String keyHex) async =>
      _value = normalizeSyncKeyHex(keyHex);
}

class _MemoryNostrTransport implements NostrTransport {
  final Map<String, Map<String, NostrEvent>> _store = {};

  @override
  Future<Map<String, NostrEvent>> fetchLatest({
    required List<String> relays,
    required String pubkey,
    required Set<String> dTags,
  }) async {
    final Map<String, NostrEvent> byTag = _store[pubkey] ?? const {};
    return {
      for (final String tag in dTags)
        if (byTag.containsKey(tag)) tag: byTag[tag]!,
    };
  }

  @override
  Future<void> publish({
    required List<String> relays,
    required List<NostrEvent> events,
  }) async {
    for (final NostrEvent event in events) {
      if (!event.verify()) {
        throw StateError('Invalid event signature');
      }
      final String? dTag = event.dTag;
      if (dTag == null) {
        continue;
      }
      final Map<String, NostrEvent> byTag = _store.putIfAbsent(
        event.pubkey,
        () => {},
      );
      final NostrEvent? existing = byTag[dTag];
      if (existing == null ||
          event.createdAt > existing.createdAt ||
          (event.createdAt == existing.createdAt &&
              event.id.compareTo(existing.id) < 0)) {
        byTag[dTag] = event;
      }
    }
  }
}

class _DeviceHarness {
  _DeviceHarness({
    required this.root,
    required this.dataStore,
    required this.libraryStorage,
    required this.historyStorage,
    required this.progressStorage,
    required this.extensionStorage,
    required this.extensionRepoStorage,
    required this.backupService,
    required this.syncService,
    required this.keyStore,
  });

  final Directory root;
  final DataStore dataStore;
  final LibraryStorage libraryStorage;
  final HistoryStorage historyStorage;
  final PlaybackProgressStorage progressStorage;
  final ExtensionStorage extensionStorage;
  final ExtensionRepoStorage extensionRepoStorage;
  final BackupService backupService;
  final SyncService syncService;
  final _MemoryKeyStore keyStore;
}

Future<_DeviceHarness> _createDevice({
  required String prefix,
  required _MemoryNostrTransport transport,
  required String keyHex,
  Map<String, Object> prefs = const {},
}) async {
  final Directory root = await Directory.systemTemp.createTemp(prefix);
  SharedPreferences.setMockInitialValues(prefs);
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  final Directory dataDir = SuhamaPaths.dataDir(root);
  final Directory deviceDir = SuhamaPaths.deviceDir(root);
  final DataStore dataStore = DataStore(
    dataDir: dataDir,
    deviceDir: deviceDir,
    preferences: preferences,
  );
  final LibraryStorage libraryStorage = LibraryStorage(dataDir);
  final HistoryStorage historyStorage = HistoryStorage(dataDir);
  final PlaybackProgressStorage progressStorage = PlaybackProgressStorage(
    dataDir,
  );
  final ExtensionStorage extensionStorage = ExtensionStorage(
    dataDir,
    deviceDir: deviceDir,
  );
  final ExtensionRepoStorage extensionRepoStorage = ExtensionRepoStorage(
    dataDir,
  );
  final BackupService backupService = BackupService(
    dataStore: dataStore,
    libraryStorage: libraryStorage,
    historyStorage: historyStorage,
    progressStorage: progressStorage,
    extensionStorage: extensionStorage,
    extensionRepoStorage: extensionRepoStorage,
  );
  final _MemoryKeyStore keyStore = _MemoryKeyStore(keyHex);
  final SyncService syncService = SyncService(
    dataStore: dataStore,
    backupService: backupService,
    keyStore: keyStore,
    transport: transport,
  );
  return _DeviceHarness(
    root: root,
    dataStore: dataStore,
    libraryStorage: libraryStorage,
    historyStorage: historyStorage,
    progressStorage: progressStorage,
    extensionStorage: extensionStorage,
    extensionRepoStorage: extensionRepoStorage,
    backupService: backupService,
    syncService: syncService,
    keyStore: keyStore,
  );
}

void main() {
  group('sync crypto and nostr chunking', () {
    test(
      'round-trips encrypted payload and rejects wrong key or path',
      () async {
        final DerivedSyncKeys keys = await DerivedSyncKeys.fromSyncKey(
          generateSyncKey(),
        );
        final DerivedSyncKeys other = await DerivedSyncKeys.fromSyncKey(
          generateSyncKey(),
        );
        final Uint8List plaintext = Uint8List.fromList(
          utf8.encode('hello world'),
        );
        final Uint8List envelope = await encryptSyncPayload(
          plaintext: plaintext,
          logicalPath: 'collections/library.json',
          encryptionKey: keys.encryptionKey,
        );
        final Uint8List decrypted = await decryptSyncPayload(
          envelope: envelope,
          logicalPath: 'collections/library.json',
          encryptionKey: keys.encryptionKey,
        );
        expect(utf8.decode(decrypted), 'hello world');
        await expectLater(
          () => decryptSyncPayload(
            envelope: envelope,
            logicalPath: 'collections/history.json',
            encryptionKey: keys.encryptionKey,
          ),
          throwsFormatException,
        );
        await expectLater(
          () => decryptSyncPayload(
            envelope: envelope,
            logicalPath: 'collections/library.json',
            encryptionKey: other.encryptionKey,
          ),
          throwsFormatException,
        );
      },
    );

    test('chunks large encrypted payloads identically for any path', () async {
      final DerivedSyncKeys keys = await DerivedSyncKeys.fromSyncKey(
        generateSyncKey(),
      );
      final _MemoryNostrTransport transport = _MemoryNostrTransport();
      final NostrBlobClient client = NostrBlobClient(transport: transport);
      final Random random = Random(42);
      final List<int> incompressible = List<int>.generate(
        90000,
        (_) => random.nextInt(256),
      );
      final Uint8List payload = Uint8List.fromList(incompressible);

      await client.putLogicalFile(
        relays: defaultNostrRelays,
        keys: keys,
        logicalPath: 'collections/library.json',
        plaintext: payload,
      );
      final Map<String, NostrEvent> stored =
          transport._store[keys.nostrPublicKeyHex]!;
      expect(stored.length, greaterThan(2));

      final Uint8List? restored = await client.getLogicalFile(
        relays: defaultNostrRelays,
        keys: keys,
        logicalPath: 'collections/library.json',
      );
      expect(restored, payload);
    });
  });

  group('sync service 1:1 parity', () {
    test('syncs collections, extension blobs, settings, ui, and respects tombstones and disabled scopes', () async {
      final String keyHex = bytesToHex(generateSyncKey());
      final _MemoryNostrTransport transport = _MemoryNostrTransport();
      final DateTime t1 = DateTime.utc(2027, 1, 1, 12);
      final DateTime t2 = DateTime.utc(2027, 1, 1, 13);

      final _DeviceHarness a = await _createDevice(
        prefix: 'sync_a_',
        transport: transport,
        keyHex: keyHex,
        prefs: {
          'theme_mode': 'dark',
          'player_speed': 1.5,
          'library_sort': 'title',
          'app_lock_enabled': true,
        },
      );
      addTearDown(() => a.root.delete(recursive: true));

      await a.libraryStorage.upsert(
        LibraryEntry(
          domain: MediaDomain.anime,
          provider: 'anilist',
          catalogId: '101',
          title: 'One',
          createdAt: t1,
          updatedAt: t1,
        ),
        now: t1,
      );
      await a.libraryStorage.upsert(
        LibraryEntry(
          domain: MediaDomain.anime,
          provider: 'anilist',
          catalogId: '102',
          title: 'Two',
          createdAt: t1,
          updatedAt: t1,
        ),
        now: t1,
      );
      await a.historyStorage.record(
        HistoryEntry(
          domain: MediaDomain.anime,
          provider: 'anilist',
          catalogId: '101',
          title: 'One',
          openedAt: t1,
        ),
      );
      await a.progressStorage.save(
        PlaybackProgress(
          mediaKey: libraryEntryKey(
            domain: MediaDomain.anime,
            provider: 'anilist',
            catalogId: '101',
          ),
          episodeKey: 's1_e3',
          position: 42000,
          total: 120000,
          updatedAt: t1,
        ),
      );
      await a.extensionRepoStorage.save([
        ExtensionRepoRecord(
          url: 'https://example.com/repo.json',
          kind: ExtensionRepoKind.suhama,
          name: 'Repo',
          description: 'Desc',
          iconUrl: '',
          entries: const [],
          updatedAt: t1,
        ),
      ], now: t1);
      await a.extensionStorage.save(
        ExtensionRecord(
          metadata: const ExtensionMetadata(
            apiVersion: 1,
            id: 'sample.ext',
            title: 'Sample',
            version: '1.0.0',
            versionCode: 1,
            domain: MediaDomain.anime,
          ),
          updatedAt: t1,
        ),
        'export default { search: () => [] };',
      );

      final SyncResult pushA = await a.syncService.sync(now: t1);
      expect(pushA.pushedSlices, greaterThan(0));

      final _DeviceHarness b = await _createDevice(
        prefix: 'sync_b_',
        transport: transport,
        keyHex: keyHex,
        prefs: {'theme_mode': 'light'},
      );
      addTearDown(() => b.root.delete(recursive: true));

      final SyncState bState = await b.dataStore.loadSyncState();
      await b.dataStore.saveSyncState(
        bState.copyWith(
          enabledScopes: DataScope.values
              .where((DataScope s) => s != DataScope.colorAndTheme)
              .toSet(),
        ),
      );

      final SyncResult pullB = await b.syncService.sync(now: t2);
      expect(pullB.pulledSlices, greaterThan(0));
      expect(
        (await b.libraryStorage.load()).map((LibraryEntry e) => e.catalogId),
        unorderedEquals(['101', '102']),
      );
      expect(
        (await b.historyStorage.load()).single.key,
        libraryEntryKey(
          domain: MediaDomain.anime,
          provider: 'anilist',
          catalogId: '101',
        ),
      );
      expect((await b.progressStorage.load()).length, 1);
      expect((await b.extensionRepoStorage.load()).length, 1);
      expect(
        await b.extensionStorage.readSource('sample.ext'),
        'export default { search: () => [] };',
      );
      expect(b.dataStore.preferences.getDouble('player_speed'), 1.5);
      expect(b.dataStore.preferences.getString('library_sort'), 'title');
      expect(b.dataStore.preferences.getString('theme_mode'), 'light');
      expect(b.dataStore.preferences.getBool('app_lock_enabled'), isNull);

      await b.libraryStorage.delete(
        libraryEntryKey(
          domain: MediaDomain.anime,
          provider: 'anilist',
          catalogId: '102',
        ),
        now: t2,
      );
      await b.syncService.sync(now: t2);

      await a.syncService.sync(now: t2.add(const Duration(seconds: 10)));
      expect(
        (await a.libraryStorage.load()).map((LibraryEntry e) => e.catalogId),
        ['101'],
      );
      final NostrBlobClient client = NostrBlobClient(transport: transport);
      final DerivedSyncKeys keys = await DerivedSyncKeys.fromSyncKey(
        hexToBytes(keyHex),
      );
      final Uint8List? remoteThemeBytes = await client.getLogicalFile(
        relays: defaultNostrRelays,
        keys: keys,
        logicalPath: DataScope.colorAndTheme.relativePath,
      );
      final Map<String, Object?> remoteTheme =
          jsonDecode(utf8.decode(remoteThemeBytes!)) as Map<String, Object?>;
      expect(
        (remoteTheme['values']! as Map<String, Object?>)['theme_mode'],
        'dark',
      );
      expect(
        (await a.dataStore.loadSyncState()).toJson().containsKey('relays'),
        isFalse,
      );
    });
  });
}
