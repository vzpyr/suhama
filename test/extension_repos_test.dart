import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/extensions/extension_models.dart';
import 'package:suhama/extensions/extension_providers.dart';
import 'package:suhama/extensions/extension_repo_models.dart';
import 'package:suhama/extensions/extension_repo_providers.dart';
import 'package:suhama/extensions/extension_repo_service.dart';
import 'package:suhama/extensions/extension_repo_storage.dart';
import 'package:suhama/extensions/extension_runtime.dart';
import 'package:suhama/extensions/extension_service.dart';
import 'package:suhama/extensions/extension_storage.dart';
import 'package:suhama/screens/extensions/extension_repos_screen.dart';
import 'package:suhama/screens/extensions/extensions_screen.dart';

Map<String, Object?> _validEntry({
  String id = 'com.example.anime',
  String title = 'Example anime',
  int apiVersion = 1,
  String version = '1.0.0',
  int versionCode = 1,
  String format = 'suhama',
  String url = 'anime/example.js',
  String iconUrl = 'icons/example.png',
  String language = 'en',
  String description = '',
  bool nsfw = false,
  String? sha256,
}) {
  return {
    'apiVersion': apiVersion,
    'id': id,
    'title': title,
    'version': version,
    'versionCode': versionCode,
    'format': format,
    'url': url,
    'iconUrl': iconUrl,
    'language': language,
    'description': description,
    'nsfw': nsfw,
    'sha256': ?sha256,
  };
}

Map<String, Object?> _validManifest({
  List<Object?> anime = const [],
  List<Object?> tv = const [],
  List<Object?> manga = const [],
  List<Object?> books = const [],
}) {
  return {
    'schemaVersion': 1,
    'name': 'Test repo',
    'description': '',
    'iconUrl': '',
    'extensions': {'anime': anime, 'tv': tv, 'manga': manga, 'books': books},
  };
}

class _StubHttpAdapter implements HttpClientAdapter {
  _StubHttpAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeInstalledNotifier extends InstalledExtensionsNotifier {
  _FakeInstalledNotifier(this._records);

  final List<ExtensionRecord> _records;

  @override
  Future<List<ExtensionRecord>> build() async => _records;
}

class _FakeReposNotifier extends ExtensionReposNotifier {
  _FakeReposNotifier(this._repos);

  final List<ExtensionRepoRecord> _repos;
  ExtensionRepoEntry? lastInstalledEntry;
  MediaDomain? lastInstalledDomain;

  @override
  Future<List<ExtensionRepoRecord>> build() async => _repos;

  @override
  Future<int> refreshAll() async => 0;

  @override
  Future<ExtensionImportResult> installEntry(
    ExtensionRepoEntry entry, {
    MediaDomain? domain,
  }) async {
    lastInstalledEntry = entry;
    lastInstalledDomain = domain;
    return ExtensionImportResult(
      record: ExtensionRecord(
        metadata: ExtensionMetadata(
          apiVersion: 1,
          id: entry.id,
          title: entry.title,
          version: entry.version,
          versionCode: entry.versionCode,
          domain: domain ?? entry.domain,
        ),
      ),
      updated: false,
    );
  }
}

class _FakeRuntime extends ExtensionRuntime {
  const _FakeRuntime(this.descriptor);

  final Map<String, Object?> descriptor;

  @override
  Future<Object?> inspectSource(String source) async => descriptor;
}

Map<String, Object?> _descriptor({
  required String id,
  required String domain,
  String title = 'Example anime',
  String version = '1.0.0',
  int versionCode = 1,
}) {
  final String contentMethod = switch (domain) {
    'anime' || 'tv' => 'streams',
    'manga' => 'pages',
    _ => 'chapter',
  };
  return {
    'validDefault': true,
    'fields': {
      'apiVersion': {'present': true, 'type': 'number', 'value': 1},
      'id': {'present': true, 'type': 'string', 'value': id},
      'title': {'present': true, 'type': 'string', 'value': title},
      'version': {'present': true, 'type': 'string', 'value': version},
      'versionCode': {'present': true, 'type': 'number', 'value': versionCode},
      'domain': {'present': true, 'type': 'string', 'value': domain},
    },
    'methods': {'search': true, 'details': true, contentMethod: true},
  };
}

void main() {
  group('ExtensionRepoManifest', () {
    final Uri baseUri = Uri.parse(
      'https://raw.githubusercontent.com/alice/my-repo/main/index.json',
    );

    test('parses strict Suhama manifest and resolves relative URLs', () {
      final ExtensionRepoManifest manifest = ExtensionRepoManifest.parse(
        _validManifest(
          anime: [_validEntry(url: 'anime/a.js', iconUrl: 'icons/a.png')],
          manga: [
            _validEntry(
              id: 'com.example.manga',
              format: 'mangayomi',
              url: 'https://cdn.example.com/m.js',
              iconUrl: '',
              language: '',
              nsfw: true,
              sha256: 'a' * 64,
            ),
          ],
        ),
        repoUrl: baseUri.toString(),
        baseUri: baseUri,
      );

      expect(manifest.kind, ExtensionRepoKind.suhama);
      expect(manifest.name, 'Test repo');
      expect(manifest.entries.length, 2);
      expect(
        manifest.entries.first.url,
        'https://raw.githubusercontent.com/alice/my-repo/main/anime/a.js',
      );
      expect(
        manifest.entries.first.iconUrl,
        'https://raw.githubusercontent.com/alice/my-repo/main/icons/a.png',
      );
      expect(manifest.entries.last.format, ExtensionFormat.mangayomi);
      expect(manifest.entries.last.domain, MediaDomain.manga);
      expect(manifest.entries.last.nsfw, isTrue);
      expect(manifest.entries.last.sha256, 'a' * 64);
    });

    test('rejects missing required fields and missing domain buckets', () {
      final Map<String, Object?> missingDesc = _validManifest();
      missingDesc.remove('description');
      expect(
        () => ExtensionRepoManifest.parse(
          missingDesc,
          repoUrl: baseUri.toString(),
          baseUri: baseUri,
        ),
        throwsFormatException,
      );

      final Map<String, Object?> missingTv = _validManifest();
      (missingTv['extensions']! as Map<String, Object?>).remove('tv');
      expect(
        () => ExtensionRepoManifest.parse(
          missingTv,
          repoUrl: baseUri.toString(),
          baseUri: baseUri,
        ),
        throwsFormatException,
      );

      final Map<String, Object?> missingLang = _validEntry();
      missingLang.remove('language');
      expect(
        () => ExtensionRepoManifest.parse(
          _validManifest(anime: [missingLang]),
          repoUrl: baseUri.toString(),
          baseUri: baseUri,
        ),
        throwsFormatException,
      );

      final Map<String, Object?> badSha = _validEntry(sha256: 'not-a-hash');
      expect(
        () => ExtensionRepoManifest.parse(
          _validManifest(anime: [badSha]),
          repoUrl: baseUri.toString(),
          baseUri: baseUri,
        ),
        throwsFormatException,
      );
    });

    test(
      'parses Mangayomi index array, filters to JS, and names user/repo',
      () {
        final ExtensionRepoManifest manifest = ExtensionRepoManifest.parse(
          [
            {
              'name': 'Dart source',
              'id': 100,
              'itemType': 0,
              'sourceCodeLanguage': 0,
              'sourceCodeUrl': 'https://example.com/dart.dart',
              'version': '1.0.0',
            },
            {
              'name': 'JS manga',
              'id': 200,
              'itemType': 0,
              'sourceCodeLanguage': 1,
              'sourceCodeUrl': 'javascript/en/jsmanga.js',
              'iconUrl': 'icons/manga.png',
              'lang': 'en',
              'notes': 'A note',
              'isNsfw': true,
              'version': '1.2.3',
            },
            {
              'name': 'JS anime',
              'id': 300,
              'itemType': 1,
              'sourceCodeUrl': 'https://example.com/anime.js',
              'version': '2.0.0',
            },
          ],
          repoUrl: baseUri.toString(),
          baseUri: baseUri,
        );

        expect(manifest.kind, ExtensionRepoKind.mangayomi);
        expect(manifest.name, 'alice/my-repo');
        expect(manifest.entries.length, 2);
        expect(manifest.entries[0].id, 'mangayomi.200');
        expect(manifest.entries[0].domain, MediaDomain.manga);
        expect(manifest.entries[0].versionCode, 1002003);
        expect(manifest.entries[0].format, ExtensionFormat.mangayomi);
        expect(manifest.entries[0].nsfw, isTrue);
        expect(
          manifest.entries[0].url,
          'https://raw.githubusercontent.com/alice/my-repo/main/javascript/en/jsmanga.js',
        );
        expect(manifest.entries[1].id, 'mangayomi.300');
        expect(manifest.entries[1].domain, MediaDomain.anime);
      },
    );

    test('deduplicates by id preferring higher versionCode then suhama', () {
      const ExtensionRepoEntry oldSuhama = ExtensionRepoEntry(
        apiVersion: 1,
        id: 'com.dup',
        title: 'Dup',
        version: '1.0.0',
        versionCode: 1,
        domain: MediaDomain.anime,
        format: ExtensionFormat.suhama,
        url: 'https://example.com/a.js',
        iconUrl: '',
        language: 'en',
        description: '',
        nsfw: false,
        repoUrl: 'https://example.com/1.json',
        repoName: 'One',
      );
      const ExtensionRepoEntry newMangayomi = ExtensionRepoEntry(
        apiVersion: 1,
        id: 'com.dup',
        title: 'Dup',
        version: '2.0.0',
        versionCode: 2,
        domain: MediaDomain.anime,
        format: ExtensionFormat.mangayomi,
        url: 'https://example.com/b.js',
        iconUrl: '',
        language: 'en',
        description: '',
        nsfw: false,
        repoUrl: 'https://example.com/2.json',
        repoName: 'Two',
      );
      const ExtensionRepoEntry tiedSuhama = ExtensionRepoEntry(
        apiVersion: 1,
        id: 'com.dup',
        title: 'Dup',
        version: '2.0.0',
        versionCode: 2,
        domain: MediaDomain.anime,
        format: ExtensionFormat.suhama,
        url: 'https://example.com/c.js',
        iconUrl: '',
        language: 'en',
        description: '',
        nsfw: false,
        repoUrl: 'https://example.com/3.json',
        repoName: 'Three',
      );

      final List<ExtensionRepoEntry> agg = aggregateRepoEntries([
        const ExtensionRepoRecord(
          url: 'https://example.com/1.json',
          kind: ExtensionRepoKind.suhama,
          name: 'One',
          description: '',
          iconUrl: '',
          entries: [oldSuhama],
        ),
        const ExtensionRepoRecord(
          url: 'https://example.com/2.json',
          kind: ExtensionRepoKind.suhama,
          name: 'Two',
          description: '',
          iconUrl: '',
          entries: [newMangayomi],
        ),
        const ExtensionRepoRecord(
          url: 'https://example.com/3.json',
          kind: ExtensionRepoKind.suhama,
          name: 'Three',
          description: '',
          iconUrl: '',
          entries: [tiedSuhama],
        ),
      ]);

      expect(agg.length, 1);
      expect(agg.single.url, 'https://example.com/c.js');
    });

    test('accepts both http and https repo URLs', () {
      expect(
        validateRepoUrl('http://127.0.0.1:8080/index.json'),
        'http://127.0.0.1:8080/index.json',
      );
      expect(
        validateRepoUrl('https://example.com/index.json'),
        'https://example.com/index.json',
      );
      expect(
        () => validateRepoUrl('ftp://example.com/index.json'),
        throwsFormatException,
      );
    });
  });

  group('ExtensionRepoStorage', () {
    test('round-trips repositories with cached entries', () async {
      final Directory temp = await Directory.systemTemp.createTemp(
        'suhama_repo_storage_',
      );
      addTearDown(() => temp.delete(recursive: true));
      final ExtensionRepoStorage storage = ExtensionRepoStorage(temp);
      final List<ExtensionRepoRecord> repos = [
        ExtensionRepoRecord(
          url: 'https://example.com/index.json',
          kind: ExtensionRepoKind.suhama,
          name: 'Test repo',
          description: '',
          iconUrl: '',
          lastFetchedAt: DateTime.utc(2026, 1, 1, 12, 0),
          entries: const [
            ExtensionRepoEntry(
              apiVersion: 1,
              id: 'com.example.one',
              title: 'One',
              version: '1.0.0',
              versionCode: 1,
              domain: MediaDomain.anime,
              format: ExtensionFormat.suhama,
              url: 'https://example.com/one.js',
              iconUrl: '',
              language: 'en',
              description: '',
              nsfw: false,
              repoUrl: 'https://example.com/index.json',
              repoName: 'Test repo',
            ),
          ],
        ),
      ];
      await storage.save(repos);
      final List<ExtensionRepoRecord> loaded = await storage.load();
      expect(loaded.length, 1);
      expect(loaded.single.name, 'Test repo');
      expect(loaded.single.entries.single.id, 'com.example.one');
    });
  });

  group('ExtensionRepoService', () {
    test('rejects sha256 mismatch and metadata mismatch on install', () async {
      final Directory temp = await Directory.systemTemp.createTemp(
        'suhama_repo_svc_',
      );
      addTearDown(() => temp.delete(recursive: true));
      const String script = 'export default {};';
      final List<int> scriptBytes = utf8.encode(script);
      final String validHash = sha256.convert(scriptBytes).toString();
      final Dio dio = Dio()
        ..httpClientAdapter = _StubHttpAdapter(
          (RequestOptions options) => ResponseBody.fromBytes(scriptBytes, 200),
        );
      final ExtensionRepoService repoService = ExtensionRepoService(
        extensionService: ExtensionService(
          storage: ExtensionStorage(temp),
          runtime: _FakeRuntime(
            _descriptor(
              id: 'com.example.real',
              domain: 'anime',
              versionCode: 1,
            ),
          ),
        ),
        dioOverride: dio,
      );

      final ExtensionRepoEntry badHash = ExtensionRepoEntry(
        apiVersion: 1,
        id: 'com.example.real',
        title: 'Real',
        version: '1.0.0',
        versionCode: 1,
        domain: MediaDomain.anime,
        format: ExtensionFormat.suhama,
        url: 'http://localhost/ext.js',
        iconUrl: '',
        language: 'en',
        description: '',
        nsfw: false,
        sha256: '0' * 64,
        repoUrl: 'http://localhost/index.json',
        repoName: 'Local',
      );
      await expectLater(
        () => repoService.installEntry(badHash),
        throwsA(isA<ExtensionException>()),
      );

      final ExtensionRepoEntry wrongId = ExtensionRepoEntry(
        apiVersion: 1,
        id: 'com.example.other',
        title: 'Other',
        version: '1.0.0',
        versionCode: 1,
        domain: MediaDomain.anime,
        format: ExtensionFormat.suhama,
        url: 'http://localhost/ext.js',
        iconUrl: '',
        language: 'en',
        description: '',
        nsfw: false,
        sha256: validHash,
        repoUrl: 'http://localhost/index.json',
        repoName: 'Local',
      );
      await expectLater(
        () => repoService.installEntry(wrongId),
        throwsA(isA<ExtensionException>()),
      );

      final ExtensionRepoEntry matching = ExtensionRepoEntry(
        apiVersion: 1,
        id: 'com.example.real',
        title: 'Real',
        version: '1.0.0',
        versionCode: 1,
        domain: MediaDomain.anime,
        format: ExtensionFormat.suhama,
        url: 'http://localhost/ext.js',
        iconUrl: '',
        language: 'en',
        description: '',
        nsfw: false,
        sha256: validHash,
        repoUrl: 'http://localhost/index.json',
        repoName: 'Local',
      );
      final ExtensionImportResult installed = await repoService.installEntry(
        matching,
      );
      expect(installed.record.metadata.id, 'com.example.real');
      expect(installed.updated, isFalse);
    });
  });

  group('Extensions UI', () {
    testWidgets(
      'switches Installed/Downloadable, hides import buttons, shows Mangayomi badge only',
      (WidgetTester tester) async {
        const ExtensionRecord installedSuhama = ExtensionRecord(
          metadata: ExtensionMetadata(
            apiVersion: 1,
            id: 'com.example.one',
            title: 'One source',
            version: '1.0.0',
            versionCode: 1,
            domain: MediaDomain.anime,
            language: 'en',
          ),
        );
        const ExtensionRecord installedMangayomi = ExtensionRecord(
          metadata: ExtensionMetadata(
            apiVersion: 1,
            id: 'mangayomi.55',
            title: 'Two source',
            version: '1.0.0',
            versionCode: 1000000,
            domain: MediaDomain.anime,
            language: 'ja',
          ),
        );
        const ExtensionRepoRecord repo = ExtensionRepoRecord(
          url: 'https://example.com/index.json',
          kind: ExtensionRepoKind.suhama,
          name: 'Example repo',
          description: '',
          iconUrl: '',
          entries: [
            ExtensionRepoEntry(
              apiVersion: 1,
              id: 'com.example.one',
              title: 'One source',
              version: '2.0.0',
              versionCode: 2,
              domain: MediaDomain.anime,
              format: ExtensionFormat.suhama,
              url: 'https://example.com/one.js',
              iconUrl: '',
              language: 'en',
              description: '',
              nsfw: false,
              repoUrl: 'https://example.com/index.json',
              repoName: 'Example repo',
            ),
            ExtensionRepoEntry(
              apiVersion: 1,
              id: 'mangayomi.55',
              title: 'Two source',
              version: '2.0.0',
              versionCode: 2000000,
              domain: MediaDomain.anime,
              format: ExtensionFormat.mangayomi,
              url: 'https://example.com/two.js',
              iconUrl: '',
              language: 'ja',
              description: '',
              nsfw: true,
              repoUrl: 'https://example.com/index.json',
              repoName: 'Example repo',
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              installedExtensionsProvider.overrideWith(
                () => _FakeInstalledNotifier([
                  installedSuhama,
                  installedMangayomi,
                ]),
              ),
              extensionReposProvider.overrideWith(
                () => _FakeReposNotifier([repo]),
              ),
            ],
            child: const MaterialApp(home: ExtensionsScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Installed'), findsOneWidget);
        expect(find.text('Downloadable'), findsOneWidget);
        expect(find.byTooltip('Import extension'), findsOneWidget);
        expect(find.byTooltip('Import Mangayomi extension'), findsOneWidget);
        expect(find.text('Update all'), findsOneWidget);
        expect(find.text('Update'), findsNWidgets(2));
        expect(find.text('Mangayomi'), findsOneWidget);
        expect(find.text('Suhama'), findsNothing);

        await tester.tap(find.text('Downloadable'));
        await tester.pumpAndSettle();

        expect(find.byTooltip('Import extension'), findsNothing);
        expect(find.byTooltip('Import Mangayomi extension'), findsNothing);
        expect(find.byTooltip('Manage repositories'), findsOneWidget);
        expect(find.text('Search extensions'), findsOneWidget);
        expect(find.text('NSFW'), findsOneWidget);
        expect(find.text('Mangayomi'), findsOneWidget);
        expect(find.text('Suhama'), findsNothing);
        expect(find.text('ja'), findsOneWidget);

        await tester.tap(find.text('ja'));
        await tester.pumpAndSettle();
        expect(find.text('Two source'), findsOneWidget);
        expect(find.text('One source'), findsNothing);
      },
    );

    testWidgets(
      'prompts for anime source type before installing from a repository',
      (WidgetTester tester) async {
        const ExtensionRepoRecord repo = ExtensionRepoRecord(
          url: 'https://example.com/anime.json',
          kind: ExtensionRepoKind.mangayomi,
          name: 'Example repo',
          description: '',
          iconUrl: '',
          entries: [
            ExtensionRepoEntry(
              apiVersion: 1,
              id: 'mangayomi.77',
              rawId: '77',
              title: 'Video source',
              version: '1.0.0',
              versionCode: 1000,
              domain: MediaDomain.anime,
              format: ExtensionFormat.mangayomi,
              url: 'https://example.com/video.js',
              iconUrl: '',
              language: 'de',
              description: '',
              nsfw: false,
              repoUrl: 'https://example.com/anime.json',
              repoName: 'Example repo',
            ),
          ],
        );
        final _FakeReposNotifier reposNotifier = _FakeReposNotifier([repo]);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              installedExtensionsProvider.overrideWith(
                () => _FakeInstalledNotifier(const []),
              ),
              extensionReposProvider.overrideWith(() => reposNotifier),
            ],
            child: const MaterialApp(home: ExtensionsScreen()),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Downloadable'));
        await tester.pumpAndSettle();
        expect(find.text('Video source'), findsOneWidget);
        await tester.tap(find.text('Install'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Choose extension type'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Anime'),
          ),
          findsOneWidget,
        );
        final Finder tvOption = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('TV and movies'),
        );
        expect(tvOption, findsOneWidget);
        await tester.tap(tvOption);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(reposNotifier.lastInstalledDomain, MediaDomain.tv);
      },
    );

    testWidgets(
      'ExtensionReposScreen shows repo name and Mangayomi badge only',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              extensionReposProvider.overrideWith(
                () => _FakeReposNotifier(const [
                  ExtensionRepoRecord(
                    url: 'https://example.com/suhama.json',
                    kind: ExtensionRepoKind.suhama,
                    name: 'Suhama list',
                    description: '',
                    iconUrl: '',
                    entries: [],
                  ),
                  ExtensionRepoRecord(
                    url: 'https://raw.githubusercontent.com/alice/ext/main/index.json',
                    kind: ExtensionRepoKind.mangayomi,
                    name: 'alice/ext',
                    description: '',
                    iconUrl: '',
                    entries: [],
                  ),
                ]),
              ),
            ],
            child: const MaterialApp(home: ExtensionReposScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Suhama list'), findsOneWidget);
        expect(find.text('alice/ext'), findsOneWidget);
        expect(find.text('Mangayomi'), findsOneWidget);
        expect(find.text('Suhama'), findsNothing);
      },
    );
  });
}
