import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'library_models.dart';
import 'library_storage.dart';

final libraryStorageProvider = FutureProvider<LibraryStorage>((ref) async {
  final Directory support = await getApplicationSupportDirectory();
  return LibraryStorage(
    Directory('${support.path}${Platform.pathSeparator}library'),
  );
});

final libraryProvider =
    AsyncNotifierProvider<LibraryNotifier, List<LibraryEntry>>(
      LibraryNotifier.new,
    );

class LibraryNotifier extends AsyncNotifier<List<LibraryEntry>> {
  @override
  Future<List<LibraryEntry>> build() async {
    final LibraryStorage storage = await ref.watch(
      libraryStorageProvider.future,
    );
    return storage.load();
  }

  Future<bool> saveEntry(LibraryEntry entry) async {
    final LibraryStorage storage = await ref.read(
      libraryStorageProvider.future,
    );
    final List<LibraryEntry> current = state.value ?? await storage.load();
    final bool existed = current.any(
      (LibraryEntry existing) => existing.key == entry.key,
    );
    await storage.upsert(entry);
    state = AsyncData(await storage.load());
    return existed;
  }

  Future<void> removeEntry(LibraryEntry entry) async {
    final LibraryStorage storage = await ref.read(
      libraryStorageProvider.future,
    );
    await storage.delete(entry.key);
    state = AsyncData(await storage.load());
  }
}
