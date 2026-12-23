import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/catalog_provider.dart';
import '../core/enums.dart';
import '../core/models.dart';
import '../core/network.dart';
import '../tracker/simkl_tracker_providers.dart';
import 'anilist_provider.dart';
import 'simkl_provider.dart';

final dioProvider = Provider<Dio>((ref) {
  return createAppDio();
});

final catalogProviderFor = Provider.family<CatalogProvider, MediaDomain>((
  ref,
  domain,
) {
  final Dio dio = ref.watch(dioProvider);
  return switch (domain) {
    MediaDomain.anime ||
    MediaDomain.manga ||
    MediaDomain.novels => AniListCatalogProvider(dio, domain),
    MediaDomain.tv => SimklCatalogProvider(
      dio,
      isLoggedIn: ref.watch(
        simklAuthProvider.select((async) => async.value?.isLoggedIn ?? false),
      ),
      runAuthorized: ref.read(simklAuthProvider.notifier).runAuthorized,
    ),
  };
});

final browseFeedProvider =
    FutureProvider.family<
      BrowseFeed,
      ({MediaDomain domain, CatalogFilter filter})
    >((ref, args) {
      final CatalogProvider provider = ref.watch(
        catalogProviderFor(args.domain),
      );
      return provider.fetchHomeFeed(filter: args.filter);
    });

final mediaDetailProvider =
    FutureProvider.family<
      MediaDetail,
      ({MediaDomain domain, String id, String? mediaTypeTag})
    >((ref, args) {
      final CatalogProvider provider = ref.watch(
        catalogProviderFor(args.domain),
      );
      return provider.fetchDetail(args.id, mediaTypeTag: args.mediaTypeTag);
    });

final searchResultsProvider =
    FutureProvider.family<
      SearchResponse,
      ({MediaDomain domain, String query, CatalogFilter filter, int page})
    >((ref, args) {
      final CatalogProvider provider = ref.watch(
        catalogProviderFor(args.domain),
      );
      return provider.search(args.query, filter: args.filter, page: args.page);
    });
