import 'dart:convert';
import 'dart:io';

import '../storage/data_paths.dart';
import '../storage/tombstone.dart';
import 'extension_repo_models.dart';

class ExtensionRepoStorage {
  ExtensionRepoStorage(this.directory);

  final Directory directory;

  File get file =>
      SuhamaPaths.dataFile(directory, SuhamaPaths.extensionReposRelativePath);

  Future<CollectionDocument<ExtensionRepoRecord>> loadDocument() async {
    try {
      if (!await file.exists()) {
        return const CollectionDocument<ExtensionRepoRecord>(entries: []);
      }
      final Object? decoded = jsonDecode(await file.readAsString());
      final CollectionDocument<ExtensionRepoRecord> doc =
          CollectionDocument.parse(
            decoded,
            decode: ExtensionRepoRecord.fromJson,
            skipInvalid: true,
          );
      final Map<String, ExtensionRepoRecord> byUrl = {};
      for (final ExtensionRepoRecord repo in doc.entries) {
        byUrl[repo.url] = repo;
      }
      return CollectionDocument<ExtensionRepoRecord>(
        entries: List<ExtensionRepoRecord>.unmodifiable(byUrl.values),
        tombstones: doc.tombstones,
      );
    } catch (_) {
      return const CollectionDocument<ExtensionRepoRecord>(entries: []);
    }
  }

  Future<List<ExtensionRepoRecord>> load() async {
    return (await loadDocument()).entries;
  }

  Future<void> writeDocument(
    CollectionDocument<ExtensionRepoRecord> document, {
    DateTime? now,
  }) async {
    await file.parent.create(recursive: true);
    final CollectionDocument<ExtensionRepoRecord> normalized =
        CollectionDocument<ExtensionRepoRecord>(
          entries: document.entries,
          tombstones: pruneTombstones(document.tombstones, now: now),
        );
    await file.writeAsString(
      jsonEncode(
        normalized.toJson((ExtensionRepoRecord repo) => repo.toJson()),
      ),
      flush: true,
    );
  }

  Future<void> save(List<ExtensionRepoRecord> repos, {DateTime? now}) async {
    final CollectionDocument<ExtensionRepoRecord> existing =
        await loadDocument();
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    final Set<String> nextUrls = {
      for (final ExtensionRepoRecord repo in repos) repo.url,
    };
    final Map<String, Tombstone> tombstones = {
      for (final Tombstone t in existing.tombstones)
        if (!nextUrls.contains(t.key)) t.key: t,
    };
    for (final ExtensionRepoRecord oldRepo in existing.entries) {
      if (!nextUrls.contains(oldRepo.url)) {
        tombstones[oldRepo.url] = Tombstone(
          key: oldRepo.url,
          deletedAt: timestamp,
        );
      }
    }
    final List<ExtensionRepoRecord> stamped = [
      for (final ExtensionRepoRecord repo in repos)
        repo.updatedAt == null ? repo.copyWith(updatedAt: timestamp) : repo,
    ];
    await writeDocument(
      CollectionDocument<ExtensionRepoRecord>(
        entries: stamped,
        tombstones: tombstones.values.toList(growable: false),
      ),
      now: timestamp,
    );
  }
}
