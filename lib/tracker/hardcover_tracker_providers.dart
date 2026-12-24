import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/dio_provider.dart';
import '../core/network.dart';
import 'hardcover_token_storage.dart';
import 'hardcover_tracker_client.dart';
import 'hardcover_tracker_models.dart';

final hardcoverTokenStoreProvider = Provider<HardcoverTokenStore>((ref) {
  return KeystoreHardcoverTokenStore();
});

final hardcoverTrackerClientProvider = Provider<HardcoverTrackerClient>((ref) {
  return HardcoverTrackerClient(ref.watch(dioProvider));
});

final hardcoverAuthProvider =
    AsyncNotifierProvider<HardcoverAuthNotifier, HardcoverAuthState>(
      HardcoverAuthNotifier.new,
    );

class HardcoverAuthNotifier extends AsyncNotifier<HardcoverAuthState> {
  @override
  Future<HardcoverAuthState> build() async {
    final HardcoverTokenStore store = ref.watch(hardcoverTokenStoreProvider);
    final String? token = await store.readToken();
    if (token == null) {
      return HardcoverAuthState.loggedOut;
    }
    return _loadViewer(token);
  }

  Future<HardcoverViewer> loginWithToken(String rawToken) async {
    final String token = rawToken.trim();
    if (token.isEmpty) {
      throw const AppNetworkException('Enter an API key');
    }
    final HardcoverTrackerClient client = ref.read(
      hardcoverTrackerClientProvider,
    );
    final HardcoverViewer viewer = await client.fetchViewer(token);
    final HardcoverTokenStore store = ref.read(hardcoverTokenStoreProvider);
    await store.writeToken(token);
    state = AsyncData(HardcoverAuthState(token: token, viewer: viewer));
    ref.invalidate(hardcoverEntryProvider);
    ref.invalidate(hardcoverCollectionProvider);
    return viewer;
  }

  Future<void> refreshViewer() async {
    final String? token = state.value?.token;
    if (token == null || token.isEmpty) {
      return;
    }
    final HardcoverAuthState next = await _loadViewer(token);
    state = AsyncData(next);
  }

  Future<void> handleAuthRevoked() async {
    final HardcoverTokenStore store = ref.read(hardcoverTokenStoreProvider);
    await store.deleteToken();
    state = const AsyncData(
      HardcoverAuthState(errorMessage: 'Session expired or revoked'),
    );
    ref.invalidate(hardcoverEntryProvider);
    ref.invalidate(hardcoverCollectionProvider);
  }

  Future<void> logout() async {
    final HardcoverTokenStore store = ref.read(hardcoverTokenStoreProvider);
    await store.deleteToken();
    state = const AsyncData(HardcoverAuthState.loggedOut);
    ref.invalidate(hardcoverEntryProvider);
    ref.invalidate(hardcoverCollectionProvider);
  }

  Future<HardcoverAuthState> _loadViewer(String token) async {
    final HardcoverTrackerClient client = ref.read(
      hardcoverTrackerClientProvider,
    );
    try {
      final HardcoverViewer viewer = await client.fetchViewer(token);
      return HardcoverAuthState(token: token, viewer: viewer);
    } on HardcoverAuthException {
      final HardcoverTokenStore store = ref.read(hardcoverTokenStoreProvider);
      await store.deleteToken();
      ref.invalidate(hardcoverEntryProvider);
      ref.invalidate(hardcoverCollectionProvider);
      return const HardcoverAuthState(
        errorMessage: 'Session expired or revoked',
      );
    } catch (error) {
      return HardcoverAuthState(
        token: token,
        errorMessage: describeAppError(error),
      );
    }
  }
}

final hardcoverEntryProvider =
    FutureProvider.family<HardcoverMediaTrackingInfo?, int>((
      ref,
      bookId,
    ) async {
      final ({String? token, int? userId}) auth = ref.watch(
        hardcoverAuthProvider.select(
          (async) =>
              (token: async.value?.token, userId: async.value?.viewer?.id),
        ),
      );
      if (auth.token == null || auth.token!.isEmpty || auth.userId == null) {
        return null;
      }
      final HardcoverTrackerClient client = ref.watch(
        hardcoverTrackerClientProvider,
      );
      try {
        return await client.fetchEntry(
          auth.token!,
          userId: auth.userId!,
          bookId: bookId,
        );
      } on HardcoverAuthException {
        await ref.read(hardcoverAuthProvider.notifier).handleAuthRevoked();
        rethrow;
      }
    });

final hardcoverCollectionProvider =
    FutureProvider<List<HardcoverCollectionItem>>((ref) async {
      final ({String? token, int? userId}) auth = ref.watch(
        hardcoverAuthProvider.select(
          (async) =>
              (token: async.value?.token, userId: async.value?.viewer?.id),
        ),
      );
      if (auth.token == null || auth.token!.isEmpty || auth.userId == null) {
        return const [];
      }
      final HardcoverTrackerClient client = ref.watch(
        hardcoverTrackerClientProvider,
      );
      try {
        return await client.fetchCollection(auth.token!, userId: auth.userId!);
      } on HardcoverAuthException {
        await ref.read(hardcoverAuthProvider.notifier).handleAuthRevoked();
        rethrow;
      }
    });
