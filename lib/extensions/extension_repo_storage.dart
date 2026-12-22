import 'dart:convert';
import 'dart:io';

import 'extension_repo_models.dart';

class ExtensionRepoStorage {
  ExtensionRepoStorage(this.directory);

  final Directory directory;

  File get _file =>
      File('${directory.path}${Platform.pathSeparator}repositories.json');

  Future<List<ExtensionRepoRecord>> load() async {
    final File file = _file;
    if (!await file.exists()) {
      return const [];
    }
    try {
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) {
        return const [];
      }
      final List<ExtensionRepoRecord> repos = [];
      for (final Object? item in decoded) {
        if (item is! Map) {
          continue;
        }
        try {
          repos.add(
            ExtensionRepoRecord.fromJson(
              item.map((Object? k, Object? v) => MapEntry('$k', v)),
            ),
          );
        } catch (_) {}
      }
      return repos;
    } catch (_) {
      return const [];
    }
  }

  Future<void> save(List<ExtensionRepoRecord> repos) async {
    await directory.create(recursive: true);
    await _file.writeAsString(
      jsonEncode([for (final ExtensionRepoRecord repo in repos) repo.toJson()]),
      flush: true,
    );
  }
}
