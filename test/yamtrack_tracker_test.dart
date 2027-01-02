import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/catalogs/catalog_registry.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/core/network.dart';
import 'package:suhama/library/library_models.dart';
import 'package:suhama/library/library_providers.dart';
import 'package:suhama/library/library_queries.dart';
import 'package:suhama/library/library_storage.dart';
import 'package:suhama/storage/tombstone.dart';
import 'package:suhama/screens/library/library_screen.dart';
import 'package:suhama/screens/settings/trackers_screen.dart';
import 'package:suhama/theme/app_theme.dart';
import 'package:suhama/theme/suhama_tokens.dart';
import 'package:suhama/tracker/anilist_token_storage.dart';
import 'package:suhama/tracker/anilist_tracker_models.dart';
import 'package:suhama/tracker/anilist_tracker_providers.dart';
import 'package:suhama/tracker/simkl_token_storage.dart';
import 'package:suhama/tracker/simkl_tracker_models.dart';
import 'package:suhama/tracker/simkl_tracker_providers.dart';
import 'package:suhama/tracker/tracker_entry_sheet.dart';
import 'package:suhama/tracker/yamtrack_auth_sheet.dart';
import 'package:suhama/tracker/yamtrack_token_storage.dart';
import 'package:suhama/tracker/yamtrack_tracker_client.dart';
import 'package:suhama/tracker/yamtrack_tracker_models.dart';
import 'package:suhama/tracker/yamtrack_tracker_providers.dart';

class _MemoryYamtrackStore implements YamtrackTokenStore {
  _MemoryYamtrackStore([this.credentials]);

  YamtrackCredentials? credentials;

  @override
  Future<YamtrackCredentials?> readCredentials() async => credentials;

  @override
  Future<void> writeCredentials(YamtrackCredentials next) async {
    credentials = next;
  }

  @override
  Future<void> deleteCredentials() async {
    credentials = null;
  }
}

class _MemoryAniListStore implements AniListTokenStore {
  _MemoryAniListStore([this.token]);

  String? token;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeToken(String next) async => token = next;

  @override
  Future<void> deleteToken() async => token = null;
}

class _MemoryLibraryStorage extends LibraryStorage {
  _MemoryLibraryStorage() : super(Directory('unused'));

  @override
  Future<CollectionDocument<LibraryEntry>> loadDocument() async =>
      const CollectionDocument<LibraryEntry>(entries: []);

  @override
  Future<void> writeDocument(
    CollectionDocument<LibraryEntry> document, {
    DateTime? now,
  }) async {}

  @override
  Future<List<LibraryEntry>> load() async => const [];

  @override
  Future<void> write(List<LibraryEntry> entries) async {}
}

class _EmptySimklStore implements SimklTokenStore {
  @override
  Future<void> deleteSession() async {}

  @override
  Future<SimklSessionTokens?> readSession() async => null;

  @override
  Future<void> writeSession(SimklSessionTokens session) async {}
}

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

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

Dio _mockDio(Future<ResponseBody> Function(RequestOptions options) handler) {
  final Dio dio = Dio();
  dio.httpClientAdapter = _MockAdapter(handler);
  return dio;
}

void main() {
  const YamtrackCredentials testCreds = YamtrackCredentials(
    serverUrl: 'https://yamtrack.local',
    token: 'secret-token',
  );

  group('normalizeYamtrackServerUrl', () {
    test('strips trailing slashes', () {
      expect(
        normalizeYamtrackServerUrl('  https://yamtrack.local///  '),
        'https://yamtrack.local',
      );
    });

    test('rejects invalid urls', () {
      expect(
        () => normalizeYamtrackServerUrl(''),
        throwsA(isA<AppNetworkException>()),
      );
      expect(
        () => normalizeYamtrackServerUrl('ftp://yamtrack.local'),
        throwsA(isA<AppNetworkException>()),
      );
      expect(
        () => normalizeYamtrackServerUrl('not-a-url'),
        throwsA(isA<AppNetworkException>()),
      );
    });
  });

  group('status and target mapping', () {
    test('parses Yamtrack statuses 0-4 with tracker labels', () {
      expect(
        [
          for (int value = 0; value <= 4; value++)
            YamtrackListStatus.fromApi(value),
        ],
        [
          YamtrackListStatus.planning,
          YamtrackListStatus.inProgress,
          YamtrackListStatus.paused,
          YamtrackListStatus.completed,
          YamtrackListStatus.dropped,
        ],
      );
      expect(
        [
          for (final YamtrackListStatus status in YamtrackListStatus.values)
            status.label,
        ],
        ['Planning', 'In progress', 'Paused', 'Completed', 'Dropped'],
      );
    });

    test('resolves targets with anilist only for anime, manga, and books', () {
      const MediaSummary anime = MediaSummary(
        id: '16498',
        domain: MediaDomain.anime,
        provider: 'AniList',
        title: 'Attack on Titan',
      );
      const MediaSummary manga = MediaSummary(
        id: '30002',
        domain: MediaDomain.manga,
        provider: 'AniList',
        title: 'Berserk',
      );
      const MediaSummary novel = MediaSummary(
        id: '85704',
        domain: MediaDomain.books,
        provider: 'AniList',
        title: 'Overlord',
      );
      expect(
        resolveYamtrackTarget(anime),
        const YamtrackTarget(
          mediaType: 'anime',
          source: 'anilist',
          mediaId: '16498',
        ),
      );
      expect(
        resolveYamtrackTarget(manga),
        const YamtrackTarget(
          mediaType: 'manga',
          source: 'anilist',
          mediaId: '30002',
        ),
      );
      expect(
        resolveYamtrackTarget(novel),
        const YamtrackTarget(
          mediaType: 'manga',
          source: 'anilist',
          mediaId: '85704',
        ),
      );
    });

    test('resolves tv and movie targets from tmdb externalId', () {
      const MediaSummary show = MediaSummary(
        id: '42',
        domain: MediaDomain.tv,
        provider: 'Simkl',
        title: 'Breaking Bad',
      );
      const MediaSummary movie = MediaSummary(
        id: '99',
        domain: MediaDomain.tv,
        provider: 'Simkl',
        title: 'The Matrix',
        isMovie: true,
        mediaTypeTag: 'movie',
      );
      const MediaDetail showDetail = MediaDetail(
        summary: show,
        externalIds: {'simkl': '42', 'tmdb': '1396'},
      );
      const MediaDetail movieDetail = MediaDetail(
        summary: movie,
        externalIds: {'simkl': '99', 'tmdb': '603'},
      );
      expect(resolveYamtrackTarget(show), isNull);
      expect(
        resolveYamtrackTarget(show, detail: showDetail),
        const YamtrackTarget(mediaType: 'tv', source: 'tmdb', mediaId: '1396'),
      );
      expect(
        resolveYamtrackTarget(movie, detail: movieDetail),
        const YamtrackTarget(
          mediaType: 'movie',
          source: 'tmdb',
          mediaId: '603',
        ),
      );
    });
  });

  group('YamtrackTrackerClient', () {
    test('sends X-API-Key and throws YamtrackAuthException on 401', () async {
      String? sentKey;
      final YamtrackTrackerClient client = YamtrackTrackerClient(
        _mockDio((RequestOptions options) async {
          sentKey = options.headers['X-API-Key']?.toString();
          return _jsonResponse({'detail': 'Invalid token'}, statusCode: 401);
        }),
      );
      await expectLater(
        client.verifyCredentials(testCreds),
        throwsA(isA<YamtrackAuthException>()),
      );
      expect(sentKey, 'secret-token');
    });

    test('rejects HTML login page returned with 200', () async {
      final YamtrackTrackerClient client = YamtrackTrackerClient(
        _mockDio((RequestOptions options) async {
          return ResponseBody.fromString(
            '<!doctype html><html><body>Login</body></html>',
            200,
            headers: const {
              Headers.contentTypeHeader: ['text/html'],
            },
          );
        }),
      );
      await expectLater(
        client.fetchServerVersion(testCreds.serverUrl),
        throwsA(isA<AppNetworkException>()),
      );
      await expectLater(
        client.verifyCredentials(testCreds),
        throwsA(isA<AppNetworkException>()),
      );
    });

    test(
      'rejects JSON response missing results on verifyCredentials',
      () async {
        final YamtrackTrackerClient client = YamtrackTrackerClient(
          _mockDio((RequestOptions options) async {
            return _jsonResponse({'ok': true});
          }),
        );
        await expectLater(
          client.verifyCredentials(testCreds),
          throwsA(isA<AppNetworkException>()),
        );
      },
    );

    test('paginates collection fetches and merges media types', () async {
      final List<String> requested = [];
      final YamtrackTrackerClient client = YamtrackTrackerClient(
        _mockDio((RequestOptions options) async {
          requested.add(options.uri.toString());
          if (options.path.endsWith('/media/tv/')) {
            return _jsonResponse({
              'pagination': {
                'total': 1,
                'limit': 200,
                'offset': 0,
                'next': null,
              },
              'results': [
                {
                  'status': 1,
                  'score': 9.5,
                  'progress': 12,
                  'item': {
                    'media_type': 'tv',
                    'source': 'tmdb',
                    'media_id': '1396',
                    'title': 'Breaking Bad',
                    'image': 'https://img/bb.jpg',
                  },
                },
              ],
            });
          }
          if (options.path.endsWith('/media/movie/')) {
            return _jsonResponse({
              'pagination': {
                'total': 1,
                'limit': 200,
                'offset': 0,
                'next': null,
              },
              'results': [
                {
                  'status': 3,
                  'score': 10.0,
                  'progress': 1,
                  'item': {
                    'media_type': 'movie',
                    'source': 'tmdb',
                    'media_id': '603',
                    'title': 'The Matrix',
                  },
                },
              ],
            });
          }
          return _jsonResponse({'results': []});
        }),
      );
      final List<YamtrackMediaEntry> items = await client.fetchCollection(
        testCreds,
        mediaTypes: const ['tv', 'movie'],
      );
      expect(items, hasLength(2));
      expect(
        items.map((e) => e.itemKey),
        containsAll(['tv/tmdb/1396', 'movie/tmdb/603']),
      );
      expect(items.firstWhere((e) => e.itemKey == 'tv/tmdb/1396').progress, 12);
      expect(requested.length, 2);
    });

    test('omits progress when patching tv entries', () async {
      Map<String, dynamic>? sentBody;
      final YamtrackTrackerClient client = YamtrackTrackerClient(
        _mockDio((RequestOptions options) async {
          sentBody = options.data as Map<String, dynamic>;
          return _jsonResponse({
            'tracked': true,
            'media_type': 'tv',
            'source': 'tmdb',
            'media_id': '1396',
            'title': 'Breaking Bad',
            'consumptions': [
              {'status': 1, 'score': 9.0, 'progress': 0},
            ],
          });
        }),
      );
      await client.updateEntry(
        testCreds,
        const YamtrackTarget(mediaType: 'tv', source: 'tmdb', mediaId: '1396'),
        status: YamtrackListStatus.inProgress,
        score: 9.0,
        progress: 5,
      );
      expect(sentBody, isNotNull);
      expect(sentBody!.containsKey('progress'), isFalse);
      expect(sentBody!['status'], 1);
      expect(sentBody!['score'], 9.0);
    });

    test('fetches watched episodes from tracked seasons only', () async {
      final List<String> paths = [];
      final YamtrackTrackerClient client = YamtrackTrackerClient(
        _mockDio((RequestOptions options) async {
          paths.add(options.uri.path);
          if (options.path.endsWith('/seasons/')) {
            return _jsonResponse({
              'pagination': {
                'total': 2,
                'limit': 200,
                'offset': 0,
                'next': null,
              },
              'results': [
                {
                  'tracked': true,
                  'item': {'season_number': 1},
                },
                {
                  'tracked': false,
                  'item': {'season_number': 2},
                },
              ],
            });
          }
          if (options.path.endsWith('/1/episodes/')) {
            return _jsonResponse({
              'pagination': {
                'total': 2,
                'limit': 200,
                'offset': 0,
                'next': null,
              },
              'results': [
                {
                  'tracked': true,
                  'item': {'episode_number': 1},
                },
                {
                  'tracked': false,
                  'item': {'episode_number': 2},
                },
              ],
            });
          }
          return _jsonResponse({'results': []});
        }),
      );
      final Map<int, Set<int>> watched = await client.fetchWatchedEpisodes(
        testCreds,
        '1396',
      );
      expect(watched, {
        1: {1},
      });
      expect(paths, [
        '/api/v1/media/tv/tmdb/1396/seasons/',
        '/api/v1/media/tv/tmdb/1396/1/episodes/',
      ]);
    });

    test('resolves simkl id from tmdb id with bearer token', () async {
      String? sentAuth;
      final YamtrackTrackerClient client = YamtrackTrackerClient(
        _mockDio((RequestOptions options) async {
          sentAuth = options.headers['Authorization']?.toString();
          expect(options.queryParameters['tmdb'], '1396');
          expect(options.queryParameters['type'], 'show');
          return _jsonResponse([
            {
              'show': {
                'ids': {'simkl': 42, 'tmdb': '1396'},
              },
            },
          ]);
        }),
      );
      final int? id = await client.resolveSimklIdFromTmdb(
        '1396',
        isMovie: false,
        simklAccessToken: 'simkl-tok',
      );
      expect(sentAuth, 'Bearer simkl-tok');
      expect(id, 42);
    });

    test(
      'resolves flat simkl /search/id response matching media type',
      () async {
        final YamtrackTrackerClient client = YamtrackTrackerClient(
          _mockDio((RequestOptions options) async {
            return _jsonResponse([
              {
                'type': 'movie',
                'title': 'Wrong Type',
                'ids': {'simkl': 100, 'tmdb': '1396'},
              },
              {
                'type': 'show',
                'title': 'Breaking Bad',
                'ids': {'simkl': 200, 'tmdb': '1396'},
              },
            ]);
          }),
        );
        final int? showId = await client.resolveSimklIdFromTmdb(
          '1396',
          isMovie: false,
          simklAccessToken: 'simkl-tok',
        );
        expect(showId, 200);
        final int? movieId = await client.resolveSimklIdFromTmdb(
          '1396',
          isMovie: true,
          simklAccessToken: 'simkl-tok',
        );
        expect(movieId, 100);
      },
    );
  });

  group('queryYamtrackCollectionItems', () {
    test('filters by status and sorts by title and score', () {
      const List<YamtrackMediaEntry> items = [
        YamtrackMediaEntry(
          mediaType: 'anime',
          source: 'anilist',
          mediaId: '1',
          title: 'Zeta',
          status: YamtrackListStatus.inProgress,
          score: 7.0,
        ),
        YamtrackMediaEntry(
          mediaType: 'anime',
          source: 'anilist',
          mediaId: '2',
          title: 'Alpha',
          status: YamtrackListStatus.inProgress,
          score: 9.5,
        ),
        YamtrackMediaEntry(
          mediaType: 'anime',
          source: 'anilist',
          mediaId: '3',
          title: 'Gamma',
          status: YamtrackListStatus.completed,
          score: 8.0,
        ),
      ];
      final List<YamtrackMediaEntry> filtered = queryYamtrackCollectionItems(
        items,
        status: YamtrackListStatus.inProgress,
        sort: LibrarySort.titleAsc,
      );
      expect(filtered.map((e) => e.title), ['Alpha', 'Zeta']);
      final List<YamtrackMediaEntry> byScore = queryYamtrackCollectionItems(
        items,
        sort: LibrarySort.ratingHigh,
      );
      expect(byScore.map((e) => e.title), ['Alpha', 'Gamma', 'Zeta']);
      final Map<YamtrackListStatus, List<YamtrackMediaEntry>> grouped =
          groupYamtrackItemsByStatus(items);
      expect(grouped.keys, [
        YamtrackListStatus.inProgress,
        YamtrackListStatus.completed,
      ]);
    });
  });

  group('Yamtrack widgets', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('YamtrackAuthSheet validates and connects', (
      WidgetTester tester,
    ) async {
      final _MemoryYamtrackStore store = _MemoryYamtrackStore();
      final Dio dio = _mockDio((RequestOptions options) async {
        if (options.path.endsWith('/api/v1/info/')) {
          return _jsonResponse({'version': '0.24.0'});
        }
        return _jsonResponse({
          'pagination': {'total': 0},
          'results': [],
        });
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            yamtrackTokenStoreProvider.overrideWithValue(store),
            dioProvider.overrideWithValue(dio),
          ],
          child: MaterialApp(
            theme: AppTheme.build(
              ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
            ),
            home: const Scaffold(body: YamtrackAuthSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Log in'));
      await tester.pump();
      expect(find.text('Enter a server URL'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Server URL'),
        'https://yamtrack.local',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'API token'),
        'tok-123',
      );
      await tester.tap(find.text('Log in'));
      await tester.pumpAndSettle();

      expect(store.credentials?.serverUrl, 'https://yamtrack.local');
      expect(store.credentials?.token, 'tok-123');
    });

    testWidgets(
      'TrackersScreen shows Yamtrack and Primary tracker when both connected',
      (WidgetTester tester) async {
        final _MemoryYamtrackStore yamStore = _MemoryYamtrackStore(testCreds);
        final _MemoryAniListStore aniStore = _MemoryAniListStore('ani-token');
        final Dio dio = _mockDio((RequestOptions options) async {
          if (options.uri.host == 'graphql.anilist.co') {
            return _jsonResponse({
              'data': {
                'Viewer': {
                  'id': 1,
                  'name': 'Tester',
                  'mediaListOptions': {'scoreFormat': 'POINT_10'},
                },
              },
            });
          }
          if (options.path.endsWith('/api/v1/info/')) {
            return _jsonResponse({'version': '0.24.0'});
          }
          return _jsonResponse({
            'pagination': {'total': 0},
            'results': [],
          });
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              yamtrackTokenStoreProvider.overrideWithValue(yamStore),
              anilistTokenStoreProvider.overrideWithValue(aniStore),
              simklTokenStoreProvider.overrideWithValue(_EmptySimklStore()),
              dioProvider.overrideWithValue(dio),
            ],
            child: MaterialApp(
              theme: AppTheme.build(
                ColorScheme.fromSeed(
                  seedColor: SuhamaPaletteSwatch.purple.color,
                ),
              ),
              home: const TrackersScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Yamtrack'), findsOneWidget);
        expect(find.text('yamtrack.local · 0.24.0'), findsOneWidget);
        expect(find.text('Primary tracker'), findsOneWidget);
        expect(find.text('AniList, Simkl, and Hardcover'), findsOneWidget);
        await tester.tap(find.text('Primary tracker'));
        await tester.pumpAndSettle();
        expect(find.text('Local'), findsOneWidget);
        expect(find.text('AniList, Simkl, and Hardcover'), findsNWidgets(2));
        expect(find.text('Yamtrack'), findsWidgets);
      },
    );

    testWidgets(
      'TrackerEntrySheetHost shows switcher only when both connected',
      (WidgetTester tester) async {
        final _MemoryYamtrackStore yamStore = _MemoryYamtrackStore(testCreds);
        final _MemoryAniListStore aniStore = _MemoryAniListStore('ani-token');
        final Dio dio = _mockDio((RequestOptions options) async {
          if (options.uri.host == 'graphql.anilist.co') {
            return _jsonResponse({
              'data': {
                'Viewer': {
                  'id': 1,
                  'name': 'Tester',
                  'mediaListOptions': {'scoreFormat': 'POINT_10'},
                },
                'Media': {
                  'id': 10,
                  'type': 'ANIME',
                  'title': {'userPreferred': 'Demo'},
                  'mediaListEntry': null,
                },
              },
            });
          }
          if (options.path.endsWith('/api/v1/info/')) {
            return _jsonResponse({'version': '0.24.0'});
          }
          return _jsonResponse({
            'pagination': {'total': 0},
            'results': [],
          });
        });
        const MediaSummary summary = MediaSummary(
          id: '10',
          domain: MediaDomain.anime,
          provider: 'AniList',
          title: 'Demo',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              libraryStorageProvider.overrideWith(
                (ref) async => _MemoryLibraryStorage(),
              ),
              yamtrackTokenStoreProvider.overrideWithValue(yamStore),
              anilistTokenStoreProvider.overrideWithValue(aniStore),
              simklTokenStoreProvider.overrideWithValue(_EmptySimklStore()),
              dioProvider.overrideWithValue(dio),
              anilistAuthProvider.overrideWith(
                () => _StaticAniListAuthNotifier(
                  const AniListAuthState(
                    token: 'ani-token',
                    viewer: AniListViewer(
                      id: 1,
                      name: 'Tester',
                      mediaListOptions: AniListMediaListOptions(
                        scoreFormat: AniListScoreFormat.point10,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.build(
                ColorScheme.fromSeed(
                  seedColor: SuhamaPaletteSwatch.purple.color,
                ),
              ),
              home: const Scaffold(
                body: TrackerEntrySheetHost(summary: summary),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Local'), findsOneWidget);
        expect(find.text('AniList'), findsOneWidget);
        expect(find.text('Yamtrack'), findsOneWidget);
        await tester.tap(find.text('Local'));
        await tester.pumpAndSettle();
        expect(find.text('Add to library'), findsOneWidget);
        await tester.tap(find.text('Yamtrack'));
        await tester.pumpAndSettle();
        expect(find.text('Track on Yamtrack'), findsOneWidget);
      },
    );

    testWidgets('library shows yamtrack progress on cards and list', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final Dio dio = _mockDio((RequestOptions options) async {
        if (options.path.endsWith('/api/v1/info/')) {
          return _jsonResponse({'version': '0.24.0'});
        }
        if (options.path.endsWith('/api/v1/media/tv/')) {
          return _jsonResponse({
            'pagination': {'total': 1, 'limit': 200, 'offset': 0, 'next': null},
            'results': [
              {
                'status': 1,
                'score': 9.0,
                'progress': 12,
                'item': {
                  'media_type': 'tv',
                  'source': 'tmdb',
                  'media_id': '1396',
                  'title': 'Breaking Bad',
                },
              },
            ],
          });
        }
        return _jsonResponse({
          'pagination': {'total': 0, 'limit': 200, 'offset': 0, 'next': null},
          'results': [],
        });
      });
      void noop() {}

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryStorageProvider.overrideWith(
              (ref) async => _MemoryLibraryStorage(),
            ),
            anilistTokenStoreProvider.overrideWithValue(_MemoryAniListStore()),
            simklTokenStoreProvider.overrideWithValue(_EmptySimklStore()),
            yamtrackTokenStoreProvider.overrideWithValue(
              _MemoryYamtrackStore(testCreds),
            ),
            dioProvider.overrideWithValue(dio),
          ],
          child: MaterialApp(
            theme: AppTheme.build(
              ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
            ),
            home: Scaffold(
              body: LibraryScreen(
                onOpenHistory: noop,
                onOpenExtensions: noop,
                onOpenSettings: noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('TV and movies'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yamtrack'));
      await tester.pumpAndSettle();

      expect(find.text('Breaking Bad'), findsOneWidget);
      expect(find.text('9/10'), findsOneWidget);
      expect(find.text('12 ep'), findsOneWidget);

      await tester.tap(find.byTooltip('List view'));
      await tester.pumpAndSettle();
      expect(find.text('Breaking Bad'), findsOneWidget);
      expect(find.text('9/10'), findsOneWidget);
      expect(find.text('12 ep'), findsOneWidget);
    });

    testWidgets(
      'TrackerEntrySheetHost uses primary tracker even when only Yamtrack has an entry',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({'primary_tracker': 'native'});
        final _MemoryYamtrackStore yamStore = _MemoryYamtrackStore(testCreds);
        final _MemoryAniListStore aniStore = _MemoryAniListStore('ani-token');
        final Dio dio = _mockDio((RequestOptions options) async {
          if (options.uri.host == 'graphql.anilist.co') {
            return _jsonResponse({
              'data': {
                'Media': {
                  'id': 10,
                  'type': 'ANIME',
                  'title': {'userPreferred': 'Demo'},
                  'mediaListEntry': null,
                },
              },
            });
          }
          if (options.path.endsWith('/api/v1/info/')) {
            return _jsonResponse({'version': '0.24.0'});
          }
          if (options.uri.path.endsWith('/api/v1/media/anime/')) {
            return _jsonResponse({
              'pagination': {
                'total': 1,
                'limit': 200,
                'offset': 0,
                'next': null,
              },
              'results': [
                {
                  'status': 1,
                  'progress': 3,
                  'item': {
                    'media_type': 'anime',
                    'source': 'anilist',
                    'media_id': '10',
                    'title': 'Demo',
                  },
                },
              ],
            });
          }
          return _jsonResponse({
            'pagination': {'total': 0},
            'results': [],
          });
        });
        const MediaSummary summary = MediaSummary(
          id: '10',
          domain: MediaDomain.anime,
          provider: 'AniList',
          title: 'Demo',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              libraryStorageProvider.overrideWith(
                (ref) async => _MemoryLibraryStorage(),
              ),
              yamtrackTokenStoreProvider.overrideWithValue(yamStore),
              anilistTokenStoreProvider.overrideWithValue(aniStore),
              simklTokenStoreProvider.overrideWithValue(_EmptySimklStore()),
              dioProvider.overrideWithValue(dio),
              anilistAuthProvider.overrideWith(
                () => _StaticAniListAuthNotifier(
                  const AniListAuthState(
                    token: 'ani-token',
                    viewer: AniListViewer(
                      id: 1,
                      name: 'Tester',
                      mediaListOptions: AniListMediaListOptions(
                        scoreFormat: AniListScoreFormat.point10,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.build(
                ColorScheme.fromSeed(
                  seedColor: SuhamaPaletteSwatch.purple.color,
                ),
              ),
              home: const Scaffold(
                body: TrackerEntrySheetHost(summary: summary),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Track on AniList'), findsOneWidget);
        expect(find.text('Edit Yamtrack entry'), findsNothing);
      },
    );
  });
}

class _StaticAniListAuthNotifier extends AniListAuthNotifier {
  _StaticAniListAuthNotifier(this._state);

  final AniListAuthState _state;

  @override
  Future<AniListAuthState> build() async => _state;
}
