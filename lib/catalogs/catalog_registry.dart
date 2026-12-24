import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/catalog_provider.dart';
import '../core/dio_provider.dart';
import '../core/enums.dart';
import '../core/models.dart';
import '../tracker/hardcover_tracker_providers.dart';
import '../tracker/simkl_tracker_providers.dart';
import 'anilist_provider.dart';
import 'hardcover_provider.dart';
import 'simkl_provider.dart';

export '../core/dio_provider.dart';

typedef CatalogProviderArgs = ({MediaDomain domain, String provider});

List<String> catalogProvidersFor(MediaDomain domain) {
  return switch (domain) {
    MediaDomain.books => const ['AniList', 'Hardcover'],
    _ => [defaultCatalogProviderFor(domain)],
  };
}

String defaultCatalogProviderFor(MediaDomain domain) {
  return switch (domain) {
    MediaDomain.tv => 'Simkl',
    _ => 'AniList',
  };
}

final catalogProviderFor =
    Provider.family<CatalogProvider, CatalogProviderArgs>((ref, args) {
      final Dio dio = ref.watch(dioProvider);
      if (args.domain == MediaDomain.books &&
          args.provider.trim().toLowerCase() == 'hardcover') {
        final String token = ref.watch(
          hardcoverAuthProvider.select((async) => async.value?.token ?? ''),
        );
        return HardcoverCatalogProvider(dio, token);
      }
      return switch (args.domain) {
        MediaDomain.anime ||
        MediaDomain.manga ||
        MediaDomain.books => AniListCatalogProvider(dio, args.domain),
        MediaDomain.tv => SimklCatalogProvider(
          dio,
          isLoggedIn: ref.watch(
            simklAuthProvider.select(
              (async) => async.value?.isLoggedIn ?? false,
            ),
          ),
          runAuthorized: ref.read(simklAuthProvider.notifier).runAuthorized,
        ),
      };
    });

final browseFeedProvider =
    FutureProvider.family<
      BrowseFeed,
      ({MediaDomain domain, String provider, CatalogFilter filter})
    >((ref, args) {
      final CatalogProvider provider = ref.watch(
        catalogProviderFor((domain: args.domain, provider: args.provider)),
      );
      return provider.fetchHomeFeed(filter: args.filter);
    });

final mediaDetailProvider =
    FutureProvider.family<
      MediaDetail,
      ({MediaDomain domain, String provider, String id, String? mediaTypeTag})
    >((ref, args) {
      final CatalogProvider provider = ref.watch(
        catalogProviderFor((domain: args.domain, provider: args.provider)),
      );
      return provider.fetchDetail(args.id, mediaTypeTag: args.mediaTypeTag);
    });

final searchResultsProvider =
    FutureProvider.family<
      SearchResponse,
      ({
        MediaDomain domain,
        String provider,
        String query,
        CatalogFilter filter,
        int page,
      })
    >((ref, args) {
      final CatalogProvider provider = ref.watch(
        catalogProviderFor((domain: args.domain, provider: args.provider)),
      );
      return provider.search(args.query, filter: args.filter, page: args.page);
    });
