import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network.dart';
import 'discord_gateway_transport.dart';
import 'discord_ipc_transport.dart';
import 'discord_models.dart';
import 'discord_token_storage.dart';

const String _enabledKey = 'discord_enabled';
const String _modeKey = 'discord_mode';
const String _warningAcceptedKey = 'discord_gateway_warning_accepted';
const String _showTimestampsKey = 'discord_show_timestamps';
const String _showCoverArtKey = 'discord_show_cover_art';
const String _hideTitlesKey = 'discord_hide_titles';

final Provider<DiscordSettings> initialDiscordSettingsProvider =
    Provider<DiscordSettings>(
      (Ref ref) =>
          DiscordSettings(mode: DiscordSettings.defaultModeForPlatform()),
    );

final Provider<DiscordTokenStore> discordTokenStoreProvider =
    Provider<DiscordTokenStore>((Ref ref) => KeystoreDiscordTokenStore());

final Provider<DiscordGatewayClient> discordGatewayClientProvider =
    Provider<DiscordGatewayClient>(
      (Ref ref) => DiscordGatewayClient(dio: createAppDio()),
    );

class DiscordSettingsNotifier extends Notifier<DiscordSettings> {
  static DiscordSettings readFromPreferences(SharedPreferences prefs) {
    final String? storedMode = prefs.getString(_modeKey);
    final DiscordMode mode = DiscordMode.values.firstWhere(
      (DiscordMode value) => value.name == storedMode,
      orElse: DiscordSettings.defaultModeForPlatform,
    );
    return DiscordSettings(
      enabled: prefs.getBool(_enabledKey) ?? false,
      mode: mode,
      gatewayWarningAccepted: prefs.getBool(_warningAcceptedKey) ?? false,
      showTimestamps: prefs.getBool(_showTimestampsKey) ?? true,
      showCoverArt: prefs.getBool(_showCoverArtKey) ?? true,
      hideTitles: prefs.getBool(_hideTitlesKey) ?? false,
    );
  }

  @override
  DiscordSettings build() => ref.watch(initialDiscordSettingsProvider);

  Future<void> reload() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) {
      return;
    }
    state = readFromPreferences(prefs);
  }

  Future<void> update(DiscordSettings next) async {
    state = next;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setBool(_enabledKey, next.enabled),
      prefs.setString(_modeKey, next.mode.name),
      prefs.setBool(_warningAcceptedKey, next.gatewayWarningAccepted),
      prefs.setBool(_showTimestampsKey, next.showTimestamps),
      prefs.setBool(_showCoverArtKey, next.showCoverArt),
      prefs.setBool(_hideTitlesKey, next.hideTitles),
    ]);
  }

  Future<void> setEnabled(bool value) => update(state.copyWith(enabled: value));

  Future<void> setMode(DiscordMode value) =>
      update(state.copyWith(mode: value));

  Future<void> acceptGatewayWarning() =>
      update(state.copyWith(gatewayWarningAccepted: true));

  Future<void> setShowTimestamps(bool value) =>
      update(state.copyWith(showTimestamps: value));

  Future<void> setShowCoverArt(bool value) =>
      update(state.copyWith(showCoverArt: value));

  Future<void> setHideTitles(bool value) =>
      update(state.copyWith(hideTitles: value));
}

final NotifierProvider<DiscordSettingsNotifier, DiscordSettings>
discordSettingsProvider =
    NotifierProvider<DiscordSettingsNotifier, DiscordSettings>(
      DiscordSettingsNotifier.new,
    );

class DiscordAuthState {
  const DiscordAuthState({this.token, this.profile, this.errorMessage});

  static const DiscordAuthState loggedOut = DiscordAuthState();

  final String? token;
  final DiscordUserProfile? profile;
  final String? errorMessage;

  bool get isLoggedIn => token != null && token!.isNotEmpty;
}

class DiscordAuthNotifier extends AsyncNotifier<DiscordAuthState> {
  @override
  Future<DiscordAuthState> build() async {
    final DiscordTokenStore store = ref.watch(discordTokenStoreProvider);
    final String? token = await store.readToken();
    if (token == null) {
      return DiscordAuthState.loggedOut;
    }
    return DiscordAuthState(token: token);
  }

  Future<DiscordUserProfile> loginWithToken(String rawToken) async {
    final String cleaned = cleanDiscordToken(rawToken);
    final DiscordGatewayClient client = ref.read(discordGatewayClientProvider);
    final DiscordUserProfile profile = await client.fetchProfile(cleaned);
    await ref.read(discordTokenStoreProvider).writeToken(cleaned);
    state = AsyncData(DiscordAuthState(token: cleaned, profile: profile));
    return profile;
  }

  Future<void> refreshProfile() async {
    final String? token =
        state.value?.token ??
        await ref.read(discordTokenStoreProvider).readToken();
    if (token == null) {
      state = const AsyncData(DiscordAuthState.loggedOut);
      return;
    }
    try {
      final DiscordUserProfile profile = await ref
          .read(discordGatewayClientProvider)
          .fetchProfile(token);
      state = AsyncData(DiscordAuthState(token: token, profile: profile));
    } on DiscordGatewayException catch (error) {
      if (error.isAuthError) {
        await ref.read(discordTokenStoreProvider).deleteToken();
        state = AsyncData(DiscordAuthState(errorMessage: error.message));
      } else {
        state = AsyncData(
          DiscordAuthState(
            token: token,
            profile: state.value?.profile,
            errorMessage: error.message,
          ),
        );
      }
    }
  }

  Future<void> logout() async {
    await ref.read(discordTokenStoreProvider).deleteToken();
    state = const AsyncData(DiscordAuthState.loggedOut);
  }
}

final AsyncNotifierProvider<DiscordAuthNotifier, DiscordAuthState>
discordAuthProvider =
    AsyncNotifierProvider<DiscordAuthNotifier, DiscordAuthState>(
      DiscordAuthNotifier.new,
    );

class DiscordPresenceController extends Notifier<DiscordConnectionState> {
  DiscordIpcTransport? _ipc;
  DiscordGatewayTransport? _gateway;
  Object? _activeOwner;
  DiscordActivity? _activeActivity;

  @override
  DiscordConnectionState build() {
    ref.onDispose(() {
      unawaited(_ipc?.dispose());
      unawaited(_gateway?.dispose());
      _ipc = null;
      _gateway = null;
    });
    ref.listen<DiscordSettings>(discordSettingsProvider, (
      DiscordSettings? previous,
      DiscordSettings next,
    ) {
      unawaited(_onSettingsChanged(previous, next));
    });
    ref.listen<AsyncValue<DiscordAuthState>>(discordAuthProvider, (
      AsyncValue<DiscordAuthState>? previous,
      AsyncValue<DiscordAuthState> next,
    ) {
      final String? prevToken = previous?.value?.token;
      final String? nextToken = next.value?.token;
      if (prevToken != nextToken) {
        unawaited(_syncActive());
      }
    });
    final DiscordSettings settings = ref.read(discordSettingsProvider);
    if (!settings.enabled) {
      return DiscordConnectionState.disabled;
    }
    return DiscordConnectionState(
      status: DiscordConnectionStatus.disconnected,
      activeMode: settings.effectiveMode,
    );
  }

  void setActivity(Object owner, DiscordActivity activity) {
    _activeOwner = owner;
    _activeActivity = activity;
    Future<void>.microtask(_syncActive);
  }

  void clearActivity(Object owner) {
    if (!identical(_activeOwner, owner)) {
      return;
    }
    _activeOwner = null;
    _activeActivity = null;
    Future<void>.microtask(_clearTransports);
  }

  Future<void> _onSettingsChanged(
    DiscordSettings? previous,
    DiscordSettings next,
  ) async {
    if (!ref.mounted) {
      return;
    }
    if (!next.enabled) {
      await _disconnectAll();
      if (ref.mounted) {
        state = DiscordConnectionState.disabled;
      }
      return;
    }
    if (previous != null && previous.effectiveMode != next.effectiveMode) {
      await _disconnectAll();
    }
    await _syncActive();
  }

  Future<void> _syncActive() async {
    if (!ref.mounted) {
      return;
    }
    final DiscordSettings settings = ref.read(discordSettingsProvider);
    if (!settings.enabled) {
      state = DiscordConnectionState.disabled;
      return;
    }
    final DiscordMode mode = settings.effectiveMode;
    final DiscordActivity? activity = _activeActivity;
    if (activity == null) {
      await _clearTransports();
      state = DiscordConnectionState(
        status: DiscordConnectionStatus.disconnected,
        activeMode: mode,
      );
      return;
    }
    final DiscordPresencePayload payload = buildDiscordPresencePayload(
      activity,
      settings,
    );
    switch (mode) {
      case DiscordMode.ipc:
        await _gateway?.disconnect();
        _ipc ??= DiscordIpcTransport(onState: _updateState);
        await _ipc!.setPresence(payload);
      case DiscordMode.gateway:
        await _ipc?.disconnect();
        final String? token =
            ref.read(discordAuthProvider).value?.token ??
            await ref.read(discordTokenStoreProvider).readToken();
        if (token == null || token.isEmpty) {
          state = const DiscordConnectionState(
            status: DiscordConnectionStatus.disconnected,
            activeMode: DiscordMode.gateway,
            message: 'Log in to enable direct gateway presence',
          );
          return;
        }
        _gateway ??= DiscordGatewayTransport(
          client: ref.read(discordGatewayClientProvider),
          onState: _updateState,
        );
        await _gateway!.setPresence(token, payload);
    }
  }

  Future<void> _clearTransports() async {
    await _ipc?.clearPresence();
    await _gateway?.clearPresence();
  }

  Future<void> _disconnectAll() async {
    await _ipc?.disconnect();
    await _gateway?.disconnect();
  }

  void _updateState(DiscordConnectionState next) {
    if (!ref.mounted) {
      return;
    }
    state = next;
  }
}

final NotifierProvider<DiscordPresenceController, DiscordConnectionState>
discordPresenceControllerProvider =
    NotifierProvider<DiscordPresenceController, DiscordConnectionState>(
      DiscordPresenceController.new,
    );
