import 'package:material_ui/material_ui.dart';

import '../../core/enums.dart';
import '../../widgets/state_views.dart';

class SourcesScreen extends StatefulWidget {
  const SourcesScreen({super.key});

  @override
  State<SourcesScreen> createState() => _SourcesScreenState();
}

class _SourcesScreenState extends State<SourcesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: MediaDomain.values.length,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sources'),
        actions: [
          IconButton(
            tooltip: 'Add repository',
            icon: const Icon(Icons.add_rounded),
            onPressed: _showAddRepositoryDialog,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(62),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Container(
              height: 46,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(999),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: scheme.onSecondaryContainer,
                unselectedLabelColor: scheme.onSurfaceVariant,
                tabs: [
                  for (final MediaDomain domain in MediaDomain.values)
                    Tab(text: domain.label),
                ],
              ),
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          for (final MediaDomain domain in MediaDomain.values)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: EmptyStateView(
                icon: _iconForDomain(domain),
                title: domain.emptyExtensionsMessage,
                subtitle: _subtitleForDomain(domain),
                actionLabel: 'Add repository',
                onAction: _showAddRepositoryDialog,
              ),
            ),
        ],
      ),
    );
  }

  IconData _iconForDomain(MediaDomain domain) => switch (domain) {
    MediaDomain.anime => Icons.movie_filter_outlined,
    MediaDomain.tv => Icons.tv_outlined,
    MediaDomain.manga => Icons.menu_book_outlined,
    MediaDomain.novels => Icons.article_outlined,
  };

  String _subtitleForDomain(MediaDomain domain) => switch (domain) {
    MediaDomain.anime =>
      'QuickJS extension packages for anime attach here once installed.',
    MediaDomain.tv => 'QuickJS extension packages for TV and movies attach here once installed.',
    MediaDomain.manga =>
      'QuickJS extension packages for manga attach here once installed.',
    MediaDomain.novels =>
      'QuickJS extension packages for novels attach here once installed.',
  };

  Future<void> _showAddRepositoryDialog() async {
    final TextEditingController controller = TextEditingController();
    final bool? added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Add repository'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.url,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Repository URL',
              hintText: 'https://api.example.com',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (added == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Repository import is not wired yet')),
      );
    }
  }
}
