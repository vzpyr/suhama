import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/catalogs/anilist_provider.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/extensions/extension_models.dart';
import 'package:suhama/extensions/extension_providers.dart';
import 'package:suhama/extensions/extension_service.dart';
import 'package:suhama/library/library_models.dart';
import 'package:suhama/library/library_providers.dart';
import 'package:suhama/screens/detail/detail_media_tab.dart';
import 'package:suhama/tracker/anilist_tracker_models.dart';
import 'package:suhama/tracker/anilist_tracker_providers.dart';
import 'package:suhama/tracker/simkl_tracker_models.dart';
import 'package:suhama/tracker/simkl_tracker_providers.dart';
import 'package:suhama/widgets/expressive_loader.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options);
  }
}

class _StaticLibraryNotifier extends LibraryNotifier {
  _StaticLibraryNotifier(this._entries);

  final List<LibraryEntry> _entries;

  @override
  Future<List<LibraryEntry>> build() async => _entries;
}

class _EmptyExtensionsNotifier extends InstalledExtensionsNotifier {
  @override
  Future<List<ExtensionRecord>> build() async => const [];
}

class _StaticExtensionsNotifier extends InstalledExtensionsNotifier {
  _StaticExtensionsNotifier(this._records);

  final List<ExtensionRecord> _records;

  @override
  Future<List<ExtensionRecord>> build() async => _records;
}

class _FakeExtensionService implements ExtensionService {
  _FakeExtensionService({required this.streamsCompleter});

  final Completer<ExtensionVideoContent> streamsCompleter;

  @override
  Future<ExtensionPagedResult> search(
    ExtensionRecord record,
    String query,
    int page,
  ) async {
    return const ExtensionPagedResult(
      items: [ExtensionMediaItem(id: 'item1', title: 'Test series')],
      hasMore: false,
    );
  }

  @override
  Future<ExtensionDetail> details(ExtensionRecord record, String itemId) async {
    return const ExtensionDetail(
      id: 'item1',
      title: 'Test series',
      entries: [
        ExtensionEntry(id: 'ep1', number: 1, title: 'One'),
        ExtensionEntry(id: 'ep2', number: 2, title: 'Two'),
      ],
    );
  }

  @override
  Future<ExtensionVideoContent> streams(
    ExtensionRecord record,
    String entryId,
  ) {
    return streamsCompleter.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ResponseBody _jsonResponse(Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    200,
    headers: const {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

MediaDetail _animeDetail({
  bool isMovie = false,
  List<EpisodeInfo> episodes = const [],
}) {
  return MediaDetail(
    summary: MediaSummary(
      id: '101',
      domain: isMovie ? MediaDomain.tv : MediaDomain.anime,
      provider: isMovie ? 'Simkl' : 'AniList',
      title: 'Test series',
      isMovie: isMovie,
    ),
    episodes: episodes,
  );
}

MediaDetail _simklDetail({
  bool isMovie = false,
  List<EpisodeInfo> episodes = const [],
}) {
  return MediaDetail(
    summary: MediaSummary(
      id: '202',
      domain: MediaDomain.tv,
      provider: 'Simkl',
      title: 'Test show',
      isMovie: isMovie,
    ),
    episodes: episodes,
  );
}

LibraryEntry _libraryEntry({
  required int progress,
  MediaDomain domain = MediaDomain.anime,
  String provider = 'AniList',
  String catalogId = '101',
}) {
  final DateTime now = DateTime.utc(2026, 1, 1);
  return LibraryEntry(
    domain: domain,
    provider: provider,
    catalogId: catalogId,
    title: 'Test series',
    createdAt: now,
    updatedAt: now,
    tracking: LibraryTracking(
      status: LibraryTrackingStatus.inProgress,
      progress: progress,
    ),
  );
}

AniListMediaTrackingInfo _anilistInfo({required int progress}) {
  return AniListMediaTrackingInfo(
    mediaId: 101,
    isManga: false,
    episodes: 12,
    entry: AniListMediaListEntry(
      id: 1,
      userId: 7,
      mediaId: 101,
      status: AniListListStatus.current,
      progress: progress,
    ),
  );
}

Widget _wrapTab({
  required MediaDetail detail,
  List<LibraryEntry> libraryEntries = const [],
  AniListMediaTrackingInfo? anilistInfo,
  SimklMediaListEntry? simklEntry,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      installedExtensionsProvider.overrideWith(_EmptyExtensionsNotifier.new),
      libraryProvider.overrideWith(
        () => _StaticLibraryNotifier(libraryEntries),
      ),
      anilistEntryProvider.overrideWith((ref, id) async => anilistInfo),
      simklEntryProvider.overrideWith((ref, args) => AsyncData(simklEntry)),
    ],
    child: MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(body: DetailMediaTab(detail: detail)),
    ),
  );
}

void main() {
  test(
    'AniListCatalogProvider parses streaming episodes and airing schedule',
    () async {
      final int pastEpoch =
          DateTime.now()
              .toUtc()
              .subtract(const Duration(days: 7))
              .millisecondsSinceEpoch ~/
          1000;
      final int futureEpoch =
          DateTime.now()
              .toUtc()
              .add(const Duration(days: 7))
              .millisecondsSinceEpoch ~/
          1000;
      String? capturedQuery;
      final Dio dio = Dio()
        ..httpClientAdapter = _MockAdapter((RequestOptions options) async {
          final Map<String, dynamic> body =
              options.data as Map<String, dynamic>;
          capturedQuery = body['query'] as String?;
          return _jsonResponse({
            'data': {
              'Media': {
                'id': 101,
                'type': 'ANIME',
                'format': 'TV',
                'title': {
                  'userPreferred': 'Test series',
                  'english': 'Test series',
                },
                'streamingEpisodes': [
                  {
                    'title': 'Episode 2 - Second step',
                    'thumbnail': 'https://example.com/ep2.jpg',
                  },
                  {
                    'title': 'Episode 1.5 - Recap',
                    'thumbnail': 'https://example.com/recap.jpg',
                  },
                  {
                    'title': 'Episode 1: First step',
                    'thumbnail': 'https://example.com/ep1.jpg',
                  },
                ],
                'airingSchedule': {
                  'nodes': [
                    {'episode': 1, 'airingAt': pastEpoch},
                    {'episode': 2, 'airingAt': pastEpoch},
                    {'episode': 3, 'airingAt': futureEpoch},
                  ],
                },
              },
            },
          });
        });

      final AniListCatalogProvider provider = AniListCatalogProvider(
        dio,
        MediaDomain.anime,
      );
      final MediaDetail detail = await provider.fetchDetail('101');
      expect(capturedQuery, contains('streamingEpisodes'));
      expect(capturedQuery, contains('airingSchedule'));
      expect(detail.episodes.length, 3);
      expect(detail.episodes[0].number, 1);
      expect(detail.episodes[0].title, 'First step');
      expect(detail.episodes[0].thumbnailUrl, 'https://example.com/ep1.jpg');
      expect(detail.episodes[0].isAired, isTrue);
      expect(detail.episodes[0].airDate, isNotNull);
      expect(detail.episodes[1].number, 2);
      expect(detail.episodes[1].title, 'Second step');
      expect(detail.episodes[1].thumbnailUrl, 'https://example.com/ep2.jpg');
      expect(detail.episodes[2].number, 3);
      expect(detail.episodes[2].title, 'Episode 3');
      expect(detail.episodes[2].isAired, isFalse);
    },
  );

  testWidgets('continue buttons adapt to library and AniList progress', (
    WidgetTester tester,
  ) async {
    final List<EpisodeInfo> episodes = [
      const EpisodeInfo(number: 1, title: 'Pilot'),
      const EpisodeInfo(number: 2, title: 'Dawn'),
      const EpisodeInfo(number: 3, title: 'Storm'),
      const EpisodeInfo(number: 4, title: 'Horizon'),
    ];
    final MediaDetail detail = _animeDetail(episodes: episodes);

    await tester.pumpWidget(_wrapTab(detail: detail));
    await tester.pumpAndSettle();
    expect(find.textContaining('Continue from'), findsNothing);
    expect(find.text('Pilot'), findsOneWidget);
    expect(find.text('Dawn'), findsOneWidget);

    await tester.pumpWidget(
      _wrapTab(detail: detail, libraryEntries: [_libraryEntry(progress: 1)]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Continue from Local'), findsOneWidget);
    expect(find.text('Episode 2 · Dawn'), findsOneWidget);
    expect(find.text('Up next'), findsOneWidget);

    await tester.pumpWidget(
      _wrapTab(detail: detail, anilistInfo: _anilistInfo(progress: 2)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Continue from AniList'), findsOneWidget);
    expect(find.text('Episode 3 · Storm'), findsOneWidget);

    await tester.pumpWidget(
      _wrapTab(
        detail: detail,
        libraryEntries: [_libraryEntry(progress: 2)],
        anilistInfo: _anilistInfo(progress: 2),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Continue from AniList'), findsOneWidget);
    expect(find.text('Continue from Local'), findsNothing);
    expect(find.text('Up next'), findsOneWidget);

    await tester.pumpWidget(
      _wrapTab(
        detail: detail,
        libraryEntries: [_libraryEntry(progress: 1)],
        anilistInfo: _anilistInfo(progress: 3),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Continue from AniList'), findsOneWidget);
    expect(find.text('Continue from Local'), findsNothing);
    expect(find.text('Episode 4 · Horizon'), findsOneWidget);
    expect(find.text('Episode 2 · Dawn'), findsNothing);
    expect(find.text('Up next'), findsOneWidget);
  });

  testWidgets('sort toggle reverses episode order', (
    WidgetTester tester,
  ) async {
    final MediaDetail detail = _animeDetail(
      episodes: const [
        EpisodeInfo(number: 1, title: 'First'),
        EpisodeInfo(number: 2, title: 'Second'),
        EpisodeInfo(number: 3, title: 'Third'),
      ],
    );
    await tester.pumpWidget(_wrapTab(detail: detail));
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('First')).dy,
      lessThan(tester.getTopLeft(find.text('Third')).dy),
    );

    await tester.tap(find.byTooltip('Newest first'));
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('Third')).dy,
      lessThan(tester.getTopLeft(find.text('First')).dy),
    );
    expect(find.byTooltip('Oldest first'), findsOneWidget);
  });

  testWidgets('movies do not show continue buttons', (
    WidgetTester tester,
  ) async {
    final MediaDetail detail = _animeDetail(isMovie: true);
    await tester.pumpWidget(
      _wrapTab(
        detail: detail,
        libraryEntries: [_libraryEntry(progress: 1)],
        anilistInfo: _anilistInfo(progress: 1),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Continue from'), findsNothing);
    expect(find.text('Local'), findsNothing);
    expect(find.text('AniList'), findsNothing);
  });

  testWidgets('Simkl watchedCountOverride falls back to linear progress', (
    WidgetTester tester,
  ) async {
    final MediaDetail detail = _simklDetail(
      episodes: const [
        EpisodeInfo(number: 1, title: 'One', season: 1),
        EpisodeInfo(number: 2, title: 'Two', season: 1),
        EpisodeInfo(number: 3, title: 'Three', season: 1),
        EpisodeInfo(number: 4, title: 'Four', season: 1),
      ],
    );
    const SimklMediaListEntry simklEntry = SimklMediaListEntry(
      simklId: 202,
      isMovie: false,
      status: SimklListStatus.watching,
      watchedCountOverride: 2,
    );
    await tester.pumpWidget(_wrapTab(detail: detail, simklEntry: simklEntry));
    await tester.pumpAndSettle();

    expect(find.text('Continue from Simkl'), findsOneWidget);
    expect(find.text('Episode 3 · Three'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
  });

  testWidgets('Simkl watched checkmarks follow local primary progress', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({'primary_tracker': 'local'});
    final MediaDetail detail = _simklDetail(
      episodes: const [
        EpisodeInfo(number: 1, title: 'One', season: 1),
        EpisodeInfo(number: 2, title: 'Two', season: 1),
        EpisodeInfo(number: 3, title: 'Three', season: 1),
        EpisodeInfo(number: 4, title: 'Four', season: 1),
      ],
    );
    const SimklMediaListEntry simklEntry = SimklMediaListEntry(
      simklId: 202,
      isMovie: false,
      status: SimklListStatus.watching,
      watchedEpisodes: {
        1: {1: null, 2: null, 3: null},
      },
    );
    await tester.pumpWidget(
      _wrapTab(
        detail: detail,
        libraryEntries: [
          _libraryEntry(
            progress: 1,
            domain: MediaDomain.tv,
            provider: 'Simkl',
            catalogId: '202',
          ),
        ],
        simklEntry: simklEntry,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Continue from Local'), findsOneWidget);
    expect(find.text('Episode 2 · Two'), findsOneWidget);
    expect(find.text('Continue from Simkl'), findsNothing);
    expect(find.text('Episode 4 · Four'), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('reverse-ordered episodes default to oldest first', (
    WidgetTester tester,
  ) async {
    final MediaDetail detail = _animeDetail(
      episodes: const [
        EpisodeInfo(number: 3, title: 'Third'),
        EpisodeInfo(number: 2, title: 'Second'),
        EpisodeInfo(number: 1, title: 'First'),
      ],
    );
    await tester.pumpWidget(_wrapTab(detail: detail));
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('First')).dy,
      lessThan(tester.getTopLeft(find.text('Third')).dy),
    );
    await tester.tap(find.byTooltip('Newest first'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Third')).dy,
      lessThan(tester.getTopLeft(find.text('First')).dy),
    );
  });

  testWidgets('movie entry uses movie label and icon', (
    WidgetTester tester,
  ) async {
    final MediaDetail detail = _simklDetail(
      isMovie: true,
      episodes: const [EpisodeInfo(number: 1, title: 'Episode 1')],
    );
    await tester.pumpWidget(_wrapTab(detail: detail));
    await tester.pumpAndSettle();

    expect(find.text('Movie'), findsOneWidget);
    expect(find.text('Full movie'), findsOneWidget);
    expect(find.byIcon(Icons.movie_outlined), findsOneWidget);
    expect(find.text('1 episode'), findsNothing);
  });

  testWidgets(
    'continue button shows spinner while loading and clears on error',
    (WidgetTester tester) async {
      const ExtensionRecord extension = ExtensionRecord(
        metadata: ExtensionMetadata(
          apiVersion: 1,
          id: 'test_ext',
          title: 'Test extension',
          version: '1.0.0',
          versionCode: 1,
          domain: MediaDomain.anime,
        ),
      );
      final Completer<ExtensionVideoContent> completer =
          Completer<ExtensionVideoContent>();
      final _FakeExtensionService service = _FakeExtensionService(
        streamsCompleter: completer,
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            installedExtensionsProvider.overrideWith(
              () => _StaticExtensionsNotifier([extension]),
            ),
            extensionServiceProvider.overrideWith((ref) async => service),
            libraryProvider.overrideWith(
              () => _StaticLibraryNotifier([_libraryEntry(progress: 1)]),
            ),
            anilistEntryProvider.overrideWith((ref, id) async => null),
          ],
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true),
            home: Scaffold(body: DetailMediaTab(detail: _animeDetail())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Continue from Local'), findsOneWidget);
      expect(find.byType(ExpressiveLoader), findsNothing);

      await tester.tap(find.text('Continue from Local'));
      await tester.pump();
      expect(find.byType(ExpressiveLoader), findsNWidgets(2));

      completer.completeError(const ExtensionException('Stream offline'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpressiveLoader), findsNothing);
      expect(
        find.text('Could not load streams: Stream offline'),
        findsOneWidget,
      );
    },
  );
}
