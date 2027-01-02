import 'dart:convert';
import 'dart:io';

import '../storage/data_paths.dart';
import '../storage/tombstone.dart';
import 'extension_models.dart';

class ExtensionStorage {
  ExtensionStorage(this.directory, {Directory? deviceDir})
    : deviceDirectory =
          deviceDir ??
          Directory('${directory.parent.path}${Platform.pathSeparator}device');

  final Directory directory;
  final Directory deviceDirectory;

  File get indexFile =>
      SuhamaPaths.dataFile(directory, SuhamaPaths.extensionsRelativePath);

  File blobFile(String sha256Digest) {
    return SuhamaPaths.dataFile(
      directory,
      SuhamaPaths.extensionBlobRelativePath(sha256Digest),
    );
  }

  File cookiesFile(String id) {
    return SuhamaPaths.extensionCookieFile(deviceDirectory, id);
  }

  String cookiesPath(String id) => cookiesFile(id).path;

  Future<CollectionDocument<ExtensionRecord>> loadDocument() async {
    try {
      if (!await indexFile.exists()) {
        return const CollectionDocument<ExtensionRecord>(entries: []);
      }
      final Object? decoded = jsonDecode(await indexFile.readAsString());
      final CollectionDocument<ExtensionRecord> doc = CollectionDocument.parse(
        decoded,
        decode: ExtensionRecord.fromJson,
        skipInvalid: true,
      );
      final Map<String, ExtensionRecord> byId = {};
      for (final ExtensionRecord record in doc.entries) {
        final String? hash = record.blobSha256;
        if (hash == null || !await blobFile(hash).exists()) {
          continue;
        }
        byId[record.metadata.id] = record;
      }
      final List<ExtensionRecord> records = _sort(byId.values);
      return CollectionDocument<ExtensionRecord>(
        entries: List<ExtensionRecord>.unmodifiable(records),
        tombstones: doc.tombstones,
      );
    } catch (_) {
      return const CollectionDocument<ExtensionRecord>(entries: []);
    }
  }

  Future<List<ExtensionRecord>> loadInstalled() async {
    return (await loadDocument()).entries;
  }

  List<ExtensionRecord> _sort(Iterable<ExtensionRecord> input) {
    final List<ExtensionRecord> records = input.toList(growable: false);
    records.sort((ExtensionRecord a, ExtensionRecord b) {
      final int domainCompare = a.metadata.domain.index.compareTo(
        b.metadata.domain.index,
      );
      if (domainCompare != 0) {
        return domainCompare;
      }
      final int titleCompare = a.metadata.title.toLowerCase().compareTo(
        b.metadata.title.toLowerCase(),
      );
      if (titleCompare != 0) {
        return titleCompare;
      }
      return a.metadata.id.compareTo(b.metadata.id);
    });
    return records;
  }

  Future<void> writeDocument(
    CollectionDocument<ExtensionRecord> document, {
    DateTime? now,
    bool pruneBlobs = true,
  }) async {
    await indexFile.parent.create(recursive: true);
    final CollectionDocument<ExtensionRecord> normalized =
        CollectionDocument<ExtensionRecord>(
          entries: _sort(document.entries),
          tombstones: pruneTombstones(document.tombstones, now: now),
        );
    await indexFile.writeAsString(
      jsonEncode(
        normalized.toJson((ExtensionRecord record) => record.toJson()),
      ),
      flush: true,
    );
    if (pruneBlobs) {
      await pruneUnreferencedBlobs(normalized.entries);
    }
  }

  Future<void> writeBlob(String sha256Digest, List<int> bytes) async {
    final File target = blobFile(sha256Digest);
    await target.parent.create(recursive: true);
    if (await target.exists()) {
      return;
    }
    await target.writeAsBytes(bytes, flush: true);
  }

  Future<List<int>?> readBlobBytes(String sha256Digest) async {
    final File target = blobFile(sha256Digest);
    if (!await target.exists()) {
      return null;
    }
    return target.readAsBytes();
  }

  Future<void> pruneUnreferencedBlobs(Iterable<ExtensionRecord> entries) async {
    final Directory blobsDir = Directory(
      joinRelativePath(directory.path, SuhamaPaths.extensionBlobsPrefix),
    );
    if (!await blobsDir.exists()) {
      return;
    }
    final Set<String> keep = {
      for (final ExtensionRecord record in entries)
        if (record.blobSha256 != null) '${record.blobSha256!.toLowerCase()}.js',
    };
    await for (final FileSystemEntity entity in blobsDir.list(
      followLinks: false,
    )) {
      if (entity is! File) {
        continue;
      }
      final String name = entity.uri.pathSegments.last.toLowerCase();
      if (!keep.contains(name)) {
        await entity.delete();
      }
    }
  }

  Future<ExtensionRecord?> findById(String id) async {
    final List<ExtensionRecord> records = await loadInstalled();
    for (final ExtensionRecord record in records) {
      if (record.metadata.id == id) {
        return record;
      }
    }
    return null;
  }

  Future<String?> readSource(String id) async {
    final ExtensionRecord? record = await findById(id);
    final String? hash = record?.blobSha256;
    if (hash == null) {
      return null;
    }
    final File target = blobFile(hash);
    if (!await target.exists()) {
      return null;
    }
    return target.readAsString();
  }

  Future<void> save(
    ExtensionRecord record,
    String source, {
    DateTime? now,
  }) async {
    final List<int> bytes = utf8.encode(source);
    final String hash = sha256Hex(bytes);
    await writeBlob(hash, bytes);
    final CollectionDocument<ExtensionRecord> doc = await loadDocument();
    final DateTime timestamp = (record.updatedAt ?? now ?? DateTime.now())
        .toUtc();
    final ExtensionRecord saved = record.copyWith(
      blobSha256: hash,
      updatedAt: timestamp,
    );
    final Map<String, ExtensionRecord> byId = {
      for (final ExtensionRecord existing in doc.entries)
        existing.metadata.id: existing,
      saved.metadata.id: saved,
    };
    final List<Tombstone> tombstones = doc.tombstones
        .where((Tombstone t) => t.key != saved.metadata.id)
        .toList(growable: false);
    await writeDocument(
      CollectionDocument<ExtensionRecord>(
        entries: byId.values.toList(growable: false),
        tombstones: tombstones,
      ),
      now: timestamp,
    );
  }

  Future<void> delete(String id, {DateTime? now}) async {
    final CollectionDocument<ExtensionRecord> doc = await loadDocument();
    final List<ExtensionRecord> next = doc.entries
        .where((ExtensionRecord record) => record.metadata.id != id)
        .toList(growable: false);
    final DateTime timestamp = (now ?? DateTime.now()).toUtc();
    if (next.length != doc.entries.length) {
      final List<Tombstone> tombstones = [
        ...doc.tombstones.where((Tombstone t) => t.key != id),
        Tombstone(key: id, deletedAt: timestamp),
      ];
      await writeDocument(
        CollectionDocument<ExtensionRecord>(
          entries: next,
          tombstones: tombstones,
        ),
        now: timestamp,
      );
    }
    final File cookie = cookiesFile(id);
    if (await cookie.exists()) {
      await cookie.delete();
    }
  }
}
