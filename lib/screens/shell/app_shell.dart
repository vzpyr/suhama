import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/enums.dart';
import '../../theme/tsuzuri_tokens.dart';
import '../browse/browse_screen.dart';
import '../history/history_screen.dart';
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

  void _openHistory() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const HistoryScreen()));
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
      duration: TsuzuriMotion.slide,
      curve: TsuzuriMotion.enter,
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
          for (int index = 0; index < MediaDomain.values.length; index++)
            _KeepAlivePage(
              active: index == _selectedIndex,
              child: BrowseScreen(
                domain: MediaDomain.values[index],
                active: index == _selectedIndex,
                onOpenHistory: _openHistory,
                onOpenSources: _openSources,
                onOpenSettings: _openSettings,
              ),
            ),
          _KeepAlivePage(
            active: _selectedIndex == MediaDomain.values.length,
            child: LibraryScreen(
              onOpenHistory: _openHistory,
              onOpenSources: _openSources,
              onOpenSettings: _openSettings,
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
  const _KeepAlivePage({required this.active, required this.child});

  final bool active;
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
    return TickerMode(enabled: widget.active, child: widget.child);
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

class _AnimatedBottomNavBar extends StatelessWidget {
  const _AnimatedBottomNavBar({
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
  });

  final int selectedIndex;
  final List<_NavDestinationData> destinations;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final int safeIndex = selectedIndex.clamp(0, destinations.length - 1);

    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: TsuzuriSizes.navHeight,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double itemWidth =
                  constraints.maxWidth / destinations.length;
              const double pillWidth = TsuzuriSizes.navPillWidth;
              const double pillHeight = TsuzuriSizes.navPillHeight;
              final double pillLeft =
                  safeIndex * itemWidth + (itemWidth - pillWidth) / 2;

              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: TsuzuriMotion.nav,
                    curve: TsuzuriMotion.enter,
                    left: pillLeft,
                    top: 11,
                    width: pillWidth,
                    height: pillHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: TsuzuriRadii.pill,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (int i = 0; i < destinations.length; i++)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: i == safeIndex,
                            label: destinations[i].label,
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                borderRadius: TsuzuriRadii.xl,
                                onTap: () => onSelected(i),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: pillWidth,
                                      height: pillHeight,
                                      child: AnimatedSwitcher(
                                        duration: TsuzuriMotion.label,
                                        switchInCurve: TsuzuriMotion.enter,
                                        switchOutCurve: TsuzuriMotion.exit,
                                        child: Icon(
                                          i == safeIndex
                                              ? destinations[i].selectedIcon
                                              : destinations[i].icon,
                                          key: ValueKey<bool>(i == safeIndex),
                                          size: TsuzuriSizes.navIcon,
                                          color: i == safeIndex
                                              ? scheme.onSecondaryContainer
                                              : scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: TsuzuriSpacing.xs),
                                    AnimatedDefaultTextStyle(
                                      duration: TsuzuriMotion.label,
                                      curve: TsuzuriMotion.enter,
                                      style: text.labelMedium!.copyWith(
                                        fontWeight: i == safeIndex
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: i == safeIndex
                                            ? scheme.onSurface
                                            : scheme.onSurfaceVariant,
                                      ),
                                      child: Text(
                                        destinations[i].label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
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
      ),
    );
  }
}
