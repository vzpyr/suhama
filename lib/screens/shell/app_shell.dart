import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/enums.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/suhama_adaptive.dart';
import '../browse/browse_screen.dart';
import '../history/history_screen.dart';
import '../library/library_screen.dart';
import '../settings/settings_screen.dart';
import '../extensions/extensions_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  late final PageController _pageController;
  late final List<GlobalKey<BrowseScreenState>> _browseKeys;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _browseKeys = List<GlobalKey<BrowseScreenState>>.generate(
      MediaDomain.values.length,
      (_) => GlobalKey<BrowseScreenState>(),
    );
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

  void _openExtensions() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const ExtensionsScreen()));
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
      duration: SuhamaMotion.slide,
      curve: SuhamaMotion.enter,
    );
  }

  void _focusSearch() {
    if (_selectedIndex >= MediaDomain.values.length) {
      return;
    }
    _browseKeys[_selectedIndex].currentState?.focusSearch();
  }

  Map<ShortcutActivator, VoidCallback> _shortcutBindings() {
    final Map<ShortcutActivator, VoidCallback> bindings = {};
    for (int i = 0; i < MediaDomain.values.length + 1; i++) {
      final LogicalKeyboardKey digit = switch (i) {
        0 => LogicalKeyboardKey.digit1,
        1 => LogicalKeyboardKey.digit2,
        2 => LogicalKeyboardKey.digit3,
        3 => LogicalKeyboardKey.digit4,
        _ => LogicalKeyboardKey.digit5,
      };
      bindings[SingleActivator(digit, control: true)] = () => _selectTab(i);
      bindings[SingleActivator(digit, meta: true)] = () => _selectTab(i);
    }
    bindings[const SingleActivator(LogicalKeyboardKey.keyF, control: true)] =
        _focusSearch;
    bindings[const SingleActivator(LogicalKeyboardKey.keyF, meta: true)] =
        _focusSearch;
    bindings[const SingleActivator(LogicalKeyboardKey.comma, control: true)] =
        _openSettings;
    bindings[const SingleActivator(LogicalKeyboardKey.comma, meta: true)] =
        _openSettings;
    return bindings;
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
      MediaDomain.books =>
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

    final Widget pageView = PageView(
      controller: _pageController,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (int index = 0; index < MediaDomain.values.length; index++)
          _KeepAlivePage(
            active: index == _selectedIndex,
            child: BrowseScreen(
              key: _browseKeys[index],
              domain: MediaDomain.values[index],
              active: index == _selectedIndex,
              onOpenHistory: _openHistory,
              onOpenExtensions: _openExtensions,
              onOpenSettings: _openSettings,
            ),
          ),
        _KeepAlivePage(
          active: _selectedIndex == MediaDomain.values.length,
          child: LibraryScreen(
            onOpenHistory: _openHistory,
            onOpenExtensions: _openExtensions,
            onOpenSettings: _openSettings,
          ),
        ),
      ],
    );

    final Widget shell;
    if (suhamaIsWide(context)) {
      shell = Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AnimatedSideNavRail(
              key: const ValueKey<String>('side_nav_rail'),
              selectedIndex: _selectedIndex,
              destinations: destinations,
              onSelected: _selectTab,
            ),
            Expanded(child: pageView),
          ],
        ),
      );
    } else {
      shell = Scaffold(
        body: pageView,
        bottomNavigationBar: _AnimatedBottomNavBar(
          key: const ValueKey<String>('bottom_nav_bar'),
          selectedIndex: _selectedIndex,
          destinations: destinations,
          onSelected: _selectTab,
        ),
      );
    }

    return CallbackShortcuts(
      bindings: _shortcutBindings(),
      child: Focus(autofocus: true, child: shell),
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

class _AnimatedSideNavRail extends StatelessWidget {
  const _AnimatedSideNavRail({
    super.key,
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
    const double itemHeight = SuhamaSizes.railItemHeight;
    const double pillWidth = SuhamaSizes.railPillWidth;
    const double pillHeight = SuhamaSizes.railPillHeight;
    final double pillTop =
        safeIndex * itemHeight + (itemHeight - pillHeight) / 2;
    final double pillLeft = (SuhamaSizes.railWidth - pillWidth) / 2;

    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: SuhamaSizes.railWidth,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: SuhamaSpacing.lg),
            child: SizedBox(
              width: SuhamaSizes.railWidth,
              height: itemHeight * destinations.length,
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: SuhamaMotion.nav,
                    curve: SuhamaMotion.enter,
                    top: pillTop,
                    left: pillLeft,
                    width: pillWidth,
                    height: pillHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: SuhamaRadii.xl,
                      ),
                    ),
                  ),
                  Column(
                    children: [
                      for (int i = 0; i < destinations.length; i++)
                        SizedBox(
                          width: SuhamaSizes.railWidth,
                          height: itemHeight,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: SuhamaSpacing.sm,
                              vertical: SuhamaSpacing.xs,
                            ),
                            child: Semantics(
                              button: true,
                              selected: i == safeIndex,
                              child: Material(
                                type: MaterialType.transparency,
                                child: InkWell(
                                  borderRadius: SuhamaRadii.xl,
                                  onTap: () => onSelected(i),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: pillWidth,
                                        height: SuhamaSizes.navPillHeight,
                                        child: AnimatedSwitcher(
                                          duration: SuhamaMotion.label,
                                          switchInCurve: SuhamaMotion.enter,
                                          switchOutCurve: SuhamaMotion.exit,
                                          child: Icon(
                                            i == safeIndex
                                                ? destinations[i].selectedIcon
                                                : destinations[i].icon,
                                            key: ValueKey<bool>(i == safeIndex),
                                            size: SuhamaSizes.navIcon,
                                            color: i == safeIndex
                                                ? scheme.onSecondaryContainer
                                                : scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: SuhamaSpacing.xs),
                                      SizedBox(
                                        width: pillWidth,
                                        child: AnimatedDefaultTextStyle(
                                          duration: SuhamaMotion.label,
                                          curve: SuhamaMotion.enter,
                                          style: text.labelMedium!.copyWith(
                                            fontWeight: i == safeIndex
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: i == safeIndex
                                                ? scheme.onSecondaryContainer
                                                : scheme.onSurfaceVariant,
                                          ),
                                          child: Text(
                                            destinations[i].label,
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnimatedBottomNavBar extends StatelessWidget {
  const _AnimatedBottomNavBar({
    super.key,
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
          height: SuhamaSizes.navHeight,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double itemWidth =
                  constraints.maxWidth / destinations.length;
              const double pillWidth = SuhamaSizes.navPillWidth;
              const double pillHeight = SuhamaSizes.navPillHeight;
              final double pillLeft =
                  safeIndex * itemWidth + (itemWidth - pillWidth) / 2;

              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: SuhamaMotion.nav,
                    curve: SuhamaMotion.enter,
                    left: pillLeft,
                    top: 11,
                    width: pillWidth,
                    height: pillHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: SuhamaRadii.pill,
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
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                borderRadius: SuhamaRadii.xl,
                                onTap: () => onSelected(i),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: pillWidth,
                                      height: pillHeight,
                                      child: AnimatedSwitcher(
                                        duration: SuhamaMotion.label,
                                        switchInCurve: SuhamaMotion.enter,
                                        switchOutCurve: SuhamaMotion.exit,
                                        child: Icon(
                                          i == safeIndex
                                              ? destinations[i].selectedIcon
                                              : destinations[i].icon,
                                          key: ValueKey<bool>(i == safeIndex),
                                          size: SuhamaSizes.navIcon,
                                          color: i == safeIndex
                                              ? scheme.onSecondaryContainer
                                              : scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: SuhamaSpacing.xs),
                                    AnimatedDefaultTextStyle(
                                      duration: SuhamaMotion.label,
                                      curve: SuhamaMotion.enter,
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
