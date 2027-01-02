import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network_settings.dart';
import '../discord/discord_providers.dart';
import '../extensions/extension_providers.dart';
import '../extensions/extension_repo_providers.dart';
import '../history/history_providers.dart';
import '../library/library_providers.dart';
import '../players/image/image_reader_settings.dart';
import '../players/text/text_reader_settings.dart';
import '../players/video/player_settings.dart';
import '../progress/playback_progress_providers.dart';
import '../theme/app_theme.dart';
import '../tracker/yamtrack_tracker_providers.dart';
import 'data_scopes.dart';

IconData iconForDataScope(DataScope scope) {
  return switch (scope) {
    DataScope.library => Icons.collections_bookmark_outlined,
    DataScope.history => Icons.history_rounded,
    DataScope.progress => Icons.play_circle_outline_rounded,
    DataScope.extensionRepos => Icons.source_outlined,
    DataScope.extensions => Icons.extension_outlined,
    DataScope.colorAndTheme => Icons.palette_outlined,
    DataScope.font => Icons.font_download_outlined,
    DataScope.trackers => Icons.sync_rounded,
    DataScope.discord => Icons.sports_esports_outlined,
    DataScope.network => Icons.dns_outlined,
    DataScope.player => Icons.video_settings_outlined,
    DataScope.imageReader => Icons.menu_book_outlined,
    DataScope.textReader => Icons.article_outlined,
    DataScope.libraryUi => Icons.filter_list_rounded,
    DataScope.browseUi => Icons.explore_outlined,
  };
}

Future<void> reloadForScopesWithRef(Ref ref, Set<DataScope> scopes) async {
  if (scopes.contains(DataScope.library)) {
    ref.invalidate(libraryProvider);
  }
  if (scopes.contains(DataScope.history)) {
    ref.invalidate(historyProvider);
  }
  if (scopes.contains(DataScope.progress)) {
    ref.invalidate(playbackProgressProvider);
  }
  if (scopes.contains(DataScope.extensions)) {
    ref.invalidate(installedExtensionsProvider);
  }
  if (scopes.contains(DataScope.extensionRepos)) {
    ref.invalidate(extensionReposProvider);
  }
  final List<Future<void>> reloads = [];
  if (scopes.contains(DataScope.colorAndTheme) ||
      scopes.contains(DataScope.font)) {
    reloads.add(ref.read(themeSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.network)) {
    reloads.add(ref.read(networkSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.textReader)) {
    reloads.add(ref.read(textReaderSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.player)) {
    reloads.add(ref.read(playerSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.imageReader)) {
    reloads.add(ref.read(imageReaderSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.discord)) {
    reloads.add(ref.read(discordSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.trackers)) {
    reloads.add(ref.read(primaryTrackerProvider.notifier).reload());
  }
  if (reloads.isNotEmpty) {
    await Future.wait<void>(reloads);
  }
}

Future<void> reloadForScopes(WidgetRef ref, Set<DataScope> scopes) async {
  if (scopes.contains(DataScope.library)) {
    ref.invalidate(libraryProvider);
  }
  if (scopes.contains(DataScope.history)) {
    ref.invalidate(historyProvider);
  }
  if (scopes.contains(DataScope.progress)) {
    ref.invalidate(playbackProgressProvider);
  }
  if (scopes.contains(DataScope.extensions)) {
    ref.invalidate(installedExtensionsProvider);
  }
  if (scopes.contains(DataScope.extensionRepos)) {
    ref.invalidate(extensionReposProvider);
  }
  final List<Future<void>> reloads = [];
  if (scopes.contains(DataScope.colorAndTheme) ||
      scopes.contains(DataScope.font)) {
    reloads.add(ref.read(themeSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.network)) {
    reloads.add(ref.read(networkSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.textReader)) {
    reloads.add(ref.read(textReaderSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.player)) {
    reloads.add(ref.read(playerSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.imageReader)) {
    reloads.add(ref.read(imageReaderSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.discord)) {
    reloads.add(ref.read(discordSettingsProvider.notifier).reload());
  }
  if (scopes.contains(DataScope.trackers)) {
    reloads.add(ref.read(primaryTrackerProvider.notifier).reload());
  }
  if (reloads.isNotEmpty) {
    await Future.wait<void>(reloads);
  }
}
