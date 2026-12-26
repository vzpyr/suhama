import 'dart:convert';
import 'dart:io';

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
import 'package:suhama/screens/settings/backup_screen.dart';
import 'package:suhama/theme/app_theme.dart';
import 'package:suhama/theme/suhama_tokens.dart';

LibraryEntry _libraryEntry({
  String catalogId = '1',
  String title = 'Title',
  DateTime? updatedAt,
}) {
  final DateTime base = DateTime.utc(2026, 1, 1);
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
    openedAt: openedAt ?? DateTime.utc(2026, 1, 1),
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
  DateTime? fetchedAt,
}) {
  final DateTime base = DateTime.utc(2026, 1, 1);
  return ExtensionRepoRecord(
    url: url,
    kind: ExtensionRepoKind.suhama,
    name: 'Repo',
    description: 'Description',
    iconUrl: '',
    entries: const [],
    lastFetchedAt: fetchedAt ?? base,
  );
}

Future<BackupService> _service(
  Directory root, {
  Map<String, Object> initialPreferences = const {},
}) async {
  SharedPreferences.setMockInitialValues(initialPreferences);
  final Directory data = Directory('${root.path}/data');
  return BackupService(
    libraryStorage: LibraryStorage(data),
    historyStorage: HistoryStorage(data),
    extensionStorage: ExtensionStorage(Directory('${root.path}/extensions')),
    extensionRepoStorage: ExtensionRepoStorage(data),
    preferences: await SharedPreferences.getInstance(),
  );
}

void main() {
  group('backup serialization', () {
    test(
      'exports only selected categories into one parseable payload',
      () async {
        final Directory root = await Directory.systemTemp.createTemp('backup');
        addTearDown(() => root.delete(recursive: true));
        final BackupService service = await _service(root);
        await service.libraryStorage.write([_libraryEntry()]);
        await service.historyStorage.write([_historyEntry(title: 'History')]);

        final String encoded = await service.encode({BackupCategory.history});
        final Map<String, Object?> json =
            jsonDecode(encoded) as Map<String, Object?>;
        expect(json['format'], backupFormat);
        expect(json['version'], backupVersion);
        expect(json.containsKey('library'), isFalse);
        expect(json.containsKey('settings'), isFalse);
        expect(json.containsKey('extensions'), isFalse);
        expect(json.containsKey('history'), isTrue);

        final BackupPayload payload = service.decode(encoded);
        expect(payload.presentCategories, {BackupCategory.history});
        expect(payload.history!.single.title, 'History');
        expect(payload.library, isNull);
      },
    );

    test('exports all categories including settings and extensions', () async {
      final Directory root = await Directory.systemTemp.createTemp('backup');
      addTearDown(() => root.delete(recursive: true));
      final BackupService service = await _service(
        root,
        initialPreferences: {
          'theme_mode': 'dark',
          'theme_use_custom_color': true,
          'theme_custom_color': 123,
          'some_list': ['a', 'b'],
          'app_lock_enabled': true,
          'upscaler_cache_chapter': 'cache',
          'anime4k_tier_a': 'high',
        },
      );
      await service.libraryStorage.write([_libraryEntry()]);
      await service.historyStorage.write([_historyEntry()]);
      await service.extensionStorage.save(
        ExtensionRecord(metadata: _metadata()),
        'export default { id: "test.ext" };',
      );
      await service.extensionRepoStorage.save([_repository()]);

      final String encoded = await service.encode({...BackupCategory.values});
      final BackupPayload payload = service.decode(encoded);
      expect(payload.presentCategories, {...BackupCategory.values});
      expect(payload.settings!['theme_mode'], 'dark');
      expect(payload.settings!['some_list'], ['a', 'b']);
      expect(payload.settings!.containsKey('app_lock_enabled'), isFalse);
      expect(payload.settings!.containsKey('upscaler_cache_chapter'), isFalse);
      expect(payload.settings!.containsKey('anime4k_tier_a'), isFalse);
      expect(payload.extensions!.installed.single.metadata.id, 'test.ext');
      expect(
        payload.extensions!.installed.single.source,
        'export default { id: "test.ext" };',
      );
      expect(payload.extensions!.repositories.single.url, _repository().url);
    });

    test('rejects invalid and empty backup files', () async {
      final Directory root = await Directory.systemTemp.createTemp('backup');
      addTearDown(() => root.delete(recursive: true));
      final BackupService service = await _service(root);
      expect(() => service.decode('not json'), throwsA(isA<FormatException>()));
      expect(
        () => service.decode('{"format":"other","version":1}'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => service.decode('{"format":"suhama-backup","version":2}'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => service.decode(
          '{"format":"suhama-backup","version":1,"history":{"entries":[]}}',
        ),
        returnsNormally,
      );
      expect(
        () => service.decode('{"format":"suhama-backup","version":1}'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('backup import', () {
    test('merge keeps existing entries and prefers newer timestamps', () async {
      final Directory root = await Directory.systemTemp.createTemp('backup');
      addTearDown(() => root.delete(recursive: true));
      final BackupService service = await _service(root);
      await service.libraryStorage.write([
        _libraryEntry(
          catalogId: '1',
          title: 'Old',
          updatedAt: DateTime.utc(2026, 1, 5),
        ),
        _libraryEntry(catalogId: '2', title: 'Existing only'),
      ]);
      await service.historyStorage.write([
        _historyEntry(
          catalogId: '1',
          title: 'Old',
          openedAt: DateTime.utc(2026, 1, 5),
        ),
      ]);
      final BackupPayload payload = BackupPayload(
        library: [
          _libraryEntry(
            catalogId: '1',
            title: 'Older',
            updatedAt: DateTime.utc(2026, 1, 2),
          ),
          _libraryEntry(
            catalogId: '2',
            title: 'Newer',
            updatedAt: DateTime.utc(2026, 1, 6),
          ),
          _libraryEntry(catalogId: '3', title: 'Imported only'),
        ],
        history: [
          _historyEntry(
            catalogId: '1',
            title: 'Older',
            openedAt: DateTime.utc(2026, 1, 2),
          ),
          _historyEntry(
            catalogId: '2',
            title: 'Imported',
            openedAt: DateTime.utc(2026, 1, 3),
          ),
        ],
      );

      await service.import(
        payload,
        categories: {BackupCategory.library, BackupCategory.history},
        mode: BackupImportMode.merge,
      );

      final List<LibraryEntry> library = await service.libraryStorage.load();
      final Map<String, LibraryEntry> byKey = {
        for (final LibraryEntry entry in library) entry.catalogId: entry,
      };
      expect(byKey.keys.toSet(), {'1', '2', '3'});
      expect(byKey['1']!.title, 'Old');
      expect(byKey['2']!.title, 'Newer');
      final List<HistoryEntry> history = await service.historyStorage.load();
      expect(history.map((HistoryEntry entry) => entry.catalogId), ['1', '2']);
      expect(history.first.title, 'Old');
      expect(history.last.title, 'Imported');
    });

    test(
      'replace clears selected categories and keeps excluded preferences',
      () async {
        final Directory root = await Directory.systemTemp.createTemp('backup');
        addTearDown(() => root.delete(recursive: true));
        final BackupService service = await _service(
          root,
          initialPreferences: {
            'theme_mode': 'light',
            'old_key': 'old',
            'app_lock_enabled': true,
            'text_ai_cache': '{}',
          },
        );
        await service.libraryStorage.write([
          _libraryEntry(catalogId: '1', title: 'Old'),
        ]);
        await service.historyStorage.write([
          _historyEntry(catalogId: '1', title: 'Old'),
        ]);
        final BackupPayload payload = BackupPayload(
          library: [_libraryEntry(catalogId: '2', title: 'New')],
          history: [_historyEntry(catalogId: '2', title: 'New')],
          settings: {'theme_mode': 'dark', 'new_key': 'new'},
        );

        await service.import(
          payload,
          categories: {
            BackupCategory.library,
            BackupCategory.history,
            BackupCategory.settings,
          },
          mode: BackupImportMode.replace,
        );

        expect((await service.libraryStorage.load()).single.title, 'New');
        expect((await service.historyStorage.load()).single.title, 'New');
        expect(service.preferences.getString('theme_mode'), 'dark');
        expect(service.preferences.getString('new_key'), 'new');
        expect(service.preferences.getString('old_key'), isNull);
        expect(service.preferences.getBool('app_lock_enabled'), isTrue);
        expect(service.preferences.getString('text_ai_cache'), '{}');
      },
    );

    test(
      'merge settings keeps existing keys and applies imported values',
      () async {
        final Directory root = await Directory.systemTemp.createTemp('backup');
        addTearDown(() => root.delete(recursive: true));
        final BackupService service = await _service(
          root,
          initialPreferences: {'keep': 'value', 'theme_mode': 'light'},
        );
        final BackupPayload payload = BackupPayload(
          settings: {'theme_mode': 'dark', 'added': true, 'flag': 2.5},
        );
        await service.import(
          payload,
          categories: {BackupCategory.settings},
          mode: BackupImportMode.merge,
        );
        expect(service.preferences.getString('keep'), 'value');
        expect(service.preferences.getString('theme_mode'), 'dark');
        expect(service.preferences.getBool('added'), isTrue);
        expect(service.preferences.getDouble('flag'), 2.5);
      },
    );

    test('merges and replaces extensions and repositories', () async {
      final Directory root = await Directory.systemTemp.createTemp('backup');
      addTearDown(() => root.delete(recursive: true));
      final BackupService service = await _service(root);
      await service.extensionStorage.save(
        ExtensionRecord(metadata: _metadata(id: 'existing', versionCode: 1)),
        'existing source',
      );
      await service.extensionStorage.save(
        ExtensionRecord(metadata: _metadata(id: 'conflict', versionCode: 2)),
        'local newer source',
      );
      await service.extensionRepoStorage.save([
        _repository(
          url: 'https://example.com/old.json',
          fetchedAt: DateTime.utc(2026, 1, 5),
        ),
      ]);
      final BackupPayload payload = BackupPayload(
        extensions: BackupExtensions(
          installed: [
            BackupInstalledExtension(
              metadata: _metadata(id: 'conflict', versionCode: 1),
              source: 'imported older source',
            ),
            BackupInstalledExtension(
              metadata: _metadata(id: 'imported', versionCode: 1),
              source: 'imported source',
            ),
          ],
          repositories: [
            _repository(
              url: 'https://example.com/old.json',
              fetchedAt: DateTime.utc(2026, 1, 2),
            ),
            _repository(url: 'https://example.com/new.json'),
          ],
        ),
      );

      await service.import(
        payload,
        categories: {BackupCategory.extensions},
        mode: BackupImportMode.merge,
      );

      final List<ExtensionRecord> merged = await service.extensionStorage
          .loadInstalled();
      expect(merged.map((ExtensionRecord r) => r.metadata.id).toSet(), {
        'existing',
        'conflict',
        'imported',
      });
      expect(
        await service.extensionStorage.readSource('conflict'),
        'local newer source',
      );
      expect(
        await service.extensionStorage.readSource('imported'),
        'imported source',
      );
      final List<ExtensionRepoRecord> mergedRepos = await service
          .extensionRepoStorage
          .load();
      expect(mergedRepos.map((ExtensionRepoRecord r) => r.url).toSet(), {
        'https://example.com/old.json',
        'https://example.com/new.json',
      });

      await service.import(
        BackupPayload(
          extensions: BackupExtensions(
            installed: [
              BackupInstalledExtension(
                metadata: _metadata(id: 'replaced', versionCode: 1),
                source: 'replaced source',
              ),
            ],
            repositories: [
              _repository(url: 'https://example.com/replaced.json'),
            ],
          ),
        ),
        categories: {BackupCategory.extensions},
        mode: BackupImportMode.replace,
      );
      final List<ExtensionRecord> replaced = await service.extensionStorage
          .loadInstalled();
      expect(replaced.single.metadata.id, 'replaced');
      expect(await service.extensionStorage.readSource('existing'), isNull);
      final List<ExtensionRepoRecord> replacedRepos = await service
          .extensionRepoStorage
          .load();
      expect(replacedRepos.single.url, 'https://example.com/replaced.json');
    });
  });

  testWidgets('backup screen toggles category checkboxes and export state', (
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
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Extensions'), findsOneWidget);
    expect(find.byType(Checkbox), findsNWidgets(4));
    FilledButton exportButton() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Export'),
    );
    expect(exportButton().onPressed, isNotNull);

    for (final String label in [
      'Library',
      'History',
      'Settings',
      'Extensions',
    ]) {
      await tester.tap(find.text(label));
      await tester.pump();
    }
    expect(
      tester
          .widgetList<Checkbox>(find.byType(Checkbox))
          .every((Checkbox checkbox) => checkbox.value == false),
      isTrue,
    );
    expect(exportButton().onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}
