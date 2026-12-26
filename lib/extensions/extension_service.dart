import 'dart:convert';
import 'dart:typed_data';

import '../core/enums.dart';
import 'extension_models.dart';
import 'extension_runtime.dart';
import 'extension_storage.dart';
import 'extension_validation.dart';
import 'mangayomi_translator.dart';

class ExtensionImportResult {
  const ExtensionImportResult({required this.record, required this.updated});

  final ExtensionRecord record;
  final bool updated;
}

class ExtensionService {
  const ExtensionService({
    required this.storage,
    required this.runtime,
    this.translator = const MangayomiTranslator(),
  });

  final ExtensionStorage storage;
  final ExtensionRuntime runtime;
  final MangayomiTranslator translator;

  Future<MangayomiInspectionResult> inspectMangayomi({
    required String fileName,
    required Uint8List bytes,
  }) {
    return _guard(() async {
      final String source = _decodeSourceFile(fileName: fileName, bytes: bytes);
      return translator.inspect(source);
    });
  }

  Future<ExtensionImportResult> importMangayomiExtension({
    required String fileName,
    required Uint8List bytes,
    int sourceIndex = 0,
    MangayomiInspectionResult? inspection,
    MediaDomain? domain,
  }) {
    return _guard(() async {
      final String source = _decodeSourceFile(fileName: fileName, bytes: bytes);
      final MangayomiTranslationResult translated = await translator.translate(
        source,
        sourceIndex: sourceIndex,
        inspection: inspection,
        domain: domain,
      );
      return importExtension(
        fileName: translated.suggestedFileName,
        bytes: Uint8List.fromList(utf8.encode(translated.source)),
      );
    });
  }

  Future<ExtensionImportResult> importExtension({
    required String fileName,
    required Uint8List bytes,
  }) {
    return _guard(() async {
      final String source = _decodeSourceFile(fileName: fileName, bytes: bytes);
      final Object? descriptor = await runtime.inspectSource(source);
      final ExtensionMetadata metadata = validateExtensionInspection(
        descriptor,
      );
      final ExtensionRecord? existing = await storage.findById(metadata.id);
      if (existing != null &&
          metadata.versionCode < existing.metadata.versionCode) {
        throw ExtensionException(
          'installed version code ${existing.metadata.versionCode} is newer',
        );
      }
      final ExtensionRecord record = ExtensionRecord(metadata: metadata);
      await storage.save(record, source);
      return ExtensionImportResult(record: record, updated: existing != null);
    });
  }

  String _decodeSourceFile({
    required String fileName,
    required Uint8List bytes,
  }) {
    if (!fileName.trim().toLowerCase().endsWith('.js')) {
      throw const ExtensionException('file must have a .js extension');
    }
    String source;
    try {
      source = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      throw const ExtensionException('file is not valid UTF-8');
    }
    if (source.trim().isEmpty) {
      throw const ExtensionException('file is empty');
    }
    return source;
  }

  Future<void> deleteExtension(ExtensionRecord record) {
    return _guard(() async {
      await storage.delete(record.metadata.id);
    });
  }

  Future<ExtensionPagedResult> search(
    ExtensionRecord record,
    String query,
    int page,
  ) {
    return _guard(() async {
      final String trimmed = query.trim();
      if (trimmed.isEmpty) {
        throw const ExtensionException('search query is empty');
      }
      final Object? raw = await _invoke(record, 'search', [
        trimmed,
        page < 1 ? 1 : page,
      ]);
      return parsePagedResult(raw, context: 'search');
    });
  }

  Future<ExtensionDetail> details(ExtensionRecord record, String itemId) {
    return _guard(() async {
      final Object? raw = await _invoke(record, 'details', [itemId]);
      return parseDetailResult(raw);
    });
  }

  Future<ExtensionVideoContent> streams(
    ExtensionRecord record,
    String entryId,
  ) {
    return _guard(() async {
      final Object? raw = await _invoke(record, 'streams', [entryId]);
      return parseVideoContent(raw);
    });
  }

  Future<ExtensionMangaContent> pages(ExtensionRecord record, String entryId) {
    return _guard(() async {
      final Object? raw = await _invoke(record, 'pages', [entryId]);
      return parseMangaContent(raw);
    });
  }

  Future<ExtensionChapterContent> chapter(
    ExtensionRecord record,
    String entryId,
  ) {
    return _guard(() async {
      final Object? raw = await _invoke(record, 'chapter', [entryId]);
      return parseChapterContent(raw);
    });
  }

  Future<Object?> _invoke(
    ExtensionRecord record,
    String operation,
    List<Object?> args,
  ) async {
    final String id = record.metadata.id;
    final String? source = await storage.readSource(id);
    if (source == null) {
      throw const ExtensionException('extension file is missing');
    }
    return runtime.invoke(
      source: source,
      operation: operation,
      args: args,
      cookiePath: storage.cookiesPath(id),
    );
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ExtensionException {
      rethrow;
    } catch (error) {
      throw ExtensionException(cleanExtensionError(error));
    }
  }
}
