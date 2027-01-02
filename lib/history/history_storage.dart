import 'dart:convert';
import 'dart:io';

import '../storage/data_paths.dart';
import '../storage/tombstone.dart';
import 'history_models.dart';

class HistoryStorage {
  HistoryStorage(this.directory);

  final Directory directory;

  File get file =>
      SuhamaPaths.dataFile(directory, SuhamaPaths.historyRelativePath);

  Future<CollectionDocument<HistoryEntry>> loadDocument() async {
    try {
      if (!await file.exists()) {
        return const CollectionDocument<HistoryEntry>(entries: []);
      }
      final Object? decoded = jsonDecode(await file.readAsString());
      final CollectionDocument<HistoryEntry> doc = CollectionDocument.parse(
        decoded,
        decode: HistoryEntry.fromJson,
        skipInvalid: true,
      );
      final Map<String, HistoryEntry> byKey = {};
      for (final HistoryEntry entry in doc.entries) {
        byKey[entry.key] = entry;
      }
      final List<HistoryEntry> entries = byKey.values.toList(growable: false)
        ..sort(
          (HistoryEntry a, HistoryEntry b) => b.openedAt.compareTo(a.openedAt),
        );
      return CollectionDocument<HistoryEntry>(
        entries: List<HistoryEntry>.unmodifiable(entries),
        tombstones: doc.tombstones,
      );
    } catch (_) {
      return const CollectionDocument<HistoryEntry>(entries: []);
    }
  }

  Future<List<HistoryEntry>> load() async {
    return (await loadDocument()).entries;
  }

  Future<void> writeDocument(
    CollectionDocument<HistoryEntry> document, {
    DateTime? now,
  }) async {
    await file.parent.create(recursive: true);
    final List<HistoryEntry> sorted = List<HistoryEntry>.from(document.entries)
      ..sort(
        (HistoryEntry a, HistoryEntry b) => b.openedAt.compareTo(a.openedAt),
      );
    final CollectionDocument<HistoryEntry> normalized =
        CollectionDocument<HistoryEntry>(
          entries: sorted,
          tombstones: pruneTombstones(document.tombstones, now: now),
        );
    await file.writeAsString(
      jsonEncode(normalized.toJson((HistoryEntry entry) => entry.toJson())),
      flush: true,
    );
  }

  Future<void> write(List<HistoryEntry> entries) async {
    final CollectionDocument<HistoryEntry> existing = await loadDocument();
    await writeDocument(
      CollectionDocument<HistoryEntry>(
        entries: entries,
        tombstones: existing.tombstones,
      ),
    );
  }

  Future<List<HistoryEntry>> record(HistoryEntry entry) async {
    final CollectionDocument<HistoryEntry> doc = await loadDocument();
    final Map<String, HistoryEntry> byKey = {
      for (final HistoryEntry existing in doc.entries) existing.key: existing,
    };
    byKey[entry.key] = entry;
    final List<HistoryEntry> entries = byKey.values.toList(growable: false)
      ..sort(
        (HistoryEntry a, HistoryEntry b) => b.openedAt.compareTo(a.openedAt),
      );
    final List<Tombstone> tombstones = doc.tombstones
        .where((Tombstone t) => t.key != entry.key)
        .toList(growable: false);
    await writeDocument(
      CollectionDocument<HistoryEntry>(
        entries: entries,
        tombstones: tombstones,
      ),
    );
    return entries;
  }

  Future<List<HistoryEntry>> delete(String key, {DateTime? now}) async {
    final CollectionDocument<HistoryEntry> doc = await loadDocument();
    final List<HistoryEntry> entries = doc.entries
        .where((HistoryEntry entry) => entry.key != key)
        .toList(growable: false);
    if (entries.length == doc.entries.length) {
      return doc.entries;
    }
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    final List<Tombstone> tombstones = [
      ...doc.tombstones.where((Tombstone t) => t.key != key),
      Tombstone(key: key, deletedAt: timestamp),
    ];
    await writeDocument(
      CollectionDocument<HistoryEntry>(
        entries: entries,
        tombstones: tombstones,
      ),
      now: timestamp,
    );
    return entries;
  }

  Future<void> clear({DateTime? now}) async {
    final CollectionDocument<HistoryEntry> doc = await loadDocument();
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    final List<Tombstone> tombstones = [
      ...doc.tombstones,
      for (final HistoryEntry entry in doc.entries)
        Tombstone(key: entry.key, deletedAt: timestamp),
    ];
    await writeDocument(
      CollectionDocument<HistoryEntry>(
        entries: const [],
        tombstones: tombstones,
      ),
      now: timestamp,
    );
  }
}
