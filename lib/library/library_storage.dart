import 'dart:convert';
import 'dart:io';

import '../storage/data_paths.dart';
import '../storage/tombstone.dart';
import 'library_models.dart';

class LibraryStorage {
  LibraryStorage(this.directory);

  final Directory directory;

  File get file =>
      SuhamaPaths.dataFile(directory, SuhamaPaths.libraryRelativePath);

  Future<CollectionDocument<LibraryEntry>> loadDocument() async {
    try {
      if (!await file.exists()) {
        return const CollectionDocument<LibraryEntry>(entries: []);
      }
      final Object? decoded = jsonDecode(await file.readAsString());
      final CollectionDocument<LibraryEntry> doc = CollectionDocument.parse(
        decoded,
        decode: LibraryEntry.fromJson,
        skipInvalid: true,
      );
      final Map<String, LibraryEntry> byKey = {};
      for (final LibraryEntry entry in doc.entries) {
        byKey[entry.key] = entry;
      }
      return CollectionDocument<LibraryEntry>(
        entries: List<LibraryEntry>.unmodifiable(byKey.values),
        tombstones: doc.tombstones,
      );
    } catch (_) {
      return const CollectionDocument<LibraryEntry>(entries: []);
    }
  }

  Future<List<LibraryEntry>> load() async {
    return (await loadDocument()).entries;
  }

  Future<void> writeDocument(
    CollectionDocument<LibraryEntry> document, {
    DateTime? now,
  }) async {
    await file.parent.create(recursive: true);
    final CollectionDocument<LibraryEntry> normalized =
        CollectionDocument<LibraryEntry>(
          entries: document.entries,
          tombstones: pruneTombstones(document.tombstones, now: now),
        );
    await file.writeAsString(
      jsonEncode(normalized.toJson((LibraryEntry entry) => entry.toJson())),
      flush: true,
    );
  }

  Future<void> write(List<LibraryEntry> entries) async {
    final CollectionDocument<LibraryEntry> existing = await loadDocument();
    await writeDocument(
      CollectionDocument<LibraryEntry>(
        entries: entries,
        tombstones: existing.tombstones,
      ),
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
    final CollectionDocument<LibraryEntry> doc = await loadDocument();
    final List<LibraryEntry> entries = List<LibraryEntry>.from(doc.entries);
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
    final List<Tombstone> tombstones = doc.tombstones
        .where((Tombstone t) => t.key != entry.key)
        .toList(growable: false);
    await writeDocument(
      CollectionDocument<LibraryEntry>(
        entries: entries,
        tombstones: tombstones,
      ),
      now: timestamp,
    );
    return saved;
  }

  Future<bool> delete(String key, {DateTime? now}) async {
    final CollectionDocument<LibraryEntry> doc = await loadDocument();
    final List<LibraryEntry> entries = List<LibraryEntry>.from(doc.entries);
    final int before = entries.length;
    entries.removeWhere((LibraryEntry entry) => entry.key == key);
    if (entries.length == before) {
      return false;
    }
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    final List<Tombstone> tombstones = [
      ...doc.tombstones.where((Tombstone t) => t.key != key),
      Tombstone(key: key, deletedAt: timestamp),
    ];
    await writeDocument(
      CollectionDocument<LibraryEntry>(
        entries: entries,
        tombstones: tombstones,
      ),
      now: timestamp,
    );
    return true;
  }
}
