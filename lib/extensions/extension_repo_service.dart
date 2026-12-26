import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../core/enums.dart';
import '../core/network.dart';
import '../core/network_settings.dart';
import 'extension_models.dart';
import 'extension_repo_models.dart';
import 'extension_service.dart';
import 'extension_validation.dart';
import 'mangayomi_translator.dart';

const int maxRepoManifestBytes = 10 * 1024 * 1024;
const int maxExtensionScriptBytes = 5 * 1024 * 1024;

class ExtensionRepoService {
  const ExtensionRepoService({
    required this.extensionService,
    this.networkSettings = const NetworkSettings(),
    this.dioOverride,
  });

  final ExtensionService extensionService;
  final NetworkSettings networkSettings;
  final Dio? dioOverride;

  Dio _createDio() => dioOverride ?? createAppDio(settings: networkSettings);

  Future<ExtensionRepoRecord> fetchRepository(String rawUrl) async {
    final String url;
    try {
      url = validateRepoUrl(rawUrl);
    } on FormatException catch (error) {
      throw ExtensionException(error.message);
    }
    final Dio dio = _createDio();
    final Response<dynamic> response;
    try {
      response = await dio.get<dynamic>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: true,
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (error) {
      throw ExtensionException(describeDioError(error));
    } catch (error) {
      throw ExtensionException(cleanExtensionError(error));
    }
    final int status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw ExtensionException(
        status > 0 ? 'HTTP $status' : 'Failed to fetch repository',
      );
    }
    final String body = switch (response.data) {
      String() => response.data as String,
      null => '',
      _ => response.data.toString(),
    };
    if (utf8.encode(body).length > maxRepoManifestBytes) {
      throw const ExtensionException('Repository manifest is too large');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw const ExtensionException('Repository is not valid JSON');
    }
    final Uri baseUri = response.realUri.hasScheme
        ? response.realUri
        : Uri.parse(url);
    final ExtensionRepoManifest manifest;
    try {
      manifest = ExtensionRepoManifest.parse(
        decoded,
        repoUrl: url,
        baseUri: baseUri,
      );
    } on FormatException catch (error) {
      throw ExtensionException(error.message);
    }
    return ExtensionRepoRecord(
      url: url,
      kind: manifest.kind,
      name: manifest.name,
      description: manifest.description,
      iconUrl: manifest.iconUrl,
      entries: manifest.entries,
      lastFetchedAt: DateTime.now().toUtc(),
      lastError: null,
    );
  }

  Future<ExtensionImportResult> installEntry(
    ExtensionRepoEntry entry, {
    MediaDomain? domain,
  }) async {
    if (entry.apiVersion != 1) {
      throw ExtensionException('apiVersion ${entry.apiVersion} is unsupported');
    }
    final Uint8List bytes = await _downloadScript(entry.url);
    if (entry.sha256 != null && entry.sha256!.isNotEmpty) {
      final String actualHash = sha256.convert(bytes).toString().toLowerCase();
      if (actualHash != entry.sha256!.toLowerCase()) {
        throw const ExtensionException('SHA-256 verification failed');
      }
    }
    final String fileName = _scriptFileName(entry);
    final String source;
    try {
      source = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      throw const ExtensionException('file is not valid UTF-8');
    }
    if (source.trim().isEmpty) {
      throw const ExtensionException('file is empty');
    }
    if (entry.format == ExtensionFormat.mangayomi) {
      return _installMangayomiEntry(
        entry,
        fileName: fileName,
        bytes: bytes,
        domain: domain,
      );
    }
    final Object? descriptor = await extensionService.runtime.inspectSource(
      source,
    );
    final ExtensionMetadata metadata = validateExtensionInspection(descriptor);
    if (metadata.id != entry.id) {
      throw const ExtensionException(
        'Extension ID does not match repository manifest',
      );
    }
    if (metadata.domain != entry.domain) {
      throw const ExtensionException(
        'Extension domain does not match repository manifest',
      );
    }
    if (metadata.versionCode < entry.versionCode) {
      throw const ExtensionException(
        'Extension version code is older than repository manifest',
      );
    }
    return extensionService.importExtension(fileName: fileName, bytes: bytes);
  }

  Future<ExtensionImportResult> _installMangayomiEntry(
    ExtensionRepoEntry entry, {
    required String fileName,
    required Uint8List bytes,
    MediaDomain? domain,
  }) async {
    final MangayomiInspectionResult inspection = await extensionService
        .inspectMangayomi(fileName: fileName, bytes: bytes);
    if (inspection.unsupportedApis.isNotEmpty) {
      throw ExtensionException(
        'unsupported Mangayomi API: ${inspection.unsupportedApis.join(', ')}',
      );
    }
    int selectedIndex = inspection.sources.indexWhere(
      (MangayomiSourceCandidate candidate) => candidate.id == entry.id,
    );
    if (selectedIndex < 0 && entry.rawId != null && entry.rawId!.isNotEmpty) {
      selectedIndex = inspection.sources.indexWhere(
        (MangayomiSourceCandidate candidate) =>
            candidate.id == 'mangayomi.${entry.rawId}',
      );
    }
    if (selectedIndex < 0) {
      if (inspection.sources.length == 1) {
        selectedIndex = 0;
      } else {
        throw const ExtensionException(
          'Matching source not found in Mangayomi script',
        );
      }
    }
    final MangayomiSourceCandidate selected = inspection.sources[selectedIndex];
    if (selected.domain.medium != entry.domain.medium) {
      throw const ExtensionException(
        'Extension domain does not match repository manifest',
      );
    }
    final MediaDomain effectiveDomain = resolveMangayomiDomain(
      selected,
      domain ??
          (selected.domain.medium == MediaMedium.video
              ? entry.domain
              : selected.domain),
    );
    return extensionService.importMangayomiExtension(
      fileName: fileName,
      bytes: bytes,
      sourceIndex: selectedIndex,
      inspection: inspection,
      domain: effectiveDomain,
    );
  }

  Future<Uint8List> _downloadScript(String url) async {
    final String validated;
    try {
      validated = validateRepoUrl(url);
    } on FormatException catch (error) {
      throw ExtensionException(error.message);
    }
    final Dio dio = _createDio();
    final Response<dynamic> response;
    try {
      response = await dio.get<dynamic>(
        validated,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (error) {
      throw ExtensionException(describeDioError(error));
    } catch (error) {
      throw ExtensionException(cleanExtensionError(error));
    }
    final int status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw ExtensionException(
        status > 0 ? 'HTTP $status' : 'Failed to download extension',
      );
    }
    final Uint8List bytes = switch (response.data) {
      Uint8List() => response.data as Uint8List,
      List<int>() => Uint8List.fromList(response.data as List<int>),
      String() => Uint8List.fromList(utf8.encode(response.data as String)),
      _ => Uint8List(0),
    };
    if (bytes.length > maxExtensionScriptBytes) {
      throw const ExtensionException('Extension file is too large');
    }
    return bytes;
  }

  String _scriptFileName(ExtensionRepoEntry entry) {
    final Uri? uri = Uri.tryParse(entry.url);
    final String lastSegment = uri != null && uri.pathSegments.isNotEmpty
        ? uri.pathSegments.last
        : '';
    if (lastSegment.toLowerCase().endsWith('.js') &&
        lastSegment.trim().length > 3) {
      return lastSegment.trim();
    }
    final String slug = entry.id.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9._-]+'),
      '_',
    );
    return '${slug.isEmpty ? 'extension' : slug}.js';
  }
}
