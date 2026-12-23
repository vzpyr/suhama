import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../theme/custom_font.dart';
import '../../widgets/state_views.dart';
import 'text_page_model.dart';
import 'text_reader_panels.dart';
import 'text_reader_settings.dart';
import '../../theme/suhama_tokens.dart';

Widget _readerFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class TextReaderScreen extends ConsumerStatefulWidget {
  const TextReaderScreen({
    super.key,
    required this.title,
    required this.chapterLabel,
    this.sources = const [],
    this.initialSourceIndex = 0,
    this.initialPageIndex = 0,
    this.onProgressChanged,
  });

  final String title;
  final String chapterLabel;
  final List<ReaderTextSource> sources;
  final int initialSourceIndex;
  final int initialPageIndex;
  final void Function(int pageIndex, int pageCount)? onProgressChanged;

  @override
  ConsumerState<TextReaderScreen> createState() => _TextReaderScreenState();
}

class _TextReaderScreenState extends ConsumerState<TextReaderScreen> {
  late List<ReaderTextSource> _sources;
  late int _activeSourceIndex;
  bool _chromeVisible = true;
  int _currentPageIndex = 0;
  PageController _pageController = PageController();
  _PagedTextLayout? _layout;
  Object? _syncKey;

  ReaderTextSource? get _activeSource {
    if (_sources.isEmpty) {
      return null;
    }
    final int safeIndex = _activeSourceIndex.clamp(0, _sources.length - 1);
    return _sources[safeIndex];
  }

  String get _activeSourceLabel {
    if (_sources.isEmpty) {
      return widget.chapterLabel;
    }
    final int safeIndex = _activeSourceIndex.clamp(0, _sources.length - 1);
    final String label = _sources[safeIndex].label.trim();
    if (label.isEmpty) {
      return widget.chapterLabel;
    }
    return label;
  }

  @override
  void initState() {
    super.initState();
    _sources = List<ReaderTextSource>.from(widget.sources);
    _activeSourceIndex = _sources.isEmpty
        ? 0
        : widget.initialSourceIndex.clamp(0, _sources.length - 1);
    _currentPageIndex = widget.initialPageIndex < 0
        ? 0
        : widget.initialPageIndex;
    final TextReaderSettings initialSettings = ref.read(
      textReaderSettingsProvider,
    );
    WakelockPlus.toggle(enable: initialSettings.keepScreenOn);
  }

  void _emitProgress() {
    final int pageCount = _layout?.pages.length ?? 0;
    if (pageCount <= 0) {
      return;
    }
    widget.onProgressChanged?.call(
      _currentPageIndex.clamp(0, pageCount - 1),
      pageCount,
    );
  }

  @override
  void dispose() {
    _emitProgress();
    WakelockPlus.disable();
    _pageController.dispose();
    _layout?.dispose();
    super.dispose();
  }

  void _selectSource(int index) {
    if (index < 0 || index >= _sources.length) {
      return;
    }
    setState(() {
      _activeSourceIndex = index;
      _currentPageIndex = 0;
      _syncKey = null;
      _pageController.dispose();
      _pageController = PageController();
    });
  }

  void _toggleChrome() {
    setState(() {
      _chromeVisible = !_chromeVisible;
    });
  }

  int _spreadIndexForPage(List<TextSpread> spreads, int pageIndex) {
    for (int i = 0; i < spreads.length; i++) {
      if (spreads[i].pageIndices.contains(pageIndex)) {
        return i;
      }
    }
    return 0;
  }

  void _syncPageController() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final _PagedTextLayout? layout = _layout;
      final int pageCount = layout?.pages.length ?? 0;
      if (pageCount == 0) {
        if (_currentPageIndex != 0) {
          setState(() {
            _currentPageIndex = 0;
          });
        }
        return;
      }
      final int clamped = _currentPageIndex.clamp(0, pageCount - 1);
      if (clamped != _currentPageIndex) {
        setState(() {
          _currentPageIndex = clamped;
        });
      }
      final List<TextSpread> spreads = buildTextSpreads(
        pageCount: pageCount,
        twoColumns: layout!.doubleColumns,
      );
      if (!_pageController.hasClients || spreads.isEmpty) {
        return;
      }
      final int targetSpread = _spreadIndexForPage(spreads, clamped);
      if (!_pageController.position.hasContentDimensions) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pageController.hasClients) {
            final int currentRound = _pageController.page?.round() ?? 0;
            if (currentRound != targetSpread) {
              _pageController.jumpToPage(targetSpread);
            }
          }
        });
        return;
      }
      final double? current = _pageController.page;
      if (current == null || current.round() != targetSpread) {
        _pageController.jumpToPage(targetSpread);
      }
    });
  }

  void _jumpToPage(int pageIndex, List<TextSpread> spreads) {
    final int pageCount = _layout?.pages.length ?? 0;
    if (pageCount == 0) {
      return;
    }
    final int clamped = pageIndex.clamp(0, pageCount - 1);
    setState(() {
      _currentPageIndex = clamped;
    });
    _emitProgress();
    final int targetSpread = _spreadIndexForPage(spreads, clamped);
    if (_pageController.hasClients) {
      _pageController.jumpToPage(targetSpread);
    }
  }

  _PagedTextLayout _buildLayout({
    required Object key,
    required String content,
    required TextReaderSettings settings,
    required TextStyle baseStyle,
    required Color foreground,
    required TextScaler textScaler,
    required double columnWidth,
    required double contentHeight,
    required bool doubleColumns,
    required double contentLeft,
    required double contentTop,
    required double gutter,
  }) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: content,
        style: baseStyle.copyWith(
          color: foreground,
          fontSize: settings.fontSize,
          height: settings.lineHeight,
        ),
      ),
      textAlign: settings.textAlign.value,
      textDirection: settings.direction.textDirection,
      textScaler: textScaler,
    );
    List<TextPageSlice> pages = const [];
    if (content.trim().isNotEmpty && columnWidth > 0 && contentHeight > 0) {
      painter.layout(maxWidth: columnWidth);
      pages = paginateText(painter, pageHeight: contentHeight);
    }
    return _PagedTextLayout(
      key: key,
      painter: painter,
      pages: pages,
      doubleColumns: doubleColumns,
      columnWidth: columnWidth,
      contentLeft: contentLeft,
      contentTop: contentTop,
      gutter: gutter,
    );
  }

  Widget _buildPageColumn({
    required TextPainter painter,
    required TextPageSlice slice,
    required double left,
    required double top,
    required double width,
  }) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: math.max(0, slice.height),
      child: ClipRect(
        child: CustomPaint(
          painter: _TextSlicePainter(textPainter: painter, sliceTop: slice.top),
        ),
      ),
    );
  }

  Widget _buildSpreadWidget({
    required TextSpread spread,
    required TextReaderSettings settings,
    required _PagedTextLayout layout,
  }) {
    final double leftColumn = layout.contentLeft;
    final double rightColumn =
        layout.contentLeft + layout.columnWidth + layout.gutter;
    final List<Widget> children = [];

    if (!layout.doubleColumns) {
      final int pageIndex = spread.pageIndices.first;
      children.add(
        _buildPageColumn(
          painter: layout.painter,
          slice: layout.pages[pageIndex],
          left: leftColumn,
          top: layout.contentTop,
          width: layout.columnWidth,
        ),
      );
    } else {
      final bool isRtl = settings.direction == TextReaderDirection.rtl;
      final int? leftIndex;
      final int? rightIndex;
      if (isRtl) {
        rightIndex = spread.pageIndices.first;
        leftIndex = spread.isDouble ? spread.pageIndices[1] : null;
      } else {
        leftIndex = spread.pageIndices.first;
        rightIndex = spread.isDouble ? spread.pageIndices[1] : null;
      }
      if (leftIndex != null) {
        children.add(
          _buildPageColumn(
            painter: layout.painter,
            slice: layout.pages[leftIndex],
            left: leftColumn,
            top: layout.contentTop,
            width: layout.columnWidth,
          ),
        );
      }
      if (rightIndex != null) {
        children.add(
          _buildPageColumn(
            painter: layout.painter,
            slice: layout.pages[rightIndex],
            left: rightColumn,
            top: layout.contentTop,
            width: layout.columnWidth,
          ),
        );
      }
    }

    return SizedBox.expand(
      child: Stack(clipBehavior: Clip.none, children: children),
    );
  }

  Widget _buildPagedReader({
    required TextReaderSettings settings,
    required _PagedTextLayout layout,
    required List<TextSpread> spreads,
  }) {
    final bool isContinuous =
        settings.layoutMode == TextReaderLayoutMode.continuous;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _toggleChrome,
      child: PageView.builder(
        controller: _pageController,
        scrollDirection: settings.direction.axis,
        reverse: settings.direction.isReversed,
        pageSnapping: !isContinuous,
        physics: isContinuous
            ? const ClampingScrollPhysics()
            : const PageScrollPhysics(),
        itemCount: spreads.length,
        onPageChanged: (int spreadIndex) {
          if (spreadIndex < 0 || spreadIndex >= spreads.length) {
            return;
          }
          final int firstPage = spreads[spreadIndex].pageIndices.first;
          if (firstPage != _currentPageIndex) {
            setState(() {
              _currentPageIndex = firstPage;
            });
            _emitProgress();
          }
        },
        itemBuilder: (BuildContext context, int spreadIndex) {
          return _buildSpreadWidget(
            spread: spreads[spreadIndex],
            settings: settings,
            layout: layout,
          );
        },
      ),
    );
  }

  Widget _buildFloatingHeader(ColorScheme scheme, TextTheme text) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: IgnorePointer(
            ignoring: !_chromeVisible,
            child: AnimatedSlide(
              duration: SuhamaMotion.medium,
              curve: SuhamaMotion.enter,
              offset: _chromeVisible ? Offset.zero : const Offset(0, -1.2),
              child: AnimatedOpacity(
                duration: SuhamaMotion.label,
                opacity: _chromeVisible ? 1 : 0,
                child: Material(
                  color: scheme.surfaceContainerHigh.withValues(alpha: 0.92),
                  borderRadius: SuhamaRadii.xl,
                  elevation: 3,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: SuhamaRadii.xl,
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _activeSourceLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Source',
                          onPressed: () => showTextReaderSourceSheet(
                            context,
                            sources: _sources,
                            activeIndex: _activeSourceIndex,
                            onSelectSource: _selectSource,
                          ),
                          icon: const Icon(Icons.layers_rounded),
                        ),
                        IconButton(
                          tooltip: 'Settings',
                          onPressed: () => showTextReaderSettingsSheet(context),
                          icon: const Icon(Icons.tune_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingFooter({
    required ColorScheme scheme,
    required TextTheme text,
    required TextReaderSettings settings,
    required List<TextSpread> spreads,
  }) {
    final int pageCount = _layout?.pages.length ?? 0;
    final int safeCurrent = pageCount == 0
        ? 0
        : _currentPageIndex.clamp(0, pageCount - 1);
    final double maxSlider = math.max(1, pageCount - 1).toDouble();
    final bool sliderEnabled = pageCount > 1;
    final bool isRtl = settings.direction == TextReaderDirection.rtl;

    Widget slider = Slider(
      value: sliderEnabled ? safeCurrent.toDouble().clamp(0, maxSlider) : 0,
      min: 0,
      max: maxSlider,
      divisions: sliderEnabled ? pageCount - 1 : null,
      onChanged: sliderEnabled
          ? (double value) {
              _jumpToPage(value.round(), spreads);
            }
          : null,
    );

    if (isRtl) {
      slider = Directionality(textDirection: TextDirection.rtl, child: slider);
    }

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: IgnorePointer(
            ignoring: !_chromeVisible,
            child: AnimatedSlide(
              duration: SuhamaMotion.medium,
              curve: SuhamaMotion.enter,
              offset: _chromeVisible ? Offset.zero : const Offset(0, 1.2),
              child: AnimatedOpacity(
                duration: SuhamaMotion.label,
                opacity: _chromeVisible ? 1 : 0,
                child: Material(
                  color: scheme.surfaceContainerHigh.withValues(alpha: 0.92),
                  borderRadius: SuhamaRadii.xxl,
                  elevation: 3,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: SuhamaRadii.xxl,
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(12, 4, 18, 4),
                    child: Row(
                      children: [
                        Expanded(child: slider),
                        const SizedBox(width: 6),
                        Text(
                          pageCount == 0
                              ? '0/0'
                              : '${safeCurrent + 1}/$pageCount',
                          style: text.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCounterPill(
    ColorScheme scheme,
    TextTheme text, {
    required bool visible,
  }) {
    final int pageCount = _layout?.pages.length ?? 0;
    final int safeCurrent = pageCount == 0
        ? 0
        : _currentPageIndex.clamp(0, pageCount - 1);

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: SafeArea(
        top: false,
        child: IgnorePointer(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Center(
              child: AnimatedSwitcher(
                duration: SuhamaMotion.medium,
                switchInCurve: SuhamaMotion.enter,
                switchOutCurve: SuhamaMotion.exit,
                transitionBuilder: _readerFadeScaleTransition,
                child: visible
                    ? Material(
                        key: const ValueKey<String>('counter-visible'),
                        color: scheme.surfaceContainerHigh.withValues(
                          alpha: 0.88,
                        ),
                        borderRadius: SuhamaRadii.pill,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: SuhamaRadii.pill,
                            border: Border.all(
                              color: scheme.outlineVariant.withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                          child: Text(
                            pageCount == 0
                                ? '0/0'
                                : '${safeCurrent + 1}/$pageCount',
                            style: text.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(
                        key: ValueKey<String>('counter-hidden'),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      textReaderSettingsProvider.select(
        (TextReaderSettings s) => s.keepScreenOn,
      ),
      (bool? previous, bool next) {
        WakelockPlus.toggle(enable: next);
      },
    );

    final TextReaderSettings settings = ref.watch(textReaderSettingsProvider);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final TextReaderPalette palette = settings.theme.resolve(scheme);
    final TextScaler textScaler = MediaQuery.textScalerOf(context);
    final EdgeInsets safePadding = MediaQuery.paddingOf(context);
    final String? readerFamily = settings.fontId.isEmpty
        ? null
        : bunnyFontFamilyKey(settings.fontId);
    final TextStyle baseStyle = readerFamily == null
        ? text.bodyLarge ?? const TextStyle()
        : (text.bodyLarge ?? const TextStyle()).copyWith(
            fontFamily: readerFamily,
          );
    final String content = _activeSource?.content ?? '';

    return Scaffold(
      backgroundColor: palette.background,
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double contentWidth = math.max(
            0,
            constraints.maxWidth -
                safePadding.horizontal -
                settings.textPadding * 2,
          );
          final double contentHeight = math.max(
            0,
            constraints.maxHeight -
                safePadding.vertical -
                settings.textPadding * 2,
          );
          final double contentLeft = safePadding.left + settings.textPadding;
          final double contentTop = safePadding.top + settings.textPadding;
          final bool doubleColumns =
              settings.twoColumns &&
              constraints.maxWidth >= 600 &&
              contentWidth > 0;
          const double gutter = 32;
          final double columnWidth = doubleColumns
              ? math.max(0, (contentWidth - gutter) / 2)
              : contentWidth;
          final Object layoutKey = (
            content,
            settings.fontSize,
            settings.lineHeight,
            settings.textAlign,
            settings.direction,
            palette.foreground,
            baseStyle.fontFamily,
            textScaler.scale(100),
            columnWidth,
            contentHeight,
            contentLeft,
            contentTop,
            doubleColumns,
          );
          if (_layout == null || _layout!.key != layoutKey) {
            final _PagedTextLayout next = _buildLayout(
              key: layoutKey,
              content: content,
              settings: settings,
              baseStyle: baseStyle,
              foreground: palette.foreground,
              textScaler: textScaler,
              columnWidth: columnWidth,
              contentHeight: contentHeight,
              doubleColumns: doubleColumns,
              contentLeft: contentLeft,
              contentTop: contentTop,
              gutter: gutter,
            );
            final _PagedTextLayout? previous = _layout;
            _layout = next;
            if (previous != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                previous.dispose();
              });
            }
          }

          final _PagedTextLayout layout = _layout!;
          final int pageCount = layout.pages.length;
          final List<TextSpread> spreads = buildTextSpreads(
            pageCount: pageCount,
            twoColumns: layout.doubleColumns,
          );
          final Object syncKey = (
            content,
            pageCount,
            layout.doubleColumns,
            settings.direction,
            settings.layoutMode,
            _activeSourceIndex,
          );
          final int safeCurrent = pageCount == 0
              ? 0
              : _currentPageIndex.clamp(0, pageCount - 1);
          if (_syncKey != syncKey || safeCurrent != _currentPageIndex) {
            _syncKey = syncKey;
            _syncPageController();
          }

          final bool showPill =
              !_chromeVisible && settings.showPageCounter && pageCount > 0;

          Widget body;
          if (pageCount == 0) {
            body = GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleChrome,
              child: EmptyStateView(
                icon: Icons.article_outlined,
                title: 'No content',
                subtitle: 'Choose a source to start reading',
                actionLabel: 'Open source',
                onAction: () => showTextReaderSourceSheet(
                  context,
                  sources: _sources,
                  activeIndex: _activeSourceIndex,
                  onSelectSource: _selectSource,
                ),
              ),
            );
          } else {
            body = _buildPagedReader(
              settings: settings,
              layout: layout,
              spreads: spreads,
            );
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              body,
              _buildCounterPill(scheme, text, visible: showPill),
              _buildFloatingHeader(scheme, text),
              if (pageCount > 0)
                _buildFloatingFooter(
                  scheme: scheme,
                  text: text,
                  settings: settings,
                  spreads: spreads,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PagedTextLayout {
  const _PagedTextLayout({
    required this.key,
    required this.painter,
    required this.pages,
    required this.doubleColumns,
    required this.columnWidth,
    required this.contentLeft,
    required this.contentTop,
    required this.gutter,
  });

  final Object key;
  final TextPainter painter;
  final List<TextPageSlice> pages;
  final bool doubleColumns;
  final double columnWidth;
  final double contentLeft;
  final double contentTop;
  final double gutter;

  void dispose() {
    painter.dispose();
  }
}

class _TextSlicePainter extends CustomPainter {
  const _TextSlicePainter({required this.textPainter, required this.sliceTop});

  final TextPainter textPainter;
  final double sliceTop;

  @override
  void paint(Canvas canvas, Size size) {
    textPainter.paint(canvas, Offset(0, -sliceTop));
  }

  @override
  bool shouldRepaint(covariant _TextSlicePainter oldDelegate) {
    return oldDelegate.textPainter != textPainter ||
        oldDelegate.sliceTop != sliceTop;
  }
}
