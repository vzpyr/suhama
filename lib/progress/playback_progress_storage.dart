import 'dart:convert';
import 'dart:io';

import 'playback_progress_models.dart';

class PlaybackProgressStorage {
  PlaybackProgressStorage(this.directory);

  final Directory directory;

  File get file =>
      File('${directory.path}${Platform.pathSeparator}playback_progress.json');

  Future<Map<String, PlaybackProgress>> load() async {
    try {
      if (!await file.exists()) {
        return const {};
      }
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        return const {};
      }
      final Object? rawEntries = decoded['entries'];
      if (rawEntries is! List) {
        return const {};
      }
      final Map<String, PlaybackProgress> byMediaKey = {};
      for (final Object? item in rawEntries) {
        if (item is! Map) {
          continue;
        }
        try {
          final PlaybackProgress entry = PlaybackProgress.fromJson(
            item.map((Object? key, Object? value) => MapEntry('$key', value)),
          );
          byMediaKey[entry.mediaKey] = entry;
        } catch (_) {}
      }
      return byMediaKey;
    } catch (_) {
      return const {};
    }
  }

  Future<void> write(Map<String, PlaybackProgress> entries) async {
    await directory.create(recursive: true);
    await file.writeAsString(
      jsonEncode({
        'entries': [
          for (final PlaybackProgress entry in entries.values) entry.toJson(),
        ],
      }),
      flush: true,
    );
  }

  Future<Map<String, PlaybackProgress>> save(PlaybackProgress entry) async {
    final Map<String, PlaybackProgress> byMediaKey = Map.of(await load());
    byMediaKey[entry.mediaKey] = entry;
    await write(byMediaKey);
    return byMediaKey;
  }

  Future<Map<String, PlaybackProgress>> clearForMedia(String mediaKey) async {
    final Map<String, PlaybackProgress> byMediaKey = Map.of(await load());
    if (byMediaKey.remove(mediaKey) == null) {
      return byMediaKey;
    }
    await write(byMediaKey);
    return byMediaKey;
  }
}
