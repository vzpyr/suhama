import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'anime4k.dart';
import '../../theme/tsuzuri_tokens.dart';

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
    SubtitleColorPreset.white => TsuzuriPlayerColors.subtitleWhite,
    SubtitleColorPreset.yellow => TsuzuriPlayerColors.subtitleYellow,
    SubtitleColorPreset.cyan => TsuzuriPlayerColors.subtitleCyan,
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
  });

  final PlayerFitMode fitMode;
  final double playbackSpeed;
  final Anime4kPreset anime4k;
  final double subtitleScale;
  final double subtitleBottomOffset;
  final SubtitleColorPreset subtitleColor;
  final int doubleTapSeekSeconds;

  PlayerSettings copyWith({
    PlayerFitMode? fitMode,
    double? playbackSpeed,
    Anime4kPreset? anime4k,
    double? subtitleScale,
    double? subtitleBottomOffset,
    SubtitleColorPreset? subtitleColor,
    int? doubleTapSeekSeconds,
  }) {
    return PlayerSettings(
      fitMode: fitMode ?? this.fitMode,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      anime4k: anime4k ?? this.anime4k,
      subtitleScale: subtitleScale ?? this.subtitleScale,
      subtitleBottomOffset: subtitleBottomOffset ?? this.subtitleBottomOffset,
      subtitleColor: subtitleColor ?? this.subtitleColor,
      doubleTapSeekSeconds: doubleTapSeekSeconds ?? this.doubleTapSeekSeconds,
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

  @override
  PlayerSettings build() {
    Future.microtask(_load);
    return const PlayerSettings();
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    state = PlayerSettings(
      fitMode: PlayerFitMode.fromName(prefs.getString(_keyFitMode)),
      playbackSpeed: prefs.getDouble(_keySpeed) ?? 1.0,
      anime4k: Anime4kPreset.fromName(prefs.getString(_keyAnime4k)),
      subtitleScale: prefs.getDouble(_keySubScale) ?? 1.0,
      subtitleBottomOffset: prefs.getDouble(_keySubOffset) ?? 28.0,
      subtitleColor: SubtitleColorPreset.fromName(
        prefs.getString(_keySubColor),
      ),
      doubleTapSeekSeconds: prefs.getInt(_keySeekSeconds) ?? 10,
    );
  }

  Future<void> setFitMode(PlayerFitMode mode) async {
    state = state.copyWith(fitMode: mode);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyFitMode, mode.name);
  }

  Future<void> setPlaybackSpeed(double speed) async {
    state = state.copyWith(playbackSpeed: speed);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keySpeed, speed);
  }

  Future<void> setAnime4k(Anime4kPreset preset) async {
    state = state.copyWith(anime4k: preset);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAnime4k, preset.name);
  }

  Future<void> setSubtitleScale(double scale) async {
    state = state.copyWith(subtitleScale: scale);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keySubScale, scale);
  }

  Future<void> setSubtitleBottomOffset(double offset) async {
    state = state.copyWith(subtitleBottomOffset: offset);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keySubOffset, offset);
  }

  Future<void> setSubtitleColor(SubtitleColorPreset color) async {
    state = state.copyWith(subtitleColor: color);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySubColor, color.name);
  }

  Future<void> setDoubleTapSeekSeconds(int seconds) async {
    state = state.copyWith(doubleTapSeekSeconds: seconds);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keySeekSeconds, seconds);
  }
}

final playerSettingsProvider =
    NotifierProvider<PlayerSettingsNotifier, PlayerSettings>(
      PlayerSettingsNotifier.new,
    );
