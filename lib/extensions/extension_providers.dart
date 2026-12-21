import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'extension_models.dart';
import 'extension_runtime.dart';
import 'extension_service.dart';
import 'extension_storage.dart';

final extensionStorageProvider = FutureProvider<ExtensionStorage>((ref) async {
  final Directory support = await getApplicationSupportDirectory();
  return ExtensionStorage(
    Directory('${support.path}${Platform.pathSeparator}extensions'),
  );
});

final extensionRuntimeProvider = Provider<ExtensionRuntime>((ref) {
  return const ExtensionRuntime();
});

final extensionServiceProvider = FutureProvider<ExtensionService>((ref) async {
  final ExtensionStorage storage = await ref.watch(
    extensionStorageProvider.future,
  );
  final ExtensionRuntime runtime = ref.watch(extensionRuntimeProvider);
  return ExtensionService(storage: storage, runtime: runtime);
});

final installedExtensionsProvider =
    AsyncNotifierProvider<InstalledExtensionsNotifier, List<ExtensionRecord>>(
      InstalledExtensionsNotifier.new,
    );

class InstalledExtensionsNotifier extends AsyncNotifier<List<ExtensionRecord>> {
  @override
  Future<List<ExtensionRecord>> build() async {
    final ExtensionStorage storage = await ref.watch(
      extensionStorageProvider.future,
    );
    return storage.loadInstalled();
  }

  Future<ExtensionImportResult> importExtension({
    required String fileName,
    required Uint8List bytes,
  }) async {
    try {
      final ExtensionService service = await ref.read(
        extensionServiceProvider.future,
      );
      final ExtensionImportResult result = await service.importExtension(
        fileName: fileName,
        bytes: bytes,
      );
      state = AsyncData(await _loadInstalled());
      return result;
    } catch (error) {
      if (error is ExtensionException) {
        rethrow;
      }
      throw ExtensionException(cleanExtensionError(error));
    }
  }

  Future<void> deleteExtension(ExtensionRecord record) async {
    try {
      final ExtensionService service = await ref.read(
        extensionServiceProvider.future,
      );
      await service.deleteExtension(record);
      state = AsyncData(await _loadInstalled());
    } catch (error) {
      if (error is ExtensionException) {
        rethrow;
      }
      throw ExtensionException(cleanExtensionError(error));
    }
  }

  Future<List<ExtensionRecord>> _loadInstalled() async {
    final ExtensionStorage storage = await ref.read(
      extensionStorageProvider.future,
    );
    return storage.loadInstalled();
  }
}
