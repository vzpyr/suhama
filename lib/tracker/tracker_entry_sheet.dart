import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/enums.dart';
import '../core/models.dart';
import '../theme/suhama_tokens.dart';
import 'anilist_entry_sheet.dart';
import 'anilist_tracker_providers.dart';
import 'simkl_entry_sheet.dart';
import 'simkl_tracker_providers.dart';
import 'yamtrack_entry_sheet.dart';
import 'yamtrack_tracker_models.dart';
import 'yamtrack_tracker_providers.dart';

Future<void> showTrackerEntrySheet(
  BuildContext context, {
  required MediaSummary summary,
  MediaDetail? detail,
}) {
  return showModalBottomSheet<void>(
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

class TrackerEntrySheetHost extends ConsumerStatefulWidget {
  const TrackerEntrySheetHost({super.key, required this.summary, this.detail});

  final MediaSummary summary;
  final MediaDetail? detail;

  @override
  ConsumerState<TrackerEntrySheetHost> createState() =>
      _TrackerEntrySheetHostState();
}

class _TrackerEntrySheetHostState extends ConsumerState<TrackerEntrySheetHost> {
  bool? _selectedYamtrack;

  @override
  Widget build(BuildContext context) {
    final bool isSimklDomain = widget.summary.domain == MediaDomain.tv;
    final bool nativeConnected = isSimklDomain
        ? (ref.watch(simklAuthProvider).value?.isLoggedIn ?? false)
        : (ref.watch(anilistAuthProvider).value?.isLoggedIn ?? false);
    final bool yamtrackConnected =
        ref.watch(yamtrackAuthProvider).value?.isLoggedIn ?? false;
    final PrimaryTracker primary = ref.watch(primaryTrackerProvider);

    final bool bothConnected = nativeConnected && yamtrackConnected;
    final int? trackerMediaId = int.tryParse(widget.summary.id);
    final bool hasNativeEntry = bothConnected && trackerMediaId != null
        ? (isSimklDomain
              ? ref
                        .watch(
                          simklEntryProvider((
                            simklId: trackerMediaId,
                            isMovie: widget.summary.isMovie,
                          )),
                        )
                        .value !=
                    null
              : ref.watch(anilistEntryProvider(trackerMediaId)).value?.entry !=
                    null)
        : false;
    final YamtrackTarget? yamtrackTarget = bothConnected
        ? resolveYamtrackTarget(widget.summary, detail: widget.detail)
        : null;
    final bool hasYamtrackEntry =
        bothConnected &&
        yamtrackTarget != null &&
        ref.watch(yamtrackEntryProvider(yamtrackTarget)).value != null;
    final bool defaultYamtrack = hasYamtrackEntry && !hasNativeEntry
        ? true
        : hasNativeEntry && !hasYamtrackEntry
        ? false
        : primary == PrimaryTracker.yamtrack;
    final bool useYamtrack = bothConnected
        ? (_selectedYamtrack ?? defaultYamtrack)
        : (yamtrackConnected && !nativeConnected);

    final Widget activeSheet = useYamtrack
        ? YamtrackEntrySheet(summary: widget.summary, detail: widget.detail)
        : isSimklDomain
        ? SimklEntrySheet(
            summary: widget.summary,
            episodes: widget.detail?.episodes ?? const [],
            totalEpisodes: widget.detail?.episodeCount,
            releaseDate: widget.detail?.startDateTime,
          )
        : AniListEntrySheet(summary: widget.summary);

    if (!bothConnected) {
      return activeSheet;
    }

    final String nativeLabel = isSimklDomain ? 'Simkl' : 'AniList';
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
          child: _TrackerPillSwitcher(
            nativeLabel: nativeLabel,
            yamtrackSelected: useYamtrack,
            onChanged: (bool nextYamtrack) {
              if (nextYamtrack == useYamtrack) {
                return;
              }
              HapticFeedback.selectionClick();
              setState(() => _selectedYamtrack = nextYamtrack);
            },
          ),
        ),
        Flexible(child: activeSheet),
      ],
    );
  }
}

class _TrackerPillSwitcher extends StatelessWidget {
  const _TrackerPillSwitcher({
    required this.nativeLabel,
    required this.yamtrackSelected,
    required this.onChanged,
  });

  final String nativeLabel;
  final bool yamtrackSelected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int selectedIndex = yamtrackSelected ? 1 : 0;

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.pill,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(SuhamaSpacing.xs),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double segmentWidth = constraints.maxWidth / 2;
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
                    Expanded(
                      child: InkWell(
                        borderRadius: SuhamaRadii.pill,
                        onTap: () => onChanged(false),
                        child: SizedBox(
                          height: 36,
                          child: Center(
                            child: Text(
                              nativeLabel,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: !yamtrackSelected
                                    ? scheme.onSecondaryContainer
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        borderRadius: SuhamaRadii.pill,
                        onTap: () => onChanged(true),
                        child: SizedBox(
                          height: 36,
                          child: Center(
                            child: Text(
                              'Yamtrack',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: yamtrackSelected
                                    ? scheme.onSecondaryContainer
                                    : scheme.onSurfaceVariant,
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
