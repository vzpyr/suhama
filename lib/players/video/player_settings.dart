import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'anime4k.dart';
import '../../theme/suhama_tokens.dart';

enum PlayerFitMode {
  fit,
  fill,
  stretch;

  String get label => switch (this) {
    PlayerFitMode.fit => 'Fit',
    PlayerFitMode.fill => 'Fill',
    PlayerFitMode.stretch => 'Stretch',
  };

  BoxFit get boxFit => switch (this) {
    PlayerFitMode.fit => BoxFit.contain,
    PlayerFitMode.fill => BoxFit.cover,
    PlayerFitMode.stretch => BoxFit.fill,
  };

  IconData get icon => switch (this) {
    PlayerFitMode.fit => Icons.fit_screen_rounded,
    PlayerFitMode.fill => Icons.crop_free_rounded,
    PlayerFitMode.stretch => Icons.open_in_full_rounded,
  };

  PlayerFitMode get next => switch (this) {
    PlayerFitMode.fit => PlayerFitMode.fill,
    PlayerFitMode.fill => PlayerFitMode.stretch,
    PlayerFitMode.stretch => PlayerFitMode.fit,
  };

  static PlayerFitMode fromName(String? value) {
    for (final PlayerFitMode mode in PlayerFitMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }
    return PlayerFitMode.fit;
  }
}

enum SubtitleColorPreset {
  white,
  yellow,
  cyan;

  String get label => switch (this) {
    SubtitleColorPreset.white => 'White',
    SubtitleColorPreset.yellow => 'Yellow',
    SubtitleColorPreset.cyan => 'Cyan',
  };

  Color get color => switch (this) {
    SubtitleColorPreset.white => SuhamaPlayerColors.subtitleWhite,
    SubtitleColorPreset.yellow => SuhamaPlayerColors.subtitleYellow,
    SubtitleColorPreset.cyan => SuhamaPlayerColors.subtitleCyan,
  };

  static SubtitleColorPreset fromName(String? value) {
    for (final SubtitleColorPreset preset in SubtitleColorPreset.values) {
      if (preset.name == value) {
        return preset;
      }
    }
    return SubtitleColorPreset.white;
  }
}

class PlayerSettings {
  const PlayerSettings({
    this.fitMode = PlayerFitMode.fit,
    this.playbackSpeed = 1.0,
    this.anime4k = Anime4kPreset.off,
    this.subtitleScale = 1.0,
    this.subtitleBottomOffset = 28.0,
    this.subtitleColor = SubtitleColorPreset.white,
    this.doubleTapSeekSeconds = 10,
    this.volumeBrightnessGestures = false,
    this.ignoreCursorMovement = false,
    this.keepCursorVisible = false,
    this.aniSkipAutoSkip = false,
    this.aniSkipOncePerSession = true,
  });

  final PlayerFitMode fitMode;
  final double playbackSpeed;
  final Anime4kPreset anime4k;
  final double subtitleScale;
  final double subtitleBottomOffset;
  final SubtitleColorPreset subtitleColor;
  final int doubleTapSeekSeconds;
  final bool volumeBrightnessGestures;
  final bool ignoreCursorMovement;
  final bool keepCursorVisible;
  final bool aniSkipAutoSkip;
  final bool aniSkipOncePerSession;

  PlayerSettings copyWith({
    PlayerFitMode? fitMode,
    double? playbackSpeed,
    Anime4kPreset? anime4k,
    double? subtitleScale,
    double? subtitleBottomOffset,
    SubtitleColorPreset? subtitleColor,
    int? doubleTapSeekSeconds,
    bool? volumeBrightnessGestures,
    bool? ignoreCursorMovement,
    bool? keepCursorVisible,
    bool? aniSkipAutoSkip,
    bool? aniSkipOncePerSession,
  }) {
    return PlayerSettings(
      fitMode: fitMode ?? this.fitMode,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      anime4k: anime4k ?? this.anime4k,
      subtitleScale: subtitleScale ?? this.subtitleScale,
      subtitleBottomOffset: subtitleBottomOffset ?? this.subtitleBottomOffset,
      subtitleColor: subtitleColor ?? this.subtitleColor,
      doubleTapSeekSeconds: doubleTapSeekSeconds ?? this.doubleTapSeekSeconds,
      volumeBrightnessGestures:
          volumeBrightnessGestures ?? this.volumeBrightnessGestures,
      ignoreCursorMovement: ignoreCursorMovement ?? this.ignoreCursorMovement,
      keepCursorVisible: keepCursorVisible ?? this.keepCursorVisible,
      aniSkipAutoSkip: aniSkipAutoSkip ?? this.aniSkipAutoSkip,
      aniSkipOncePerSession:
          aniSkipOncePerSession ?? this.aniSkipOncePerSession,
    );
  }
}

class PlayerSettingsNotifier extends Notifier<PlayerSettings> {
  static const String _keyFitMode = 'player_fit_mode';
  static const String _keySpeed = 'player_speed';
  static const String _keyAnime4k = 'player_anime4k';
  static const String _keySubScale = 'player_sub_scale';
  static const String _keySubOffset = 'player_sub_offset';
  static const String _keySubColor = 'player_sub_color';
  static const String _keySeekSeconds = 'player_seek_seconds';
  static const String _keyVolumeBrightnessGestures =
      'player_volume_brightness_gestures';
  static const String _keyIgnoreCursorMovement =
      'player_ignore_cursor_movement';
  static const String _keyKeepCursorVisible = 'player_keep_cursor_visible';
  static const String _keyAniSkipAutoSkip = 'player_aniskip_auto_skip';
  static const String _keyAniSkipOncePerSession =
      'player_aniskip_once_per_session';

  int _mutationVersion = 0;

  static PlayerSettings readFromPreferences(SharedPreferences prefs) {
    return PlayerSettings(
      fitMode: PlayerFitMode.fromName(prefs.getString(_keyFitMode)),
      playbackSpeed: prefs.getDouble(_keySpeed) ?? 1.0,
      anime4k: Anime4kPreset.fromName(prefs.getString(_keyAnime4k)),
      subtitleScale: prefs.getDouble(_keySubScale) ?? 1.0,
      subtitleBottomOffset: prefs.getDouble(_keySubOffset) ?? 28.0,
      subtitleColor: SubtitleColorPreset.fromName(
        prefs.getString(_keySubColor),
      ),
      doubleTapSeekSeconds: prefs.getInt(_keySeekSeconds) ?? 10,
      volumeBrightnessGestures:
          prefs.getBool(_keyVolumeBrightnessGestures) ?? false,
      ignoreCursorMovement: prefs.getBool(_keyIgnoreCursorMovement) ?? false,
      keepCursorVisible: prefs.getBool(_keyKeepCursorVisible) ?? false,
      aniSkipAutoSkip: prefs.getBool(_keyAniSkipAutoSkip) ?? false,
      aniSkipOncePerSession: prefs.getBool(_keyAniSkipOncePerSession) ?? true,
    );
  }

  @override
  PlayerSettings build() {
    final PlayerSettings? initial = ref.read(initialPlayerSettingsProvider);
    if (initial != null) {
      return initial;
    }
    final int versionAtBuild = _mutationVersion;
    Future.microtask(() => _load(versionAtBuild));
    return const PlayerSettings();
  }

  Future<void> _load(int versionAtBuild) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (_mutationVersion != versionAtBuild || !ref.mounted) {
      return;
    }
    state = readFromPreferences(prefs);
  }

  Future<void> reload() async {
    _mutationVersion += 1;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) {
      return;
    }
    state = readFromPreferences(prefs);
  }

  Future<void> setFitMode(PlayerFitMode mode) async {
    _mutationVersion += 1;
    state = state.copyWith(fitMode: mode);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyFitMode, mode.name);
  }

  Future<void> setPlaybackSpeed(double speed) async {
    _mutationVersion += 1;
    state = state.copyWith(playbackSpeed: speed);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keySpeed, speed);
  }

  Future<void> setAnime4k(Anime4kPreset preset) async {
    _mutationVersion += 1;
    state = state.copyWith(anime4k: preset);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAnime4k, preset.name);
  }

  Future<void> setSubtitleScale(double scale) async {
    _mutationVersion += 1;
    state = state.copyWith(subtitleScale: scale);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keySubScale, scale);
  }

  Future<void> setSubtitleBottomOffset(double offset) async {
    _mutationVersion += 1;
    state = state.copyWith(subtitleBottomOffset: offset);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keySubOffset, offset);
  }

  Future<void> setSubtitleColor(SubtitleColorPreset color) async {
    _mutationVersion += 1;
    state = state.copyWith(subtitleColor: color);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySubColor, color.name);
  }

  Future<void> setDoubleTapSeekSeconds(int seconds) async {
    _mutationVersion += 1;
    state = state.copyWith(doubleTapSeekSeconds: seconds);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keySeekSeconds, seconds);
  }

  Future<void> setVolumeBrightnessGestures(bool enabled) async {
    _mutationVersion += 1;
    state = state.copyWith(volumeBrightnessGestures: enabled);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyVolumeBrightnessGestures, enabled);
  }

  Future<void> setIgnoreCursorMovement(bool enabled) async {
    _mutationVersion += 1;
    state = state.copyWith(ignoreCursorMovement: enabled);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyIgnoreCursorMovement, enabled);
  }

  Future<void> setKeepCursorVisible(bool enabled) async {
    _mutationVersion += 1;
    state = state.copyWith(keepCursorVisible: enabled);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyKeepCursorVisible, enabled);
  }

  Future<void> setAniSkipAutoSkip(bool enabled) async {
    _mutationVersion += 1;
    state = state.copyWith(aniSkipAutoSkip: enabled);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAniSkipAutoSkip, enabled);
  }

  Future<void> setAniSkipOncePerSession(bool enabled) async {
    _mutationVersion += 1;
    state = state.copyWith(aniSkipOncePerSession: enabled);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAniSkipOncePerSession, enabled);
  }
}

final initialPlayerSettingsProvider = Provider<PlayerSettings?>((ref) => null);

final playerSettingsProvider =
    NotifierProvider<PlayerSettingsNotifier, PlayerSettings>(
      PlayerSettingsNotifier.new,
    );
