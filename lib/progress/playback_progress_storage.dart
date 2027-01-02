import 'dart:convert';
import 'dart:io';

import '../storage/data_paths.dart';
import '../storage/tombstone.dart';
import 'playback_progress_models.dart';

class PlaybackProgressStorage {
  PlaybackProgressStorage(this.directory);

  final Directory directory;

  File get file =>
      SuhamaPaths.dataFile(directory, SuhamaPaths.progressRelativePath);

  Future<CollectionDocument<PlaybackProgress>> loadDocument() async {
    try {
      if (!await file.exists()) {
        return const CollectionDocument<PlaybackProgress>(entries: []);
      }
      final Object? decoded = jsonDecode(await file.readAsString());
      final CollectionDocument<PlaybackProgress> doc = CollectionDocument.parse(
        decoded,
        decode: PlaybackProgress.fromJson,
        skipInvalid: true,
      );
      final Map<String, PlaybackProgress> byMediaKey = {};
      for (final PlaybackProgress entry in doc.entries) {
        byMediaKey[entry.mediaKey] = entry;
      }
      return CollectionDocument<PlaybackProgress>(
        entries: List<PlaybackProgress>.unmodifiable(byMediaKey.values),
        tombstones: doc.tombstones,
      );
    } catch (_) {
      return const CollectionDocument<PlaybackProgress>(entries: []);
    }
  }

  Future<Map<String, PlaybackProgress>> load() async {
    final CollectionDocument<PlaybackProgress> doc = await loadDocument();
    return {
      for (final PlaybackProgress entry in doc.entries) entry.mediaKey: entry,
    };
  }

  Future<void> writeDocument(
    CollectionDocument<PlaybackProgress> document, {
    DateTime? now,
  }) async {
    await file.parent.create(recursive: true);
    final CollectionDocument<PlaybackProgress> normalized =
        CollectionDocument<PlaybackProgress>(
          entries: document.entries,
          tombstones: pruneTombstones(document.tombstones, now: now),
        );
    await file.writeAsString(
      jsonEncode(normalized.toJson((PlaybackProgress entry) => entry.toJson())),
      flush: true,
    );
  }

  Future<void> write(Map<String, PlaybackProgress> entries) async {
    final CollectionDocument<PlaybackProgress> existing = await loadDocument();
    await writeDocument(
      CollectionDocument<PlaybackProgress>(
        entries: entries.values.toList(growable: false),
        tombstones: existing.tombstones,
      ),
    );
  }

  Future<Map<String, PlaybackProgress>> save(PlaybackProgress entry) async {
    final CollectionDocument<PlaybackProgress> doc = await loadDocument();
    final Map<String, PlaybackProgress> byMediaKey = {
      for (final PlaybackProgress existing in doc.entries)
        existing.mediaKey: existing,
      entry.mediaKey: entry,
    };
    final List<Tombstone> tombstones = doc.tombstones
        .where((Tombstone t) => t.key != entry.mediaKey)
        .toList(growable: false);
    await writeDocument(
      CollectionDocument<PlaybackProgress>(
        entries: byMediaKey.values.toList(growable: false),
        tombstones: tombstones,
      ),
    );
    return byMediaKey;
  }

  Future<Map<String, PlaybackProgress>> clearForMedia(
    String mediaKey, {
    DateTime? now,
  }) async {
    final CollectionDocument<PlaybackProgress> doc = await loadDocument();
    final Map<String, PlaybackProgress> byMediaKey = {
      for (final PlaybackProgress existing in doc.entries)
        existing.mediaKey: existing,
    };
    if (byMediaKey.remove(mediaKey) == null) {
      return byMediaKey;
    }
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    final List<Tombstone> tombstones = [
      ...doc.tombstones.where((Tombstone t) => t.key != mediaKey),
      Tombstone(key: mediaKey, deletedAt: timestamp),
    ];
    await writeDocument(
      CollectionDocument<PlaybackProgress>(
        entries: byMediaKey.values.toList(growable: false),
        tombstones: tombstones,
      ),
      now: timestamp,
    );
    return byMediaKey;
  }
}
