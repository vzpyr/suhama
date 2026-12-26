import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/models.dart';
import '../core/navigation.dart';
import '../theme/suhama_scroll.dart';
import '../theme/suhama_tokens.dart';
import 'media_image.dart';

class HeroBannerCarousel extends StatefulWidget {
  const HeroBannerCarousel({
    super.key,
    required this.items,
    required this.onItemTap,
    this.active = true,
  });

  final List<MediaSummary> items;
  final ValueChanged<MediaSummary> onItemTap;
  final bool active;

  @override
  State<HeroBannerCarousel> createState() => _HeroBannerCarouselState();
}

class _HeroBannerCarouselState extends State<HeroBannerCarousel>
    with SingleTickerProviderStateMixin, RouteAware {
  late final PageController _controller;
  late final AnimationController _storyController;
  int _currentIndex = 0;
  int _currentPage = 0;
  bool _pointerDown = false;
  bool _routeCurrent = true;
  ModalRoute<void>? _subscribedRoute;

  @override
  void initState() {
    super.initState();
    final int count = widget.items.take(6).length;
    _currentPage = count > 0 ? count * 1000 : 0;
    _controller = PageController(initialPage: _currentPage);
    _storyController = AnimationController(
      vsync: this,
      duration: SuhamaMotion.story,
    )..addStatusListener(_handleStoryStatus);
    if (widget.active) {
      _storyController.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ModalRoute<void>? route = ModalRoute.of(context);
    if (route == _subscribedRoute) {
      return;
    }
    if (_subscribedRoute != null) {
      appRouteObserver.unsubscribe(this);
    }
    _subscribedRoute = route;
    if (route != null) {
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didUpdateWidget(HeroBannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      if (widget.active) {
        _syncStory();
      } else {
        _pauseStoryForInactive();
      }
    }
  }

  @override
  void didPush() {
    _routeCurrent = true;
    _syncStory();
  }

  @override
  void didPopNext() {
    _routeCurrent = true;
    _syncStory();
  }

  @override
  void didPushNext() {
    _routeCurrent = false;
    _pauseStoryForInactive();
  }

  @override
  void didPop() {
    _routeCurrent = false;
    _pauseStoryForInactive();
  }

  void _syncStory() {
    final bool shouldRun = widget.active && _routeCurrent && !_pointerDown;
    if (!shouldRun) {
      _storyController.stop();
      return;
    }
    if (_storyController.value >= 1) {
      _storyController.stop();
      _storyController.value = 0;
    }
    if (!_storyController.isAnimating) {
      _storyController.forward();
    }
  }

  void _pauseStoryForInactive() {
    _storyController.stop();
    if (_controller.hasClients &&
        _controller.position.isScrollingNotifier.value) {
      _controller.jumpTo(_currentPage.toDouble());
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _storyController.removeStatusListener(_handleStoryStatus);
    _storyController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleStoryStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted || !widget.active) {
      return;
    }
    final int count = widget.items.take(6).length;
    if (count <= 1) {
      _storyController.forward(from: 0);
      return;
    }
    final int currentPage = _controller.hasClients
        ? (_controller.page?.round() ?? _currentPage)
        : _currentPage;
    _controller.animateToPage(
      currentPage + 1,
      duration: SuhamaMotion.slide,
      curve: SuhamaMotion.enter,
    );
  }

  void _pauseStory(PointerDownEvent event) {
    _pointerDown = true;
    _storyController.stop();
  }

  void _resumeStory(PointerEvent event) {
    _pointerDown = false;
    _syncStory();
  }

  void _handlePageChanged(int page) {
    final int count = widget.items.take(6).length;
    if (count == 0) {
      return;
    }
    setState(() {
      _currentPage = page;
      _currentIndex = page % count;
    });
    _storyController.stop();
    _storyController.value = 0;
    _syncStory();
  }

  @override
  Widget build(BuildContext context) {
    final List<MediaSummary> featured = widget.items.take(6).toList();
    if (featured.isEmpty) {
      return const SizedBox.shrink();
    }

    final int safeIndex = _currentIndex.clamp(0, featured.length - 1);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: SuhamaSpacing.lg),
          child: SizedBox(
            height: SuhamaSizes.heroHeight,
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _pauseStory,
              onPointerUp: _resumeStory,
              onPointerCancel: _resumeStory,
              child: PageView.builder(
                controller: _controller,
                physics: suhamaScrollPhysics(context),
                onPageChanged: _handlePageChanged,
                itemBuilder: (context, index) {
                  final MediaSummary item = featured[index % featured.length];
                  return AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      double delta = 0;
                      if (_controller.position.haveDimensions) {
                        final double page =
                            _controller.page ?? _currentPage.toDouble();
                        delta = (page - index).abs().clamp(0, 1);
                      } else {
                        delta = index == _currentPage ? 0 : 1;
                      }
                      final double scale = 1 - (delta * 0.055);
                      return Transform.scale(scale: scale, child: child);
                    },
                    child: _HeroBannerCard(
                      item: item,
                      activeIndex: safeIndex,
                      itemCount: featured.length,
                      progress: _storyController,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onItemTap(item);
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        if (featured.length > 1) ...[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List<Widget>.generate(featured.length, (index) {
              final bool active = index == safeIndex;
              return AnimatedContainer(
                duration: SuhamaMotion.medium,
                curve: SuhamaMotion.enter,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 24 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active
                      ? scheme.primary
                      : scheme.surfaceContainerHighest,
                  borderRadius: SuhamaRadii.pill,
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

class _HeroBannerCard extends StatelessWidget {
  const _HeroBannerCard({
    required this.item,
    required this.activeIndex,
    required this.itemCount,
    required this.progress,
    required this.onTap,
  });

  final MediaSummary item;
  final int activeIndex;
  final int itemCount;
  final Animation<double> progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextTheme textTheme = theme.textTheme;
    final String scoreText = AppFormatters.scoreOutOfTen(item.score);
    final String? rawFormat = item.format;
    final String formatLabel = rawFormat != null && rawFormat.trim().isNotEmpty
        ? AppFormatters.humanizeEnum(rawFormat)
        : '';
    final String overview = item.overview?.trim() ?? '';
    final IconData actionIcon = item.domain.medium == MediaMedium.video
        ? Icons.play_arrow_rounded
        : Icons.menu_book_rounded;

    return ClipRRect(
      borderRadius: SuhamaRadii.xxl,
      clipBehavior: Clip.antiAliasWithSaveLayer,
      child: Stack(
        fit: StackFit.expand,
        children: [
          MediaImage(
            url: item.bannerUrl ?? item.coverUrl,
            fit: BoxFit.cover,
            memCacheWidth: 1200,
          ),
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
                  stops: const [0, 0.34, 0.68, 1],
                  colors: [
                    SuhamaColors.scrim.withValues(alpha: 0.30),
                    SuhamaColors.scrim.withValues(alpha: 0.10),
                    SuhamaColors.scrim.withValues(alpha: 0.70),
                    SuhamaColors.scrim.withValues(alpha: 0.94),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: SuhamaSpacing.md,
            left: SuhamaSpacing.md,
            right: SuhamaSpacing.md,
            child: AnimatedBuilder(
              animation: progress,
              builder: (context, child) => _StoryProgress(
                activeIndex: activeIndex,
                itemCount: itemCount,
                progress: progress.value,
              ),
            ),
          ),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap, child: const SizedBox.expand()),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (formatLabel.isNotEmpty) _MetaPill(label: formatLabel),
                    if (item.year != null && item.year! > 0)
                      _MetaPill(label: '${item.year}'),
                    if (scoreText.isNotEmpty)
                      _MetaPill(
                        label: scoreText,
                        icon: Icons.star_rounded,
                        iconColor: SuhamaColors.rating,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.headlineSmall?.copyWith(
                    color: SuhamaColors.onMedia,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                  ),
                ),
                if (overview.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    overview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: SuhamaColors.onMedia.withValues(alpha: 0.84),
                      height: 1.38,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: onTap,
                      icon: Icon(actionIcon),
                      label: Text(item.domain.actionLabel),
                    ),
                    if (item.genres.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      Flexible(
                        child: _MetaPill(
                          label: AppFormatters.sentenceCase(item.genres.first),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StoryProgress extends StatelessWidget {
  const _StoryProgress({
    required this.activeIndex,
    required this.itemCount,
    required this.progress,
  });

  final int activeIndex;
  final int itemCount;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final double clamped = progress.clamp(0.0, 1.0);
    return Row(
      children: [
        for (int index = 0; index < itemCount; index++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: index == itemCount - 1 ? 0 : SuhamaSpacing.xs,
              ),
              child: ClipRRect(
                borderRadius: SuhamaRadii.pill,
                child: SizedBox(
                  height: SuhamaSizes.storyBarHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: SuhamaColors.onMedia.withValues(alpha: 0.28),
                      ),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: index < activeIndex
                            ? 1
                            : index == activeIndex
                            ? clamped
                            : 0,
                        child: const ColoredBox(color: SuhamaColors.onMedia),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label, this.icon, this.iconColor});

  final String label;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: SuhamaColors.onMedia.withValues(alpha: 0.16),
        borderRadius: SuhamaRadii.pill,
        border: Border.all(color: SuhamaColors.onMedia.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: iconColor ?? SuhamaColors.onMedia),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: SuhamaColors.onMedia,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
