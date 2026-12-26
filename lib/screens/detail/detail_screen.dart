import 'package:cached_network_image/cached_network_image.dart';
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
import '../../players/image/image_gallery_saver.dart';
import '../../tracker/anilist_tracker_providers.dart';
import '../../tracker/hardcover_tracker_providers.dart';
import '../../tracker/native_tracker.dart';
import '../../tracker/simkl_tracker_providers.dart';
import '../../tracker/tracker_entry_sheet.dart';
import '../../tracker/yamtrack_tracker_models.dart';
import '../../tracker/yamtrack_tracker_providers.dart';
import '../../widgets/expressive_loader.dart';
import '../../widgets/media_image.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_adaptive.dart';
import '../../theme/suhama_tokens.dart';
import 'detail_details_tab.dart';
import 'detail_media_tab.dart';

Widget _detailFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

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
  final ScrollController _wideDetailsController = ScrollController();
  final ScrollController _wideMediaController = ScrollController();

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
    _wideDetailsController.dispose();
    _wideMediaController.dispose();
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
      provider: summary.provider,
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
    final NativeTrackerService nativeService = nativeTrackerForSummary(summary);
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
    final int? trackerMediaId = int.tryParse(summary.id);
    final bool isNativeTracked = trackerMediaId == null
        ? false
        : switch (nativeService) {
            NativeTrackerService.simkl =>
              ref
                      .watch(
                        simklEntryProvider((
                          simklId: trackerMediaId,
                          isMovie: summary.isMovie,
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
          };
    final YamtrackTarget? yamtrackTarget = yamtrackConnected
        ? resolveYamtrackTarget(summary, detail: detail)
        : null;
    final bool isYamtrackTracked =
        yamtrackTarget != null &&
        ref.watch(yamtrackEntryProvider(yamtrackTarget)).value != null;
    final bool isTracked = isNativeTracked || isYamtrackTracked;
    final String trackerService = nativeService.label;
    final String entryTooltip = isTracked
        ? (nativeConnected && yamtrackConnected
              ? 'Edit tracker entry'
              : yamtrackConnected && !nativeConnected
              ? 'Edit Yamtrack entry'
              : 'Edit $trackerService entry')
        : isSaved
        ? 'Edit library entry'
        : nativeConnected && yamtrackConnected
        ? 'Track title'
        : yamtrackConnected && !nativeConnected
        ? 'Track on Yamtrack'
        : nativeConnected
        ? 'Track on $trackerService'
        : 'Add to library';
    final IconData entryIcon = isTracked || isSaved
        ? Icons.fact_check_rounded
        : Icons.fact_check_outlined;
    final int actionCount = 1 + (browserUrl != null ? 1 : 0);

    if (suhamaIsWide(context)) {
      return _buildWide(
        context: context,
        summary: summary,
        detail: detail,
        detailAsync: detailAsync,
        browserUrl: browserUrl,
        entryTooltip: entryTooltip,
        entryIcon: entryIcon,
        savedEntry: savedEntry,
        onRetry: () => ref.invalidate(mediaDetailProvider(record)),
      );
    }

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
                AnimatedSwitcher(
                  duration: SuhamaMotion.fast,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  transitionBuilder: _detailFadeScaleTransition,
                  child: browserUrl == null
                      ? const SizedBox.shrink(
                          key: ValueKey<String>('browser-action-hidden'),
                        )
                      : Padding(
                          key: const ValueKey<String>('browser-action-visible'),
                          padding: const EdgeInsets.only(right: 8),
                          child: IconButton(
                            tooltip: 'Open in browser',
                            style: IconButton.styleFrom(
                              backgroundColor: scheme.surface.withValues(
                                alpha: 0.72,
                              ),
                              foregroundColor: scheme.onSurface,
                            ),
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 20,
                            ),
                            onPressed: () => _openUrl(context, browserUrl),
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    tooltip: entryTooltip,
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surface.withValues(alpha: 0.72),
                      foregroundColor: scheme.onSurface,
                    ),
                    icon: AnimatedSwitcher(
                      duration: SuhamaMotion.label,
                      switchInCurve: SuhamaMotion.enter,
                      switchOutCurve: SuhamaMotion.exit,
                      transitionBuilder: _detailFadeScaleTransition,
                      child: Icon(
                        entryIcon,
                        key: ValueKey<IconData>(entryIcon),
                        size: 20,
                      ),
                    ),
                    onPressed: () =>
                        _openEntrySheet(context, summary, detail, savedEntry),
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

  void _scrollToMedia() {
    if (!_wideMediaController.hasClients) {
      return;
    }
    _wideMediaController.animateTo(
      0,
      duration: SuhamaMotion.medium,
      curve: SuhamaMotion.enter,
    );
  }

  Widget _overlayIconButton({
    required ColorScheme scheme,
    required String tooltip,
    required Widget icon,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      style: IconButton.styleFrom(
        backgroundColor: scheme.surface.withValues(alpha: 0.72),
        foregroundColor: scheme.onSurface,
      ),
      icon: icon,
      onPressed: onPressed,
    );
  }

  Widget _buildWide({
    required BuildContext context,
    required MediaSummary summary,
    required MediaDetail? detail,
    required AsyncValue<MediaDetail> detailAsync,
    required String? browserUrl,
    required String entryTooltip,
    required IconData entryIcon,
    required LibraryEntry? savedEntry,
    required VoidCallback onRetry,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double headerHeight = (MediaQuery.sizeOf(context).height * 0.36)
        .clamp(
          SuhamaSizes.detailWideHeaderMinHeight,
          SuhamaSizes.detailWideHeaderHeight,
        );
    final Widget header = SizedBox(
      height: headerHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _HeroBannerHeader(summary: summary, detail: detail),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Row(
                  children: [
                    _overlayIconButton(
                      scheme: scheme,
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                    if (browserUrl != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _overlayIconButton(
                          scheme: scheme,
                          tooltip: 'Open in browser',
                          icon: const Icon(Icons.open_in_new_rounded, size: 20),
                          onPressed: () => _openUrl(context, browserUrl),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _overlayIconButton(
                        scheme: scheme,
                        tooltip: entryTooltip,
                        icon: Icon(entryIcon, size: 20),
                        onPressed: () => _openEntrySheet(
                          context,
                          summary,
                          detail,
                          savedEntry,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          _ActionButtonsRow(
            summary: summary,
            trailerUrl: detail?.trailerUrl,
            showPrimary: false,
            onPrimaryTap: _scrollToMedia,
            onTrailerTap: detail?.trailerUrl != null
                ? () => _openUrl(context, detail!.trailerUrl!)
                : null,
          ),
          Expanded(
            child: detailAsync.when(
              loading: () => const LoadingStateView(message: 'Loading details'),
              error: (Object error, StackTrace stackTrace) => ErrorStateView(
                title: 'Could not load details',
                message: describeAppError(error),
                onRetry: onRetry,
              ),
              data: (MediaDetail loaded) => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _DetailWidePane(
                      title: 'Details',
                      child: DetailDetailsTab(
                        detail: loaded,
                        state: _detailsTabState,
                        controller: _wideDetailsController,
                      ),
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                  Expanded(
                    child: _DetailWidePane(
                      title: summary.domain.actionLabel,
                      child: DetailMediaTab(
                        detail: loaded,
                        state: _mediaTabState,
                        controller: _wideMediaController,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openEntrySheet(
    BuildContext context,
    MediaSummary summary,
    MediaDetail? detail,
    LibraryEntry? existing,
  ) async {
    final LibrarySheetResult? result = await showTrackerEntrySheet(
      context,
      summary: summary,
      detail: detail,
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
  return _showImageSheet(
    context,
    url: summary.coverUrl?.trim(),
    title: summary.title,
    suffix: 'cover',
    aspectRatio: 0.68,
    fit: BoxFit.cover,
    useNaturalAspectRatio: false,
  );
}

Future<void> _showBannerSheet(BuildContext context, MediaSummary summary) {
  final String? banner = summary.bannerUrl?.trim();
  final bool hasBanner = banner != null && banner.isNotEmpty;
  final String? url = hasBanner ? banner : summary.coverUrl?.trim();
  return _showImageSheet(
    context,
    url: url,
    title: summary.title,
    suffix: hasBanner ? 'banner' : 'cover',
    aspectRatio: hasBanner ? 16 / 9 : 0.68,
    fit: BoxFit.cover,
    useNaturalAspectRatio: hasBanner,
  );
}

Future<void> _showImageSheet(
  BuildContext context, {
  required String? url,
  required String title,
  required String suffix,
  required double aspectRatio,
  required BoxFit fit,
  required bool useNaturalAspectRatio,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) {
      return _ImagePreviewSheet(
        url: url,
        title: title,
        suffix: suffix,
        aspectRatio: aspectRatio,
        fit: fit,
        useNaturalAspectRatio: useNaturalAspectRatio,
      );
    },
  );
}

class _ImagePreviewSheet extends StatefulWidget {
  const _ImagePreviewSheet({
    required this.url,
    required this.title,
    required this.suffix,
    required this.aspectRatio,
    required this.fit,
    required this.useNaturalAspectRatio,
  });

  final String? url;
  final String title;
  final String suffix;
  final double aspectRatio;
  final BoxFit fit;
  final bool useNaturalAspectRatio;

  @override
  State<_ImagePreviewSheet> createState() => _ImagePreviewSheetState();
}

class _ImagePreviewSheetState extends State<_ImagePreviewSheet> {
  bool _saving = false;
  bool _isError = false;
  String? _status;
  double? _naturalAspectRatio;
  bool _probeStarted = false;
  ImageStream? _probeStream;
  ImageStreamListener? _probeListener;

  bool get _hasUrl => widget.url != null && widget.url!.trim().isNotEmpty;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _probeNaturalAspectRatio();
  }

  @override
  void dispose() {
    final ImageStream? stream = _probeStream;
    final ImageStreamListener? listener = _probeListener;
    if (stream != null && listener != null) {
      stream.removeListener(listener);
    }
    super.dispose();
  }

  void _probeNaturalAspectRatio() {
    if (_probeStarted || !widget.useNaturalAspectRatio || !_hasUrl) {
      return;
    }
    _probeStarted = true;
    final String url = widget.url!.trim();
    final ImageProvider<Object> provider = ResizeImage(
      CachedNetworkImageProvider(
        url,
        headers: {'User-Agent': activeNetworkSettings.resolvedUserAgent},
      ),
      width: 1080,
    );
    final ImageStream stream = provider.resolve(
      createLocalImageConfiguration(context),
    );
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        stream.removeListener(listener);
        _probeStream = null;
        _probeListener = null;
        final double imageWidth = info.image.width.toDouble();
        final double imageHeight = info.image.height.toDouble();
        if (imageWidth <= 0 || imageHeight <= 0) {
          return;
        }
        final double ratio = imageWidth / imageHeight;
        if (synchronousCall) {
          _naturalAspectRatio = ratio;
          return;
        }
        if (!mounted) {
          return;
        }
        setState(() => _naturalAspectRatio = ratio);
      },
      onError: (Object error, StackTrace? stackTrace) {
        stream.removeListener(listener);
        _probeStream = null;
        _probeListener = null;
      },
    );
    _probeStream = stream;
    _probeListener = listener;
    stream.addListener(listener);
  }

  Future<void> _save() async {
    final String? url = widget.url?.trim();
    if (_saving || url == null || url.isEmpty) {
      return;
    }
    setState(() {
      _saving = true;
      _status = null;
      _isError = false;
    });
    try {
      await saveRemoteImageToGallery(
        url: url,
        title: widget.title,
        suffix: widget.suffix,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _status = 'Saved to gallery';
        _isError = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _status = 'Could not save image: ${describeAppError(error)}';
        _isError = true;
      });
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Size size = MediaQuery.sizeOf(context);
    final double maxWidth = size.width - 48;
    final double maxHeight = size.height * 0.58;
    double width = maxWidth;
    final double aspectRatio = _naturalAspectRatio ?? widget.aspectRatio;
    double height = width / aspectRatio;
    if (height > maxHeight) {
      height = maxHeight;
      width = height * aspectRatio;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: width,
            height: height,
            child: MediaImage(
              url: widget.url,
              fit: widget.fit,
              memCacheWidth: 1080,
              borderRadius: SuhamaRadii.xl,
            ),
          ),
          const SizedBox(height: SuhamaSpacing.lg),
          FilledButton.icon(
            onPressed: _saving || !_hasUrl ? null : _save,
            icon: AnimatedSwitcher(
              duration: SuhamaMotion.label,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _detailFadeScaleTransition,
              child: _saving
                  ? const SizedBox(
                      key: ValueKey<String>('gallery-saving'),
                      width: 18,
                      height: 18,
                      child: ExpressiveLoader(),
                    )
                  : const Icon(
                      Icons.download_rounded,
                      key: ValueKey<String>('gallery-idle'),
                      size: 20,
                    ),
            ),
            label: const Text('Save to gallery'),
          ),
          AnimatedSize(
            duration: SuhamaMotion.medium,
            curve: SuhamaMotion.enter,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: SuhamaMotion.fast,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _detailFadeScaleTransition,
              child: _status == null
                  ? const SizedBox.shrink(
                      key: ValueKey<String>('gallery-status-hidden'),
                    )
                  : Padding(
                      key: ValueKey<String>('$_status-$_isError'),
                      padding: const EdgeInsets.only(top: SuhamaSpacing.sm),
                      child: Text(
                        _status!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: _isError
                              ? scheme.error
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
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
      clipBehavior: Clip.hardEdge,
      children: [
        if (banner != null && banner.isNotEmpty)
          MediaImage(url: banner, fit: BoxFit.cover, memCacheWidth: 1080)
        else
          Container(color: scheme.surfaceContainerHighest),
        Positioned(
          left: -1,
          top: -1,
          right: -1,
          bottom: -1,
          child: DecoratedBox(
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
        ),
        Positioned.fill(
          child: Tooltip(
            message: 'View banner',
            child: Semantics(
              button: true,
              label: 'View banner',
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: const ValueKey('detail_banner'),
                  onTap: () => _showBannerSheet(context, summary),
                  child: const SizedBox.expand(),
                ),
              ),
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
      chips.add('$units ${summary.domain.unitShortFor(summary.provider)}');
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
    this.showPrimary = true,
  });

  final MediaSummary summary;
  final String? trailerUrl;
  final VoidCallback onPrimaryTap;
  final VoidCallback? onTrailerTap;
  final bool showPrimary;

  @override
  Widget build(BuildContext context) {
    final bool isVideo = summary.domain.medium == MediaMedium.video;
    final bool hasTrailer = trailerUrl != null && trailerUrl!.isNotEmpty;
    if (!showPrimary && !hasTrailer) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Row(
        children: [
          if (showPrimary)
            Expanded(
              child: FilledButton.icon(
                onPressed: onPrimaryTap,
                icon: Icon(
                  isVideo ? Icons.play_arrow_rounded : Icons.menu_book_rounded,
                ),
                label: Text(summary.domain.actionLabel),
              ),
            )
          else
            const Spacer(),
          AnimatedSize(
            duration: SuhamaMotion.medium,
            curve: SuhamaMotion.enter,
            alignment: Alignment.centerRight,
            child: AnimatedSwitcher(
              duration: SuhamaMotion.fast,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _detailFadeScaleTransition,
              child: hasTrailer
                  ? Row(
                      key: const ValueKey<String>('trailer-visible'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showPrimary) const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: onTrailerTap,
                          icon: const Icon(
                            Icons.smart_display_outlined,
                            size: 20,
                          ),
                          label: const Text('Trailer'),
                        ),
                      ],
                    )
                  : const SizedBox.shrink(
                      key: ValueKey<String>('trailer-hidden'),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailWidePane extends StatelessWidget {
  const _DetailWidePane({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            SuhamaSpacing.lg,
            SuhamaSpacing.md,
            SuhamaSpacing.lg,
            SuhamaSpacing.xs,
          ),
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(child: child),
      ],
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
