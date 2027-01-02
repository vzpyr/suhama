import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
import 'package:suhama/screens/settings/backup_screen.dart';
import 'package:suhama/storage/data_paths.dart';
import 'package:suhama/storage/data_scopes.dart';
import 'package:suhama/storage/data_store.dart';
import 'package:suhama/theme/app_theme.dart';
import 'package:suhama/theme/suhama_tokens.dart';

LibraryEntry _libraryEntry({
  String catalogId = '1',
  String title = 'Title',
  DateTime? updatedAt,
}) {
  final DateTime base = DateTime.utc(2027, 1, 1);
  return LibraryEntry(
    domain: MediaDomain.anime,
    provider: 'anilist',
    catalogId: catalogId,
    title: title,
    createdAt: base,
    updatedAt: updatedAt ?? base,
    tracking: const LibraryTracking(
      status: LibraryTrackingStatus.inProgress,
      rating: 8,
      progress: 4,
    ),
  );
}

HistoryEntry _historyEntry({
  String catalogId = '1',
  String title = 'Title',
  DateTime? openedAt,
}) {
  return HistoryEntry(
    domain: MediaDomain.anime,
    provider: 'anilist',
    catalogId: catalogId,
    title: title,
    openedAt: openedAt ?? DateTime.utc(2027, 1, 1),
  );
}

ExtensionMetadata _metadata({String id = 'test.ext', int versionCode = 1}) {
  return ExtensionMetadata(
    apiVersion: 1,
    id: id,
    title: 'Test extension',
    version: '1.$versionCode.0',
    versionCode: versionCode,
    domain: MediaDomain.anime,
  );
}

ExtensionRepoRecord _repository({
  String url = 'https://example.com/repo.json',
  DateTime? updatedAt,
}) {
  final DateTime base = DateTime.utc(2027, 1, 1);
  return ExtensionRepoRecord(
    url: url,
    kind: ExtensionRepoKind.suhama,
    name: 'Repo',
    description: 'Description',
    iconUrl: '',
    entries: const [],
    lastFetchedAt: updatedAt ?? base,
    updatedAt: updatedAt ?? base,
  );
}

Future<BackupService> _service(
  Directory root, {
  Map<String, Object> initialPreferences = const {},
}) async {
  SharedPreferences.setMockInitialValues(initialPreferences);
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  final Directory dataDir = SuhamaPaths.dataDir(root);
  final Directory deviceDir = SuhamaPaths.deviceDir(root);
  return BackupService(
    dataStore: DataStore(
      dataDir: dataDir,
      deviceDir: deviceDir,
      preferences: preferences,
    ),
    libraryStorage: LibraryStorage(dataDir),
    historyStorage: HistoryStorage(dataDir),
    progressStorage: PlaybackProgressStorage(dataDir),
    extensionStorage: ExtensionStorage(dataDir, deviceDir: deviceDir),
    extensionRepoStorage: ExtensionRepoStorage(dataDir),
  );
}

void main() {
  group('backup zip archive', () {
    test('exports only selected scopes with canonical paths', () async {
      final Directory root = await Directory.systemTemp.createTemp('backup');
      addTearDown(() => root.delete(recursive: true));
      final BackupService service = await _service(
        root,
        initialPreferences: {
          'theme_mode': 'dark',
          'theme_font_id': 'inter',
          'app_lock_enabled': true,
        },
      );
      await service.libraryStorage.write([_libraryEntry()]);
      await service.historyStorage.write([_historyEntry(title: 'History')]);
      await service.progressStorage.save(
        PlaybackProgress(
          mediaKey: libraryEntryKey(
            domain: MediaDomain.anime,
            provider: 'anilist',
            catalogId: '1',
          ),
          episodeKey: 's1_e2',
          position: 1000,
          updatedAt: DateTime.utc(2027, 1, 1),
        ),
      );
      await service.extensionStorage.save(
        ExtensionRecord(metadata: _metadata()),
        'export default {};',
      );

      final Uint8List zip = await service.encode({
        DataScope.history,
        DataScope.progress,
        DataScope.colorAndTheme,
        DataScope.extensions,
      });
      final BackupArchive archive = service.decode(zip);

      expect(
        archive.files.keys,
        containsAll([
          'collections/history.json',
          'collections/progress.json',
          'collections/extensions.json',
          'settings/color_and_theme.json',
        ]),
      );
      expect(
        archive.files.keys.any((String k) => k.startsWith('blobs/extensions/')),
        isTrue,
      );
      expect(archive.files.containsKey('collections/library.json'), isFalse);
      expect(archive.files.containsKey('settings/font.json'), isFalse);
      final Map<String, Object?> themeJson = jsonDecode(
        utf8.decode(archive.files['settings/color_and_theme.json']!),
      ) as Map<String, Object?>;
      final Map<String, Object?> values =
          themeJson['values']! as Map<String, Object?>;
      expect(values['theme_mode'], 'dark');
      expect(values.containsKey('app_lock_enabled'), isFalse);
      expect(values.containsKey('theme_font_id'), isFalse);
    });

    test(
      'merges collections with tombstones and replaces scopes cleanly',
      () async {
        final Directory sourceRoot = await Directory.systemTemp.createTemp(
          'backup_src',
        );
        final Directory targetRoot = await Directory.systemTemp.createTemp(
          'backup_dst',
        );
        addTearDown(() => sourceRoot.delete(recursive: true));
        addTearDown(() => targetRoot.delete(recursive: true));

        final DateTime oldTime = DateTime.utc(2027, 1, 1, 10);
        final DateTime newTime = DateTime.utc(2027, 1, 1, 12);

        final BackupService source = await _service(sourceRoot);
        await source.libraryStorage.upsert(
          _libraryEntry(catalogId: '1', title: 'Newer', updatedAt: newTime),
          now: newTime,
        );
        await source.extensionRepoStorage.save([
          _repository(url: 'https://example.com/a.json', updatedAt: newTime),
        ], now: newTime);
        final Uint8List zip = await source.encode({
          DataScope.library,
          DataScope.extensionRepos,
        }, now: newTime);

        final BackupService target = await _service(targetRoot);
        await target.libraryStorage.upsert(
          _libraryEntry(catalogId: '1', title: 'Older', updatedAt: oldTime),
          now: oldTime,
        );
        await target.libraryStorage.upsert(
          _libraryEntry(catalogId: '2', title: 'Kept', updatedAt: oldTime),
          now: oldTime,
        );

        final BackupArchive archive = target.decode(zip);
        await target.import(
          archive,
          scopes: {DataScope.library, DataScope.extensionRepos},
          mode: BackupImportMode.merge,
          now: newTime,
        );
        final List<LibraryEntry> merged = await target.libraryStorage.load();
        expect(merged.length, 2);
        expect(
          merged.firstWhere((LibraryEntry e) => e.catalogId == '1').title,
          'Newer',
        );
        expect((await target.extensionRepoStorage.load()).length, 1);

        await target.import(
          archive,
          scopes: {DataScope.library},
          mode: BackupImportMode.replace,
          now: newTime,
        );
        final List<LibraryEntry> replaced = await target.libraryStorage.load();
        expect(replaced.map((LibraryEntry e) => e.catalogId), ['1']);
      },
    );

    test('rejects invalid zip archive', () async {
      final Directory root = await Directory.systemTemp.createTemp(
        'backup_bad',
      );
      addTearDown(() => root.delete(recursive: true));
      final BackupService service = await _service(root);
      expect(
        () => service.decode(Uint8List.fromList(utf8.encode('not a zip'))),
        throwsFormatException,
      );
    });
  });

  group('BackupScreen', () {
    testWidgets('renders grouped data scopes and actions', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.build(
              ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
            ),
            home: const BackupScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Backup'), findsOneWidget);
      expect(find.text('Export'), findsOneWidget);
      expect(find.text('Import'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('Playback progress'), findsOneWidget);
      expect(find.text('Extensions'), findsOneWidget);
      expect(SuhamaSpacing.lg, greaterThan(0));
    });
  });
}
