import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/catalogs/catalog_registry.dart';
import 'package:suhama/core/config.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/core/network.dart';
import 'package:suhama/history/history_models.dart';
import 'package:suhama/history/history_providers.dart';
import 'package:suhama/history/history_storage.dart';
import 'package:suhama/library/library_models.dart';
import 'package:suhama/library/library_providers.dart';
import 'package:suhama/library/library_queries.dart';
import 'package:suhama/library/library_storage.dart';
import 'package:suhama/storage/tombstone.dart';
import 'package:suhama/screens/detail/detail_screen.dart';
import 'package:suhama/screens/library/library_screen.dart';
import 'package:suhama/screens/settings/settings_screen.dart';
import 'package:suhama/screens/settings/trackers_screen.dart';
import 'package:suhama/theme/app_theme.dart';
import 'package:suhama/theme/suhama_tokens.dart';
import 'package:suhama/tracker/anilist_auth_sheet.dart';
import 'package:suhama/tracker/anilist_entry_sheet.dart';
import 'package:suhama/tracker/anilist_token_storage.dart';
import 'package:suhama/tracker/anilist_tracker_client.dart';
import 'package:suhama/tracker/anilist_tracker_models.dart';
import 'package:suhama/tracker/anilist_tracker_providers.dart';
import 'package:suhama/tracker/simkl_token_storage.dart';
import 'package:suhama/tracker/simkl_tracker_models.dart';
import 'package:suhama/tracker/simkl_tracker_providers.dart';

class _EmptySimklStore implements SimklTokenStore {
  @override
  Future<void> deleteSession() async {}

  @override
  Future<SimklSessionTokens?> readSession() async => null;

  @override
  Future<void> writeSession(SimklSessionTokens session) async {}
}

class _MemoryTokenStore implements AniListTokenStore {
  _MemoryTokenStore([this.token]);

  String? token;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeToken(String value) async => token = value;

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

class _MemoryHistoryStorage extends HistoryStorage {
  _MemoryHistoryStorage() : super(Directory('unused'));

  @override
  Future<CollectionDocument<HistoryEntry>> loadDocument() async =>
      const CollectionDocument<HistoryEntry>(entries: []);

  @override
  Future<void> writeDocument(
    CollectionDocument<HistoryEntry> document, {
    DateTime? now,
  }) async {}

  @override
  Future<List<HistoryEntry>> load() async => const [];

  @override
  Future<void> write(List<HistoryEntry> entries) async {}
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

ResponseBody _jsonResponse(Map<String, dynamic> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

AniListViewer _viewer({
  AniListScoreFormat scoreFormat = AniListScoreFormat.point10Decimal,
  List<String> customLists = const ['Favorites'],
  List<String> advancedScoring = const ['Story', 'Art'],
  bool advancedScoringEnabled = true,
}) {
  return AniListViewer(
    id: 42,
    name: 'SuhamaUser',
    mediaListOptions: AniListMediaListOptions(
      scoreFormat: scoreFormat,
      animeList: AniListListTypeOptions(
        customLists: customLists,
        advancedScoring: advancedScoring,
        advancedScoringEnabled: advancedScoringEnabled,
      ),
      mangaList: AniListListTypeOptions(
        customLists: customLists,
        advancedScoring: advancedScoring,
        advancedScoringEnabled: advancedScoringEnabled,
      ),
    ),
  );
}

class _FakeTrackerClient extends AniListTrackerClient {
  _FakeTrackerClient({
    this.info,
    this.collection = const [],
    this.scoreFormat = AniListScoreFormat.point10Decimal,
  }) : super(Dio());

  AniListMediaTrackingInfo? info;
  List<AniListCollectionItem> collection;
  AniListScoreFormat scoreFormat;
  AniListMediaListDraft? lastSavedDraft;
  bool? lastSavedIsManga;
  int? lastDeletedId;
  Object? viewerError;
  Object? entryError;
  Object? saveError;

  @override
  Future<List<AniListCollectionItem>> fetchCollection(
    String token, {
    required int userId,
    required bool isManga,
  }) async {
    return [
      for (final AniListCollectionItem item in collection)
        if ((item.summary.domain != MediaDomain.anime) == isManga) item,
    ];
  }

  @override
  Future<AniListViewer> fetchViewer(String token) async {
    if (viewerError != null) {
      throw viewerError!;
    }
    return _viewer(scoreFormat: scoreFormat);
  }

  @override
  Future<AniListMediaTrackingInfo> fetchEntry(String token, int mediaId) async {
    if (entryError != null) {
      throw entryError!;
    }
    return info ?? AniListMediaTrackingInfo(mediaId: mediaId, isManga: false);
  }

  @override
  Future<AniListMediaListEntry> saveEntry(
    String token,
    AniListMediaListDraft draft, {
    required bool isManga,
  }) async {
    if (saveError != null) {
      throw saveError!;
    }
    lastSavedDraft = draft;
    lastSavedIsManga = isManga;
    final AniListMediaListEntry saved = AniListMediaListEntry(
      id: draft.id ?? 999,
      userId: 42,
      mediaId: draft.mediaId,
      status: draft.status,
      score: draft.score,
      progress: draft.progress,
      progressVolumes: draft.progressVolumes,
      repeat: draft.repeat,
      priority: draft.priority,
      isPrivate: draft.isPrivate,
      hiddenFromStatusLists: draft.hiddenFromStatusLists,
      startedAt: draft.startedAt,
      completedAt: draft.completedAt,
      notes: draft.notes,
    );
    info = info?.copyWithEntry(saved);
    return saved;
  }

  @override
  Future<bool> deleteEntry(String token, int entryId) async {
    lastDeletedId = entryId;
    info = info?.copyWithEntry(null);
    return true;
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

MediaSummary _summary(MediaDomain domain, {String id = '1'}) {
  return MediaSummary(
    id: id,
    domain: domain,
    provider: domain == MediaDomain.tv ? 'Simkl' : 'AniList',
    title: 'Sample ${domain.name}',
    mediaTypeTag: domain == MediaDomain.anime ? 'anime' : 'manga',
  );
}

void main() {
  test('app config hardcodes client ids and oauth url', () {
    expect(AppConfig.anilistClientId, '25089');
    expect(AppConfig.simklClientId, isNotEmpty);
    expect(
      AppConfig.anilistOAuthUrl,
      'https://anilist.co/api/v2/oauth/authorize?client_id=25089&response_type=token',
    );
  });

  test('fuzzy dates support partial values and validation', () {
    const AniListFuzzyDate yearOnly = AniListFuzzyDate(year: 2024);
    expect(yearOnly.isEmpty, isFalse);
    expect(yearOnly.isComplete, isFalse);
    expect(yearOnly.toJson(), {'year': 2024, 'month': null, 'day': null});
    expect(yearOnly.validate(), isNull);
    expect(yearOnly.display(), '2024');

    const AniListFuzzyDate yearMonth = AniListFuzzyDate(year: 2024, month: 5);
    expect(yearMonth.validate(), isNull);
    expect(yearMonth.display(), 'May 2024');

    const AniListFuzzyDate badDay = AniListFuzzyDate(
      year: 2023,
      month: 2,
      day: 29,
    );
    expect(badDay.validate(), isNotNull);

    const AniListFuzzyDate leapDay = AniListFuzzyDate(
      year: 2024,
      month: 2,
      day: 29,
    );
    expect(leapDay.validate(), isNull);

    const AniListFuzzyDate monthDay = AniListFuzzyDate(month: 2, day: 29);
    expect(monthDay.validate(), isNull);
    expect(monthDay.display(), '02-29');

    expect(AniListFuzzyDate.empty.toJson(), {
      'year': null,
      'month': null,
      'day': null,
    });
  });

  test('formats AniList score badges for every score format', () {
    expect(AniListScoreFormat.point100.formatScoreBadge(85), '85/100');
    expect(AniListScoreFormat.point10Decimal.formatScoreBadge(8.5), '8.5/10');
    expect(AniListScoreFormat.point10.formatScoreBadge(8), '8/10');
    expect(AniListScoreFormat.point5.formatScoreBadge(4), '4/5');
    expect(AniListScoreFormat.point3.formatScoreBadge(3), 'Like');
    expect(AniListScoreFormat.point3.formatScoreBadge(2), 'Neutral');
    expect(AniListScoreFormat.point3.formatScoreBadge(1), 'Dislike');
    expect(AniListScoreFormat.point10.formatScoreBadge(0), '');
  });

  test(
    'entry model parses all AniList fields and draft serializes cleanly',
    () {
      final AniListMediaListEntry entry = AniListMediaListEntry.fromJson({
        'id': 77,
        'userId': 42,
        'mediaId': 21,
        'status': 'CURRENT',
        'score': 8.5,
        'progress': 12,
        'progressVolumes': 3,
        'repeat': 1,
        'priority': 2,
        'private': true,
        'hiddenFromStatusLists': true,
        'customLists': {'Favorites': true, 'Rewatch': false},
        'advancedScores': {'Story': 9, 'Art': 8.5},
        'startedAt': {'year': 2025, 'month': 4, 'day': null},
        'completedAt': {'year': null, 'month': null, 'day': null},
        'notes': 'Great series',
        'createdAt': 1700000000,
        'updatedAt': 1700001000,
      });

      expect(entry.id, 77);
      expect(entry.status, AniListListStatus.current);
      expect(entry.score, 8.5);
      expect(entry.progress, 12);
      expect(entry.progressVolumes, 3);
      expect(entry.repeat, 1);
      expect(entry.priority, 2);
      expect(entry.isPrivate, isTrue);
      expect(entry.hiddenFromStatusLists, isTrue);
      expect(entry.customLists, {'Favorites': true, 'Rewatch': false});
      expect(entry.advancedScores, {'Story': 9.0, 'Art': 8.5});
      expect(entry.startedAt, const AniListFuzzyDate(year: 2025, month: 4));
      expect(entry.completedAt, AniListFuzzyDate.empty);
      expect(entry.notes, 'Great series');
      expect(entry.createdAt, isNotNull);
      expect(entry.updatedAt, isNotNull);

      const AniListMediaListDraft animeDraft = AniListMediaListDraft(
        mediaId: 21,
        status: AniListListStatus.completed,
        score: 9,
        progress: 24,
        startedAt: AniListFuzzyDate(year: 2025),
        completedAt: AniListFuzzyDate.empty,
        notes: 'Done',
      );
      final Map<String, dynamic> animeVars = animeDraft.toVariables(
        isManga: false,
      );
      expect(animeVars.containsKey('id'), isFalse);
      expect(animeVars.containsKey('progressVolumes'), isFalse);
      expect(animeVars.containsKey('customLists'), isFalse);
      expect(animeVars.containsKey('advancedScores'), isFalse);
      expect(animeVars['startedAt'], {
        'year': 2025,
        'month': null,
        'day': null,
      });
      expect(animeVars['completedAt'], {
        'year': null,
        'month': null,
        'day': null,
      });

      const AniListMediaListDraft mangaDraft = AniListMediaListDraft(
        id: 77,
        mediaId: 21,
        status: AniListListStatus.current,
        progress: 10,
        progressVolumes: 2,
        customLists: ['Favorites'],
        advancedScores: [9, 8],
      );
      final Map<String, dynamic> mangaVars = mangaDraft.toVariables(
        isManga: true,
      );
      expect(mangaVars['id'], 77);
      expect(mangaVars['progressVolumes'], 2);
      expect(mangaVars['customLists'], ['Favorites']);
      expect(mangaVars['advancedScores'], [9, 8]);
    },
  );

  test('tracker client handles viewer, entry, save, delete, and 401', () async {
    RequestOptions? lastRequest;
    bool return401 = false;
    final Dio dio = Dio();
    dio.httpClientAdapter = _MockAdapter((RequestOptions options) async {
      lastRequest = options;
      if (return401) {
        return _jsonResponse({
          'errors': [
            {'status': 401, 'message': 'Invalid token'},
          ],
        }, statusCode: 401);
      }
      final String query = (options.data as Map)['query'].toString();
      if (query.contains('Viewer')) {
        return _jsonResponse({
          'data': {
            'Viewer': {
              'id': 42,
              'name': 'SuhamaUser',
              'mediaListOptions': {'scoreFormat': 'POINT_100'},
            },
          },
        });
      }
      if (query.contains('SaveMediaListEntry')) {
        return _jsonResponse({
          'data': {
            'SaveMediaListEntry': {
              'id': 123,
              'userId': 42,
              'mediaId': 21,
              'status': 'CURRENT',
              'score': 85,
              'progress': 5,
            },
          },
        });
      }
      if (query.contains('DeleteMediaListEntry')) {
        return _jsonResponse({
          'data': {
            'DeleteMediaListEntry': {'deleted': true},
          },
        });
      }
      return _jsonResponse({
        'data': {
          'Media': {
            'id': 21,
            'type': 'ANIME',
            'episodes': 12,
            'mediaListEntry': null,
          },
        },
      });
    });

    final AniListTrackerClient client = AniListTrackerClient(dio);
    final AniListViewer viewer = await client.fetchViewer('abc');
    expect(viewer.name, 'SuhamaUser');
    expect(viewer.mediaListOptions.scoreFormat, AniListScoreFormat.point100);
    expect(lastRequest?.headers['Authorization'], 'Bearer abc');

    final AniListMediaTrackingInfo info = await client.fetchEntry('abc', 21);
    expect(info.episodes, 12);
    expect(info.entry, isNull);

    final AniListMediaListEntry saved = await client.saveEntry(
      'abc',
      const AniListMediaListDraft(
        mediaId: 21,
        status: AniListListStatus.current,
        score: 85,
        progress: 5,
      ),
      isManga: false,
    );
    expect(saved.id, 123);
    expect(saved.score, 85);

    expect(await client.deleteEntry('abc', 123), isTrue);

    return401 = true;
    expect(
      () => client.fetchViewer('bad'),
      throwsA(isA<AniListAuthException>()),
    );
  });

  testWidgets('auth sheet transitions on token button and browser launch', (
    WidgetTester tester,
  ) async {
    final _MemoryTokenStore store = _MemoryTokenStore();
    final _FakeTrackerClient client = _FakeTrackerClient();
    Uri? launchedUri;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          anilistTokenStoreProvider.overrideWithValue(store),
          anilistTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(
          Scaffold(
            body: AniListAuthSheet(
              launcher: (Uri uri) async {
                launchedUri = uri;
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Open in browser'), findsOneWidget);
    expect(find.text('Already have a token'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Already have a token'));
    await tester.pumpAndSettle();

    expect(launchedUri, isNull);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Open in browser'), findsOneWidget);

    await tester.tap(find.text('Open in browser'));
    await tester.pumpAndSettle();
    expect(launchedUri.toString(), AppConfig.anilistOAuthUrl);

    await tester.enterText(find.byType(TextField), 'my-secret-token');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(store.token, 'my-secret-token');
  });

  testWidgets('settings opens trackers screen and handles logout', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final _MemoryTokenStore store = _MemoryTokenStore('saved-token');
    final _FakeTrackerClient client = _FakeTrackerClient();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          anilistTokenStoreProvider.overrideWithValue(store),
          anilistTrackerClientProvider.overrideWithValue(client),
          simklTokenStoreProvider.overrideWithValue(_EmptySimklStore()),
        ],
        child: _app(const SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trackers'));
    await tester.pumpAndSettle();

    expect(find.byType(TrackersScreen), findsOneWidget);
    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('Simkl'), findsOneWidget);
    expect(find.text('SuhamaUser'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();

    expect(store.token, isNull);
    expect(find.text('Log in'), findsNWidgets(2));
  });

  testWidgets('entry sheet shows settings prompt when logged out', (
    WidgetTester tester,
  ) async {
    final _MemoryTokenStore store = _MemoryTokenStore();
    final _FakeTrackerClient client = _FakeTrackerClient();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          anilistTokenStoreProvider.overrideWithValue(store),
          anilistTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(
          Scaffold(
            body: AniListEntrySheet(summary: _summary(MediaDomain.anime)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Log in to AniList in settings to track this title.'),
      findsOneWidget,
    );
    expect(find.text('Go to settings'), findsOneWidget);
  });

  testWidgets('entry sheet saves all mirrored fields and supports delete', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final _MemoryTokenStore store = _MemoryTokenStore('tok');
    final _FakeTrackerClient client = _FakeTrackerClient(
      info: const AniListMediaTrackingInfo(
        mediaId: 1,
        isManga: true,
        chapters: 100,
        volumes: 10,
        entry: AniListMediaListEntry(
          id: 55,
          userId: 42,
          mediaId: 1,
          status: AniListListStatus.current,
          score: 8.5,
          progress: 20,
          progressVolumes: 2,
          repeat: 1,
          priority: 3,
          isPrivate: true,
          hiddenFromStatusLists: true,
          customLists: {'Favorites': true},
          advancedScores: {'Story': 9, 'Art': 8},
          startedAt: AniListFuzzyDate(year: 2024),
          completedAt: AniListFuzzyDate.empty,
          notes: 'Initial note',
        ),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          anilistTokenStoreProvider.overrideWithValue(store),
          anilistTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(
          Scaffold(
            body: AniListEntrySheet(summary: _summary(MediaDomain.manga)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit AniList entry'), findsOneWidget);
    expect(find.text('Chapters read'), findsOneWidget);
    expect(find.text('Volumes read'), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);
    expect(find.text('Hide from status lists'), findsOneWidget);
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('Story'), findsOneWidget);
    expect(find.text('Art'), findsOneWidget);

    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(client.lastSavedIsManga, isTrue);
    expect(client.lastSavedDraft?.id, 55);
    expect(client.lastSavedDraft?.score, 8.5);
    expect(client.lastSavedDraft?.progress, 20);
    expect(client.lastSavedDraft?.progressVolumes, 2);
    expect(client.lastSavedDraft?.repeat, 1);
    expect(client.lastSavedDraft?.priority, 3);
    expect(client.lastSavedDraft?.isPrivate, isTrue);
    expect(client.lastSavedDraft?.hiddenFromStatusLists, isTrue);
    expect(client.lastSavedDraft?.customLists, ['Favorites']);
    expect(client.lastSavedDraft?.advancedScores, [9.0, 8.0]);
    expect(
      client.lastSavedDraft?.startedAt,
      const AniListFuzzyDate(year: 2024),
    );
    expect(client.lastSavedDraft?.notes, 'Initial note');
  });

  testWidgets('entry sheet removes existing entry after confirmation', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final _MemoryTokenStore store = _MemoryTokenStore('tok');
    final _FakeTrackerClient client = _FakeTrackerClient(
      info: const AniListMediaTrackingInfo(
        mediaId: 1,
        isManga: false,
        entry: AniListMediaListEntry(
          id: 88,
          userId: 42,
          mediaId: 1,
          status: AniListListStatus.planning,
        ),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          anilistTokenStoreProvider.overrideWithValue(store),
          anilistTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(
          Scaffold(
            body: AniListEntrySheet(summary: _summary(MediaDomain.anime)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Remove from AniList'));
    await tester.tap(find.text('Remove from AniList'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(client.lastDeletedId, 88);
  });

  testWidgets('detail screen shows single entry button for all domains', (
    WidgetTester tester,
  ) async {
    final _MemoryTokenStore store = _MemoryTokenStore();
    final _FakeTrackerClient client = _FakeTrackerClient();
    final _MemoryLibraryStorage libStorage = _MemoryLibraryStorage();
    final _MemoryHistoryStorage histStorage = _MemoryHistoryStorage();

    for (final MediaDomain domain in MediaDomain.values) {
      final MediaSummary item = _summary(domain, id: '123');
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(domain),
          overrides: [
            anilistTokenStoreProvider.overrideWithValue(store),
            anilistTrackerClientProvider.overrideWithValue(client),
            libraryStorageProvider.overrideWith((ref) async => libStorage),
            historyStorageProvider.overrideWith((ref) async => histStorage),
            mediaDetailProvider((
              domain: domain,
              provider: item.provider,
              id: '123',
              mediaTypeTag: item.mediaTypeTag,
            )).overrideWith((ref) async => MediaDetail(summary: item)),
          ],
          child: _app(DetailScreen(summary: item)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Add to library'), findsOneWidget);
      expect(find.byTooltip('Track on AniList'), findsNothing);
      expect(find.byTooltip('Track on Simkl'), findsNothing);
      expect(find.byTooltip('Edit library entry'), findsNothing);
    }
  });

  testWidgets('save failure shows inline error and keeps sheet open', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final _MemoryTokenStore store = _MemoryTokenStore('tok');
    final _FakeTrackerClient client = _FakeTrackerClient(
      info: const AniListMediaTrackingInfo(mediaId: 1, isManga: false),
    )..saveError = const AppNetworkException('Network unavailable');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          anilistTokenStoreProvider.overrideWithValue(store),
          anilistTrackerClientProvider.overrideWithValue(client),
        ],
        child: _app(
          Scaffold(
            body: AniListEntrySheet(summary: _summary(MediaDomain.anime)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text('Could not save AniList entry: Network unavailable'),
      findsOneWidget,
    );
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('revoked token auto logs out on trackers screen and save', (
    WidgetTester tester,
  ) async {
    final _MemoryTokenStore store = _MemoryTokenStore('revoked-token');
    final _FakeTrackerClient client = _FakeTrackerClient()
      ..viewerError = const AniListAuthException('Invalid token');

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('trackers_revoked'),
        overrides: [
          anilistTokenStoreProvider.overrideWithValue(store),
          anilistTrackerClientProvider.overrideWithValue(client),
          simklTokenStoreProvider.overrideWithValue(_EmptySimklStore()),
        ],
        child: _app(const TrackersScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(store.token, isNull);
    expect(find.text('Log in'), findsNWidgets(2));
    expect(find.text('Session expired or revoked'), findsWidgets);

    final _MemoryTokenStore store2 = _MemoryTokenStore('active-token');
    final _FakeTrackerClient client2 = _FakeTrackerClient(
      info: const AniListMediaTrackingInfo(mediaId: 1, isManga: false),
    )..saveError = const AniListAuthException('Invalid token');

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('save_revoked'),
        overrides: [
          anilistTokenStoreProvider.overrideWithValue(store2),
          anilistTrackerClientProvider.overrideWithValue(client2),
        ],
        child: _app(
          Scaffold(
            body: AniListEntrySheet(summary: _summary(MediaDomain.anime)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(store2.token, isNull);
    expect(
      find.text(
        'Your AniList session expired or was revoked. Log in again in settings.',
      ),
      findsOneWidget,
    );
    expect(find.text('Go to settings'), findsOneWidget);
  });

  test('fetchCollection paginates, deduplicates, and splits books', () async {
    int calls = 0;
    final Dio dio = Dio();
    dio.httpClientAdapter = _MockAdapter((RequestOptions options) async {
      calls++;
      final int chunk = (options.data as Map)['variables']['chunk'] as int;
      if (chunk == 1) {
        return _jsonResponse({
          'data': {
            'MediaListCollection': {
              'hasNextChunk': true,
              'lists': [
                {
                  'entries': [
                    {
                      'id': 1,
                      'userId': 42,
                      'mediaId': 10,
                      'status': 'CURRENT',
                      'score': 8,
                      'progress': 5,
                      'media': {
                        'id': 10,
                        'type': 'MANGA',
                        'format': 'MANGA',
                        'title': {'english': 'Manga One'},
                      },
                    },
                    {
                      'id': 1,
                      'userId': 42,
                      'mediaId': 10,
                      'status': 'CURRENT',
                      'score': 8,
                      'progress': 5,
                      'media': {
                        'id': 10,
                        'type': 'MANGA',
                        'format': 'MANGA',
                        'title': {'english': 'Manga One'},
                      },
                    },
                  ],
                },
              ],
            },
          },
        });
      }
      return _jsonResponse({
        'data': {
          'MediaListCollection': {
            'hasNextChunk': false,
            'lists': [
              {
                'entries': [
                  {
                    'id': 2,
                    'userId': 42,
                    'mediaId': 20,
                    'status': 'COMPLETED',
                    'score': 9,
                    'progress': 12,
                    'media': {
                      'id': 20,
                      'type': 'MANGA',
                      'format': 'NOVEL',
                      'title': {'english': 'Novel One'},
                    },
                  },
                ],
              },
            ],
          },
        },
      });
    });

    final AniListTrackerClient client = AniListTrackerClient(dio);
    final List<AniListCollectionItem> items = await client.fetchCollection(
      'tok',
      userId: 42,
      isManga: true,
    );
    expect(calls, 2);
    expect(items.length, 2);
    expect(items.first.summary.domain, MediaDomain.manga);
    expect(items.last.summary.domain, MediaDomain.books);
  });

  test('remote query filters and sorts fuzzy dates and scores', () {
    final List<AniListCollectionItem> items = [
      AniListCollectionItem(
        entry: const AniListMediaListEntry(
          id: 1,
          userId: 42,
          mediaId: 10,
          status: AniListListStatus.current,
          score: 7.5,
          startedAt: AniListFuzzyDate(year: 2024),
        ),
        summary: _summary(MediaDomain.anime, id: '10'),
      ),
      AniListCollectionItem(
        entry: const AniListMediaListEntry(
          id: 2,
          userId: 42,
          mediaId: 20,
          status: AniListListStatus.completed,
          score: 9.0,
          startedAt: AniListFuzzyDate(year: 2025, month: 3),
        ),
        summary: _summary(MediaDomain.anime, id: '20'),
      ),
    ];

    final List<AniListCollectionItem> byRating = queryRemoteCollectionItems(
      items,
      domain: MediaDomain.anime,
      sort: LibrarySort.ratingHigh,
    );
    expect(byRating.first.entry.mediaId, 20);

    final List<AniListCollectionItem> byStart = queryRemoteCollectionItems(
      items,
      domain: MediaDomain.anime,
      sort: LibrarySort.started,
    );
    expect(byStart.first.entry.mediaId, 20);

    final List<AniListCollectionItem> filtered = queryRemoteCollectionItems(
      items,
      domain: MediaDomain.anime,
      status: AniListListStatus.current,
    );
    expect(filtered.length, 1);
    expect(filtered.first.entry.mediaId, 10);

    final Map<AniListListStatus, List<AniListCollectionItem>> grouped =
        groupRemoteItemsByStatus(items);
    expect(grouped.keys.toSet(), {
      AniListListStatus.current,
      AniListListStatus.completed,
    });
  });

  testWidgets('library switches between local and remote including empty tv', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final _MemoryLibraryStorage libStorage = _MemoryLibraryStorage();
    final _MemoryTokenStore store = _MemoryTokenStore('tok');
    final _FakeTrackerClient client = _FakeTrackerClient(
      scoreFormat: AniListScoreFormat.point100,
      collection: [
        AniListCollectionItem(
          entry: const AniListMediaListEntry(
            id: 1,
            userId: 42,
            mediaId: 101,
            status: AniListListStatus.current,
            score: 85,
            progress: 12,
            isPrivate: true,
          ),
          episodes: 24,
          summary: const MediaSummary(
            id: '101',
            domain: MediaDomain.anime,
            provider: 'AniList',
            title: 'Remote Anime',
          ),
        ),
        AniListCollectionItem(
          entry: const AniListMediaListEntry(
            id: 2,
            userId: 42,
            mediaId: 202,
            status: AniListListStatus.planning,
          ),
          summary: const MediaSummary(
            id: '202',
            domain: MediaDomain.books,
            provider: 'AniList',
            title: 'Remote Novel',
          ),
        ),
      ],
    );

    void noop() {}

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('lib_logged_in'),
        overrides: [
          libraryStorageProvider.overrideWith((ref) async => libStorage),
          anilistTokenStoreProvider.overrideWithValue(store),
          anilistTrackerClientProvider.overrideWithValue(client),
          simklTokenStoreProvider.overrideWithValue(_EmptySimklStore()),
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

    expect(find.text('Local'), findsOneWidget);
    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('Saved titles appear here'), findsOneWidget);

    await tester.tap(find.text('AniList'));
    await tester.pumpAndSettle();
    expect(find.text('Remote Anime'), findsOneWidget);
    expect(find.text('85/100'), findsOneWidget);
    expect(find.text('12/24 ep'), findsOneWidget);

    await tester.tap(find.byTooltip('List view'));
    await tester.pumpAndSettle();
    expect(find.text('85/100'), findsOneWidget);
    expect(find.text('12/24 ep'), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);

    await tester.tap(find.text('TV and movies'));
    await tester.pumpAndSettle();
    expect(find.text('Remote Anime'), findsNothing);
    expect(find.text('Simkl'), findsNothing);
    expect(find.text('Local'), findsNothing);
    expect(find.text('Saved titles appear here'), findsOneWidget);

    await tester.tap(find.text('Books'));
    await tester.pumpAndSettle();
    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('Remote Novel'), findsOneWidget);

    final _MemoryTokenStore emptyStore = _MemoryTokenStore();
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('lib_logged_out'),
        overrides: [
          libraryStorageProvider.overrideWith((ref) async => libStorage),
          anilistTokenStoreProvider.overrideWithValue(emptyStore),
          anilistTrackerClientProvider.overrideWithValue(client),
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
    expect(find.text('AniList'), findsNothing);
    expect(find.text('Simkl'), findsNothing);
    expect(find.text('Yamtrack'), findsNothing);
    expect(find.text('Local'), findsNothing);
    expect(find.text('Saved titles appear here'), findsOneWidget);
  });
}
