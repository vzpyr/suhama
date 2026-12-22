import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../theme/suhama_tokens.dart';
import 'suhama_logo.dart';

class SuhamaTabHeader extends StatelessWidget {
  const SuhamaTabHeader({
    super.key,
    required this.onOpenHistory,
    required this.onOpenExtensions,
    required this.onOpenSettings,
  });

  final VoidCallback onOpenHistory;
  final VoidCallback onOpenExtensions;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      floating: true,
      snap: true,
      titleSpacing: SuhamaSpacing.lg,
      toolbarHeight: SuhamaSizes.headerHeight,
      title: Semantics(
        header: true,
        label: AppConfig.appName,
        child: const SuhamaLogoPill(),
      ),
      actions: [
        IconButton(
          tooltip: 'History',
          onPressed: onOpenHistory,
          icon: const Icon(Icons.history_rounded),
        ),
        IconButton(
          tooltip: 'Extensions',
          onPressed: onOpenExtensions,
          icon: const Icon(Icons.extension_outlined),
        ),
        IconButton(
          tooltip: 'Settings',
          onPressed: onOpenSettings,
          icon: const Icon(Icons.settings_outlined),
        ),
        const SizedBox(width: SuhamaSpacing.xs),
      ],
    );
  }
}
