import 'dart:convert';
import 'dart:io';

import 'library_models.dart';

class LibraryStorage {
  LibraryStorage(this.directory);

  final Directory directory;

  File get file =>
      File('${directory.path}${Platform.pathSeparator}library.json');

  Future<List<LibraryEntry>> load() async {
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
      final Map<String, LibraryEntry> byKey = {};
      for (final Object? item in rawEntries) {
        if (item is! Map) {
          continue;
        }
        try {
          final LibraryEntry entry = LibraryEntry.fromJson(
            item.map((Object? key, Object? value) => MapEntry('$key', value)),
          );
          byKey[entry.key] = entry;
        } catch (_) {}
      }
      return byKey.values.toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> write(List<LibraryEntry> entries) async {
    await directory.create(recursive: true);
    await file.writeAsString(
      jsonEncode({
        'entries': [for (final LibraryEntry entry in entries) entry.toJson()],
      }),
      flush: true,
    );
  }

  Future<LibraryEntry?> findByKey(String key) async {
    final List<LibraryEntry> entries = await load();
    for (final LibraryEntry entry in entries) {
      if (entry.key == key) {
        return entry;
      }
    }
    return null;
  }

  Future<LibraryEntry> upsert(LibraryEntry entry, {DateTime? now}) async {
    final List<LibraryEntry> entries = List<LibraryEntry>.from(await load());
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    final int index = entries.indexWhere(
      (LibraryEntry existing) => existing.key == entry.key,
    );
    late final LibraryEntry saved;
    if (index >= 0) {
      saved = entry.copyWith(
        createdAt: entries[index].createdAt,
        updatedAt: timestamp,
      );
      entries[index] = saved;
    } else {
      saved = entry.copyWith(createdAt: timestamp, updatedAt: timestamp);
      entries.add(saved);
    }
    await write(entries);
    return saved;
  }

  Future<bool> delete(String key) async {
    final List<LibraryEntry> entries = List<LibraryEntry>.from(await load());
    final int before = entries.length;
    entries.removeWhere((LibraryEntry entry) => entry.key == key);
    if (entries.length == before) {
      return false;
    }
    await write(entries);
    return true;
  }
}
