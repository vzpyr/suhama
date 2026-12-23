import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../catalogs/catalog_registry.dart';
import '../../core/enums.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../core/network.dart';
import '../../history/history_models.dart';
import '../../history/history_providers.dart';
import '../../library/library_entry_sheet.dart';
import '../../library/library_models.dart';
import '../../library/library_providers.dart';
import '../../tracker/anilist_tracker_providers.dart';
import '../../tracker/simkl_tracker_providers.dart';
import '../../tracker/tracker_entry_sheet.dart';
import '../../tracker/yamtrack_tracker_models.dart';
import '../../tracker/yamtrack_tracker_providers.dart';
import '../../widgets/expressive_loader.dart';
import '../../widgets/media_image.dart';
import '../../widgets/state_views.dart';
import '../../theme/suhama_tokens.dart';
import 'detail_details_tab.dart';
import 'detail_media_tab.dart';

class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({super.key, required this.summary});

  final MediaSummary summary;

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final DetailDetailsTabState _detailsTabState = DetailDetailsTabState();
  final DetailMediaTabState _mediaTabState = DetailMediaTabState();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    ref
        .read(historyProvider.notifier)
        .record(
          HistoryEntry.fromSummary(
            widget.summary,
            openedAt: DateTime.now().toUtc(),
          ),
        );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _mediaTabState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final MediaSummary summary = widget.summary;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final record = (
      domain: summary.domain,
      id: summary.id,
      mediaTypeTag: summary.mediaTypeTag,
    );
    final AsyncValue<MediaDetail> detailAsync = ref.watch(
      mediaDetailProvider(record),
    );
    final MediaDetail? detail = detailAsync.value;
    final String? browserUrl = detail != null && detail.externalLinks.isNotEmpty
        ? detail.externalLinks.first.url
        : null;
    final List<LibraryEntry> libraryEntries =
        ref.watch(libraryProvider).value ?? const [];
    final String entryKey = libraryEntryKey(
      domain: summary.domain,
      provider: summary.provider,
      catalogId: summary.id,
    );
    LibraryEntry? savedEntry;
    for (final LibraryEntry entry in libraryEntries) {
      if (entry.key == entryKey) {
        savedEntry = entry;
        break;
      }
    }
    final bool isSaved = savedEntry != null;
    final bool isSimklDomain = summary.domain == MediaDomain.tv;
    final bool nativeConnected = isSimklDomain
        ? (ref.watch(simklAuthProvider).value?.isLoggedIn ?? false)
        : (ref.watch(anilistAuthProvider).value?.isLoggedIn ?? false);
    final bool yamtrackConnected =
        ref.watch(yamtrackAuthProvider).value?.isLoggedIn ?? false;
    final int? trackerMediaId = int.tryParse(summary.id);
    final bool isNativeTracked = isSimklDomain
        ? (trackerMediaId != null &&
              ref
                      .watch(
                        simklEntryProvider((
                          simklId: trackerMediaId,
                          isMovie: summary.isMovie,
                        )),
                      )
                      .value !=
                  null)
        : (trackerMediaId != null &&
              ref.watch(anilistEntryProvider(trackerMediaId)).value?.entry !=
                  null);
    final YamtrackTarget? yamtrackTarget = yamtrackConnected
        ? resolveYamtrackTarget(summary, detail: detail)
        : null;
    final bool isYamtrackTracked =
        yamtrackTarget != null &&
        ref.watch(yamtrackEntryProvider(yamtrackTarget)).value != null;
    final bool isTracked = isNativeTracked || isYamtrackTracked;
    final String trackerService = isSimklDomain ? 'Simkl' : 'AniList';
    final String trackerTooltip = nativeConnected && yamtrackConnected
        ? (isTracked ? 'Edit tracker entry' : 'Track title')
        : yamtrackConnected && !nativeConnected
        ? (isTracked ? 'Edit Yamtrack entry' : 'Track on Yamtrack')
        : (isTracked
              ? 'Edit $trackerService entry'
              : 'Track on $trackerService');
    final int actionCount = 2 + (browserUrl != null ? 1 : 0);

    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            SliverAppBar(
              expandedHeight: 312,
              pinned: true,
              backgroundColor: scheme.surface,
              surfaceTintColor: Colors.transparent,
              leading: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton(
                  tooltip: 'Back',
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surface.withValues(alpha: 0.72),
                    foregroundColor: scheme.onSurface,
                  ),
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    tooltip: trackerTooltip,
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surface.withValues(alpha: 0.72),
                      foregroundColor: scheme.onSurface,
                    ),
                    icon: Icon(
                      isTracked
                          ? Icons.fact_check_rounded
                          : Icons.fact_check_outlined,
                      size: 20,
                    ),
                    onPressed: () => showTrackerEntrySheet(
                      context,
                      summary: summary,
                      detail: detail,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    tooltip: isSaved ? 'Edit library entry' : 'Add to library',
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surface.withValues(alpha: 0.72),
                      foregroundColor: scheme.onSurface,
                    ),
                    icon: Icon(
                      isSaved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 20,
                    ),
                    onPressed: () =>
                        _openLibrarySheet(context, summary, savedEntry),
                  ),
                ),
                if (browserUrl != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: IconButton(
                      tooltip: 'Open in browser',
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.surface.withValues(alpha: 0.72),
                        foregroundColor: scheme.onSurface,
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 20),
                      onPressed: () => _openUrl(context, browserUrl),
                    ),
                  ),
              ],
              flexibleSpace: LayoutBuilder(
                builder: (context, constraints) {
                  final double topPadding = MediaQuery.paddingOf(context).top;
                  final double minExtent = topPadding + kToolbarHeight;
                  final double current = constraints.biggest.height;
                  final double ratio = ((current - minExtent) / 220).clamp(
                    0.0,
                    1.0,
                  );
                  final double titleOpacity = (1.0 - ratio * 2.2).clamp(
                    0.0,
                    1.0,
                  );

                  return FlexibleSpaceBar(
                    collapseMode: CollapseMode.pin,
                    titlePadding: EdgeInsetsDirectional.only(
                      start: 60,
                      end: actionCount * 52.0 + 8,
                      bottom: 16,
                    ),
                    title: Opacity(
                      opacity: titleOpacity,
                      child: Text(
                        summary.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    background: _HeroBannerHeader(
                      summary: summary,
                      detail: detail,
                    ),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(
              child: _ActionButtonsRow(
                summary: summary,
                trailerUrl: detail?.trailerUrl,
                onPrimaryTap: () => _tabController.animateTo(1),
                onTrailerTap: detail?.trailerUrl != null
                    ? () => _openUrl(context, detail!.trailerUrl!)
                    : null,
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _PillTabBarDelegate(
                backgroundColor: scheme.surface,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: SuhamaRadii.pill,
                    ),
                    child: TabBar(
                      controller: _tabController,
                      indicator: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: SuhamaRadii.pill,
                      ),
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      labelColor: scheme.onSecondaryContainer,
                      unselectedLabelColor: scheme.onSurfaceVariant,
                      tabs: [
                        const Tab(text: 'Details'),
                        Tab(text: summary.domain.actionLabel),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ];
        },
        body: detailAsync.when(
          loading: () => TabBarView(
            controller: _tabController,
            children: [
              ListView(
                padding: const EdgeInsets.only(top: 72),
                children: const [
                  Center(child: ExpressiveLoader(contained: true)),
                ],
              ),
              const LoadingStateView(message: 'Loading details'),
            ],
          ),
          error: (error, _) => TabBarView(
            controller: _tabController,
            children: [
              ErrorStateView(
                title: 'Could not load details',
                message: describeAppError(error),
                onRetry: () => ref.invalidate(mediaDetailProvider(record)),
              ),
              ErrorStateView(
                title: 'Could not load details',
                message: describeAppError(error),
                onRetry: () => ref.invalidate(mediaDetailProvider(record)),
              ),
            ],
          ),
          data: (loaded) => TabBarView(
            controller: _tabController,
            children: [
              DetailDetailsTab(detail: loaded, state: _detailsTabState),
              DetailMediaTab(detail: loaded, state: _mediaTabState),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openLibrarySheet(
    BuildContext context,
    MediaSummary summary,
    LibraryEntry? existing,
  ) async {
    final LibrarySheetResult? result = await showLibraryEntrySheet(
      context,
      summary: summary,
      existing: existing,
    );
    if (result == null || !mounted) {
      return;
    }
    if (result.removed) {
      if (existing == null) {
        return;
      }
      try {
        await ref.read(libraryProvider.notifier).removeEntry(existing);
        if (mounted) {
          _showSnackBar('Removed from library');
        }
      } catch (error) {
        if (mounted) {
          _showSnackBar('Could not remove library entry: ${_reason(error)}');
        }
      }
      return;
    }
    final LibraryEntry? entry = result.entry;
    if (entry == null) {
      return;
    }
    try {
      final bool updated = await ref
          .read(libraryProvider.notifier)
          .saveEntry(entry);
      if (mounted) {
        _showSnackBar(updated ? 'Library entry updated' : 'Saved to library');
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not save library entry: ${_reason(error)}');
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _reason(Object error) {
    final String message = error.toString().trim();
    final int newline = message.indexOf('\n');
    final String single = newline >= 0
        ? message.substring(0, newline)
        : message;
    return single.replaceFirst(RegExp(r'\.+$'), '');
  }

  Future<void> _openUrl(BuildContext context, String rawUrl) async {
    final Uri? uri = Uri.tryParse(rawUrl);
    if (uri == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open link')));
      return;
    }
    final bool ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open link')));
    }
  }
}

Future<void> _showCoverSheet(BuildContext context, MediaSummary summary) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) {
      final Size size = MediaQuery.sizeOf(sheetContext);
      final double maxWidth = size.width - 48;
      final double maxHeight = size.height * 0.78;
      double width = maxWidth;
      double height = width / 0.68;
      if (height > maxHeight) {
        height = maxHeight;
        width = height * 0.68;
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Center(
          heightFactor: 1,
          child: SizedBox(
            width: width,
            height: height,
            child: MediaImage(
              url: summary.coverUrl,
              fit: BoxFit.cover,
              memCacheWidth: 1080,
              borderRadius: SuhamaRadii.xl,
            ),
          ),
        ),
      );
    },
  );
}

class _HeroBannerHeader extends StatelessWidget {
  const _HeroBannerHeader({required this.summary, required this.detail});

  final MediaSummary summary;
  final MediaDetail? detail;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String? banner = summary.bannerUrl ?? summary.coverUrl;
    final String? subtitle = _pickSubtitle(summary, detail);
    final String score = AppFormatters.scoreOutOfTen(summary.score);
    final List<String> chips = _buildMetaChips(summary, detail);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (banner != null && banner.isNotEmpty)
          MediaImage(url: banner, fit: BoxFit.cover, memCacheWidth: 1080)
        else
          Container(color: scheme.surfaceContainerHighest),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.35, 0.72, 1.0],
              colors: [
                Colors.transparent,
                scheme.surface.withValues(alpha: 0.35),
                scheme.surface.withValues(alpha: 0.92),
                scheme.surface,
              ],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 12,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Tooltip(
                message: 'View cover',
                child: Semantics(
                  button: true,
                  label: 'View cover',
                  child: SizedBox(
                    width: 112,
                    child: AspectRatio(
                      aspectRatio: 0.68,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Hero(
                            tag: summary.heroTag,
                            transitionOnUserGestures: true,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: SuhamaRadii.lg,
                                boxShadow: [
                                  BoxShadow(
                                    color: scheme.shadow.withValues(
                                      alpha: 0.28,
                                    ),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: MediaImage(
                                url: summary.coverUrl,
                                borderRadius: SuhamaRadii.lg,
                                memCacheWidth: 420,
                              ),
                            ),
                          ),
                          Material(
                            type: MaterialType.transparency,
                            clipBehavior: Clip.antiAlias,
                            borderRadius: SuhamaRadii.lg,
                            child: InkWell(
                              key: const ValueKey('detail_cover'),
                              borderRadius: SuhamaRadii.lg,
                              onTap: () => _showCoverSheet(context, summary),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: text.headlineSmall?.copyWith(height: 1.15),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (score.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: SuhamaRadii.pill,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.star_rounded,
                                  size: 14,
                                  color: scheme.onPrimaryContainer,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  score,
                                  style: text.labelMedium?.copyWith(
                                    color: scheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        for (final String chip in chips)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh.withValues(
                                alpha: 0.92,
                              ),
                              borderRadius: SuhamaRadii.pill,
                            ),
                            child: Text(
                              chip,
                              style: text.labelSmall?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String? _pickSubtitle(MediaSummary summary, MediaDetail? detail) {
    final String? native = detail?.nativeTitle?.trim();
    if (native != null && native.isNotEmpty && native != summary.title) {
      return native;
    }
    final String? romaji = detail?.romajiTitle?.trim();
    if (romaji != null && romaji.isNotEmpty && romaji != summary.title) {
      return romaji;
    }
    final String? fallback = summary.subtitle?.trim();
    if (fallback != null && fallback.isNotEmpty && fallback != summary.title) {
      return fallback;
    }
    return null;
  }

  List<String> _buildMetaChips(MediaSummary summary, MediaDetail? detail) {
    final List<String> chips = [];
    final String? formatRaw = detail?.format ?? summary.format;
    if (formatRaw != null && formatRaw.trim().isNotEmpty) {
      chips.add(AppFormatters.humanizeEnum(formatRaw));
    }
    if (summary.year != null) {
      chips.add('${summary.year}');
    }
    final String? statusRaw = detail?.status ?? summary.status;
    if (statusRaw != null && statusRaw.trim().isNotEmpty) {
      chips.add(AppFormatters.humanizeEnum(statusRaw));
    }
    final int? runtime = detail?.runtimeMinutes;
    final int? units =
        detail?.episodeCount ?? detail?.chapterCount ?? summary.unitCount;
    if (summary.isMovie && runtime != null && runtime > 0) {
      chips.add(AppFormatters.runtime(runtime));
    } else if (units != null && units > 0) {
      final String unitName = summary.domain.medium == MediaMedium.video
          ? 'ep'
          : 'ch';
      chips.add('$units $unitName');
    } else if (runtime != null && runtime > 0) {
      chips.add(AppFormatters.runtime(runtime));
    }
    final String? cert = detail?.certification?.trim();
    if (cert != null && cert.isNotEmpty) {
      chips.add(cert);
    }
    return chips;
  }
}

class _ActionButtonsRow extends StatelessWidget {
  const _ActionButtonsRow({
    required this.summary,
    required this.trailerUrl,
    required this.onPrimaryTap,
    required this.onTrailerTap,
  });

  final MediaSummary summary;
  final String? trailerUrl;
  final VoidCallback onPrimaryTap;
  final VoidCallback? onTrailerTap;

  @override
  Widget build(BuildContext context) {
    final bool isVideo = summary.domain.medium == MediaMedium.video;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: onPrimaryTap,
              icon: Icon(
                isVideo ? Icons.play_arrow_rounded : Icons.menu_book_rounded,
              ),
              label: Text(summary.domain.actionLabel),
            ),
          ),
          if (trailerUrl != null && trailerUrl!.isNotEmpty) ...[
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: onTrailerTap,
              icon: const Icon(Icons.smart_display_outlined, size: 20),
              label: const Text('Trailer'),
            ),
          ],
        ],
      ),
    );
  }
}

class _PillTabBarDelegate extends SliverPersistentHeaderDelegate {
  const _PillTabBarDelegate({
    required this.backgroundColor,
    required this.child,
  });

  final Color backgroundColor;
  final Widget child;

  @override
  double get minExtent => 66;

  @override
  double get maxExtent => 66;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(color: backgroundColor, child: child);
  }

  @override
  bool shouldRebuild(covariant _PillTabBarDelegate oldDelegate) {
    return backgroundColor != oldDelegate.backgroundColor ||
        child != oldDelegate.child;
  }
}
