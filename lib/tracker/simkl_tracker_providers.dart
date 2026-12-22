import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../catalogs/catalog_registry.dart';
import '../core/network.dart';
import 'simkl_token_storage.dart';
import 'simkl_tracker_client.dart';
import 'simkl_tracker_models.dart';

final simklTokenStoreProvider = Provider<SimklTokenStore>((ref) {
  return KeystoreSimklTokenStore();
});

final simklTrackerClientProvider = Provider<SimklTrackerClient>((ref) {
  return SimklTrackerClient(ref.watch(dioProvider));
});

final simklAuthProvider =
    AsyncNotifierProvider<SimklAuthNotifier, SimklAuthState>(
      SimklAuthNotifier.new,
    );

class SimklAuthNotifier extends AsyncNotifier<SimklAuthState> {
  @override
  Future<SimklAuthState> build() async {
    final SimklTokenStore store = ref.watch(simklTokenStoreProvider);
    final SimklSessionTokens? tokens = await store.readSession();
    if (tokens == null) {
      return SimklAuthState.loggedOut;
    }
    return _loadViewer(tokens);
  }

  Future<SimklViewer> completeLogin(SimklSessionTokens tokens) async {
    final SimklTrackerClient client = ref.read(simklTrackerClientProvider);
    final SimklViewer viewer = await client.fetchViewer(tokens.accessToken);
    final SimklTokenStore store = ref.read(simklTokenStoreProvider);
    await store.writeSession(tokens);
    state = AsyncData(SimklAuthState(tokens: tokens, viewer: viewer));
    ref.invalidate(simklCollectionProvider);
    return viewer;
  }

  Future<void> refreshViewer() async {
    final SimklSessionTokens? tokens = state.value?.tokens;
    if (tokens == null) {
      return;
    }
    final SimklAuthState next = await _loadViewer(tokens);
    state = AsyncData(next);
  }

  Future<T> runAuthorized<T>(
    Future<T> Function(String accessToken) action,
  ) async {
    SimklSessionTokens? tokens = state.value?.tokens;
    if (tokens == null) {
      throw const SimklAuthException('Authentication required');
    }
    if (tokens.isExpired) {
      tokens = await _refreshOrRevoke(tokens);
    }
    try {
      return await action(tokens.accessToken);
    } on SimklAuthException {
      final SimklSessionTokens refreshed = await _refreshOrRevoke(tokens);
      try {
        return await action(refreshed.accessToken);
      } on SimklAuthException {
        await handleAuthRevoked();
        rethrow;
      }
    }
  }

  Future<void> handleAuthRevoked() async {
    final SimklTokenStore store = ref.read(simklTokenStoreProvider);
    await store.deleteSession();
    state = const AsyncData(
      SimklAuthState(errorMessage: 'Session expired or revoked'),
    );
    ref.invalidate(simklCollectionProvider);
  }

  Future<void> logout() async {
    final SimklTokenStore store = ref.read(simklTokenStoreProvider);
    await store.deleteSession();
    state = const AsyncData(SimklAuthState.loggedOut);
    ref.invalidate(simklCollectionProvider);
  }

  Future<SimklSessionTokens> _refreshOrRevoke(
    SimklSessionTokens current,
  ) async {
    final String? refreshToken = current.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      await handleAuthRevoked();
      throw const SimklAuthException('Session expired or revoked');
    }
    final SimklTrackerClient client = ref.read(simklTrackerClientProvider);
    try {
      final SimklSessionTokens next = await client.refreshAccessToken(
        refreshToken,
      );
      final SimklTokenStore store = ref.read(simklTokenStoreProvider);
      await store.writeSession(next);
      state = AsyncData(
        SimklAuthState(tokens: next, viewer: state.value?.viewer),
      );
      return next;
    } on SimklAuthException {
      await handleAuthRevoked();
      rethrow;
    }
  }

  Future<SimklAuthState> _loadViewer(SimklSessionTokens tokens) async {
    SimklSessionTokens active = tokens;
    final SimklTrackerClient client = ref.read(simklTrackerClientProvider);
    final SimklTokenStore store = ref.read(simklTokenStoreProvider);
    if (active.isExpired) {
      if (active.refreshToken == null) {
        await store.deleteSession();
        ref.invalidate(simklCollectionProvider);
        return const SimklAuthState(errorMessage: 'Session expired or revoked');
      }
      try {
        active = await client.refreshAccessToken(active.refreshToken!);
        await store.writeSession(active);
      } on SimklAuthException {
        await store.deleteSession();
        ref.invalidate(simklCollectionProvider);
        return const SimklAuthState(errorMessage: 'Session expired or revoked');
      } catch (error) {
        return SimklAuthState(
          tokens: active,
          errorMessage: describeAppError(error),
        );
      }
    }
    try {
      final SimklViewer viewer = await client.fetchViewer(active.accessToken);
      return SimklAuthState(tokens: active, viewer: viewer);
    } on SimklAuthException {
      if (active.refreshToken == null) {
        await store.deleteSession();
        ref.invalidate(simklCollectionProvider);
        return const SimklAuthState(errorMessage: 'Session expired or revoked');
      }
      try {
        final SimklSessionTokens refreshed = await client.refreshAccessToken(
          active.refreshToken!,
        );
        await store.writeSession(refreshed);
        final SimklViewer viewer = await client.fetchViewer(
          refreshed.accessToken,
        );
        return SimklAuthState(tokens: refreshed, viewer: viewer);
      } on SimklAuthException {
        await store.deleteSession();
        ref.invalidate(simklCollectionProvider);
        return const SimklAuthState(errorMessage: 'Session expired or revoked');
      } catch (error) {
        return SimklAuthState(
          tokens: active,
          errorMessage: describeAppError(error),
        );
      }
    } catch (error) {
      return SimklAuthState(
        tokens: active,
        errorMessage: describeAppError(error),
      );
    }
  }
}

final simklCollectionProvider = FutureProvider<List<SimklCollectionItem>>((
  ref,
) async {
  final SimklSessionTokens? tokens = ref.watch(
    simklAuthProvider.select((async) => async.value?.tokens),
  );
  if (tokens == null) {
    return const [];
  }
  final SimklTrackerClient client = ref.watch(simklTrackerClientProvider);
  return ref
      .read(simklAuthProvider.notifier)
      .runAuthorized(client.fetchCollection);
});

final simklEntryProvider =
    Provider.family<
      AsyncValue<SimklMediaListEntry?>,
      ({int simklId, bool isMovie})
    >((ref, args) {
      final AsyncValue<List<SimklCollectionItem>> collectionAsync = ref.watch(
        simklCollectionProvider,
      );
      return collectionAsync.whenData((List<SimklCollectionItem> items) {
        for (final SimklCollectionItem item in items) {
          if (item.entry.simklId == args.simklId &&
              item.entry.isMovie == args.isMovie) {
            return item.entry;
          }
        }
        return null;
      });
    });
