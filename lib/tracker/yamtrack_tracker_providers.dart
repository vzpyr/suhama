import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/dio_provider.dart';
import '../core/enums.dart';
import '../core/network.dart';
import 'yamtrack_token_storage.dart';
import 'yamtrack_tracker_client.dart';
import 'yamtrack_tracker_models.dart';

final yamtrackTokenStoreProvider = Provider<YamtrackTokenStore>((ref) {
  return KeystoreYamtrackTokenStore();
});

final yamtrackTrackerClientProvider = Provider<YamtrackTrackerClient>((ref) {
  return YamtrackTrackerClient(ref.watch(dioProvider));
});

final yamtrackAuthProvider =
    AsyncNotifierProvider<YamtrackAuthNotifier, YamtrackAuthState>(
      YamtrackAuthNotifier.new,
    );

class YamtrackAuthNotifier extends AsyncNotifier<YamtrackAuthState> {
  @override
  Future<YamtrackAuthState> build() async {
    final YamtrackTokenStore store = ref.watch(yamtrackTokenStoreProvider);
    final YamtrackCredentials? credentials = await store.readCredentials();
    if (credentials == null) {
      return YamtrackAuthState.loggedOut;
    }
    return _loadStatus(credentials);
  }

  Future<YamtrackAuthState> login({
    required String serverUrl,
    required String token,
  }) async {
    final String normalizedUrl = normalizeYamtrackServerUrl(serverUrl);
    final String cleanToken = token.trim();
    if (cleanToken.isEmpty) {
      throw const AppNetworkException('Enter an API token');
    }
    final YamtrackCredentials credentials = YamtrackCredentials(
      serverUrl: normalizedUrl,
      token: cleanToken,
    );
    final YamtrackTrackerClient client = ref.read(
      yamtrackTrackerClientProvider,
    );
    final String? version = await client.fetchServerVersion(normalizedUrl);
    await client.verifyCredentials(credentials);
    final YamtrackTokenStore store = ref.read(yamtrackTokenStoreProvider);
    await store.writeCredentials(credentials);
    final YamtrackAuthState next = YamtrackAuthState(
      credentials: credentials,
      serverVersion: version,
    );
    state = AsyncData(next);
    ref.invalidate(yamtrackCollectionProvider);
    ref.invalidate(yamtrackWatchedEpisodesProvider);
    return next;
  }

  Future<void> refresh() async {
    final YamtrackCredentials? credentials = state.value?.credentials;
    if (credentials == null) {
      return;
    }
    final YamtrackAuthState next = await _loadStatus(credentials);
    state = AsyncData(next);
  }

  Future<void> handleAuthRevoked() async {
    final YamtrackTokenStore store = ref.read(yamtrackTokenStoreProvider);
    await store.deleteCredentials();
    state = const AsyncData(
      YamtrackAuthState(errorMessage: 'Session expired or revoked'),
    );
    ref.invalidate(yamtrackCollectionProvider);
    ref.invalidate(yamtrackWatchedEpisodesProvider);
  }

  Future<void> logout() async {
    final YamtrackTokenStore store = ref.read(yamtrackTokenStoreProvider);
    await store.deleteCredentials();
    state = const AsyncData(YamtrackAuthState.loggedOut);
    ref.invalidate(yamtrackCollectionProvider);
    ref.invalidate(yamtrackWatchedEpisodesProvider);
  }

  Future<YamtrackAuthState> _loadStatus(YamtrackCredentials credentials) async {
    final YamtrackTrackerClient client = ref.read(
      yamtrackTrackerClientProvider,
    );
    try {
      final String? version = await client.fetchServerVersion(
        credentials.serverUrl,
      );
      await client.verifyCredentials(credentials);
      return YamtrackAuthState(
        credentials: credentials,
        serverVersion: version,
      );
    } on YamtrackAuthException {
      final YamtrackTokenStore store = ref.read(yamtrackTokenStoreProvider);
      await store.deleteCredentials();
      ref.invalidate(yamtrackCollectionProvider);
      ref.invalidate(yamtrackWatchedEpisodesProvider);
      return const YamtrackAuthState(
        errorMessage: 'Session expired or revoked',
      );
    } catch (error) {
      return YamtrackAuthState(
        credentials: credentials,
        errorMessage: describeAppError(error),
      );
    }
  }
}

final primaryTrackerProvider =
    NotifierProvider<PrimaryTrackerNotifier, PrimaryTracker>(
      PrimaryTrackerNotifier.new,
    );

class PrimaryTrackerNotifier extends Notifier<PrimaryTracker> {
  static const String _prefKey = 'primary_tracker';

  int _mutationVersion = 0;

  @override
  PrimaryTracker build() {
    final int version = _mutationVersion;
    Future<void>.microtask(() => _load(version));
    return PrimaryTracker.native;
  }

  Future<void> _load(int version, {bool reset = false}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (_mutationVersion != version || !ref.mounted) {
      return;
    }
    final String? raw = prefs.getString(_prefKey);
    PrimaryTracker resolved = PrimaryTracker.native;
    for (final PrimaryTracker value in PrimaryTracker.values) {
      if (value.name == raw) {
        resolved = value;
        break;
      }
    }
    if (reset || raw != null) {
      state = resolved;
    }
  }

  Future<void> reload() {
    final int version = ++_mutationVersion;
    return _load(version, reset: true);
  }

  Future<void> setPrimary(PrimaryTracker next) async {
    _mutationVersion++;
    state = next;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, next.name);
  }
}

final yamtrackCollectionProvider =
    FutureProvider.family<List<YamtrackMediaEntry>, MediaDomain>((
      ref,
      domain,
    ) async {
      final YamtrackCredentials? credentials = ref.watch(
        yamtrackAuthProvider.select((async) => async.value?.credentials),
      );
      if (credentials == null) {
        return const [];
      }
      final YamtrackTrackerClient client = ref.watch(
        yamtrackTrackerClientProvider,
      );
      try {
        return await client.fetchCollection(
          credentials,
          mediaTypes: yamtrackMediaTypesForDomain(domain),
        );
      } on YamtrackAuthException {
        await ref.read(yamtrackAuthProvider.notifier).handleAuthRevoked();
        rethrow;
      }
    });

final yamtrackEntryProvider =
    Provider.family<AsyncValue<YamtrackMediaEntry?>, YamtrackTarget>((
      ref,
      target,
    ) {
      final MediaDomain domain = switch (target.mediaType) {
        'anime' => MediaDomain.anime,
        'manga' => MediaDomain.manga,
        _ => MediaDomain.tv,
      };
      final AsyncValue<List<YamtrackMediaEntry>> collectionAsync = ref.watch(
        yamtrackCollectionProvider(domain),
      );
      return collectionAsync.whenData((List<YamtrackMediaEntry> items) {
        for (final YamtrackMediaEntry item in items) {
          if (item.itemKey == target.itemKey) {
            return item;
          }
        }
        return null;
      });
    });

final yamtrackWatchedEpisodesProvider =
    FutureProvider.family<Map<int, Set<int>>, String>((ref, tmdbId) async {
      final YamtrackCredentials? credentials = ref.watch(
        yamtrackAuthProvider.select((async) => async.value?.credentials),
      );
      if (credentials == null || tmdbId.trim().isEmpty) {
        return const {};
      }
      final YamtrackTrackerClient client = ref.watch(
        yamtrackTrackerClientProvider,
      );
      try {
        return await client.fetchWatchedEpisodes(credentials, tmdbId);
      } on YamtrackAuthException {
        await ref.read(yamtrackAuthProvider.notifier).handleAuthRevoked();
        rethrow;
      }
    });
