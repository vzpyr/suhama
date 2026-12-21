import 'dart:convert';
import 'dart:io';

import 'history_models.dart';

class HistoryStorage {
  HistoryStorage(this.directory);

  final Directory directory;

  File get file =>
      File('${directory.path}${Platform.pathSeparator}history.json');

  Future<List<HistoryEntry>> load() async {
    try {
      if (!await file.exists()) {
        return const [];
      }
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        return const [];
      }
      final Object? rawEntries = decoded['entries'];
      if (rawEntries is! List) {
        return const [];
      }
      final Map<String, HistoryEntry> byKey = {};
      for (final Object? item in rawEntries) {
        if (item is! Map) {
          continue;
        }
        try {
          final HistoryEntry entry = HistoryEntry.fromJson(
            item.map((Object? key, Object? value) => MapEntry('$key', value)),
          );
          byKey[entry.key] = entry;
        } catch (_) {}
      }
      final List<HistoryEntry> entries = byKey.values.toList(growable: false);
      entries.sort(
        (HistoryEntry a, HistoryEntry b) => b.openedAt.compareTo(a.openedAt),
      );
      return entries;
    } catch (_) {
      return const [];
    }
  }

  Future<void> write(List<HistoryEntry> entries) async {
    await directory.create(recursive: true);
    await file.writeAsString(
      jsonEncode({
        'entries': [for (final HistoryEntry entry in entries) entry.toJson()],
      }),
      flush: true,
    );
  }

  Future<List<HistoryEntry>> record(HistoryEntry entry) async {
    final Map<String, HistoryEntry> byKey = {
      for (final HistoryEntry existing in await load()) existing.key: existing,
    };
    byKey[entry.key] = entry;
    final List<HistoryEntry> entries = byKey.values.toList(growable: false);
    entries.sort(
      (HistoryEntry a, HistoryEntry b) => b.openedAt.compareTo(a.openedAt),
    );
    await write(entries);
    return entries;
  }

  Future<void> clear() async {
    await write(const []);
  }
}
