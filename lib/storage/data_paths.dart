import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

String sha256Hex(List<int> bytes) {
  return sha256.convert(bytes).toString().toLowerCase();
}

String sha256StringHex(String value) {
  return sha256Hex(utf8.encode(value));
}

String joinRelativePath(String root, String relativePath) {
  final List<String> segments = relativePath
      .split('/')
      .where((String segment) => segment.isNotEmpty)
      .toList(growable: false);
  return <String>[root, ...segments].join(Platform.pathSeparator);
}

abstract final class SuhamaPaths {
  static const String manifestRelativePath = 'manifest.json';
  static const String libraryRelativePath = 'collections/library.json';
  static const String historyRelativePath = 'collections/history.json';
  static const String progressRelativePath = 'collections/progress.json';
  static const String extensionReposRelativePath =
      'collections/extension_repos.json';
  static const String extensionsRelativePath = 'collections/extensions.json';
  static const String extensionBlobsPrefix = 'blobs/extensions/';

  static String extensionBlobRelativePath(String sha256Digest) {
    return '$extensionBlobsPrefix${sha256Digest.toLowerCase()}.js';
  }

  static Directory dataDir(Directory supportDir) {
    return Directory(joinRelativePath(supportDir.path, 'data'));
  }

  static Directory deviceDir(Directory supportDir) {
    return Directory(joinRelativePath(supportDir.path, 'device'));
  }

  static Directory cacheDir(Directory supportDir) {
    return Directory(joinRelativePath(supportDir.path, 'cache'));
  }

  static Directory cookiesDir(Directory deviceDir) {
    return Directory(joinRelativePath(deviceDir.path, 'cookies'));
  }

  static Directory fontsCacheDir(Directory supportDir) {
    return Directory(joinRelativePath(supportDir.path, 'cache/fonts'));
  }

  static Directory modelsCacheDir(Directory supportDir) {
    return Directory(joinRelativePath(supportDir.path, 'cache/models'));
  }

  static File syncStateFile(Directory deviceDir) {
    return File(joinRelativePath(deviceDir.path, 'sync_state.json'));
  }

  static File dataFile(Directory dataDir, String relativePath) {
    return File(joinRelativePath(dataDir.path, relativePath));
  }

  static File manifestFile(Directory dataDir) {
    return dataFile(dataDir, manifestRelativePath);
  }

  static File extensionCookieFile(Directory deviceDir, String extensionId) {
    return File(
      joinRelativePath(
        cookiesDir(deviceDir).path,
        '${sha256StringHex(extensionId)}.json',
      ),
    );
  }
}
