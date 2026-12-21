import 'dart:ui' show SemanticsRole;

import 'package:flutter/physics.dart' show SpringSimulation;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/enums.dart';
import '../browse/browse_screen.dart';
import '../library/library_screen.dart';
import '../settings/settings_screen.dart';
import '../sources/sources_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _openSources() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SourcesScreen()));
  }

  void _openSettings() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _selectedIndex = index);
    _pageController.animateToPage(
      index,
      duration: Durations.medium4,
      curve: Curves.easeInOutCubicEmphasized,
    );
  }

  IconData _iconFor(MediaDomain domain, {required bool selected}) {
    return switch (domain) {
      MediaDomain.anime =>
        selected
            ? Icons.play_circle_rounded
            : Icons.play_circle_outline_rounded,
      MediaDomain.tv =>
        selected ? Icons.live_tv_rounded : Icons.live_tv_outlined,
      MediaDomain.manga =>
        selected ? Icons.auto_stories_rounded : Icons.auto_stories_outlined,
      MediaDomain.novels =>
        selected ? Icons.menu_book_rounded : Icons.menu_book_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final List<_NavDestinationData> destinations = [
      for (final MediaDomain domain in MediaDomain.values)
        _NavDestinationData(
          icon: _iconFor(domain, selected: false),
          selectedIcon: _iconFor(domain, selected: true),
          label: domain.label,
        ),
      const _NavDestinationData(
        icon: Icons.bookmark_border_rounded,
        selectedIcon: Icons.bookmark_rounded,
        label: 'Library',
      ),
    ];

    return Scaffold(
      body: PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (int i = 0; i < MediaDomain.values.length; i++)
            _KeepAlivePage(
              child: HeroMode(
                enabled: _selectedIndex == i,
                child: BrowseScreen(
                  domain: MediaDomain.values[i],
                  onOpenSources: _openSources,
                  onOpenSettings: _openSettings,
                ),
              ),
            ),
          _KeepAlivePage(
            child: HeroMode(
              enabled: _selectedIndex == MediaDomain.values.length,
              child: const LibraryScreen(),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _AnimatedBottomNavBar(
        selectedIndex: _selectedIndex,
        destinations: destinations,
        onSelected: _selectTab,
      ),
    );
  }
}

class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child});

  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _NavDestinationData {
  const _NavDestinationData({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class _AnimatedBottomNavBar extends StatefulWidget {
  const _AnimatedBottomNavBar({
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
  });

  final int selectedIndex;
  final List<_NavDestinationData> destinations;
  final ValueChanged<int> onSelected;

  @override
  State<_AnimatedBottomNavBar> createState() => _AnimatedBottomNavBarState();
}

class _AnimatedBottomNavBarState extends State<_AnimatedBottomNavBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _positionController;

  @override
  void initState() {
    super.initState();
    _positionController = AnimationController.unbounded(
      vsync: this,
      value: widget.selectedIndex.toDouble(),
    );
  }

  @override
  void didUpdateWidget(_AnimatedBottomNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _positionController.animateWith(
        _springSimulation(
          from: _positionController.value,
          to: widget.selectedIndex.toDouble(),
        ),
      );
    }
  }

  SpringSimulation _springSimulation({
    required double from,
    required double to,
  }) {
    return SpringSimulation(
      Springs.expressiveDefaultSpatial,
      from,
      to,
      _positionController.velocity,
    );
  }

  @override
  void dispose() {
    _positionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int count = widget.destinations.length;
    final int safeIndex = widget.selectedIndex.clamp(0, count - 1);

    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Semantics(
          role: SemanticsRole.tabBar,
          explicitChildNodes: true,
          container: true,
          child: SizedBox(
            height: 74,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double itemWidth = constraints.maxWidth / count;
                const double pillWidth = 64;
                const double pillHeight = 32;
                return Stack(
                  children: [
                    AnimatedBuilder(
                      animation: _positionController,
                      builder: (BuildContext context, Widget? child) {
                        final double position = _positionController.value
                            .clamp(0.0, (count - 1).toDouble())
                            .toDouble();
                        final double left =
                            position * itemWidth + (itemWidth - pillWidth) / 2;
                        return Positioned(
                          left: left,
                          top: 11,
                          width: pillWidth,
                          height: pillHeight,
                          child: child!,
                        );
                      },
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (int i = 0; i < count; i++)
                          Expanded(
                            child: _NavDestinationButton(
                              data: widget.destinations[i],
                              selected: i == safeIndex,
                              onTap: () => widget.onSelected(i),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NavDestinationButton extends StatefulWidget {
  const _NavDestinationButton({
    required this.data,
    required this.selected,
    required this.onTap,
  });

  final _NavDestinationData data;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavDestinationButton> createState() => _NavDestinationButtonState();
}

class _NavDestinationButtonState extends State<_NavDestinationButton> {
  final GlobalKey _iconKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return Semantics(
      role: SemanticsRole.tab,
      selected: widget.selected,
      label: widget.data.label,
      child: _DestinationInkResponse(
        iconKey: _iconKey,
        customBorder: const StadiumBorder(),
        containedInkWell: true,
        highlightColor: Colors.transparent,
        onTap: widget.onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              key: _iconKey,
              width: 64,
              height: 32,
              child: AnimatedSwitcher(
                duration: Durations.short4,
                switchInCurve: Easing.emphasizedDecelerate,
                switchOutCurve: Easing.emphasizedAccelerate,
                child: Icon(
                  widget.selected ? widget.data.selectedIcon : widget.data.icon,
                  key: ValueKey<bool>(widget.selected),
                  size: 24,
                  color: widget.selected
                      ? scheme.onSecondaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: Durations.short4,
              curve: Easing.emphasizedDecelerate,
              style:
                  text.labelMedium?.copyWith(
                    fontWeight: widget.selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: widget.selected
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                  ) ??
                  TextStyle(
                    fontSize: 12,
                    fontWeight: widget.selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: widget.selected
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                  ),
              child: Text(
                widget.data.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DestinationInkResponse extends InkResponse {
  const _DestinationInkResponse({
    required this.iconKey,
    super.customBorder,
    super.containedInkWell,
    super.highlightColor,
    super.onTap,
    super.child,
  });

  final GlobalKey iconKey;

  @override
  RectCallback? getRectCallback(RenderBox referenceBox) {
    return () {
      final RenderBox? iconBox =
          iconKey.currentContext?.findRenderObject() as RenderBox?;
      if (iconBox == null || !iconBox.hasSize) {
        return Rect.zero;
      }
      final Rect iconRect = iconBox.localToGlobal(Offset.zero) & iconBox.size;
      return referenceBox.globalToLocal(iconRect.topLeft) & iconBox.size;
    };
  }
}
