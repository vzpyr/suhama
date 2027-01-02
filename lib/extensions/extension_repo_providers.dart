import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../core/network_settings.dart';
import '../core/enums.dart';
import '../storage/data_paths.dart';
import 'extension_models.dart';
import 'extension_providers.dart';
import 'extension_repo_models.dart';
import 'extension_repo_service.dart';
import 'extension_repo_storage.dart';
import 'extension_service.dart';

final extensionRepoStorageProvider = FutureProvider<ExtensionRepoStorage>((
  ref,
) async {
  final Directory support = await getApplicationSupportDirectory();
  return ExtensionRepoStorage(SuhamaPaths.dataDir(support));
});

final extensionRepoServiceProvider = FutureProvider<ExtensionRepoService>((
  ref,
) async {
  final ExtensionService service = await ref.watch(
    extensionServiceProvider.future,
  );
  final NetworkSettings networkSettings = ref.watch(networkSettingsProvider);
  return ExtensionRepoService(
    extensionService: service,
    networkSettings: networkSettings,
  );
});

final extensionReposProvider =
    AsyncNotifierProvider<ExtensionReposNotifier, List<ExtensionRepoRecord>>(
      ExtensionReposNotifier.new,
    );

class ExtensionReposNotifier extends AsyncNotifier<List<ExtensionRepoRecord>> {
  @override
  Future<List<ExtensionRepoRecord>> build() async {
    final ExtensionRepoStorage storage = await ref.watch(
      extensionRepoStorageProvider.future,
    );
    return storage.load();
  }

  Future<ExtensionRepoRecord> addRepository(String rawUrl) async {
    final String url;
    try {
      url = validateRepoUrl(rawUrl);
    } on FormatException catch (error) {
      throw ExtensionException(error.message);
    }
    final List<ExtensionRepoRecord> current = state.value ?? await future;
    if (current.any((ExtensionRepoRecord repo) => repo.url == url)) {
      throw const ExtensionException('Repository already added');
    }
    final ExtensionRepoService service = await ref.read(
      extensionRepoServiceProvider.future,
    );
    final ExtensionRepoRecord fetched = await service.fetchRepository(url);
    final List<ExtensionRepoRecord> next = [...current, fetched];
    final ExtensionRepoStorage storage = await ref.read(
      extensionRepoStorageProvider.future,
    );
    await storage.save(next);
    if (ref.mounted) {
      state = AsyncData(next);
    }
    return fetched;
  }

  Future<void> removeRepository(String url) async {
    final List<ExtensionRepoRecord> current = state.value ?? await future;
    final List<ExtensionRepoRecord> next = current
        .where((ExtensionRepoRecord repo) => repo.url != url)
        .toList(growable: false);
    final ExtensionRepoStorage storage = await ref.read(
      extensionRepoStorageProvider.future,
    );
    await storage.save(next);
    if (ref.mounted) {
      state = AsyncData(next);
    }
  }

  Future<ExtensionRepoRecord> refreshRepository(String url) async {
    final List<ExtensionRepoRecord> current = state.value ?? await future;
    final ExtensionRepoService service = await ref.read(
      extensionRepoServiceProvider.future,
    );
    ExtensionRepoRecord updated;
    try {
      updated = await service.fetchRepository(url);
    } catch (error) {
      final int index = current.indexWhere(
        (ExtensionRepoRecord repo) => repo.url == url,
      );
      if (index < 0) {
        rethrow;
      }
      final String message = cleanExtensionError(error);
      final List<ExtensionRepoRecord> next = [...current];
      next[index] = next[index].copyWith(lastError: message);
      final ExtensionRepoStorage storage = await ref.read(
        extensionRepoStorageProvider.future,
      );
      await storage.save(next);
      if (ref.mounted) {
        state = AsyncData(next);
      }
      throw ExtensionException(message);
    }
    final ExtensionRepoRecord updatedRecord = updated.copyWith(
      updatedAt: DateTime.now().toUtc(),
    );
    final List<ExtensionRepoRecord> next = [
      for (final ExtensionRepoRecord repo in current)
        if (repo.url == url) updatedRecord else repo,
    ];
    final ExtensionRepoStorage storage = await ref.read(
      extensionRepoStorageProvider.future,
    );
    await storage.save(next);
    if (ref.mounted) {
      state = AsyncData(next);
    }
    return updated;
  }

  Future<int> refreshAll() async {
    final List<ExtensionRepoRecord> current = state.value ?? await future;
    if (current.isEmpty) {
      return 0;
    }
    final ExtensionRepoService service = await ref.read(
      extensionRepoServiceProvider.future,
    );
    int failures = 0;
    final List<ExtensionRepoRecord> results = await Future.wait(
      current.map((ExtensionRepoRecord repo) async {
        try {
          final ExtensionRepoRecord fetched = await service.fetchRepository(
            repo.url,
          );
          return fetched.copyWith(updatedAt: DateTime.now().toUtc());
        } catch (error) {
          failures++;
          return repo.copyWith(lastError: cleanExtensionError(error));
        }
      }),
    );
    final ExtensionRepoStorage storage = await ref.read(
      extensionRepoStorageProvider.future,
    );
    await storage.save(results);
    if (ref.mounted) {
      state = AsyncData(results);
    }
    return failures;
  }

  Future<ExtensionImportResult> installEntry(
    ExtensionRepoEntry entry, {
    MediaDomain? domain,
  }) async {
    final ExtensionRepoService service = await ref.read(
      extensionRepoServiceProvider.future,
    );
    final ExtensionImportResult result = await service.installEntry(
      entry,
      domain: domain,
    );
    await ref.read(installedExtensionsProvider.notifier).reload();
    return result;
  }
}

final downloadableExtensionsProvider = Provider<List<ExtensionRepoEntry>>((
  ref,
) {
  final List<ExtensionRepoRecord> repos =
      ref.watch(extensionReposProvider).value ?? const [];
  return aggregateRepoEntries(repos);
});

final availableExtensionUpdatesProvider =
    Provider<Map<String, ExtensionRepoEntry>>((ref) {
      final List<ExtensionRecord> installed =
          ref.watch(installedExtensionsProvider).value ?? const [];
      final List<ExtensionRepoEntry> downloadable = ref.watch(
        downloadableExtensionsProvider,
      );
      return computeAvailableUpdates(
        installed: installed,
        downloadable: downloadable,
      );
    });
