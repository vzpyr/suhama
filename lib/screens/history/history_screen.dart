import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/enums.dart';
import '../../core/formatters.dart';
import '../../core/network.dart';
import '../../history/history_models.dart';
import '../../history/history_providers.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/media_image.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_adaptive.dart';
import '../detail/detail_screen.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _selectedIndex = 0;
  int _slideDirection = 1;

  MediaDomain? get _domain =>
      _selectedIndex == 0 ? null : MediaDomain.values[_selectedIndex - 1];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: MediaDomain.values.length + 1,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _confirmClear(List<HistoryEntry> entries) async {
    if (entries.isEmpty) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Clear history?'),
          content: const Text(
            'This removes every opened title from history. This action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.error,
                foregroundColor: Theme.of(dialogContext).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Clear'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await ref.read(historyProvider.notifier).clear();
  }

  void _openEntry(HistoryEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetailScreen(summary: entry.toMediaSummary()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AsyncValue<List<HistoryEntry>> historyAsync = ref.watch(
      historyProvider,
    );
    final List<HistoryEntry> allEntries = historyAsync.value ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          IconButton(
            tooltip: 'Clear history',
            onPressed: allEntries.isEmpty
                ? null
                : () => _confirmClear(allEntries),
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
          const SizedBox(width: SuhamaSpacing.xs),
        ],
      ),
      body: SuhamaAdaptiveContent(
        maxWidth: SuhamaSizes.narrowContentMaxWidth,
        child: ListView(
          padding: const EdgeInsets.only(bottom: SuhamaSpacing.xxxl),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SuhamaSpacing.lg,
                SuhamaSpacing.xs,
                SuhamaSpacing.lg,
                SuhamaSpacing.md,
              ),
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
                    const Tab(text: 'All'),
                    for (final MediaDomain domain in MediaDomain.values)
                      Tab(text: domain.label),
                  ],
                  onTap: (int index) {
                    if (index == _selectedIndex) {
                      return;
                    }
                    HapticFeedback.selectionClick();
                    setState(() {
                      _slideDirection = index > _selectedIndex ? 1 : -1;
                      _selectedIndex = index;
                    });
                  },
                ),
              ),
            ),
            AnimatedSwitcher(
              duration: SuhamaMotion.slide,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              layoutBuilder:
                  (Widget? currentChild, List<Widget> previousChildren) =>
                      Stack(
                        alignment: Alignment.topCenter,
                        children: [...previousChildren, ?currentChild],
                      ),
              transitionBuilder: (Widget child, Animation<double> animation) {
                final Animation<Offset> slide = Tween<Offset>(
                  begin: Offset(0.14 * _slideDirection, 0),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: slide, child: child),
                );
              },
              child: KeyedSubtree(
                key: ValueKey<String>(_domain?.name ?? 'all'),
                child: _buildContent(context, historyAsync, allEntries),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stateView(Widget child) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.55,
      child: child,
    );
  }

  Widget _buildContent(
    BuildContext context,
    AsyncValue<List<HistoryEntry>> historyAsync,
    List<HistoryEntry> allEntries,
  ) {
    if (historyAsync.isLoading && !historyAsync.hasValue) {
      return _stateView(const LoadingStateView(message: 'Loading history'));
    }
    if (historyAsync.hasError && !historyAsync.hasValue) {
      return _stateView(
        ErrorStateView(
          title: 'Could not load history',
          message: describeAppError(historyAsync.error!),
          onRetry: () => ref.invalidate(historyProvider),
        ),
      );
    }
    final MediaDomain? domain = _domain;
    final List<HistoryEntry> entries = domain == null
        ? allEntries
        : allEntries
              .where((HistoryEntry entry) => entry.domain == domain)
              .toList(growable: false);
    if (allEntries.isEmpty) {
      return _stateView(
        const EmptyStateView(
          icon: Icons.history_rounded,
          title: 'No history yet',
          subtitle: 'Titles you open appear here',
        ),
      );
    }
    if (entries.isEmpty) {
      return _stateView(
        EmptyStateView(
          icon: Icons.history_rounded,
          title: 'No opened titles',
          subtitle: 'Nothing opened in ${domain!.label} yet',
        ),
      );
    }
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        SuhamaSpacing.lg,
        0,
        SuhamaSpacing.lg,
        SuhamaSpacing.sm,
      ),
      itemCount: entries.length,
      itemBuilder: (BuildContext context, int index) {
        final HistoryEntry entry = entries[index];
        return Padding(
          padding: EdgeInsets.only(
            bottom: index == entries.length - 1 ? 0 : 12,
          ),
          child: _HistoryTile(entry: entry, onTap: () => _openEntry(entry)),
        );
      },
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry, required this.onTap});

  final HistoryEntry entry;
  final VoidCallback onTap;

  String _subtitleText() {
    final List<String> parts = [entry.domain.label];
    if (entry.year != null && entry.year! > 0) {
      parts.add('${entry.year}');
    }
    if (entry.format != null && entry.format!.trim().isNotEmpty) {
      parts.add(AppFormatters.humanizeEnum(entry.format!));
    }
    return parts.join(' · ');
  }

  String _openedAtText() {
    final DateTime local = entry.openedAt.toLocal();
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime day = DateTime(local.year, local.month, local.day);
    final String time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    final int deltaDays = today.difference(day).inDays;
    if (deltaDays == 0) {
      return 'Today, $time';
    }
    if (deltaDays == 1) {
      return 'Yesterday, $time';
    }
    return '${AppFormatters.date(local)}, $time';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.xl,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                width: 54,
                height: 78,
                child: MediaImage(
                  url: entry.coverUrl,
                  width: 54,
                  height: 78,
                  memCacheWidth: 162,
                  borderRadius: SuhamaRadii.md,
                ),
              ),
              const SizedBox(width: SuhamaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _subtitleText(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: SuhamaSpacing.sm),
              Text(
                _openedAtText(),
                textAlign: TextAlign.right,
                style: text.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
