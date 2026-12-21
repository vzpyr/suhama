import 'package:material_ui/material_ui.dart';

import '../theme/tsuzuri_tokens.dart';

class TsuzuriTabHeader extends StatelessWidget {
  const TsuzuriTabHeader({
    super.key,
    required this.onOpenHistory,
    required this.onOpenSources,
    required this.onOpenSettings,
  });

  final VoidCallback onOpenHistory;
  final VoidCallback onOpenSources;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      floating: true,
      snap: true,
      titleSpacing: TsuzuriSpacing.lg,
      toolbarHeight: TsuzuriSizes.headerHeight,
      title: const Text('Tsuzuri'),
      actions: [
        IconButton(
          tooltip: 'History',
          onPressed: onOpenHistory,
          icon: const Icon(Icons.history_rounded),
        ),
        IconButton(
          tooltip: 'Sources',
          onPressed: onOpenSources,
          icon: const Icon(Icons.extension_outlined),
        ),
        IconButton(
          tooltip: 'Settings',
          onPressed: onOpenSettings,
          icon: const Icon(Icons.settings_outlined),
        ),
        const SizedBox(width: TsuzuriSpacing.xs),
      ],
    );
  }
}
