import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import '../../core/models.dart';
import '../../core/platform.dart';
import '../../theme/app_theme.dart';
import 'anime4k.dart';
import 'player_settings.dart';
import '../../theme/suhama_tokens.dart';

ThemeData playerPanelTheme(ColorScheme base) {
  return AppTheme.build(SuhamaPlayerColors.panelScheme(base))
      .copyWith(sliderTheme: SuhamaPlayerColors.sliderTheme);
}

Widget _panelFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class FloatingPlayerPanel extends StatelessWidget {
  const FloatingPlayerPanel({
    super.key,
    required this.title,
    required this.onClose,
    required this.child,
    this.width = 336,
  });

  final String title;
  final VoidCallback onClose;
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;

    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Material(
          color: SuhamaPlayerColors.panelScrim,
          elevation: 8,
          borderRadius: SuhamaRadii.xxl,
          clipBehavior: Clip.antiAlias,
          child: Container(
            width: width,
            constraints: const BoxConstraints(maxHeight: double.infinity),
            decoration: BoxDecoration(
              borderRadius: SuhamaRadii.xxl,
              border: Border.all(
                color: SuhamaColors.onMedia.withValues(alpha: 0.1),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 10, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: text.titleLarge?.copyWith(
                            color: SuhamaColors.onMedia,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: onClose,
                        color: SuhamaColors.onMedia.withValues(alpha: 0.70),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Divider(
                  color: SuhamaColors.onMedia.withValues(alpha: 0.1),
                  height: 1,
                ),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PlayerSettingsPanel extends StatelessWidget {
  const PlayerSettingsPanel({
    super.key,
    required this.settings,
    required this.onFitModeChanged,
    required this.onSpeedChanged,
    required this.onAnime4kChanged,
    required this.onDoubleTapSeekChanged,
    required this.onVolumeBrightnessGesturesChanged,
    required this.onIgnoreCursorMovementChanged,
    required this.onKeepCursorVisibleChanged,
    required this.onAniSkipAutoSkipChanged,
    required this.onAniSkipOncePerSessionChanged,
    required this.onClose,
  });

  final PlayerSettings settings;
  final ValueChanged<PlayerFitMode> onFitModeChanged;
  final ValueChanged<double> onSpeedChanged;
  final ValueChanged<Anime4kPreset> onAnime4kChanged;
  final ValueChanged<int> onDoubleTapSeekChanged;
  final ValueChanged<bool> onVolumeBrightnessGesturesChanged;
  final ValueChanged<bool> onIgnoreCursorMovementChanged;
  final ValueChanged<bool> onKeepCursorVisibleChanged;
  final ValueChanged<bool> onAniSkipAutoSkipChanged;
  final ValueChanged<bool> onAniSkipOncePerSessionChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return FloatingPlayerPanel(
      title: 'Player settings',
      onClose: onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        children: [
          Text(
            'Fit mode',
            style: text.labelLarge?.copyWith(color: scheme.primary),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<PlayerFitMode>(
              showSelectedIcon: false,
              segments: [
                for (final PlayerFitMode mode in PlayerFitMode.values)
                  ButtonSegment<PlayerFitMode>(
                    value: mode,
                    label: Text(mode.label),
                  ),
              ],
              selected: {settings.fitMode},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  onFitModeChanged(selection.first);
                }
              },
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Playback speed',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
              ),
              AnimatedSwitcher(
                duration: SuhamaMotion.fast,
                switchInCurve: SuhamaMotion.enter,
                switchOutCurve: SuhamaMotion.exit,
                transitionBuilder: _panelFadeScaleTransition,
                child: (settings.playbackSpeed - 1.0).abs() >= 0.01
                    ? TextButton(
                        key: const ValueKey<String>('speed-reset'),
                        onPressed: () => onSpeedChanged(1.0),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: const Text('Reset'),
                      )
                    : const SizedBox.shrink(
                        key: ValueKey<String>('speed-reset-hidden'),
                      ),
              ),
              Text(
                _formatSpeed(settings.playbackSpeed),
                style: text.labelLarge?.copyWith(color: SuhamaColors.onMedia),
              ),
            ],
          ),
          Slider(
            value: settings.playbackSpeed.clamp(0.25, 3.0),
            min: 0.25,
            max: 3.0,
            divisions: 11,
            label: _formatSpeed(settings.playbackSpeed),
            onChanged: (value) {
              final double snapped = (value * 4).round() / 4;
              onSpeedChanged(snapped);
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Double-tap seek',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
              ),
              Text(
                '${settings.doubleTapSeekSeconds} s',
                style: text.labelLarge?.copyWith(color: SuhamaColors.onMedia),
              ),
            ],
          ),
          Slider(
            value: settings.doubleTapSeekSeconds.toDouble().clamp(5.0, 60.0),
            min: 5,
            max: 60,
            divisions: 11,
            label: '${settings.doubleTapSeekSeconds} s',
            onChanged: (value) {
              final int snapped = ((value / 5).round() * 5).clamp(5, 60);
              onDoubleTapSeekChanged(snapped);
            },
          ),
          const SizedBox(height: 8),
          if (suhamaIsMobile(context))
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Volume and brightness gestures'),
              subtitle: const Text(
                'Swipe vertically on the left or right side to adjust',
              ),
              value: settings.volumeBrightnessGestures,
              onChanged: onVolumeBrightnessGesturesChanged,
            ),
          if (suhamaIsDesktop(context)) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ignore cursor movement'),
              subtitle: const Text('Only show or hide controls when clicked'),
              value: settings.ignoreCursorMovement,
              onChanged: onIgnoreCursorMovementChanged,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Keep cursor visible'),
              subtitle: const Text('Do not hide the cursor during playback'),
              value: settings.keepCursorVisible,
              onChanged: onKeepCursorVisibleChanged,
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('AniSkip auto-skip'),
            subtitle: const Text(
              'Automatically skip anime intros using AniSkip',
            ),
            value: settings.aniSkipAutoSkip,
            onChanged: onAniSkipAutoSkipChanged,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Skip once per session'),
            subtitle: const Text('Do not auto-skip again if you seek back'),
            value: settings.aniSkipOncePerSession,
            onChanged: settings.aniSkipAutoSkip
                ? onAniSkipOncePerSessionChanged
                : null,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                'Anime4K upscaling',
                style: text.labelLarge?.copyWith(color: scheme.primary),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: SuhamaMotion.label,
                switchInCurve: SuhamaMotion.enter,
                switchOutCurve: SuhamaMotion.exit,
                transitionBuilder: _panelFadeScaleTransition,
                child: settings.anime4k != Anime4kPreset.off
                    ? Container(
                        key: const ValueKey<String>('anime4k-active'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: SuhamaRadii.pill,
                        ),
                        child: Text(
                          'Active',
                          style: text.labelSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(
                        key: ValueKey<String>('anime4k-active-hidden'),
                      ),
              ),
              const Spacer(),
              Text(
                settings.anime4k.label,
                style: text.labelLarge?.copyWith(color: SuhamaColors.onMedia),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            settings.anime4k == Anime4kPreset.off
                ? '${settings.anime4k.description}.'
                : '${settings.anime4k.description}. Uses copy-back hardware decoding and adapts to the source resolution.',
            style: text.bodySmall?.copyWith(
              color: SuhamaColors.onMedia.withValues(alpha: 0.60),
            ),
          ),
          Slider(
            key: const ValueKey<String>('anime4k-slider'),
            value: settings.anime4k.index.toDouble(),
            min: 0,
            max: (Anime4kPreset.values.length - 1).toDouble(),
            divisions: Anime4kPreset.values.length - 1,
            label: settings.anime4k.label,
            onChanged: (value) {
              final int index = value.round().clamp(
                0,
                Anime4kPreset.values.length - 1,
              );
              onAnime4kChanged(Anime4kPreset.values[index]);
            },
          ),
        ],
      ),
    );
  }

  String _formatSpeed(double speed) {
    if (speed == speed.roundToDouble()) {
      return '${speed.toInt()}×';
    }
    return '$speed×';
  }
}

class PlayerSourcePanel extends StatelessWidget {
  const PlayerSourcePanel({
    super.key,
    required this.sources,
    required this.activeIndex,
    required this.onSelectSource,
    required this.onClose,
  });

  final List<StreamOption> sources;
  final int activeIndex;
  final ValueChanged<int> onSelectSource;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return FloatingPlayerPanel(
      title: 'Source',
      onClose: onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        children: [
          if (sources.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No streams available',
                  style: text.bodyMedium?.copyWith(
                    color: SuhamaColors.onMedia.withValues(alpha: 0.70),
                  ),
                ),
              ),
            )
          else ...[
            Text(
              'Available streams',
              style: text.labelLarge?.copyWith(color: scheme.primary),
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < sources.length; i++) ...[
              _SelectableRow(
                title: sources[i].label,
                subtitle: [
                  if (sources[i].hoster != null) sources[i].hoster!,
                  if (sources[i].quality != null) sources[i].quality!,
                  if (sources[i].subtitles.isNotEmpty)
                    '${sources[i].subtitles.length} sub',
                ].join(' · '),
                selected: i == activeIndex,
                onTap: () => onSelectSource(i),
              ),
              const SizedBox(height: 6),
            ],
          ],
        ],
      ),
    );
  }
}

class PlayerSubtitlePanel extends StatelessWidget {
  const PlayerSubtitlePanel({
    super.key,
    required this.embeddedTracks,
    required this.activeTrack,
    required this.externalSubtitles,
    required this.settings,
    required this.onSelectTrack,
    required this.onSelectExternal,
    required this.onImportFile,
    required this.onScaleChanged,
    required this.onBottomOffsetChanged,
    required this.onColorChanged,
    required this.onClose,
  });

  final List<SubtitleTrack> embeddedTracks;
  final SubtitleTrack activeTrack;
  final List<ExternalSubtitle> externalSubtitles;
  final PlayerSettings settings;
  final ValueChanged<SubtitleTrack> onSelectTrack;
  final ValueChanged<ExternalSubtitle> onSelectExternal;
  final VoidCallback onImportFile;
  final ValueChanged<double> onScaleChanged;
  final ValueChanged<double> onBottomOffsetChanged;
  final ValueChanged<SubtitleColorPreset> onColorChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<SubtitleTrack> realTracks = embeddedTracks
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList();

    return FloatingPlayerPanel(
      title: 'Subtitles',
      onClose: onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        children: [
          _SelectableRow(
            title: 'Off',
            selected: activeTrack.id == 'no',
            onTap: () => onSelectTrack(SubtitleTrack.no()),
          ),
          if (realTracks.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Embedded tracks',
              style: text.labelLarge?.copyWith(color: scheme.primary),
            ),
            const SizedBox(height: 8),
            for (final SubtitleTrack track in realTracks) ...[
              _SelectableRow(
                title: _trackLabel(track),
                subtitle: track.language,
                selected: activeTrack.id == track.id,
                onTap: () => onSelectTrack(track),
              ),
              const SizedBox(height: 6),
            ],
          ],
          if (externalSubtitles.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Extension subtitles',
              style: text.labelLarge?.copyWith(color: scheme.primary),
            ),
            const SizedBox(height: 8),
            for (final ExternalSubtitle sub in externalSubtitles) ...[
              _SelectableRow(
                title: sub.label,
                subtitle: sub.language,
                selected: activeTrack.uri && activeTrack.id == sub.url,
                onTap: () => onSelectExternal(sub),
              ),
              const SizedBox(height: 6),
            ],
          ],
          const SizedBox(height: 14),
          _ActionRow(
            icon: Icons.upload_file_rounded,
            title: 'Import subtitle file',
            subtitle: 'Load a local SRT, ASS, or VTT file',
            onTap: onImportFile,
          ),
          const SizedBox(height: 20),
          Text(
            'Appearance',
            style: text.labelLarge?.copyWith(color: scheme.primary),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Size',
                  style: text.bodyMedium?.copyWith(color: SuhamaColors.onMedia),
                ),
              ),
              Text(
                '${(settings.subtitleScale * 100).round()}%',
                style: text.bodySmall?.copyWith(
                  color: SuhamaColors.onMedia.withValues(alpha: 0.70),
                ),
              ),
            ],
          ),
          Slider(
            value: settings.subtitleScale.clamp(0.6, 1.8),
            min: 0.6,
            max: 1.8,
            divisions: 12,
            onChanged: onScaleChanged,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Bottom offset',
                  style: text.bodyMedium?.copyWith(color: SuhamaColors.onMedia),
                ),
              ),
              Text(
                '${settings.subtitleBottomOffset.round()} dp',
                style: text.bodySmall?.copyWith(
                  color: SuhamaColors.onMedia.withValues(alpha: 0.70),
                ),
              ),
            ],
          ),
          Slider(
            value: settings.subtitleBottomOffset.clamp(8.0, 96.0),
            min: 8,
            max: 96,
            divisions: 11,
            onChanged: onBottomOffsetChanged,
          ),
          const SizedBox(height: 8),
          Text(
            'Text color',
            style: text.bodyMedium?.copyWith(color: SuhamaColors.onMedia),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final SubtitleColorPreset preset
                  in SubtitleColorPreset.values)
                ChoiceChip(
                  avatar: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: preset.color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: SuhamaColors.onMedia.withValues(alpha: 0.24),
                      ),
                    ),
                  ),
                  label: Text(preset.label),
                  selected: settings.subtitleColor == preset,
                  showCheckmark: false,
                  chipAnimationStyle: SuhamaMotion.instant,
                  onSelected: (_) => onColorChanged(preset),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _trackLabel(SubtitleTrack track) {
    final String? title = track.title?.trim();
    if (title != null && title.isNotEmpty) {
      return title;
    }
    final String? lang = track.language?.trim();
    if (lang != null && lang.isNotEmpty) {
      return lang.toUpperCase();
    }
    return 'Track ${track.id}';
  }
}

class PlayerAudioPanel extends StatelessWidget {
  const PlayerAudioPanel({
    super.key,
    required this.tracks,
    required this.activeTrack,
    required this.onSelectTrack,
    required this.onClose,
  });

  final List<AudioTrack> tracks;
  final AudioTrack activeTrack;
  final ValueChanged<AudioTrack> onSelectTrack;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final List<AudioTrack> realTracks = tracks
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList();

    return FloatingPlayerPanel(
      title: 'Audio',
      onClose: onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        children: [
          for (final AudioTrack track in realTracks) ...[
            _SelectableRow(
              title: _audioLabel(track),
              subtitle: [
                if (track.language != null && track.language!.isNotEmpty)
                  track.language!.toUpperCase(),
                if (track.channels != null && track.channels!.isNotEmpty)
                  '${track.channels} ch',
              ].join(' · '),
              selected: activeTrack.id == track.id,
              onTap: () => onSelectTrack(track),
            ),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }

  String _audioLabel(AudioTrack track) {
    final String? title = track.title?.trim();
    if (title != null && title.isNotEmpty) {
      return title;
    }
    final String? lang = track.language?.trim();
    if (lang != null && lang.isNotEmpty) {
      return lang.toUpperCase();
    }
    return 'Track ${track.id}';
  }
}

class _SelectableRow extends StatelessWidget {
  const _SelectableRow({
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    final String cleanSubtitle = subtitle?.trim() ?? '';

    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.28)
          : SuhamaColors.onMedia.withValues(alpha: 0.06),
      borderRadius: SuhamaRadii.lg,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        color: SuhamaColors.onMedia,
                      ),
                    ),
                    if (cleanSubtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        cleanSubtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: SuhamaColors.onMedia.withValues(alpha: 0.60),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: SuhamaMotion.label,
                switchInCurve: SuhamaMotion.enter,
                switchOutCurve: SuhamaMotion.exit,
                transitionBuilder: _panelFadeScaleTransition,
                child: selected
                    ? Icon(
                        Icons.check_circle_rounded,
                        key: const ValueKey<String>('selected'),
                        size: 20,
                        color: scheme.primary,
                      )
                    : const SizedBox.shrink(
                        key: ValueKey<String>('unselected'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;

    return Material(
      color: SuhamaColors.onMedia.withValues(alpha: 0.07),
      borderRadius: SuhamaRadii.lg,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer.withValues(alpha: 0.28),
                  borderRadius: SuhamaRadii.sm,
                ),
                child: Icon(icon, size: 20, color: SuhamaColors.onMedia),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.titleSmall?.copyWith(
                        color: SuhamaColors.onMedia,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: text.bodySmall?.copyWith(
                        color: SuhamaColors.onMedia.withValues(alpha: 0.60),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
