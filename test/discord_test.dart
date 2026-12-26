import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/core/config.dart';
import 'package:suhama/discord/discord_gateway_transport.dart';
import 'package:suhama/discord/discord_ipc_transport.dart';
import 'package:suhama/discord/discord_models.dart';
import 'package:suhama/discord/discord_providers.dart';
import 'package:suhama/discord/discord_token_storage.dart';
import 'package:suhama/screens/settings/discord_screen.dart';

class _MemoryDiscordTokenStore implements DiscordTokenStore {
  String? value;

  @override
  Future<void> deleteToken() async {
    value = null;
  }

  @override
  Future<String?> readToken() async => value;

  @override
  Future<void> writeToken(String token) async {
    value = token;
  }
}

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._handler);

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

void main() {
  test('cleanDiscordToken strips whitespace and surrounding quotes', () {
    expect(cleanDiscordToken('  "abc.def.ghi"  '), 'abc.def.ghi');
    expect(cleanDiscordToken(" 'xyz.123' "), 'xyz.123');
    expect(cleanDiscordToken('plain'), 'plain');
    expect(cleanDiscordToken('   '), '');
  });

  test('buildDiscordPresencePayload formats media fields and toggles', () {
    final DateTime start = DateTime.fromMillisecondsSinceEpoch(1000000);
    final DateTime end = DateTime.fromMillisecondsSinceEpoch(2000000);
    final DiscordActivity activity = DiscordActivity(
      kind: DiscordActivityKind.anime,
      title: 'Frieren',
      subtitle: 'Episode 1 · The Journey',
      coverUrl: 'https://example.com/cover.jpg',
      startedAt: start,
      endsAt: end,
    );

    final DiscordPresencePayload full = buildDiscordPresencePayload(
      activity,
      const DiscordSettings(enabled: true),
    );
    expect(full.type, 3);
    expect(full.name, AppConfig.appName);
    expect(full.details, 'Frieren');
    expect(full.state, 'Episode 1 · The Journey');
    expect(full.largeImageUrl, 'https://example.com/cover.jpg');
    expect(full.startMs, 1000000);
    expect(full.endMs, 2000000);

    final DiscordPresencePayload hidden = buildDiscordPresencePayload(
      activity,
      const DiscordSettings(
        enabled: true,
        hideTitles: true,
        showCoverArt: true,
        showTimestamps: true,
      ),
    );
    expect(hidden.details, 'Watching anime');
    expect(hidden.state, AppConfig.appName);
    expect(hidden.largeImageUrl, isNull);
    expect(hidden.largeImageText, AppConfig.appName);

    final DiscordPresencePayload paused = buildDiscordPresencePayload(
      activity.copyWith(isPaused: true),
      const DiscordSettings(
        enabled: true,
        showCoverArt: false,
        showTimestamps: true,
      ),
    );
    expect(paused.state, 'Paused · Episode 1 · The Journey');
    expect(paused.largeImageUrl, isNull);
    expect(paused.startMs, isNull);
    expect(paused.endMs, isNull);
  });

  test(
    'buildDiscordPresencePayload clamps long text and rejects invalid urls',
    () {
      final String longText = 'A' * 200;
      final DiscordPresencePayload payload = buildDiscordPresencePayload(
        DiscordActivity(
          kind: DiscordActivityKind.manga,
          title: longText,
          subtitle: longText,
          coverUrl: 'ftp://example.com/cover.jpg',
        ),
        const DiscordSettings(enabled: true),
      );
      expect(payload.type, 3);
      expect(payload.details.length, 128);
      expect(payload.state!.length, 128);
      expect(payload.largeImageUrl, isNull);
    },
  );

  test('toIpcPresence converts millisecond timestamps to unix seconds', () {
    final ipc = toIpcPresence(
      const DiscordPresencePayload(
        type: 3,
        name: AppConfig.appName,
        details: 'Show',
        state: 'Episode 2',
        largeImageUrl: 'https://example.com/a.jpg',
        largeImageText: 'Show',
        startMs: 1700000000123,
        endMs: 1700001800456,
      ),
    );
    expect(ipc.timestamps?.start, 1700000000);
    expect(ipc.timestamps?.end, 1700001800);
    expect(ipc.largeAsset?.effectiveKey, 'https://example.com/a.jpg');
    expect(ipc.statusDisplayType?.value, 2);
  });

  test('buildGatewayPresenceFrame keeps millisecond timestamps and clears', () {
    final Map<String, dynamic> active = buildGatewayPresenceFrame(
      payload: const DiscordPresencePayload(
        type: 3,
        name: AppConfig.appName,
        details: 'Show',
        state: 'Episode 2',
        largeImageText: 'Show',
        startMs: 1700000000123,
        endMs: 1700001800456,
      ),
      largeAssetKey: 'mp:external/abc',
    );
    final Map<String, dynamic> activity =
        ((active['d'] as Map<String, dynamic>)['activities'] as List<dynamic>)
                .first
            as Map<String, dynamic>;
    expect(activity['application_id'], AppConfig.discordApplicationId);
    expect(activity['status_display_type'], 2);
    expect(
      (activity['timestamps'] as Map<String, dynamic>)['start'],
      1700000000123,
    );
    expect(
      (activity['timestamps'] as Map<String, dynamic>)['end'],
      1700001800456,
    );
    expect(
      (activity['assets'] as Map<String, dynamic>)['large_image'],
      'mp:external/abc',
    );

    final Map<String, dynamic> cleared = buildGatewayPresenceFrame();
    expect((cleared['d'] as Map<String, dynamic>)['activities'], isEmpty);
  });

  test(
    'DiscordGatewayClient validates profile and caches external assets',
    () async {
      int assetCalls = 0;
      final Dio dio = Dio();
      dio.httpClientAdapter = _StubAdapter((RequestOptions options) async {
        if (options.path.endsWith('/users/@me')) {
          if (options.headers['Authorization'] == 'bad') {
            return ResponseBody.fromString(
              jsonEncode({'message': '401: Unauthorized'}),
              401,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          return ResponseBody.fromString(
            jsonEncode({
              'id': '42',
              'username': 'suhama_user',
              'global_name': 'Suhama User',
            }),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        assetCalls += 1;
        return ResponseBody.fromString(
          jsonEncode([
            {'external_asset_path': 'external/xyz/https/example.com/a.jpg'},
          ]),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      final DiscordGatewayClient client = DiscordGatewayClient(dio: dio);

      final DiscordUserProfile profile = await client.fetchProfile(
        'good-token',
      );
      expect(profile.displayName, 'Suhama User');

      await expectLater(
        client.fetchProfile('bad'),
        throwsA(
          isA<DiscordGatewayException>().having(
            (DiscordGatewayException e) => e.isAuthError,
            'isAuthError',
            true,
          ),
        ),
      );

      final String? first = await client.resolveExternalAsset(
        'good-token',
        'https://example.com/a.jpg',
      );
      final String? second = await client.resolveExternalAsset(
        'good-token',
        'https://example.com/a.jpg',
      );
      expect(first, 'mp:external/xyz/https/example.com/a.jpg');
      expect(second, first);
      expect(assetCalls, 1);
    },
  );

  test('DiscordSettingsNotifier reads persisted values', () async {
    SharedPreferences.setMockInitialValues({
      'discord_enabled': true,
      'discord_mode': 'gateway',
      'discord_gateway_warning_accepted': true,
      'discord_show_timestamps': false,
      'discord_show_cover_art': false,
      'discord_hide_titles': true,
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final DiscordSettings settings =
        DiscordSettingsNotifier.readFromPreferences(prefs);
    expect(settings.enabled, true);
    expect(settings.mode, DiscordMode.gateway);
    expect(settings.gatewayWarningAccepted, true);
    expect(settings.showTimestamps, false);
    expect(settings.showCoverArt, false);
    expect(settings.hideTitles, true);
  });

  testWidgets(
    'DiscordScreen renders settings and warns before direct gateway',
    (WidgetTester tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      SharedPreferences.setMockInitialValues({});
      final _MemoryDiscordTokenStore store = _MemoryDiscordTokenStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            discordTokenStoreProvider.overrideWithValue(store),
            initialDiscordSettingsProvider.overrideWithValue(
              const DiscordSettings(mode: DiscordMode.ipc),
            ),
          ],
          child: const MaterialApp(home: DiscordScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Enable Rich Presence'), findsOneWidget);
      expect(find.text('Connection mode'), findsOneWidget);
      expect(find.text('Show timestamps'), findsOneWidget);
      expect(find.text('Show cover art'), findsOneWidget);
      expect(find.text('Hide titles'), findsOneWidget);

      await tester.tap(find.text('Connection mode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Direct gateway'));
      await tester.pumpAndSettle();

      expect(find.text('Use direct gateway?'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Log in'), findsOneWidget);
    },
  );
}
