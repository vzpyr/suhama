import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'history_models.dart';
import 'history_storage.dart';

final historyStorageProvider = FutureProvider<HistoryStorage>((ref) async {
  final Directory support = await getApplicationSupportDirectory();
  return HistoryStorage(
    Directory('${support.path}${Platform.pathSeparator}history'),
  );
});

final historyProvider =
    AsyncNotifierProvider<HistoryNotifier, List<HistoryEntry>>(
      HistoryNotifier.new,
    );

class HistoryNotifier extends AsyncNotifier<List<HistoryEntry>> {
  @override
  Future<List<HistoryEntry>> build() async {
    final HistoryStorage storage = await ref.watch(
      historyStorageProvider.future,
    );
    return storage.load();
  }

  Future<void> record(HistoryEntry entry) async {
    final HistoryStorage storage = await ref.read(
      historyStorageProvider.future,
    );
    final List<HistoryEntry> entries = await storage.record(entry);
    state = AsyncData(entries);
  }

  Future<void> clear() async {
    final HistoryStorage storage = await ref.read(
      historyStorageProvider.future,
    );
    await storage.clear();
    state = const AsyncData([]);
  }
}
