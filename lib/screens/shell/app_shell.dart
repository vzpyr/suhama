import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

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

  void _openSources() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SourcesScreen()));
  }

  void _openSettings() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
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
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          for (final MediaDomain domain in MediaDomain.values)
            BrowseScreen(
              domain: domain,
              onOpenSources: _openSources,
              onOpenSettings: _openSettings,
            ),
          const LibraryScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          if (index == _selectedIndex) {
            return;
          }
          HapticFeedback.selectionClick();
          setState(() => _selectedIndex = index);
        },
        destinations: [
          for (final MediaDomain domain in MediaDomain.values)
            NavigationDestination(
              icon: Icon(_iconFor(domain, selected: false)),
              selectedIcon: Icon(_iconFor(domain, selected: true)),
              label: domain.label,
              tooltip: '',
            ),
          const NavigationDestination(
            icon: Icon(Icons.bookmark_border_rounded),
            selectedIcon: Icon(Icons.bookmark_rounded),
            label: 'Library',
            tooltip: '',
          ),
        ],
      ),
    );
  }
}
