import 'data_paths.dart';

enum DataScopeGroup {
  collections,
  settings,
  ui;

  String get title => switch (this) {
    DataScopeGroup.collections => 'Data',
    DataScopeGroup.settings => 'Settings',
    DataScopeGroup.ui => 'View state',
  };
}

enum DataScope {
  library,
  history,
  progress,
  extensionRepos,
  extensions,
  colorAndTheme,
  font,
  trackers,
  discord,
  network,
  player,
  imageReader,
  textReader,
  libraryUi,
  browseUi;

  String get id => switch (this) {
    DataScope.library => 'collections.library',
    DataScope.history => 'collections.history',
    DataScope.progress => 'collections.progress',
    DataScope.extensionRepos => 'collections.extension_repos',
    DataScope.extensions => 'collections.extensions',
    DataScope.colorAndTheme => 'settings.color_and_theme',
    DataScope.font => 'settings.font',
    DataScope.trackers => 'settings.trackers',
    DataScope.discord => 'settings.discord',
    DataScope.network => 'settings.network',
    DataScope.player => 'settings.player',
    DataScope.imageReader => 'settings.image_reader',
    DataScope.textReader => 'settings.text_reader',
    DataScope.libraryUi => 'ui.library',
    DataScope.browseUi => 'ui.browse',
  };

  DataScopeGroup get group => switch (this) {
    DataScope.library ||
    DataScope.history ||
    DataScope.progress ||
    DataScope.extensionRepos ||
    DataScope.extensions => DataScopeGroup.collections,
    DataScope.colorAndTheme ||
    DataScope.font ||
    DataScope.trackers ||
    DataScope.discord ||
    DataScope.network ||
    DataScope.player ||
    DataScope.imageReader ||
    DataScope.textReader => DataScopeGroup.settings,
    DataScope.libraryUi || DataScope.browseUi => DataScopeGroup.ui,
  };

  String get relativePath => switch (this) {
    DataScope.library => SuhamaPaths.libraryRelativePath,
    DataScope.history => SuhamaPaths.historyRelativePath,
    DataScope.progress => SuhamaPaths.progressRelativePath,
    DataScope.extensionRepos => SuhamaPaths.extensionReposRelativePath,
    DataScope.extensions => SuhamaPaths.extensionsRelativePath,
    DataScope.colorAndTheme => 'settings/color_and_theme.json',
    DataScope.font => 'settings/font.json',
    DataScope.trackers => 'settings/trackers.json',
    DataScope.discord => 'settings/discord.json',
    DataScope.network => 'settings/network.json',
    DataScope.player => 'settings/player.json',
    DataScope.imageReader => 'settings/image_reader.json',
    DataScope.textReader => 'settings/text_reader.json',
    DataScope.libraryUi => 'ui/library.json',
    DataScope.browseUi => 'ui/browse.json',
  };

  String get title => switch (this) {
    DataScope.library => 'Library',
    DataScope.history => 'History',
    DataScope.progress => 'Playback progress',
    DataScope.extensionRepos => 'Extension repositories',
    DataScope.extensions => 'Extensions',
    DataScope.colorAndTheme => 'Color and theme',
    DataScope.font => 'Font',
    DataScope.trackers => 'Trackers',
    DataScope.discord => 'Discord',
    DataScope.network => 'DNS and user agent',
    DataScope.player => 'Video player',
    DataScope.imageReader => 'Image reader',
    DataScope.textReader => 'Text reader',
    DataScope.libraryUi => 'Library view state',
    DataScope.browseUi => 'Browse view state',
  };

  String get description => switch (this) {
    DataScope.library => 'Saved titles, ratings, progress, and notes',
    DataScope.history => 'Titles opened in the app',
    DataScope.progress => 'Resume positions and selected sources',
    DataScope.extensionRepos => 'Added extension repository URLs',
    DataScope.extensions => 'Installed extensions and source blobs',
    DataScope.colorAndTheme => 'Theme mode, dynamic color, and palette',
    DataScope.font => 'App font selection',
    DataScope.trackers => 'Primary tracker preference',
    DataScope.discord => 'Rich Presence display preferences',
    DataScope.network => 'DNS over HTTPS and user agent settings',
    DataScope.player => 'Playback, subtitle, shader, and skip settings',
    DataScope.imageReader => 'Layout, fit, upscale, and page settings',
    DataScope.textReader => 'Typography, theme, layout, and font settings',
    DataScope.libraryUi => 'Filters, sort order, and view mode',
    DataScope.browseUi => 'Selected catalog provider',
  };

  bool get isPreferenceScope => group != DataScopeGroup.collections;

  List<String> get preferenceKeys => switch (this) {
    DataScope.colorAndTheme => const [
      'theme_mode',
      'theme_dynamic_color',
      'theme_palette_color',
      'theme_use_custom_color',
      'theme_custom_color',
      'theme_palette_variant',
      'theme_amoled_dark',
    ],
    DataScope.font => const ['theme_font_id', 'theme_font_name'],
    DataScope.trackers => const ['primary_tracker'],
    DataScope.discord => const [
      'discord_enabled',
      'discord_mode',
      'discord_gateway_warning_accepted',
      'discord_show_timestamps',
      'discord_show_cover_art',
      'discord_hide_titles',
    ],
    DataScope.network => const [
      'network_doh_preset',
      'network_custom_doh_url',
      'network_ua_preset',
      'network_custom_ua',
    ],
    DataScope.player => const [
      'player_fit_mode',
      'player_speed',
      'player_anime4k',
      'player_sub_scale',
      'player_sub_offset',
      'player_sub_color',
      'player_seek_seconds',
      'player_volume_brightness_gestures',
      'player_ignore_cursor_movement',
      'player_keep_cursor_visible',
      'player_aniskip_auto_skip',
      'player_aniskip_once_per_session',
    ],
    DataScope.imageReader => const [
      'image_reader_direction',
      'image_reader_layout_mode',
      'image_reader_background',
      'image_reader_fit_mode',
      'image_reader_invert_colors',
      'image_reader_upscale_model',
      'image_reader_double_page',
      'image_reader_preload_count',
      'image_reader_page_gap',
      'image_reader_show_page_counter',
      'image_reader_keep_screen_on',
    ],
    DataScope.textReader => const [
      'text_reader_theme',
      'text_reader_direction',
      'text_reader_layout_mode',
      'text_reader_text_align',
      'text_reader_font_size',
      'text_reader_line_height',
      'text_reader_text_padding',
      'text_reader_two_columns',
      'text_reader_show_page_counter',
      'text_reader_keep_screen_on',
      'text_reader_font_id',
      'text_reader_font_name',
    ],
    DataScope.libraryUi => const [
      'library_source',
      'library_domain',
      'library_status_filter',
      'library_sort',
      'library_view_mode',
    ],
    DataScope.browseUi => const ['books_catalog'],
    _ => const [],
  };

  static DataScope? fromId(String id) {
    for (final DataScope scope in DataScope.values) {
      if (scope.id == id) {
        return scope;
      }
    }
    return null;
  }

  static DataScope? fromRelativePath(String path) {
    for (final DataScope scope in DataScope.values) {
      if (scope.relativePath == path) {
        return scope;
      }
    }
    if (path.startsWith(SuhamaPaths.extensionBlobsPrefix)) {
      return DataScope.extensions;
    }
    return null;
  }
}

const Set<String> deviceOnlyPreferenceKeys = {
  'app_lock_enabled',
  'app_lock_biometrics_enabled',
  'upscaler_cache_chapter',
  'upscaler_cache_model',
  'text_ai_cache',
};

final Map<String, DataScope> _preferenceKeyToScope = {
  for (final DataScope scope in DataScope.values)
    for (final String key in scope.preferenceKeys) key: scope,
};

DataScope? scopeForPreferenceKey(String key) => _preferenceKeyToScope[key];

bool isSyncablePreferenceKey(String key) {
  return !deviceOnlyPreferenceKeys.contains(key) &&
      _preferenceKeyToScope.containsKey(key);
}

List<DataScope> scopesInGroup(DataScopeGroup group) {
  return DataScope.values
      .where((DataScope scope) => scope.group == group)
      .toList(growable: false);
}
