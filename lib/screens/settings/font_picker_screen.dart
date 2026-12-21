import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/network.dart';
import '../../theme/app_theme.dart';
import '../../theme/custom_font.dart';
import '../../theme/tsuzuri_tokens.dart';
import '../../widgets/state_views.dart';
import '../../widgets/tsuzuri_search_field.dart';
import 'settings_widgets.dart';

class FontPickerScreen extends ConsumerStatefulWidget {
  const FontPickerScreen({super.key});

  @override
  ConsumerState<FontPickerScreen> createState() => _FontPickerScreenState();
}

class _FontPickerScreenState extends ConsumerState<FontPickerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _query = '';
  String? _loadingFontId;

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    setState(() => _query = raw.trim().toLowerCase());
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  Future<void> _selectDefault() async {
    if (_loadingFontId != null) {
      return;
    }
    HapticFeedback.selectionClick();
    await ref
        .read(themeSettingsProvider.notifier)
        .setCustomFont('', ThemeSettings.defaultFontName);
  }

  Future<void> _selectFont(BunnyFontInfo font) async {
    if (_loadingFontId != null) {
      return;
    }
    final ThemeSettings current = ref.read(themeSettingsProvider);
    if (current.fontId == font.id) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _loadingFontId = font.id);
    try {
      await ref.read(customFontServiceProvider).loadFont(font.id);
      if (!mounted) {
        return;
      }
      await ref
          .read(themeSettingsProvider.notifier)
          .setCustomFont(font.id, font.name);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not load ${font.name}: ${describeDioError(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loadingFontId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final ThemeSettings settings = ref.watch(themeSettingsProvider);
    final AsyncValue<List<BunnyFontInfo>> fontsAsync = ref.watch(
      bunnyFontsProvider,
    );
    final bool isDefaultSelected = settings.fontId.isEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Font')),
      body: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                TsuzuriSpacing.lg,
                TsuzuriSpacing.xs,
                TsuzuriSpacing.lg,
                TsuzuriSpacing.md,
              ),
              child: TsuzuriSearchField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                hintText: 'Search Bunny Fonts',
                onChanged: _onQueryChanged,
                onSubmitted: _onQueryChanged,
                onClear: _clearSearch,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: TsuzuriSpacing.lg,
              ),
              child: Column(
                children: [
                  const SettingsSectionHeader(title: 'Built-in'),
                  SettingsGroup(
                    children: [
                      SettingsRow(
                        icon: Icons.text_fields_rounded,
                        title: 'Default font',
                        subtitle: ThemeSettings.defaultFontName,
                        trailing: isDefaultSelected
                            ? Icon(Icons.check_rounded, color: scheme.primary)
                            : null,
                        onTap: _loadingFontId != null ? null : _selectDefault,
                      ),
                    ],
                  ),
                  const SizedBox(height: TsuzuriSpacing.xxl),
                  const SettingsSectionHeader(title: 'Bunny Fonts'),
                ],
              ),
            ),
          ),
          fontsAsync.when(
            loading: () => const SliverFillRemaining(
              hasScrollBody: false,
              child: LoadingStateView(message: 'Loading fonts'),
            ),
            error: (Object error, StackTrace stackTrace) => SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorStateView(
                message: 'Could not load fonts: $error',
                onRetry: () => ref.invalidate(bunnyFontsProvider),
              ),
            ),
            data: (List<BunnyFontInfo> fonts) {
              final List<BunnyFontInfo> filtered = _query.isEmpty
                  ? fonts
                  : fonts
                        .where(
                          (BunnyFontInfo font) =>
                              font.name.toLowerCase().contains(_query) ||
                              font.id.toLowerCase().contains(_query),
                        )
                        .toList(growable: false);
              if (filtered.isEmpty) {
                return const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyStateView(
                    icon: Icons.search_off_rounded,
                    title: 'No fonts found',
                    subtitle: 'Try another search.',
                  ),
                );
              }
              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  TsuzuriSpacing.lg,
                  0,
                  TsuzuriSpacing.lg,
                  TsuzuriSpacing.xxxl,
                ),
                sliver: SliverList.builder(
                  itemCount: filtered.length,
                  itemBuilder: (BuildContext context, int index) {
                    final BunnyFontInfo font = filtered[index];
                    final bool selected = settings.fontId == font.id;
                    final bool loading = _loadingFontId == font.id;
                    final String category = font.category.trim().isEmpty
                        ? ''
                        : AppFormatters.sentenceCase(
                            font.category.replaceAll('-', ' '),
                          );
                    return Padding(
                      padding: EdgeInsets.only(
                        bottom: index == filtered.length - 1
                            ? 0
                            : TsuzuriSpacing.sm,
                      ),
                      child: Material(
                        color: scheme.surfaceContainerLow,
                        borderRadius: TsuzuriRadii.xl,
                        clipBehavior: Clip.antiAlias,
                        child: SettingsRow(
                          icon: Icons.font_download_outlined,
                          title: font.name,
                          subtitle: category.isEmpty ? null : category,
                          trailing: loading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : selected
                              ? Icon(Icons.check_rounded, color: scheme.primary)
                              : null,
                          onTap: _loadingFontId != null
                              ? null
                              : () => _selectFont(font),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
