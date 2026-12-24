import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/network.dart';
import '../../theme/app_theme.dart';
import '../../players/text/text_reader_settings.dart';
import '../../theme/custom_font.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_search_field.dart';
import 'settings_widgets.dart';

enum FontPickerMode { app, reader }

class FontPickerScreen extends ConsumerStatefulWidget {
  const FontPickerScreen({
    super.key,
    this.mode = FontPickerMode.app,
    this.embedded = false,
  });

  final FontPickerMode mode;
  final bool embedded;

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

  bool get _isReader => widget.mode == FontPickerMode.reader;

  String _selectedFontId() {
    return _isReader
        ? ref.read(textReaderSettingsProvider).fontId
        : ref.read(themeSettingsProvider).fontId;
  }

  Future<void> _selectDefault() async {
    if (_loadingFontId != null) {
      return;
    }
    HapticFeedback.selectionClick();
    if (_isReader) {
      await ref.read(textReaderSettingsProvider.notifier).setFont('', '');
    } else {
      await ref
          .read(themeSettingsProvider.notifier)
          .setCustomFont('', ThemeSettings.defaultFontName);
    }
  }

  Future<void> _selectFont(BunnyFontInfo font) async {
    if (_loadingFontId != null) {
      return;
    }
    if (_selectedFontId() == font.id) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _loadingFontId = font.id);
    try {
      await ref.read(customFontServiceProvider).loadFont(font.id);
      if (!mounted) {
        return;
      }
      if (_isReader) {
        await ref
            .read(textReaderSettingsProvider.notifier)
            .setFont(font.id, font.name);
      } else {
        await ref
            .read(themeSettingsProvider.notifier)
            .setCustomFont(font.id, font.name);
      }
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
    final ThemeSettings appSettings = ref.watch(themeSettingsProvider);
    final TextReaderSettings readerSettings = ref.watch(
      textReaderSettingsProvider,
    );
    final String selectedFontId = _isReader
        ? readerSettings.fontId
        : appSettings.fontId;
    final String selectedFontName = _isReader
        ? readerSettings.fontName
        : appSettings.fontName;
    final bool isPrimarySelected = selectedFontId.isEmpty;
    final String primaryFontName = _isReader
        ? appSettings.fontName
        : ThemeSettings.defaultFontName;
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return SettingsPage(
      title: _isReader ? 'Reader font' : 'Font',
      embedded: widget.embedded,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                SuhamaSpacing.lg,
                SuhamaSpacing.xs,
                SuhamaSpacing.lg,
                SuhamaSpacing.md,
              ),
              child: SuhamaSearchField(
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
              padding: const EdgeInsets.symmetric(horizontal: SuhamaSpacing.lg),
              child: Column(
                children: [
                  SettingsSectionHeader(title: _isReader ? 'App' : 'Built-in'),
                  SettingsGroup(
                    children: [
                      SettingsRow(
                        icon: Icons.text_fields_rounded,
                        title: _isReader ? 'App font' : 'Default font',
                        subtitle: primaryFontName,
                        trailing: isPrimarySelected
                            ? Icon(Icons.check_rounded, color: scheme.primary)
                            : null,
                        onTap: _loadingFontId != null ? null : _selectDefault,
                      ),
                    ],
                  ),
                  if (selectedFontId.isNotEmpty) ...[
                    const SizedBox(height: SuhamaSpacing.xxl),
                    const SettingsSectionHeader(title: 'Current'),
                    _FontPreviewTile(
                      key: ValueKey<String>('current_$selectedFontId'),
                      font: BunnyFontInfo(
                        id: selectedFontId,
                        name: selectedFontName,
                        category: '',
                      ),
                      selected: true,
                      loading: _loadingFontId == selectedFontId,
                      onTap: () {},
                    ),
                  ],
                  if (_query.isNotEmpty) ...[
                    const SizedBox(height: SuhamaSpacing.xxl),
                    const SettingsSectionHeader(title: 'Results'),
                  ],
                ],
              ),
            ),
          ),
          if (_query.isNotEmpty)
            _FontResultsSliver(
              query: _query,
              selectedFontId: selectedFontId,
              loadingFontId: _loadingFontId,
              onSelect: _selectFont,
            ),
          const SliverToBoxAdapter(child: SizedBox(height: SuhamaSpacing.xxxl)),
        ],
      ),
    );
  }
}

class _FontResultsSliver extends ConsumerWidget {
  const _FontResultsSliver({
    required this.query,
    required this.selectedFontId,
    required this.loadingFontId,
    required this.onSelect,
  });

  final String query;
  final String selectedFontId;
  final String? loadingFontId;
  final ValueChanged<BunnyFontInfo> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<BunnyFontInfo>> fontsAsync = ref.watch(
      bunnyFontsProvider,
    );
    return fontsAsync.when(
      loading: () => const SliverFillRemaining(
        hasScrollBody: false,
        child: LoadingStateView(message: 'Loading fonts'),
      ),
      error: (Object error, StackTrace stackTrace) => SliverFillRemaining(
        hasScrollBody: false,
        child: ErrorStateView(
          title: 'Could not load fonts',
          message: describeAppError(error),
          onRetry: () => ref.invalidate(bunnyFontsProvider),
        ),
      ),
      data: (List<BunnyFontInfo> fonts) {
        final List<BunnyFontInfo> filtered = fonts
            .where(
              (BunnyFontInfo font) =>
                  font.name.toLowerCase().contains(query) ||
                  font.id.toLowerCase().contains(query),
            )
            .toList(growable: false);
        if (filtered.isEmpty) {
          return const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyStateView(
              icon: Icons.search_off_rounded,
              title: 'No fonts found',
              subtitle: 'Try another search',
            ),
          );
        }
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            SuhamaSpacing.lg,
            0,
            SuhamaSpacing.lg,
            SuhamaSpacing.xxxl,
          ),
          sliver: SliverList.builder(
            itemCount: filtered.length,
            itemBuilder: (BuildContext context, int index) {
              final BunnyFontInfo font = filtered[index];
              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == filtered.length - 1 ? 0 : SuhamaSpacing.sm,
                ),
                child: _FontPreviewTile(
                  key: ValueKey<String>(font.id),
                  font: font,
                  selected: selectedFontId == font.id,
                  loading: loadingFontId == font.id,
                  onTap: loadingFontId != null ? null : () => onSelect(font),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _FontPreviewTile extends ConsumerStatefulWidget {
  const _FontPreviewTile({
    super.key,
    required this.font,
    required this.selected,
    required this.loading,
    required this.onTap,
  });

  final BunnyFontInfo font;
  final bool selected;
  final bool loading;
  final VoidCallback? onTap;

  @override
  ConsumerState<_FontPreviewTile> createState() => _FontPreviewTileState();
}

class _FontPreviewTileState extends ConsumerState<_FontPreviewTile> {
  late final Future<void> _previewFuture;

  @override
  void initState() {
    super.initState();
    _previewFuture = ref
        .read(customFontServiceProvider)
        .loadPreview(widget.font.id);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _previewFuture,
      builder: (BuildContext context, AsyncSnapshot<void> snapshot) {
        final ThemeData base = Theme.of(context);
        final bool ready =
            snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError;
        final ThemeData effective = ready
            ? base.copyWith(
                textTheme: base.textTheme.apply(
                  fontFamily: bunnyPreviewFamilyKey(widget.font.id),
                ),
              )
            : base;
        final TextTheme text = effective.textTheme;
        final ColorScheme scheme = effective.colorScheme;
        final String category = widget.font.category.trim().isEmpty
            ? ''
            : AppFormatters.sentenceCase(
                widget.font.category.replaceAll('-', ' '),
              );
        return Theme(
          data: effective,
          child: Material(
            color: scheme.surfaceContainerLow,
            borderRadius: SuhamaRadii.xl,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  SuhamaSpacing.lg,
                  SuhamaSpacing.md,
                  SuhamaSpacing.lg,
                  SuhamaSpacing.md,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.font.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: SuhamaSpacing.xs),
                          Text(
                            'The quick brown fox jumps over the lazy dog',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyMedium,
                          ),
                          if (category.isNotEmpty) ...[
                            const SizedBox(height: SuhamaSpacing.xs),
                            Text(
                              category,
                              style: text.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    AnimatedSize(
                      duration: SuhamaMotion.label,
                      curve: SuhamaMotion.enter,
                      alignment: Alignment.centerRight,
                      child: AnimatedSwitcher(
                        duration: SuhamaMotion.label,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        child: widget.loading
                            ? const Padding(
                                key: ValueKey<String>('font-loading'),
                                padding: EdgeInsets.only(
                                  left: SuhamaSpacing.md,
                                ),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                ),
                              )
                            : widget.selected
                            ? Padding(
                                key: const ValueKey<String>('font-selected'),
                                padding: const EdgeInsets.only(
                                  left: SuhamaSpacing.md,
                                ),
                                child: Icon(
                                  Icons.check_rounded,
                                  color: scheme.primary,
                                ),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey<String>('font-idle'),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
