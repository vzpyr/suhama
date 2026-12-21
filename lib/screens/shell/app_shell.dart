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
      duration: Durations.medium2,
      curve: Easing.emphasizedDecelerate,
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
        destinations: [
          for (final MediaDomain domain in MediaDomain.values)
            NavigationDestination(
              icon: Icon(_iconFor(domain, selected: false)),
              selectedIcon: Icon(_iconFor(domain, selected: true)),
              label: domain.label,
            ),
          const NavigationDestination(
            icon: Icon(Icons.bookmark_border_rounded),
            selectedIcon: Icon(Icons.bookmark_rounded),
            label: 'Library',
          ),
        ],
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
