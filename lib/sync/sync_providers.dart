import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backup/backup_providers.dart';
import '../core/network_settings.dart';
import '../discord/discord_models.dart';
import '../discord/discord_providers.dart';
import '../extensions/extension_models.dart';
import '../extensions/extension_providers.dart';
import '../extensions/extension_repo_models.dart';
import '../extensions/extension_repo_providers.dart';
import '../history/history_models.dart';
import '../history/history_providers.dart';
import '../library/library_models.dart';
import '../library/library_providers.dart';
import '../players/image/image_reader_settings.dart';
import '../players/text/text_reader_settings.dart';
import '../players/video/player_settings.dart';
import '../progress/playback_progress_models.dart';
import '../progress/playback_progress_providers.dart';
import '../storage/data_providers.dart';
import '../storage/data_reload.dart';
import '../storage/data_scopes.dart';
import '../storage/data_store.dart';
import '../theme/app_theme.dart';
import '../tracker/yamtrack_tracker_models.dart';
import '../tracker/yamtrack_tracker_providers.dart';
import 'nostr_client.dart';
import 'sync_crypto.dart';
import 'sync_service.dart';

final syncKeyStoreProvider = Provider<SyncKeyStore>(
  (ref) => KeystoreSyncKeyStore(),
);

final nostrTransportProvider = Provider<NostrTransport>(
  (ref) => const WebSocketNostrTransport(),
);

final syncServiceProvider = FutureProvider<SyncService>((ref) async {
  return SyncService(
    dataStore: await ref.watch(dataStoreProvider.future),
    backupService: await ref.watch(backupServiceProvider.future),
    keyStore: ref.watch(syncKeyStoreProvider),
    transport: ref.watch(nostrTransportProvider),
  );
});

class SyncSnapshot {
  const SyncSnapshot({
    required this.state,
    required this.syncKeyHex,
    this.syncing = false,
  });

  final SyncState state;
  final String? syncKeyHex;
  final bool syncing;

  bool get hasKey => syncKeyHex != null;

  SyncSnapshot copyWith({
    SyncState? state,
    String? syncKeyHex,
    bool clearKey = false,
    bool? syncing,
  }) {
    return SyncSnapshot(
      state: state ?? this.state,
      syncKeyHex: clearKey ? null : (syncKeyHex ?? this.syncKeyHex),
      syncing: syncing ?? this.syncing,
    );
  }
}

final syncControllerProvider =
    AsyncNotifierProvider<SyncController, SyncSnapshot>(SyncController.new);

class SyncController extends AsyncNotifier<SyncSnapshot> {
  static const Duration _standardDebounce = Duration(seconds: 5);
  static const Duration _progressDebounce = Duration(seconds: 45);
  static const Duration _exitFlushDelay = Duration(seconds: 2);
  static const Duration _resumeCooldown = Duration(seconds: 60);
  static const List<Duration> _backoffSteps = [
    Duration(seconds: 30),
    Duration(minutes: 2),
    Duration(minutes: 10),
  ];

  Timer? _debounceTimer;
  Timer? _backoffTimer;
  bool _dirty = false;
  bool _inFlight = false;
  bool _rerunAfterInFlight = false;
  bool _suppressAutoSync = false;
  int _failureCount = 0;

  @override
  Future<SyncSnapshot> build() async {
    ref.onDispose(() {
      _debounceTimer?.cancel();
      _backoffTimer?.cancel();
    });
    _attachAutoListeners();
    final DataStore store = await ref.watch(dataStoreProvider.future);
    final SyncKeyStore keyStore = ref.watch(syncKeyStoreProvider);
    final SyncState syncState = await store.loadSyncState();
    final String? keyHex = await keyStore.read();
    return SyncSnapshot(state: syncState, syncKeyHex: keyHex);
  }

  void _attachAutoListeners() {
    ref.listen<AsyncValue<List<LibraryEntry>>>(libraryProvider, (
      AsyncValue<List<LibraryEntry>>? prev,
      AsyncValue<List<LibraryEntry>> next,
    ) {
      if (prev?.hasValue == true && next.hasValue) {
        scheduleScopeChange(DataScope.library);
      }
    });
    ref.listen<AsyncValue<List<HistoryEntry>>>(historyProvider, (
      AsyncValue<List<HistoryEntry>>? prev,
      AsyncValue<List<HistoryEntry>> next,
    ) {
      if (prev?.hasValue == true && next.hasValue) {
        scheduleScopeChange(DataScope.history);
      }
    });
    ref.listen<AsyncValue<Map<String, PlaybackProgress>>>(
      playbackProgressProvider,
      (
        AsyncValue<Map<String, PlaybackProgress>>? prev,
        AsyncValue<Map<String, PlaybackProgress>> next,
      ) {
        if (prev?.hasValue == true && next.hasValue) {
          scheduleScopeChange(DataScope.progress, delay: _progressDebounce);
        }
      },
    );
    ref.listen<AsyncValue<List<ExtensionRecord>>>(installedExtensionsProvider, (
      AsyncValue<List<ExtensionRecord>>? prev,
      AsyncValue<List<ExtensionRecord>> next,
    ) {
      if (prev?.hasValue == true && next.hasValue) {
        scheduleScopeChange(DataScope.extensions);
      }
    });
    ref.listen<AsyncValue<List<ExtensionRepoRecord>>>(extensionReposProvider, (
      AsyncValue<List<ExtensionRepoRecord>>? prev,
      AsyncValue<List<ExtensionRepoRecord>> next,
    ) {
      if (prev?.hasValue == true && next.hasValue) {
        if (!_reposOnlyErrorChanged(prev!.value!, next.value!)) {
          scheduleScopeChange(DataScope.extensionRepos);
        }
      }
    });
    ref.listen<ThemeSettings>(themeSettingsProvider, (
      ThemeSettings? prev,
      ThemeSettings next,
    ) {
      if (prev == null) {
        return;
      }
      final bool colorChanged =
          prev.mode != next.mode ||
          prev.useDynamicColor != next.useDynamicColor ||
          prev.paletteColor != next.paletteColor ||
          prev.useCustomColor != next.useCustomColor ||
          prev.customColor != next.customColor ||
          prev.paletteVariant != next.paletteVariant ||
          prev.useAmoledDark != next.useAmoledDark;
      final bool fontChanged =
          prev.fontId != next.fontId || prev.fontName != next.fontName;
      if (colorChanged) {
        scheduleScopeChange(DataScope.colorAndTheme);
      }
      if (fontChanged) {
        scheduleScopeChange(DataScope.font);
      }
    });
    ref.listen<PrimaryTracker>(primaryTrackerProvider, (
      PrimaryTracker? prev,
      PrimaryTracker next,
    ) {
      if (prev != null && prev != next) {
        scheduleScopeChange(DataScope.trackers);
      }
    });
    ref.listen<DiscordSettings>(discordSettingsProvider, (
      DiscordSettings? prev,
      DiscordSettings next,
    ) {
      if (prev != null) {
        scheduleScopeChange(DataScope.discord);
      }
    });
    ref.listen<NetworkSettings>(networkSettingsProvider, (
      NetworkSettings? prev,
      NetworkSettings next,
    ) {
      if (prev != null) {
        scheduleScopeChange(DataScope.network);
      }
    });
    ref.listen<PlayerSettings>(playerSettingsProvider, (
      PlayerSettings? prev,
      PlayerSettings next,
    ) {
      if (prev != null) {
        scheduleScopeChange(DataScope.player);
      }
    });
    ref.listen<ImageReaderSettings>(imageReaderSettingsProvider, (
      ImageReaderSettings? prev,
      ImageReaderSettings next,
    ) {
      if (prev != null) {
        scheduleScopeChange(DataScope.imageReader);
      }
    });
    ref.listen<TextReaderSettings>(textReaderSettingsProvider, (
      TextReaderSettings? prev,
      TextReaderSettings next,
    ) {
      if (prev != null) {
        scheduleScopeChange(DataScope.textReader);
      }
    });
  }

  bool _reposOnlyErrorChanged(
    List<ExtensionRepoRecord> prev,
    List<ExtensionRepoRecord> next,
  ) {
    if (prev.length != next.length) {
      return false;
    }
    for (int i = 0; i < prev.length; i++) {
      final ExtensionRepoRecord a = prev[i];
      final ExtensionRepoRecord b = next[i];
      if (a.url != b.url ||
          a.name != b.name ||
          a.description != b.description ||
          a.iconUrl != b.iconUrl ||
          a.entries.length != b.entries.length ||
          a.updatedAt != b.updatedAt) {
        return false;
      }
    }
    return true;
  }

  Future<void> onAppStarted() async {
    await _runAutoSync();
  }

  Future<void> onAppResumed() async {
    final SyncSnapshot? current = state.value;
    if (current == null || !current.hasKey || !current.state.enabled) {
      return;
    }
    final DateTime? last = current.state.lastSyncAt;
    if (last != null &&
        DateTime.now().toUtc().difference(last) < _resumeCooldown) {
      return;
    }
    await _runAutoSync();
  }

  Future<void> onAppPaused() async {
    if (!_dirty) {
      return;
    }
    _debounceTimer?.cancel();
    _debounceTimer = null;
    await _runAutoSync();
  }

  void scheduleScopeChange(DataScope scope, {Duration? delay}) {
    if (_suppressAutoSync) {
      return;
    }
    final SyncSnapshot? current = state.value;
    if (current == null ||
        !current.hasKey ||
        !current.state.enabled ||
        !current.state.enabledScopes.contains(scope)) {
      return;
    }
    _dirty = true;
    _backoffTimer?.cancel();
    final Duration effectiveDelay = delay ?? _standardDebounce;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(effectiveDelay, () {
      _debounceTimer = null;
      unawaited(_runAutoSync());
    });
  }

  Future<void> flushIfDirtyAfterExit() {
    return flushIfDirty(delay: _exitFlushDelay);
  }

  Future<void> flushIfDirty({Duration delay = Duration.zero}) async {
    if (!_dirty || _suppressAutoSync) {
      return;
    }
    _debounceTimer?.cancel();
    if (delay == Duration.zero) {
      _debounceTimer = null;
      await _runAutoSync();
      return;
    }
    _debounceTimer = Timer(delay, () {
      _debounceTimer = null;
      unawaited(_runAutoSync());
    });
  }

  Future<void> triggerImmediate({Set<DataScope>? scopes}) async {
    if (_suppressAutoSync) {
      return;
    }
    final SyncSnapshot current = await future;
    if (!current.hasKey || !current.state.enabled) {
      return;
    }
    if (scopes != null &&
        !scopes.any((DataScope s) => current.state.enabledScopes.contains(s))) {
      return;
    }
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _backoffTimer?.cancel();
    await _runAutoSync();
  }

  Future<void> _runAutoSync() async {
    final SyncSnapshot current = await future;
    if (!current.hasKey ||
        !current.state.enabled ||
        current.state.enabledScopes.isEmpty) {
      return;
    }
    if (_inFlight) {
      _rerunAfterInFlight = true;
      return;
    }
    try {
      await _performSync(throwOnError: false);
    } catch (_) {}
  }

  Future<String> generateKey() async {
    final SyncSnapshot current = await future;
    final String keyHex = bytesToHex(generateSyncKey());
    final SyncKeyStore keyStore = ref.read(syncKeyStoreProvider);
    final DataStore store = await ref.read(dataStoreProvider.future);
    await keyStore.write(keyHex);
    final SyncState nextState = current.state.copyWith(
      enabled: true,
      clearError: true,
    );
    await store.saveSyncState(nextState);
    state = AsyncData(current.copyWith(state: nextState, syncKeyHex: keyHex));
    unawaited(triggerImmediate());
    return keyHex;
  }

  Future<void> importKey(String rawKey) async {
    final String keyHex = normalizeSyncKeyHex(rawKey);
    final SyncSnapshot current = await future;
    final SyncKeyStore keyStore = ref.read(syncKeyStoreProvider);
    final DataStore store = await ref.read(dataStoreProvider.future);
    await keyStore.write(keyHex);
    final SyncState nextState = current.state.copyWith(
      enabled: true,
      clearError: true,
    );
    await store.saveSyncState(nextState);
    state = AsyncData(current.copyWith(state: nextState, syncKeyHex: keyHex));
    unawaited(triggerImmediate());
  }

  Future<void> removeKey() async {
    _debounceTimer?.cancel();
    _backoffTimer?.cancel();
    _dirty = false;
    _rerunAfterInFlight = false;
    _failureCount = 0;
    final SyncSnapshot current = await future;
    final SyncKeyStore keyStore = ref.read(syncKeyStoreProvider);
    final DataStore store = await ref.read(dataStoreProvider.future);
    await keyStore.clear();
    final SyncState nextState = current.state.copyWith(
      enabled: false,
      clearError: true,
    );
    await store.saveSyncState(nextState);
    state = AsyncData(current.copyWith(state: nextState, clearKey: true));
  }

  Future<void> toggleScope(DataScope scope) async {
    final SyncSnapshot current = await future;
    final DataStore store = await ref.read(dataStoreProvider.future);
    final Set<DataScope> nextScopes = Set.of(current.state.enabledScopes);
    final bool turnedOn;
    if (nextScopes.contains(scope)) {
      nextScopes.remove(scope);
      turnedOn = false;
    } else {
      nextScopes.add(scope);
      turnedOn = true;
    }
    final SyncState nextState = current.state.copyWith(
      enabledScopes: Set<DataScope>.unmodifiable(nextScopes),
    );
    await store.saveSyncState(nextState);
    state = AsyncData(current.copyWith(state: nextState));
    if (turnedOn && current.hasKey && nextState.enabled) {
      unawaited(triggerImmediate(scopes: {scope}));
    }
  }

  Future<SyncResult> syncNow() async {
    _debounceTimer?.cancel();
    _backoffTimer?.cancel();
    _failureCount = 0;
    return _performSync(throwOnError: true);
  }

  Future<SyncResult> _performSync({required bool throwOnError}) async {
    final SyncSnapshot current = await future;
    if (_inFlight) {
      if (throwOnError) {
        throw const FormatException('Sync is already running');
      }
      _rerunAfterInFlight = true;
      return SyncResult(
        pulledSlices: 0,
        pushedSlices: 0,
        syncedAt: current.state.lastSyncAt ?? DateTime.now().toUtc(),
        changedScopes: const {},
      );
    }
    _inFlight = true;
    _dirty = false;
    state = AsyncData(current.copyWith(syncing: true));
    try {
      final SyncService service = await ref.read(syncServiceProvider.future);
      final SyncResult result = await service.sync();
      _failureCount = 0;
      if (result.changedScopes.isNotEmpty) {
        _suppressAutoSync = true;
        try {
          await reloadForScopesWithRef(ref, result.changedScopes);
        } finally {
          _suppressAutoSync = false;
        }
      }
      final DataStore store = await ref.read(dataStoreProvider.future);
      final SyncState refreshed = await store.loadSyncState();
      if (ref.mounted) {
        state = AsyncData(current.copyWith(state: refreshed, syncing: false));
      }
      return result;
    } catch (error) {
      final DataStore store = await ref.read(dataStoreProvider.future);
      final SyncState failed = current.state.copyWith(
        lastError: error.toString(),
      );
      await store.saveSyncState(failed);
      if (ref.mounted) {
        state = AsyncData(current.copyWith(state: failed, syncing: false));
      }
      if (!throwOnError) {
        final int stepIndex = _failureCount.clamp(0, _backoffSteps.length - 1);
        _failureCount++;
        final Duration backoff = _backoffSteps[stepIndex];
        _backoffTimer?.cancel();
        _backoffTimer = Timer(backoff, () {
          _backoffTimer = null;
          if (_dirty) {
            unawaited(_runAutoSync());
          }
        });
      }
      if (throwOnError) {
        rethrow;
      }
      return SyncResult(
        pulledSlices: 0,
        pushedSlices: 0,
        syncedAt: current.state.lastSyncAt ?? DateTime.now().toUtc(),
        changedScopes: const {},
      );
    } finally {
      _inFlight = false;
      if (_rerunAfterInFlight) {
        _rerunAfterInFlight = false;
        unawaited(_runAutoSync());
      }
    }
  }
}
