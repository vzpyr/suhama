import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/extensions/extension_models.dart';
import 'package:suhama/extensions/extension_providers.dart';
import 'package:suhama/library/library_models.dart';
import 'package:suhama/library/library_providers.dart';
import 'package:suhama/players/text/text_page_model.dart';
import 'package:suhama/players/text/text_reader_screen.dart';
import 'package:suhama/progress/playback_progress_models.dart';
import 'package:suhama/progress/playback_progress_providers.dart';
import 'package:suhama/progress/playback_progress_storage.dart';
import 'package:suhama/screens/detail/detail_media_tab.dart';
import 'package:suhama/tracker/anilist_tracker_providers.dart';

class _EmptyLibraryNotifier extends LibraryNotifier {
  @override
  Future<List<LibraryEntry>> build() async => const [];
}

class _EmptyExtensionsNotifier extends InstalledExtensionsNotifier {
  @override
  Future<List<ExtensionRecord>> build() async => const [];
}

class _StaticProgressNotifier extends PlaybackProgressNotifier {
  _StaticProgressNotifier(this._entries);

  final Map<String, PlaybackProgress> _entries;

  @override
  Future<Map<String, PlaybackProgress>> build() async => _entries;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'storage stores one entry per media and wipes on replace or clear',
    () async {
      final Directory temp = await Directory.systemTemp.createTemp(
        'suhama_progress_',
      );
      addTearDown(() async {
        if (await temp.exists()) {
          await temp.delete(recursive: true);
        }
      });
      final PlaybackProgressStorage storage = PlaybackProgressStorage(temp);
      final DateTime now = DateTime.utc(2026, 12, 22, 12);

      await storage.save(
        PlaybackProgress(
          mediaKey: 'anime|AniList|1',
          episodeKey: 's0_e5',
          position: 600000,
          total: 1440000,
          sources: const [
            PlaybackSource(
              label: 'A-Stream',
              hoster: 'Server A',
              quality: '1080p',
            ),
            PlaybackSource(
              label: 'B-Stream',
              hoster: 'Server B',
              quality: '1080p',
            ),
          ],
          activeSourceIndex: 1,
          updatedAt: now,
        ),
      );
      await storage.save(
        PlaybackProgress(
          mediaKey: 'manga|AniList|2',
          episodeKey: 's0_e10',
          position: 11,
          total: 34,
          updatedAt: now,
        ),
      );

      Map<String, PlaybackProgress> loaded = await storage.load();
      expect(loaded.length, 2);
      expect(loaded['anime|AniList|1']?.episodeKey, 's0_e5');
      expect(loaded['anime|AniList|1']?.position, 600000);
      expect(loaded['anime|AniList|1']?.activeSourceIndex, 1);
      expect(loaded['anime|AniList|1']?.sources, const [
        PlaybackSource(label: 'A-Stream', hoster: 'Server A', quality: '1080p'),
        PlaybackSource(label: 'B-Stream', hoster: 'Server B', quality: '1080p'),
      ]);
      expect(loaded['manga|AniList|2']?.sources, isEmpty);
      expect(loaded['manga|AniList|2']?.activeSourceIndex, isNull);

      await storage.save(
        PlaybackProgress(
          mediaKey: 'anime|AniList|1',
          episodeKey: 's0_e6',
          position: 15000,
          total: 1440000,
          updatedAt: now.add(const Duration(minutes: 5)),
        ),
      );
      loaded = await storage.load();
      expect(loaded.length, 2);
      expect(loaded['anime|AniList|1']?.episodeKey, 's0_e6');
      expect(loaded['anime|AniList|1']?.position, 15000);

      await storage.clearForMedia('anime|AniList|1');
      loaded = await storage.load();
      expect(loaded.containsKey('anime|AniList|1'), isFalse);
      expect(loaded['manga|AniList|2']?.episodeKey, 's0_e10');
    },
  );

  test('notifier clears and replaces entries cleanly', () async {
    final Directory temp = await Directory.systemTemp.createTemp(
      'suhama_progress_notifier_',
    );
    addTearDown(() async {
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });
    final PlaybackProgressStorage storage = PlaybackProgressStorage(temp);
    final ProviderContainer container = ProviderContainer(
      overrides: [
        playbackProgressStorageProvider.overrideWith((ref) async => storage),
      ],
    );
    addTearDown(container.dispose);

    await container.read(playbackProgressProvider.future);
    final PlaybackProgressNotifier notifier = container.read(
      playbackProgressProvider.notifier,
    );
    await notifier.save(
      PlaybackProgress(
        mediaKey: 'anime|AniList|42',
        episodeKey: 's0_e5',
        position: 600000,
        updatedAt: DateTime.utc(2026, 12, 22),
      ),
    );
    expect(
      container
          .read(playbackProgressProvider)
          .value?['anime|AniList|42']
          ?.episodeKey,
      's0_e5',
    );
    await notifier.clearForMedia('anime|AniList|42');
    expect(
      container
          .read(playbackProgressProvider)
          .value
          ?.containsKey('anime|AniList|42'),
      isFalse,
    );
    expect(await storage.load(), isEmpty);
  });

  test('formats playback timestamps and episode keys', () {
    expect(formatPlaybackTimestamp(600000), '10:00');
    expect(formatPlaybackTimestamp(3723000), '1:02:03');
    expect(playbackEpisodeKey(number: 5, isMovie: false), 's0_e5');
    expect(playbackEpisodeKey(season: 2, number: 3, isMovie: false), 's2_e3');
    expect(playbackEpisodeKey(number: 1, isMovie: true), 'movie');
  });

  test('resolves active source only when ordered source metadata matches', () {
    final PlaybackProgress progress = PlaybackProgress(
      mediaKey: 'anime|AniList|7',
      episodeKey: 's0_e1',
      position: 270000,
      total: 1440000,
      sources: const [
        PlaybackSource(label: 'A-Stream', hoster: 'Host A', quality: '1080p'),
        PlaybackSource(label: 'B-Stream', hoster: 'Host B', quality: '720p'),
      ],
      activeSourceIndex: 1,
      updatedAt: DateTime.utc(2026, 12, 22),
    );

    expect(
      progress.resolveSourceIndex(const [
        PlaybackSource(label: 'A-Stream', hoster: 'Host A', quality: '1080p'),
        PlaybackSource(label: 'B-Stream', hoster: 'Host B', quality: '720p'),
      ]),
      1,
    );
    expect(
      progress.resolveSourceIndex(const [
        PlaybackSource(label: 'B-Stream', hoster: 'Host B', quality: '720p'),
        PlaybackSource(label: 'A-Stream', hoster: 'Host A', quality: '1080p'),
      ]),
      isNull,
    );
    expect(
      progress.resolveSourceIndex(const [
        PlaybackSource(label: 'A-Stream', hoster: 'Host A', quality: '1080p'),
      ]),
      isNull,
    );
    expect(
      progress.resolveSourceIndex(const [
        PlaybackSource(label: 'A-Stream', hoster: 'Host A', quality: '1080p'),
        PlaybackSource(label: 'B-Stream', hoster: 'Host B', quality: '1080p'),
      ]),
      isNull,
    );
    expect(
      PlaybackProgress(
        mediaKey: 'anime|AniList|7',
        episodeKey: 's0_e1',
        position: 270000,
        updatedAt: DateTime.utc(2026, 12, 22),
      ).resolveSourceIndex(const [
        PlaybackSource(label: 'A-Stream', hoster: 'Host A', quality: '1080p'),
      ]),
      isNull,
    );
  });

  test('rejects invalid saved source index in fromJson', () {
    expect(
      () => PlaybackProgress.fromJson({
        'mediaKey': 'anime|AniList|1',
        'episodeKey': 's0_e1',
        'position': 5000,
        'activeSourceIndex': 0,
        'updatedAt': DateTime.utc(2026, 12, 22).toIso8601String(),
      }),
      throwsFormatException,
    );
    expect(
      () => PlaybackProgress.fromJson({
        'mediaKey': 'anime|AniList|1',
        'episodeKey': 's0_e1',
        'position': 5000,
        'sources': [
          {'label': 'A-Stream'},
        ],
        'activeSourceIndex': 1,
        'updatedAt': DateTime.utc(2026, 12, 22).toIso8601String(),
      }),
      throwsFormatException,
    );
    expect(
      () => PlaybackProgress.fromJson({
        'mediaKey': 'anime|AniList|1',
        'episodeKey': 's0_e1',
        'position': 5000,
        'sources': 'invalid',
        'updatedAt': DateTime.utc(2026, 12, 22).toIso8601String(),
      }),
      throwsFormatException,
    );
  });

  testWidgets('DetailMediaTab displays saved resume timestamp and page', (
    WidgetTester tester,
  ) async {
    final DateTime now = DateTime.utc(2026, 12, 22);
    final MediaDetail animeDetail = const MediaDetail(
      summary: MediaSummary(
        id: '101',
        domain: MediaDomain.anime,
        provider: 'AniList',
        title: 'Test anime',
      ),
      episodes: [
        EpisodeInfo(number: 4, title: 'Four'),
        EpisodeInfo(number: 5, title: 'Five'),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          installedExtensionsProvider.overrideWith(
            _EmptyExtensionsNotifier.new,
          ),
          libraryProvider.overrideWith(_EmptyLibraryNotifier.new),
          anilistEntryProvider.overrideWith((ref, id) async => null),
          playbackProgressProvider.overrideWith(
            () => _StaticProgressNotifier({
              'anime|AniList|101': PlaybackProgress(
                mediaKey: 'anime|AniList|101',
                episodeKey: 's0_e5',
                position: 600000,
                total: 1440000,
                updatedAt: now,
              ),
            }),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: Scaffold(body: DetailMediaTab(detail: animeDetail)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('10:00 / 24:00'), findsOneWidget);

    final MediaDetail mangaDetail = const MediaDetail(
      summary: MediaSummary(
        id: '202',
        domain: MediaDomain.manga,
        provider: 'AniList',
        title: 'Test manga',
      ),
      episodes: [EpisodeInfo(number: 5, title: 'Chapter five')],
    );
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          installedExtensionsProvider.overrideWith(
            _EmptyExtensionsNotifier.new,
          ),
          libraryProvider.overrideWith(_EmptyLibraryNotifier.new),
          anilistEntryProvider.overrideWith((ref, id) async => null),
          playbackProgressProvider.overrideWith(
            () => _StaticProgressNotifier({
              'manga|AniList|202': PlaybackProgress(
                mediaKey: 'manga|AniList|202',
                episodeKey: 's0_e5',
                position: 11,
                total: 34,
                updatedAt: now,
              ),
            }),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: Scaffold(body: DetailMediaTab(detail: mangaDetail)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Page 12/34'), findsOneWidget);
  });

  testWidgets(
    'TextReaderScreen restores initialPageIndex and reports progress',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'text_reader_two_columns': false,
      });
      final String longText = List<String>.generate(
        260,
        (int i) => 'Paragraph $i with enough words to span multiple pages.',
      ).join('\n\n');
      int? lastSavedPage;
      int? lastTotal;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true),
            home: TextReaderScreen(
              title: 'Novel',
              chapterLabel: 'Chapter 1',
              initialPageIndex: 2,
              onProgressChanged: (int pageIndex, int pageCount) {
                lastSavedPage = pageIndex;
                lastTotal = pageCount;
              },
              sources: [
                ReaderTextSource(label: 'Chapter 1', content: longText),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('3/'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(lastSavedPage, 2);
      expect(lastTotal, isNotNull);
      expect(lastTotal!, greaterThan(2));
    },
  );
}
