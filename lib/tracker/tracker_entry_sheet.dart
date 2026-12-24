import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../library/library_entry_sheet.dart';
import '../library/library_models.dart';
import '../library/library_providers.dart';
import '../theme/suhama_tokens.dart';
import 'anilist_entry_sheet.dart';
import 'anilist_tracker_providers.dart';
import 'hardcover_entry_sheet.dart';
import 'hardcover_tracker_providers.dart';
import 'native_tracker.dart';
import 'simkl_entry_sheet.dart';
import 'simkl_tracker_providers.dart';
import 'yamtrack_entry_sheet.dart';
import 'yamtrack_tracker_models.dart';
import 'yamtrack_tracker_providers.dart';

Widget _entryFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.94, end: 1).animate(animation),
      child: child,
    ),
  );
}

Future<LibrarySheetResult?> showTrackerEntrySheet(
  BuildContext context, {
  required MediaSummary summary,
  MediaDetail? detail,
}) {
  return showModalBottomSheet<LibrarySheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) {
      final Size size = MediaQuery.sizeOf(sheetContext);
      final double keyboardInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      final double maxHeight = (size.height - keyboardInset) * 0.92;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: TrackerEntrySheetHost(summary: summary, detail: detail),
        ),
      );
    },
  );
}

enum _EntryTab { local, native, yamtrack }

class TrackerEntrySheetHost extends ConsumerStatefulWidget {
  const TrackerEntrySheetHost({super.key, required this.summary, this.detail});

  final MediaSummary summary;
  final MediaDetail? detail;

  @override
  ConsumerState<TrackerEntrySheetHost> createState() =>
      _TrackerEntrySheetHostState();
}

class _TrackerEntrySheetHostState extends ConsumerState<TrackerEntrySheetHost> {
  _EntryTab? _selectedTab;

  @override
  Widget build(BuildContext context) {
    final NativeTrackerService nativeService = nativeTrackerForSummary(
      widget.summary,
    );
    final bool nativeConnected = switch (nativeService) {
      NativeTrackerService.anilist =>
        ref.watch(anilistAuthProvider).value?.isLoggedIn ?? false,
      NativeTrackerService.simkl =>
        ref.watch(simklAuthProvider).value?.isLoggedIn ?? false,
      NativeTrackerService.hardcover =>
        ref.watch(hardcoverAuthProvider).value?.isLoggedIn ?? false,
    };
    final bool yamtrackConnected =
        ref.watch(yamtrackAuthProvider).value?.isLoggedIn ?? false;
    final PrimaryTracker primary = ref.watch(primaryTrackerProvider);

    final List<LibraryEntry> entries =
        ref.watch(libraryProvider).value ?? const [];
    final String entryKey = libraryEntryKey(
      domain: widget.summary.domain,
      provider: widget.summary.provider,
      catalogId: widget.summary.id,
    );
    LibraryEntry? savedEntry;
    for (final LibraryEntry entry in entries) {
      if (entry.key == entryKey) {
        savedEntry = entry;
        break;
      }
    }

    final int? trackerMediaId = int.tryParse(widget.summary.id);
    final bool hasNativeEntry = nativeConnected && trackerMediaId != null
        ? switch (nativeService) {
            NativeTrackerService.simkl =>
              ref
                      .watch(
                        simklEntryProvider((
                          simklId: trackerMediaId,
                          isMovie: widget.summary.isMovie,
                        )),
                      )
                      .value !=
                  null,
            NativeTrackerService.anilist =>
              ref.watch(anilistEntryProvider(trackerMediaId)).value?.entry !=
                  null,
            NativeTrackerService.hardcover =>
              ref.watch(hardcoverEntryProvider(trackerMediaId)).value?.entry !=
                  null,
          }
        : false;
    final YamtrackTarget? yamtrackTarget = yamtrackConnected
        ? resolveYamtrackTarget(widget.summary, detail: widget.detail)
        : null;
    final bool yamtrackAvailable = yamtrackConnected && yamtrackTarget != null;
    final bool hasYamtrackEntry =
        yamtrackAvailable &&
        ref.watch(yamtrackEntryProvider(yamtrackTarget)).value != null;

    final List<_EntryTab> tabs = [
      _EntryTab.local,
      if (nativeConnected) _EntryTab.native,
      if (yamtrackAvailable) _EntryTab.yamtrack,
    ];

    final bool useYamtrackDefault = hasYamtrackEntry && !hasNativeEntry
        ? true
        : hasNativeEntry && !hasYamtrackEntry
        ? false
        : primary == PrimaryTracker.yamtrack;

    _EntryTab defaultTab() {
      if (!nativeConnected && !yamtrackAvailable) {
        return _EntryTab.local;
      }
      if (savedEntry != null && !hasNativeEntry && !hasYamtrackEntry) {
        return _EntryTab.local;
      }
      if (nativeConnected && yamtrackAvailable) {
        return useYamtrackDefault ? _EntryTab.yamtrack : _EntryTab.native;
      }
      if (yamtrackAvailable) {
        return _EntryTab.yamtrack;
      }
      return _EntryTab.native;
    }

    final _EntryTab selected =
        _selectedTab != null && tabs.contains(_selectedTab)
        ? _selectedTab!
        : defaultTab();

    String labelFor(_EntryTab tab) {
      return switch (tab) {
        _EntryTab.local => 'Local',
        _EntryTab.native => nativeService.label,
        _EntryTab.yamtrack => 'Yamtrack',
      };
    }

    final Widget activeSheet = switch (selected) {
      _EntryTab.local => LibraryEntrySheet(
        summary: widget.summary,
        existing: savedEntry,
      ),
      _EntryTab.yamtrack => YamtrackEntrySheet(
        summary: widget.summary,
        detail: widget.detail,
      ),
      _EntryTab.native => switch (nativeService) {
        NativeTrackerService.simkl => SimklEntrySheet(
          summary: widget.summary,
          episodes: widget.detail?.episodes ?? const [],
          totalEpisodes: widget.detail?.episodeCount,
          releaseDate: widget.detail?.startDateTime,
        ),
        NativeTrackerService.anilist => AniListEntrySheet(
          summary: widget.summary,
        ),
        NativeTrackerService.hardcover => HardcoverEntrySheet(
          summary: widget.summary,
        ),
      },
    };

    if (tabs.length == 1) {
      return activeSheet;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            SuhamaSpacing.xl,
            0,
            SuhamaSpacing.xl,
            SuhamaSpacing.md,
          ),
          child: _EntryPillSwitcher(
            labels: [for (final _EntryTab tab in tabs) labelFor(tab)],
            selectedIndex: tabs.indexOf(selected),
            onChanged: (int index) {
              final _EntryTab next = tabs[index];
              if (next == selected) {
                return;
              }
              HapticFeedback.selectionClick();
              setState(() => _selectedTab = next);
            },
          ),
        ),
        Flexible(
          child: AnimatedSwitcher(
            duration: SuhamaMotion.medium,
            switchInCurve: SuhamaMotion.enter,
            switchOutCurve: SuhamaMotion.exit,
            transitionBuilder: _entryFadeScaleTransition,
            child: KeyedSubtree(
              key: ValueKey<_EntryTab>(selected),
              child: activeSheet,
            ),
          ),
        ),
      ],
    );
  }
}

class _EntryPillSwitcher extends StatelessWidget {
  const _EntryPillSwitcher({
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.pill,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(SuhamaSpacing.xs),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double segmentWidth = constraints.maxWidth / labels.length;
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: SuhamaMotion.medium,
                  curve: SuhamaMotion.enter,
                  left: selectedIndex * segmentWidth,
                  top: 0,
                  bottom: 0,
                  width: segmentWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: SuhamaRadii.pill,
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (int index = 0; index < labels.length; index++)
                      Expanded(
                        child: InkWell(
                          borderRadius: SuhamaRadii.pill,
                          onTap: () => onChanged(index),
                          child: SizedBox(
                            height: 36,
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: SuhamaMotion.label,
                                curve: SuhamaMotion.enter,
                                style:
                                    (theme.textTheme.labelLarge ??
                                            const TextStyle())
                                        .copyWith(
                                          color: index == selectedIndex
                                              ? scheme.onSecondaryContainer
                                              : scheme.onSurfaceVariant,
                                        ),
                                child: Text(
                                  labels[index],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
