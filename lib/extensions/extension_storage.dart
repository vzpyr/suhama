import 'dart:convert';
import 'dart:io';

import 'extension_models.dart';

class ExtensionStorage {
  ExtensionStorage(this.directory);

  final Directory directory;

  String encodeId(String id) {
    return base64Url.encode(utf8.encode(id)).replaceAll('=', '');
  }

  File sourceFile(String id) {
    return File('${directory.path}${Platform.pathSeparator}${encodeId(id)}.js');
  }

  File metadataFile(String id) {
    return File(
      '${directory.path}${Platform.pathSeparator}${encodeId(id)}.json',
    );
  }

  File cookiesFile(String id) {
    return File(
      '${directory.path}${Platform.pathSeparator}${encodeId(id)}.cookies.json',
    );
  }

  String cookiesPath(String id) => cookiesFile(id).path;

  Future<List<ExtensionRecord>> loadInstalled() async {
    if (!await directory.exists()) {
      return const [];
    }
    final List<ExtensionRecord> records = [];
    await for (final FileSystemEntity entity in directory.list(
      followLinks: false,
    )) {
      if (entity is! File) {
        continue;
      }
      final String path = entity.path;
      if (!path.endsWith('.json') || path.endsWith('.cookies.json')) {
        continue;
      }
      try {
        final Object? decoded = jsonDecode(await entity.readAsString());
        if (decoded is! Map) {
          continue;
        }
        final ExtensionMetadata metadata = ExtensionMetadata.fromJson(
          decoded.map((Object? k, Object? v) => MapEntry('$k', v)),
        );
        if (!await sourceFile(metadata.id).exists()) {
          continue;
        }
        records.add(ExtensionRecord(metadata: metadata));
      } catch (_) {}
    }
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

  Future<ExtensionRecord?> findById(String id) async {
    final File file = metadataFile(id);
    if (!await file.exists()) {
      return null;
    }
    try {
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        return null;
      }
      final ExtensionMetadata metadata = ExtensionMetadata.fromJson(
        decoded.map((Object? k, Object? v) => MapEntry('$k', v)),
      );
      return ExtensionRecord(metadata: metadata);
    } catch (_) {
      return null;
    }
  }

  Future<String?> readSource(String id) async {
    final File file = sourceFile(id);
    if (!await file.exists()) {
      return null;
    }
    return file.readAsString();
  }

  Future<void> save(ExtensionRecord record, String source) async {
    await directory.create(recursive: true);
    final String id = record.metadata.id;
    await sourceFile(id).writeAsString(source, flush: true);
    await metadataFile(id)
        .writeAsString(jsonEncode(record.metadata.toJson()), flush: true);
  }

  Future<void> delete(String id) async {
    final List<File> files = [
      sourceFile(id),
      metadataFile(id),
      cookiesFile(id),
    ];
    for (final File file in files) {
      if (await file.exists()) {
        await file.delete();
      }
    }
  }
}
