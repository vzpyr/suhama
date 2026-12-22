import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../catalogs/catalog_registry.dart';
import '../core/network.dart';
import 'anilist_token_storage.dart';
import 'anilist_tracker_client.dart';
import 'anilist_tracker_models.dart';

final anilistTokenStoreProvider = Provider<AniListTokenStore>((ref) {
  return KeystoreAniListTokenStore();
});

final anilistTrackerClientProvider = Provider<AniListTrackerClient>((ref) {
  return AniListTrackerClient(ref.watch(dioProvider));
});

final anilistAuthProvider =
    AsyncNotifierProvider<AniListAuthNotifier, AniListAuthState>(
      AniListAuthNotifier.new,
    );

class AniListAuthNotifier extends AsyncNotifier<AniListAuthState> {
  @override
  Future<AniListAuthState> build() async {
    final AniListTokenStore store = ref.watch(anilistTokenStoreProvider);
    final String? token = await store.readToken();
    if (token == null) {
      return AniListAuthState.loggedOut;
    }
    return _loadViewer(token);
  }

  Future<AniListViewer> loginWithToken(String rawToken) async {
    final String token = rawToken.trim();
    if (token.isEmpty) {
      throw const AppNetworkException('Enter an auth token');
    }
    final AniListTrackerClient client = ref.read(anilistTrackerClientProvider);
    final AniListViewer viewer = await client.fetchViewer(token);
    final AniListTokenStore store = ref.read(anilistTokenStoreProvider);
    await store.writeToken(token);
    state = AsyncData(AniListAuthState(token: token, viewer: viewer));
    ref.invalidate(anilistEntryProvider);
    ref.invalidate(anilistCollectionProvider);
    return viewer;
  }

  Future<void> refreshViewer() async {
    final String? token = state.value?.token;
    if (token == null || token.isEmpty) {
      return;
    }
    final AniListAuthState next = await _loadViewer(token);
    state = AsyncData(next);
  }

  Future<void> handleAuthRevoked() async {
    final AniListTokenStore store = ref.read(anilistTokenStoreProvider);
    await store.deleteToken();
    state = const AsyncData(
      AniListAuthState(errorMessage: 'Session expired or revoked'),
    );
    ref.invalidate(anilistEntryProvider);
    ref.invalidate(anilistCollectionProvider);
  }

  Future<void> logout() async {
    final AniListTokenStore store = ref.read(anilistTokenStoreProvider);
    await store.deleteToken();
    state = const AsyncData(AniListAuthState.loggedOut);
    ref.invalidate(anilistEntryProvider);
    ref.invalidate(anilistCollectionProvider);
  }

  Future<AniListAuthState> _loadViewer(String token) async {
    final AniListTrackerClient client = ref.read(anilistTrackerClientProvider);
    try {
      final AniListViewer viewer = await client.fetchViewer(token);
      return AniListAuthState(token: token, viewer: viewer);
    } on AniListAuthException {
      final AniListTokenStore store = ref.read(anilistTokenStoreProvider);
      await store.deleteToken();
      ref.invalidate(anilistEntryProvider);
      ref.invalidate(anilistCollectionProvider);
      return const AniListAuthState(errorMessage: 'Session expired or revoked');
    } catch (error) {
      return AniListAuthState(
        token: token,
        errorMessage: describeAppError(error),
      );
    }
  }
}

final anilistEntryProvider =
    FutureProvider.family<AniListMediaTrackingInfo?, int>((ref, mediaId) async {
      final String? token = ref.watch(
        anilistAuthProvider.select((async) => async.value?.token),
      );
      if (token == null || token.isEmpty) {
        return null;
      }
      final AniListTrackerClient client = ref.watch(
        anilistTrackerClientProvider,
      );
      try {
        return await client.fetchEntry(token, mediaId);
      } on AniListAuthException {
        await ref.read(anilistAuthProvider.notifier).handleAuthRevoked();
        rethrow;
      }
    });

final anilistCollectionProvider =
    FutureProvider.family<List<AniListCollectionItem>, bool>((
      ref,
      isManga,
    ) async {
      final ({String? token, int? userId}) auth = ref.watch(
        anilistAuthProvider.select(
          (async) =>
              (token: async.value?.token, userId: async.value?.viewer?.id),
        ),
      );
      if (auth.token == null || auth.token!.isEmpty || auth.userId == null) {
        return const [];
      }
      final AniListTrackerClient client = ref.watch(
        anilistTrackerClientProvider,
      );
      try {
        return await client.fetchCollection(
          auth.token!,
          userId: auth.userId!,
          isManga: isManga,
        );
      } on AniListAuthException {
        await ref.read(anilistAuthProvider.notifier).handleAuthRevoked();
        rethrow;
      }
    });
