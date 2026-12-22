import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'playback_progress_models.dart';
import 'playback_progress_storage.dart';

final playbackProgressStorageProvider = FutureProvider<PlaybackProgressStorage>(
  (ref) async {
    final Directory support = await getApplicationSupportDirectory();
    return PlaybackProgressStorage(
      Directory('${support.path}${Platform.pathSeparator}progress'),
    );
  },
);

final playbackProgressProvider =
    AsyncNotifierProvider<
      PlaybackProgressNotifier,
      Map<String, PlaybackProgress>
    >(PlaybackProgressNotifier.new);

class PlaybackProgressNotifier
    extends AsyncNotifier<Map<String, PlaybackProgress>> {
  Future<void> _pending = Future<void>.value();

  @override
  Future<Map<String, PlaybackProgress>> build() async {
    final PlaybackProgressStorage storage = await ref.watch(
      playbackProgressStorageProvider.future,
    );
    return storage.load();
  }

  Future<void> save(PlaybackProgress entry) {
    final Map<String, PlaybackProgress>? current = state.value;
    if (current != null) {
      final Map<String, PlaybackProgress> optimistic = Map.of(current)
        ..[entry.mediaKey] = entry;
      state = AsyncData(Map.unmodifiable(optimistic));
    }
    return _enqueue(() async {
      final PlaybackProgressStorage storage = await ref.read(
        playbackProgressStorageProvider.future,
      );
      final Map<String, PlaybackProgress> saved = await storage.save(entry);
      if (ref.mounted) {
        state = AsyncData(Map.unmodifiable(saved));
      }
    });
  }

  Future<void> clearForMedia(String mediaKey) {
    final Map<String, PlaybackProgress>? current = state.value;
    if (current != null) {
      if (!current.containsKey(mediaKey)) {
        return Future<void>.value();
      }
      final Map<String, PlaybackProgress> optimistic = Map.of(current)
        ..remove(mediaKey);
      state = AsyncData(Map.unmodifiable(optimistic));
    }
    return _enqueue(() async {
      final PlaybackProgressStorage storage = await ref.read(
        playbackProgressStorageProvider.future,
      );
      final Map<String, PlaybackProgress> saved = await storage.clearForMedia(
        mediaKey,
      );
      if (ref.mounted) {
        state = AsyncData(Map.unmodifiable(saved));
      }
    });
  }

  Future<void> _enqueue(Future<void> Function() task) {
    final Future<void> next = _pending.then(
      (_) => task(),
      onError: (_) => task(),
    );
    _pending = next.catchError((_) {});
    return next;
  }
}
