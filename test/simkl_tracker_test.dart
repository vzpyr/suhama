import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suhama/catalogs/simkl_provider.dart';
import 'package:suhama/core/config.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/core/network.dart';
import 'package:suhama/library/library_models.dart';
import 'package:suhama/library/library_providers.dart';
import 'package:suhama/library/library_storage.dart';
import 'package:suhama/storage/tombstone.dart';
import 'package:suhama/screens/library/library_screen.dart';
import 'package:suhama/screens/settings/trackers_screen.dart';
import 'package:suhama/theme/app_theme.dart';
import 'package:suhama/theme/suhama_tokens.dart';
import 'package:suhama/tracker/anilist_token_storage.dart';
import 'package:suhama/tracker/anilist_tracker_providers.dart';
import 'package:suhama/tracker/simkl_auth_sheet.dart';
import 'package:suhama/tracker/simkl_entry_sheet.dart';
import 'package:suhama/tracker/simkl_episode_grid_sheet.dart';
import 'package:suhama/tracker/simkl_token_storage.dart';
import 'package:suhama/tracker/simkl_tracker_client.dart';
import 'package:suhama/tracker/simkl_tracker_models.dart';
import 'package:suhama/tracker/simkl_tracker_providers.dart';

class _MemorySimklStore implements SimklTokenStore {
  _MemorySimklStore([this.session]);

  SimklSessionTokens? session;

  @override
  Future<SimklSessionTokens?> readSession() async => session;

  @override
  Future<void> writeSession(SimklSessionTokens next) async => session = next;

  @override
  Future<void> deleteSession() async => session = null;
}

class _EmptyAniListStore implements AniListTokenStore {
  @override
  Future<void> deleteToken() async {}

  @override
  Future<String?> readToken() async => null;

  @override
  Future<void> writeToken(String token) async {}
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

class _FakeSimklClient extends SimklTrackerClient {
  _FakeSimklClient({
    this.collection = const [],
    this.viewer = const SimklViewer(id: 99, name: 'SimklUser'),
  }) : super(Dio());

  List<SimklCollectionItem> collection;
  SimklViewer viewer;
  final List<String> calls = [];
  DateTime? lastWatchedAt;
  bool? lastUnknownDate;
  Map<int, Map<int, DateTime?>>? lastEpisodeDates;
  Object? viewerError;
  Object? writeError;
  Object? pollError;
  int pollAttempts = 0;

  @override
  Future<SimklDeviceCode> requestDeviceCode() async {
    return const SimklDeviceCode(
      deviceCode: 'dev-123',
      userCode: 'ABCD-1234',
      verificationUri: 'https://simkl.com/pin',
      intervalSeconds: 1,
      expiresInSeconds: 120,
    );
  }

  @override
  Future<SimklSessionTokens> pollDeviceToken(String deviceCode) async {
    pollAttempts++;
    if (pollError != null) {
      throw pollError!;
    }
    return const SimklSessionTokens(
      accessToken: 'new-access',
      refreshToken: 'new-refresh',
    );
  }

  @override
  Future<SimklSessionTokens> refreshAccessToken(String refreshToken) async {
    throw const SimklAuthException('Session expired or revoked');
  }

  @override
  Future<SimklViewer> fetchViewer(String accessToken) async {
    if (viewerError != null) {
      throw viewerError!;
    }
    return viewer;
  }

  @override
  Future<List<SimklCollectionItem>> fetchCollection(String accessToken) async {
    return collection;
  }

  @override
  Future<void> setStatus(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    required SimklListStatus status,
  }) async {
    if (writeError != null) {
      throw writeError!;
    }
    calls.add('status:${status.apiValue}');
  }

  @override
  Future<void> setRating(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    required int? rating,
  }) async {
    if (writeError != null) {
      throw writeError!;
    }
    calls.add('rating:$rating');
  }

  @override
  Future<void> markWatched(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    Map<int, Set<int>>? episodes,
    DateTime? watchedAt,
    bool unknownDate = false,
    Map<int, Map<int, DateTime?>>? episodeDates,
  }) async {
    if (writeError != null) {
      throw writeError!;
    }
    lastWatchedAt = watchedAt;
    lastUnknownDate = unknownDate;
    lastEpisodeDates = episodeDates;
    calls.add('mark:$isMovie');
  }

  @override
  Future<void> unmarkWatched(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    Map<int, Set<int>>? episodes,
  }) async {
    if (writeError != null) {
      throw writeError!;
    }
    calls.add('unmark:$isMovie');
  }

  @override
  Future<void> removeEntry(
    String accessToken, {
    required int simklId,
    required bool isMovie,
  }) async {
    if (writeError != null) {
      throw writeError!;
    }
    calls.add('remove:$simklId');
  }

  @override
  Future<void> editDates(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    DateTime? watchedAt,
    bool unknownDate = false,
  }) async {
    if (writeError != null) {
      throw writeError!;
    }
    calls.add('date:$unknownDate');
  }

  @override
  Future<void> editMemo(
    String accessToken, {
    required int simklId,
    required bool isMovie,
    required SimklMemo? memo,
  }) async {
    if (writeError != null) {
      throw writeError!;
    }
    calls.add('memo:${memo?.text ?? ''}:${memo?.isPrivate ?? false}');
  }
}

Widget _app(Widget home) {
  return MaterialApp(
    theme: AppTheme.build(
      ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
    ),
    home: home,
  );
}

void main() {
  test('models handle statuses, unknown date, and session expiry', () {
    expect(
      SimklListStatus.fromApi('plan to watch'),
      SimklListStatus.plantowatch,
    );
    expect(SimklListStatus.fromApi('on hold'), SimklListStatus.hold);
    expect(SimklListStatus.allowedFor(isMovie: true), const [
      SimklListStatus.plantowatch,
      SimklListStatus.completed,
      SimklListStatus.dropped,
    ]);
    expect(isSimklUnknownDate(DateTime.parse(simklUnknownDateIso)), isTrue);
    expect(isSimklUnknownDate(DateTime.utc(2025, 1, 1)), isFalse);

    final SimklSessionTokens expired = SimklSessionTokens(
      accessToken: 'a',
      expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
    );
    expect(expired.isExpired, isTrue);

    final SimklSessionTokens valid = SimklSessionTokens(
      accessToken: 'a',
      expiresAt: DateTime.now().toUtc().add(const Duration(days: 1)),
    );
    expect(valid.isExpired, isFalse);
  });

  test('parses Simkl default watched date preferences', () {
    final SimklViewer viewer = SimklViewer.fromJson({
      'user': {'name': 'Tester', 'avatar': 'https://img/a.png'},
      'account': {'id': 5},
      'preferences': {
        'default_watched_date': {
          'tv': 'now',
          'anime': 'released',
          'movies': 'unknown',
        },
      },
    });
    expect(viewer.watchedDateDefaults.tv, SimklWatchedDatePreference.now);
    expect(
      viewer.watchedDateDefaults.anime,
      SimklWatchedDatePreference.released,
    );
    expect(
      viewer.watchedDateDefaults.movies,
      SimklWatchedDatePreference.unknown,
    );
    expect(
      viewer.watchedDateDefaults.preferenceFor(isMovie: true, isAnime: false),
      SimklWatchedDatePreference.unknown,
    );
    final SimklViewer fallback = SimklViewer.fromJson({
      'user': {'name': 'Tester'},
      'account': {'id': 6},
    });
    expect(fallback.watchedDateDefaults.tv, SimklWatchedDatePreference.ask);
  });

  test('client handles device flow, refresh, collection, and sync', () async {
    final List<String> paths = [];
    Map<String, dynamic>? lastHistoryBody;
    final Dio dio = Dio();
    dio.httpClientAdapter = _MockAdapter((RequestOptions options) async {
      paths.add(options.path);
      if (options.path.endsWith('/sync/history')) {
        lastHistoryBody = options.data as Map<String, dynamic>;
        return _jsonResponse({'added': {}});
      }
      if (options.path.endsWith('/oauth2/device')) {
        expect(options.contentType, Headers.formUrlEncodedContentType);
        return _jsonResponse({
          'device_code': 'dev',
          'user_code': 'WXYZ-9999',
          'verification_uri': 'https://simkl.com/pin',
          'interval': 1,
          'expires_in': 600,
        });
      }
      if (options.path.endsWith('/oauth2/token')) {
        final Map data = options.data as Map;
        if (data['grant_type'] ==
            'urn:ietf:params:oauth:grant-type:device_code') {
          return _jsonResponse({
            'error': 'authorization_pending',
          }, statusCode: 400);
        }
        return _jsonResponse({
          'access_token': 'refreshed-access',
          'expires_in': 3600,
        });
      }
      if (options.path.endsWith('/sync/all-items/shows')) {
        expect(options.headers['simkl-api-key'], AppConfig.simklClientId);
        return _jsonResponse({
          'shows': [
            {
              'status': 'watching',
              'user_rating': 9,
              'watched_episodes_count': 2,
              'memo': {'text': 'Great', 'is_private': true},
              'show': {
                'title': 'Show One',
                'year': 2024,
                'ids': {'simkl': 10},
                'total_episodes': 10,
              },
              'seasons': [
                {
                  'number': 1,
                  'episodes': [
                    {'number': 1, 'watched_at': '2025-01-01T00:00:00Z'},
                    {'number': 2, 'watched_at': '2025-01-02T00:00:00Z'},
                  ],
                },
              ],
            },
          ],
        });
      }
      if (options.path.endsWith('/sync/all-items/movies')) {
        return _jsonResponse({
          'movies': [
            {
              'status': 'completed',
              'user_rating': 8,
              'watched_at': simklUnknownDateIso,
              'movie': {
                'title': 'Movie One',
                'year': 2023,
                'ids': {'simkl': 20},
              },
            },
          ],
        });
      }
      return _jsonResponse({'added': {}});
    });

    final SimklTrackerClient client = SimklTrackerClient(dio);
    final SimklDeviceCode code = await client.requestDeviceCode();
    expect(code.userCode, 'WXYZ-9999');

    expect(
      () => client.pollDeviceToken('dev'),
      throwsA(isA<SimklDevicePollPending>()),
    );

    final SimklSessionTokens refreshed = await client.refreshAccessToken('ref');
    expect(refreshed.accessToken, 'refreshed-access');
    expect(refreshed.refreshToken, 'ref');

    final List<SimklCollectionItem> items = await client.fetchCollection('tok');
    expect(items.length, 2);
    expect(items.first.entry.watchedEpisodeCount, 2);
    expect(items.first.entry.memo?.isPrivate, isTrue);
    expect(isSimklUnknownDate(items.last.entry.watchedAt), isTrue);

    await client.editMemo(
      'tok',
      simklId: 10,
      isMovie: false,
      memo: const SimklMemo(text: 'Note', isPrivate: true),
    );
    await client.markWatched(
      'tok',
      simklId: 10,
      isMovie: false,
      episodes: const {
        1: {1, 2},
      },
      episodeDates: {
        1: {1: DateTime.utc(2024, 1, 2)},
      },
    );
    final List<dynamic> seasons =
        ((lastHistoryBody?['shows'] as List<dynamic>).first
                as Map<String, dynamic>)['seasons']
            as List<dynamic>;
    final List<dynamic> episodes =
        (seasons.first as Map<String, dynamic>)['episodes'] as List<dynamic>;
    expect(
      (episodes.first as Map<String, dynamic>)['watched_at'],
      '2024-01-02T00:00:00.000Z',
    );
    expect(
      (episodes.last as Map<String, dynamic>).containsKey('watched_at'),
      isFalse,
    );
    await client.editDates(
      'tok',
      simklId: 20,
      isMovie: true,
      unknownDate: true,
    );
    expect(
      paths.any((String p) => p.endsWith('/sync/history/edit-memos')),
      isTrue,
    );
    expect(
      paths.any((String p) => p.endsWith('/sync/history/edit-dates')),
      isTrue,
    );
  });

  testWidgets('auth sheet displays code and completes polling login', (
    WidgetTester tester,
  ) async {
    final _MemorySimklStore store = _MemorySimklStore();
    final _FakeSimklClient client = _FakeSimklClient();
    Uri? launched;

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('simkl_auth_transient'),
        overrides: [
          simklTokenStoreProvider.overrideWithValue(store),
          simklTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(
          Scaffold(
            body: SimklAuthSheet(
              launcher: (Uri uri) async {
                launched = uri;
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('ABCD-1234'), findsOneWidget);
    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(find.text('Check now'), findsOneWidget);

    await tester.tap(find.text('Open in browser'));
    await tester.pump();
    expect(launched.toString(), 'https://simkl.com/pin');

    client.pollError = const AppNetworkException('Network unavailable');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(find.text('ABCD-1234'), findsOneWidget);
    expect(
      find.text('Could not check status: Network unavailable'),
      findsOneWidget,
    );
    expect(find.text('Check now'), findsOneWidget);
    expect(find.text('Get new code'), findsNothing);

    client.pollError = null;
    await tester.tap(find.text('Check now'));
    await tester.pump();
    await tester.pump();

    expect(client.pollAttempts, 2);
    expect(store.session?.accessToken, 'new-access');
    expect(store.session?.refreshToken, 'new-refresh');
  });

  testWidgets('episode grid sheet toggles episodes and switches seasons', (
    WidgetTester tester,
  ) async {
    Map<int, Set<int>>? result;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Builder(
            builder: (BuildContext context) {
              return FilledButton(
                onPressed: () async {
                  result = await showSimklEpisodeGridSheet(
                    context,
                    title: 'Test show',
                    catalogEpisodes: const [
                      EpisodeInfo(number: 1, title: 'Ep 1', season: 1),
                      EpisodeInfo(number: 2, title: 'Ep 2', season: 1),
                      EpisodeInfo(number: 1, title: 'Ep 1', season: 2),
                    ],
                    initialWatched: const {
                      1: {1},
                    },
                  );
                },
                child: const Text('Open'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Season 1 · 1/2 watched'), findsOneWidget);
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.text('Season 1 · 2/2 watched'), findsOneWidget);

    await tester.tap(find.text('Season 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark all'));
    await tester.pumpAndSettle();
    expect(find.text('Season 2 · 1/1 watched'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(result, {
      1: {1, 2},
      2: {1},
    });
  });

  testWidgets('entry sheet sends dirty updates and handles inline errors', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final _MemorySimklStore store = _MemorySimklStore(
      const SimklSessionTokens(accessToken: 'tok'),
    );
    final _FakeSimklClient client = _FakeSimklClient(
      collection: [
        const SimklCollectionItem(
          entry: SimklMediaListEntry(
            simklId: 10,
            isMovie: false,
            status: SimklListStatus.watching,
            rating: 7,
            watchedEpisodes: {
              1: {1: null},
            },
          ),
          summary: MediaSummary(
            id: '10',
            domain: MediaDomain.tv,
            provider: 'Simkl',
            title: 'Show One',
            mediaTypeTag: 'tv',
          ),
          totalEpisodes: 6,
        ),
      ],
    );

    const MediaSummary summary = MediaSummary(
      id: '10',
      domain: MediaDomain.tv,
      provider: 'Simkl',
      title: 'Show One',
      mediaTypeTag: 'tv',
    );

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('simkl_save_ok'),
        overrides: [
          simklTokenStoreProvider.overrideWithValue(store),
          simklTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(const Scaffold(body: SimklEntrySheet(summary: summary))),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Memo'),
      'Solid pilot',
    );
    await tester.ensureVisible(find.text('Private memo'));
    await tester.tap(find.text('Private memo'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(client.calls, ['memo:Solid pilot:true']);

    client.writeError = const AppNetworkException('Network unavailable');
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('simkl_save_err'),
        overrides: [
          simklTokenStoreProvider.overrideWithValue(store),
          simklTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(const Scaffold(body: SimklEntrySheet(summary: summary))),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Remove from Simkl'));
    await tester.tap(find.text('Remove from Simkl'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(
      find.text('Could not remove Simkl entry: Network unavailable'),
      findsOneWidget,
    );
  });

  testWidgets('entry sheet applies released watched date preference', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final _MemorySimklStore store = _MemorySimklStore(
      const SimklSessionTokens(accessToken: 'tok'),
    );
    final _FakeSimklClient client = _FakeSimklClient(
      viewer: const SimklViewer(
        id: 99,
        name: 'SimklUser',
        watchedDateDefaults: SimklWatchDateDefaults(
          tv: SimklWatchedDatePreference.released,
        ),
      ),
    );
    final List<EpisodeInfo> episodes = [
      EpisodeInfo(
        number: 1,
        title: 'Ep 1',
        season: 1,
        airDate: DateTime(2024, 1, 2),
      ),
      EpisodeInfo(
        number: 2,
        title: 'Ep 2',
        season: 1,
        airDate: DateTime(2024, 1, 9),
      ),
    ];
    const MediaSummary summary = MediaSummary(
      id: '10',
      domain: MediaDomain.tv,
      provider: 'Simkl',
      title: 'Show One',
      mediaTypeTag: 'tv',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          simklTokenStoreProvider.overrideWithValue(store),
          simklTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(
          Scaffold(
            body: SimklEntrySheet(
              summary: summary,
              episodes: episodes,
              totalEpisodes: 2,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byTooltip('Add 1 episode'));
    await tester.tap(find.byTooltip('Add 1 episode'));
    await tester.pump();
    await tester.tap(find.byTooltip('Add 1 episode'));
    await tester.pump();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(client.calls, ['status:plantowatch', 'mark:false']);
    expect(client.lastWatchedAt, isNull);
    expect(client.lastUnknownDate, isFalse);
    final Map<int, Map<int, DateTime?>>? dates = client.lastEpisodeDates;
    expect(dates?[1]?[1], DateTime(2024, 1, 2));
    expect(dates?[1]?[2], DateTime(2024, 1, 9));
  });

  testWidgets(
    'entry sheet applies unknown and movie released date preferences',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final _MemorySimklStore store = _MemorySimklStore(
        const SimklSessionTokens(accessToken: 'tok'),
      );
      final _FakeSimklClient unknownClient = _FakeSimklClient(
        viewer: const SimklViewer(
          id: 99,
          name: 'SimklUser',
          watchedDateDefaults: SimklWatchDateDefaults(
            tv: SimklWatchedDatePreference.unknown,
          ),
        ),
      );
      const MediaSummary summary = MediaSummary(
        id: '10',
        domain: MediaDomain.tv,
        provider: 'Simkl',
        title: 'Show One',
        mediaTypeTag: 'tv',
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('simkl_unknown_pref'),
          overrides: [
            simklTokenStoreProvider.overrideWithValue(store),
            simklTrackerClientProvider.overrideWithValue(unknownClient),
          ],
          child: _app(const Scaffold(body: SimklEntrySheet(summary: summary))),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unknown date'), findsNWidgets(2));
      await tester.ensureVisible(find.byTooltip('Add 1 episode'));
      await tester.tap(find.byTooltip('Add 1 episode'));
      await tester.pump();
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(unknownClient.lastUnknownDate, isTrue);
      expect(unknownClient.lastWatchedAt, isNull);

      final DateTime releaseDate = DateTime(2023, 5, 1);
      final _FakeSimklClient movieClient = _FakeSimklClient(
        viewer: const SimklViewer(
          id: 99,
          name: 'SimklUser',
          watchedDateDefaults: SimklWatchDateDefaults(
            movies: SimklWatchedDatePreference.released,
          ),
        ),
      );
      const MediaSummary movie = MediaSummary(
        id: '20',
        domain: MediaDomain.tv,
        provider: 'Simkl',
        title: 'Movie One',
        isMovie: true,
        mediaTypeTag: 'movie',
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('simkl_movie_released_pref'),
          overrides: [
            simklTokenStoreProvider.overrideWithValue(store),
            simklTrackerClientProvider.overrideWithValue(movieClient),
          ],
          child: _app(
            Scaffold(
              body: SimklEntrySheet(summary: movie, releaseDate: releaseDate),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('May 1, 2023'), findsOneWidget);
      await tester.tap(find.text('Plan to watch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Completed').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(movieClient.lastWatchedAt, releaseDate);
      expect(movieClient.lastUnknownDate, isFalse);
      expect(movieClient.calls.contains('mark:true'), isTrue);
    },
  );

  testWidgets('revoked simkl token auto logs out on trackers screen', (
    WidgetTester tester,
  ) async {
    final _MemorySimklStore store = _MemorySimklStore(
      const SimklSessionTokens(accessToken: 'revoked'),
    );
    final _FakeSimklClient client = _FakeSimklClient()
      ..viewerError = const SimklAuthException('Invalid token');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          anilistTokenStoreProvider.overrideWithValue(_EmptyAniListStore()),
          simklTokenStoreProvider.overrideWithValue(store),
          simklTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(const TrackersScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(store.session, isNull);
    expect(find.text('Simkl'), findsOneWidget);
    expect(find.text('Log in'), findsNWidgets(2));
    expect(find.text('Session expired or revoked'), findsWidgets);
  });

  testWidgets('library remote tv tab shows simkl items and badges', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final _MemorySimklStore store = _MemorySimklStore(
      const SimklSessionTokens(accessToken: 'tok'),
    );
    final _FakeSimklClient client = _FakeSimklClient(
      collection: [
        const SimklCollectionItem(
          entry: SimklMediaListEntry(
            simklId: 7,
            isMovie: false,
            status: SimklListStatus.watching,
            rating: 9,
            memo: SimklMemo(text: 'Peak', isPrivate: true),
            watchedEpisodes: {
              1: {1: null, 2: null, 3: null},
            },
          ),
          totalEpisodes: 12,
          summary: MediaSummary(
            id: '7',
            domain: MediaDomain.tv,
            provider: 'Simkl',
            title: 'Remote Show',
            mediaTypeTag: 'tv',
          ),
        ),
      ],
    );

    void noop() {}

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryStorageProvider.overrideWith(
            (ref) async => _MemoryLibraryStorage(),
          ),
          anilistTokenStoreProvider.overrideWithValue(_EmptyAniListStore()),
          simklTokenStoreProvider.overrideWithValue(store),
          simklTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(
          Scaffold(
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
    await tester.tap(find.text('Simkl'));
    await tester.pumpAndSettle();

    expect(find.text('Remote Show'), findsOneWidget);
    expect(find.text('9/10'), findsOneWidget);
    expect(find.text('3/12 ep'), findsOneWidget);
    await tester.tap(find.byTooltip('List view'));
    await tester.pumpAndSettle();
    expect(find.text('9/10'), findsOneWidget);
    expect(find.text('3/12 ep'), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);
  });

  test('SimklCatalogProvider search uses user token when logged in and falls back with notice when logged out', () async {
    final Dio loggedOutDio = Dio()
      ..httpClientAdapter = _MockAdapter((RequestOptions options) async {
        return _jsonResponse([
          {
            'title': 'Trending Show',
            'ids': {'simkl_id': 1},
          },
        ]);
      });
    final SimklCatalogProvider loggedOutProvider = SimklCatalogProvider(
      loggedOutDio,
    );
    final SearchResponse loggedOutRes = await loggedOutProvider.search(
      'mr. robot',
      filter: CatalogFilter.series,
    );
    expect(loggedOutRes.items, isEmpty);
    expect(loggedOutRes.notice, 'Log in to Simkl in settings for full search');

    String? sentAuth;
    final Dio loggedInDio = Dio()
      ..httpClientAdapter = _MockAdapter((RequestOptions options) async {
        sentAuth = options.headers['Authorization']?.toString();
        expect(options.uri.path, '/search/tv');
        expect(options.queryParameters['q'], 'mr. robot');
        return _jsonResponse([
          {
            'show': {
              'title': 'Mr. Robot',
              'year': 2015,
              'ids': {'simkl_id': 62560},
            },
          },
        ]);
      });
    final SimklCatalogProvider loggedInProvider = SimklCatalogProvider(
      loggedInDio,
      isLoggedIn: true,
      runAuthorized: <T>(Future<T> Function(String token) action) {
        return action('user-tok');
      },
    );
    final SearchResponse loggedInRes = await loggedInProvider.search(
      'mr. robot',
      filter: CatalogFilter.series,
    );
    expect(sentAuth, 'Bearer user-tok');
    expect(loggedInRes.notice, isNull);
    expect(loggedInRes.items.map((MediaSummary s) => s.title), ['Mr. Robot']);
  });
}
