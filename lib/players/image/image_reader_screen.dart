import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/fullscreen.dart';
import '../../core/network.dart';
import '../../core/platform.dart';
import '../../discord/discord_models.dart';
import '../../discord/discord_providers.dart';
import '../../widgets/expressive_loader.dart';
import '../../widgets/state_views.dart';
import 'image_gallery_saver.dart';
import 'image_page_model.dart';
import 'image_reader_panels.dart';
import 'image_reader_settings.dart';
import 'manga_upscaler.dart';
import '../../theme/suhama_scroll.dart';
import '../../theme/suhama_tokens.dart';

enum _ReaderZoomAction { zoomIn, zoomOut, reset }

class _ReaderZoomRequest {
  const _ReaderZoomRequest({required this.id, required this.action});

  final int id;
  final _ReaderZoomAction action;
}

const ColorFilter _invertColorFilter = ColorFilter.matrix(<double>[
  -1,
  0,
  0,
  0,
  255,
  0,
  -1,
  0,
  0,
  255,
  0,
  0,
  -1,
  0,
  255,
  0,
  0,
  0,
  1,
  0,
]);

Widget _readerFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

Widget _readerFadeTransition(Widget child, Animation<double> animation) {
  return FadeTransition(opacity: animation, child: child);
}

class ImageReaderScreen extends ConsumerStatefulWidget {
  const ImageReaderScreen({
    super.key,
    required this.title,
    required this.chapterLabel,
    this.coverUrl,
    this.sources = const [],
    this.initialSourceIndex = 0,
    this.initialPageIndex = 0,
    this.onProgressChanged,
    this.onChapterProgressChanged,
  });

  final String title;
  final String chapterLabel;
  final String? coverUrl;
  final List<ReaderChapterSource> sources;
  final int initialSourceIndex;
  final int initialPageIndex;
  final void Function(int pageIndex, int pageCount)? onProgressChanged;
  final void Function(int chapterIndex, int pageIndex, int pageCount)?
  onChapterProgressChanged;

  @override
  ConsumerState<ImageReaderScreen> createState() => _ImageReaderScreenState();
}

class _ImageReaderScreenState extends ConsumerState<ImageReaderScreen> {
  late List<ReaderChapterSource> _sources;
  late int _activeSourceIndex;
  bool _chromeVisible = true;
  int _currentPageIndex = 0;
  bool _isZoomed = false;
  bool _savingImage = false;
  int _zoomResetToken = 0;
  int _lastSyncedSpreadCount = -1;
  bool _lastSyncedDoublePage = false;
  bool _didRestoreContinuousInitialPage = false;
  bool _loadingSource = false;
  String? _sourceError;
  int _sourceLoadToken = 0;

  final Map<int, double> _aspectRatios = {};
  final Map<int, int> _retryTokens = {};
  final Map<int, GlobalKey> _continuousKeys = {};
  final Map<String, String> _upscaledPaths = {};
  final Set<String> _precachedKeys = {};
  final Set<String> _upscalingKeys = {};
  final Set<String> _upscaleSkippedKeys = {};
  final Map<String, int> _upscaleAttempts = {};
  final Set<int> _probingAspectIndices = {};
  bool _upscalePumpRunning = false;
  Timer? _upscaleRetryTimer;
  Future<void> _upscaleCachePreparation = Future<void>.value();

  PageController _pageController = PageController();
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<_ReaderZoomRequest?> _zoomRequest =
      ValueNotifier<_ReaderZoomRequest?>(null);
  int _zoomRequestId = 0;
  Size _lastViewportSize = Size.zero;
  late final DiscordPresenceController _discord;
  final Object _discordOwner = Object();
  final DateTime _discordStartedAt = DateTime.now();
  String? _lastDiscordKey;
  bool _disposing = false;

  List<MangaPageSource> get _pages {
    if (_sources.isEmpty) {
      return const [];
    }
    final int safeIndex = _activeSourceIndex.clamp(0, _sources.length - 1);
    return _sources[safeIndex].pages;
  }

  String get _activeChapterLabel {
    if (_sources.isEmpty) {
      return widget.chapterLabel;
    }
    final int safeIndex = _activeSourceIndex.clamp(0, _sources.length - 1);
    final String sourceLabel = _sources[safeIndex].label.trim();
    if (sourceLabel.isEmpty) {
      return widget.chapterLabel;
    }
    return sourceLabel;
  }

  @override
  void initState() {
    super.initState();
    _sources = List<ReaderChapterSource>.from(widget.sources);
    _activeSourceIndex = _sources.isEmpty
        ? 0
        : widget.initialSourceIndex.clamp(0, _sources.length - 1);
    _seedKnownAspectRatios();
    final int initialCount = _pages.length;
    _currentPageIndex = initialCount == 0
        ? 0
        : widget.initialPageIndex.clamp(0, initialCount - 1);

    final ImageReaderSettings initialSettings = ref.read(
      imageReaderSettingsProvider,
    );
    _upscaleCachePreparation = _prepareUpscaleCache(
      initialSettings.upscaleModel,
    );
    WakelockPlus.toggle(enable: initialSettings.keepScreenOn);
    _discord = ref.read(discordPresenceControllerProvider.notifier);
    _updateDiscordPresence();
    if (_sources.isNotEmpty && !_sources[_activeSourceIndex].isLoaded) {
      _loadingSource = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _loadActiveSource();
        }
      });
    }
  }

  void _updateDiscordPresence() {
    if (_disposing) {
      return;
    }
    final int pageCount = _pages.length;
    final String chapter = _activeChapterLabel.trim();
    final String progress = pageCount > 0
        ? '${_currentPageIndex + 1}/$pageCount'
        : '';
    final String subtitle = [
      if (chapter.isNotEmpty) chapter,
      if (progress.isNotEmpty) progress,
    ].join(' · ');
    final String key = '${widget.title}|$subtitle';
    if (_lastDiscordKey == key) {
      return;
    }
    _lastDiscordKey = key;
    _discord.setActivity(
      _discordOwner,
      DiscordActivity(
        kind: DiscordActivityKind.manga,
        title: widget.title,
        subtitle: subtitle.isEmpty ? null : subtitle,
        coverUrl: widget.coverUrl,
        startedAt: _discordStartedAt,
      ),
    );
  }

  void _emitProgress() {
    final int pageCount = _pages.length;
    widget.onProgressChanged?.call(_currentPageIndex, pageCount);
    widget.onChapterProgressChanged?.call(
      _activeSourceIndex,
      _currentPageIndex,
      pageCount,
    );
    _updateDiscordPresence();
  }

  @override
  void dispose() {
    _disposing = true;
    _discord.clearActivity(_discordOwner);
    _emitProgress();
    _upscaleRetryTimer?.cancel();
    WakelockPlus.disable();
    _pageController.dispose();
    _scrollController.dispose();
    _zoomRequest.dispose();
    super.dispose();
  }

  void _resetSourceCaches() {
    _aspectRatios.clear();
    _retryTokens.clear();
    _continuousKeys.clear();
    _upscaledPaths.clear();
    _upscalingKeys.clear();
    _upscaleSkippedKeys.clear();
    _upscaleAttempts.clear();
    _upscaleRetryTimer?.cancel();
    _upscaleRetryTimer = null;
    _precachedKeys.clear();
    _probingAspectIndices.clear();
    _isZoomed = false;
    _zoomResetToken += 1;
    _lastSyncedSpreadCount = -1;
  }

  void _seedKnownAspectRatios() {
    final List<MangaPageSource> pages = _pages;
    for (int i = 0; i < pages.length; i++) {
      final double? ratio = pages[i].aspectRatio;
      if (ratio != null && ratio > 0) {
        _aspectRatios[i] = ratio;
      }
    }
  }

  Future<void> _selectSource(int index) async {
    if (index < 0 || index >= _sources.length) {
      return;
    }
    final ReaderChapterSource source = _sources[index];
    _sourceLoadToken += 1;
    setState(() {
      _activeSourceIndex = index;
      _currentPageIndex = 0;
      _resetSourceCaches();
      _seedKnownAspectRatios();
      _pageController.dispose();
      _pageController = PageController(initialPage: 0);
      _loadingSource = !source.isLoaded;
      _sourceError = null;
    });
    _emitProgress();
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    if (!source.isLoaded) {
      await _loadActiveSource();
      return;
    }
    _upscaleCachePreparation = _upscaleCachePreparation.then(
      (_) => _prepareUpscaleCache(
        ref.read(imageReaderSettingsProvider).upscaleModel,
      ),
    );
  }

  Future<void> _loadActiveSource() async {
    if (_sources.isEmpty) {
      return;
    }
    final int index = _activeSourceIndex;
    final ReaderChapterSource source = _sources[index];
    final ReaderChapterLoader? loader = source.load;
    if (loader == null) {
      return;
    }
    final int token = ++_sourceLoadToken;
    if (mounted) {
      setState(() {
        _loadingSource = true;
        _sourceError = null;
      });
    }
    try {
      final ReaderChapterSource loaded = await loader();
      if (!mounted ||
          token != _sourceLoadToken ||
          index != _activeSourceIndex) {
        return;
      }
      if (loaded.pages.isEmpty) {
        throw Exception('No pages found');
      }
      setState(() {
        _sources[index] = loaded;
        _loadingSource = false;
        _sourceError = null;
        _resetSourceCaches();
        _seedKnownAspectRatios();
        _pageController.dispose();
        _pageController = PageController(initialPage: 0);
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      _upscaleCachePreparation = _upscaleCachePreparation.then(
        (_) => _prepareUpscaleCache(
          ref.read(imageReaderSettingsProvider).upscaleModel,
        ),
      );
    } catch (error) {
      if (!mounted ||
          token != _sourceLoadToken ||
          index != _activeSourceIndex) {
        return;
      }
      setState(() {
        _loadingSource = false;
        _sourceError = 'Could not load pages: ${describeAppError(error)}';
      });
    }
  }

  Future<void> _prepareUpscaleCache(MangaUpscaleModel model) async {
    final List<MangaPageSource> pages = List<MangaPageSource>.from(_pages);
    final String chapterKey = mangaChapterCacheKey(
      title: widget.title,
      sourceLabel: _activeChapterLabel,
      pages: pages,
    );
    final MangaUpscalerService service = ref.read(mangaUpscalerServiceProvider);
    try {
      await service.prepareChapterCache(chapterKey: chapterKey, model: model);
      if (!mounted) {
        return;
      }
      ref.invalidate(mangaUpscalerCacheBytesProvider);
    } catch (_) {}
  }

  void _handleUpscaleModelChanged(MangaUpscaleModel model) {
    _upscaleRetryTimer?.cancel();
    _upscaleRetryTimer = null;
    if (mounted) {
      setState(() {
        _upscaledPaths.clear();
        _upscalingKeys.clear();
        _upscaleSkippedKeys.clear();
        _upscaleAttempts.clear();
      });
    }
    _upscaleCachePreparation = _upscaleCachePreparation.then(
      (_) => _prepareUpscaleCache(model),
    );
    unawaited(
      _upscaleCachePreparation.then((_) {
        if (!mounted) {
          return;
        }
        _maybeUpscaleNearby(
          _currentPageIndex,
          ref.read(imageReaderSettingsProvider),
        );
      }),
    );
  }

  void _toggleChrome() {
    setState(() {
      _chromeVisible = !_chromeVisible;
    });
  }

  void _sendZoom(_ReaderZoomAction action) {
    _zoomRequestId += 1;
    _zoomRequest.value = _ReaderZoomRequest(id: _zoomRequestId, action: action);
  }

  List<ReaderSpread> _spreadsFor(ImageReaderSettings settings) {
    final bool doublePageActive =
        settings.doublePage &&
        settings.direction.isHorizontal &&
        _lastViewportSize.width >= 600 &&
        _lastViewportSize.width > _lastViewportSize.height;
    return buildSpreads(
      pageCount: _pages.length,
      doublePage: doublePageActive,
      aspectRatios: _aspectRatios,
    );
  }

  void _animateToSpread(
    ImageReaderSettings settings,
    List<ReaderSpread> spreads,
    int spreadIndex,
  ) {
    if (spreads.isEmpty || spreadIndex < 0 || spreadIndex >= spreads.length) {
      return;
    }
    final int targetPage = spreads[spreadIndex].pageIndices.first;
    setState(() {
      _currentPageIndex = targetPage;
      _isZoomed = false;
      _zoomResetToken += 1;
    });
    _emitProgress();
    if (_pageController.hasClients) {
      unawaited(
        _pageController.animateToPage(
          spreadIndex,
          duration: SuhamaMotion.slide,
          curve: SuhamaMotion.enter,
        ),
      );
    }
  }

  void _turnPage(int delta) {
    if (_pages.isEmpty || delta == 0) {
      return;
    }
    final ImageReaderSettings settings = ref.read(imageReaderSettingsProvider);
    final List<ReaderSpread> spreads = _spreadsFor(settings);
    if (settings.layoutMode == ReaderLayoutMode.paged) {
      final int currentSpread = _spreadIndexForPage(spreads, _currentPageIndex);
      _animateToSpread(
        settings,
        spreads,
        (currentSpread + delta).clamp(0, spreads.length - 1),
      );
      return;
    }
    final int target = (_currentPageIndex + delta).clamp(0, _pages.length - 1);
    if (target == _currentPageIndex) {
      return;
    }
    _jumpToPage(target, settings, spreads, _lastViewportSize);
  }

  void _jumpToEdge(bool end) {
    if (_pages.isEmpty) {
      return;
    }
    final ImageReaderSettings settings = ref.read(imageReaderSettingsProvider);
    final List<ReaderSpread> spreads = _spreadsFor(settings);
    if (settings.layoutMode == ReaderLayoutMode.paged) {
      _animateToSpread(settings, spreads, end ? spreads.length - 1 : 0);
      return;
    }
    _jumpToPage(
      end ? _pages.length - 1 : 0,
      settings,
      spreads,
      _lastViewportSize,
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final LogicalKeyboardKey key = event.logicalKey;
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF || key == LogicalKeyboardKey.f11) {
      unawaited(SuhamaFullscreen.toggle());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd) {
      _sendZoom(_ReaderZoomAction.zoomIn);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      _sendZoom(_ReaderZoomAction.zoomOut);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      _sendZoom(_ReaderZoomAction.reset);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space) {
      _turnPage(keyboard.isShiftPressed ? -1 : 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageDown ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowDown) {
      _turnPage(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowUp) {
      _turnPage(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _jumpToEdge(false);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _jumpToEdge(true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  int _spreadIndexForPage(List<ReaderSpread> spreads, int pageIndex) {
    for (int i = 0; i < spreads.length; i++) {
      if (spreads[i].pageIndices.contains(pageIndex)) {
        return i;
      }
    }
    return 0;
  }

  void _syncPageControllerForSpreads(
    List<ReaderSpread> spreads,
    bool doublePageActive,
  ) {
    if (spreads.isEmpty) {
      return;
    }
    if (_lastSyncedSpreadCount == spreads.length &&
        _lastSyncedDoublePage == doublePageActive) {
      return;
    }
    if (_pageController.hasClients &&
        _pageController.position.isScrollingNotifier.value) {
      return;
    }
    _lastSyncedSpreadCount = spreads.length;
    _lastSyncedDoublePage = doublePageActive;
    final int targetSpread = _spreadIndexForPage(spreads, _currentPageIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pageController.hasClients) {
        return;
      }
      if (_pageController.position.isScrollingNotifier.value) {
        _lastSyncedSpreadCount = -1;
        return;
      }
      final int currentPage = _pageController.page?.round() ?? 0;
      if (currentPage != targetSpread) {
        _pageController.jumpToPage(targetSpread);
      }
    });
  }

  Future<void> _saveCurrentImage(
    ImageReaderSettings settings,
    List<ReaderSpread> spreads,
  ) async {
    final List<MangaPageSource> pages = _pages;
    if (_savingImage || pages.isEmpty) {
      return;
    }
    final int safePage = _currentPageIndex.clamp(0, pages.length - 1);
    final ReaderSpread spread =
        settings.layoutMode == ReaderLayoutMode.paged && spreads.isNotEmpty
        ? spreads[_spreadIndexForPage(spreads, safePage)]
        : ReaderSpread([safePage]);
    setState(() => _savingImage = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final MangaUpscaleModel upscaleModel = settings.upscaleModel;
      Map<int, Uint8List>? upscaledBytes;
      if (upscaleModel.isEnabled) {
        final Map<int, String> paths = {};
        bool allReady = true;
        for (final int pageIndex in spread.pageIndices) {
          final String? path =
              _upscaledPaths[_upscaleStateKey(pages[pageIndex], upscaleModel)];
          if (path == null) {
            allReady = false;
            break;
          }
          paths[pageIndex] = path;
        }
        if (allReady) {
          final Map<int, Uint8List> loaded = {};
          for (final MapEntry<int, String> entry in paths.entries) {
            try {
              final File file = File(entry.value);
              if (!await file.exists()) {
                allReady = false;
                break;
              }
              loaded[entry.key] = await file.readAsBytes();
            } catch (_) {
              allReady = false;
              break;
            }
          }
          if (allReady) {
            upscaledBytes = loaded;
          }
        }
      }
      await saveSpreadToGallery(
        pages: pages,
        spread: spread,
        isRtl: settings.direction == ReaderDirection.rtl,
        title: widget.title,
        pageBytesLoader: upscaledBytes == null
            ? null
            : (MangaPageSource page, int pageIndex) async {
                return upscaledBytes![pageIndex];
              },
      );
      if (!mounted) {
        return;
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Saved to gallery')));
    } catch (error) {
      if (!mounted) {
        return;
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Could not save image: ${describeAppError(error)}'),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _savingImage = false);
      }
    }
  }

  void _jumpToPage(
    int pageIndex,
    ImageReaderSettings settings,
    List<ReaderSpread> spreads,
    Size viewportSize,
  ) {
    final List<MangaPageSource> pages = _pages;
    if (pages.isEmpty) {
      return;
    }
    final int clamped = pageIndex.clamp(0, pages.length - 1);
    setState(() {
      _currentPageIndex = clamped;
      _isZoomed = false;
      _zoomResetToken += 1;
    });
    _emitProgress();

    if (settings.layoutMode == ReaderLayoutMode.paged) {
      final int targetSpread = _spreadIndexForPage(spreads, clamped);
      if (_pageController.hasClients) {
        _pageController.jumpToPage(targetSpread);
      }
      return;
    }

    if (!_scrollController.hasClients) {
      return;
    }
    double offset = 0;
    for (int i = 0; i < clamped; i++) {
      offset += _continuousItemExtent(i, settings, viewportSize);
      offset += settings.pageGap;
    }
    final double maxExtent = _scrollController.position.maxScrollExtent;
    _scrollController.jumpTo(offset.clamp(0.0, maxExtent));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final BuildContext? targetContext =
          _continuousKeys[clamped]?.currentContext;
      if (targetContext != null) {
        Scrollable.ensureVisible(
          targetContext,
          alignment: 0,
          duration: Duration.zero,
        );
      }
    });
  }

  double _continuousItemExtent(
    int index,
    ImageReaderSettings settings,
    Size viewportSize,
  ) {
    final double ratio = _aspectRatios[index] ?? (2 / 3);
    if (settings.direction.isHorizontal) {
      return switch (settings.fitMode) {
        ReaderFitMode.fitHeight => viewportSize.height * ratio,
        ReaderFitMode.fitWidth => viewportSize.width,
        ReaderFitMode.fitScreen => math.min(
          viewportSize.width,
          viewportSize.height * ratio,
        ),
      };
    }
    return switch (settings.fitMode) {
      ReaderFitMode.fitHeight => viewportSize.height,
      ReaderFitMode.fitWidth ||
      ReaderFitMode.fitScreen => viewportSize.width / ratio,
    };
  }

  void _updateCurrentPageFromContinuousScroll(
    BuildContext viewportContext,
    ImageReaderSettings settings,
  ) {
    final RenderBox? viewportBox =
        viewportContext.findRenderObject() as RenderBox?;
    if (viewportBox == null || !viewportBox.hasSize) {
      return;
    }
    final bool isHorizontal = settings.direction.isHorizontal;
    final double viewportMid = isHorizontal
        ? viewportBox.size.width / 2
        : viewportBox.size.height / 2;

    int? bestIndex;
    double bestDistance = double.infinity;

    for (final MapEntry<int, GlobalKey> entry in _continuousKeys.entries) {
      final BuildContext? itemContext = entry.value.currentContext;
      if (itemContext == null) {
        continue;
      }
      final RenderBox? itemBox = itemContext.findRenderObject() as RenderBox?;
      if (itemBox == null || !itemBox.hasSize || !itemBox.attached) {
        continue;
      }
      final Offset topLeft = itemBox.localToGlobal(
        Offset.zero,
        ancestor: viewportBox,
      );
      final double start = isHorizontal ? topLeft.dx : topLeft.dy;
      final double end =
          start + (isHorizontal ? itemBox.size.width : itemBox.size.height);

      if (start <= viewportMid && end >= viewportMid) {
        bestIndex = entry.key;
        break;
      }
      final double center = (start + end) / 2;
      final double distance = (center - viewportMid).abs();
      if (distance < bestDistance) {
        bestDistance = distance;
        bestIndex = entry.key;
      }
    }

    if (bestIndex != null && bestIndex != _currentPageIndex && mounted) {
      setState(() {
        _currentPageIndex = bestIndex!;
      });
      _emitProgress();
    }
  }

  int _computeCacheWidth(double viewportWidth) {
    final double dpr = MediaQuery.devicePixelRatioOf(context);
    return (viewportWidth * dpr).round().clamp(400, 2400);
  }

  ImageProvider<Object> _providerForPage(
    MangaPageSource page,
    int cacheWidth, {
    int retryToken = 0,
  }) {
    final ImageProvider<Object> base = switch (page.kind) {
      MangaPageKind.network => CachedNetworkImageProvider(
        page.uri,
        headers: activeNetworkSettings.applyUserAgent(page.headers),
        cacheKey: retryToken == 0 ? null : '${page.id}_retry_$retryToken',
      ),
      MangaPageKind.file => FileImage(File(page.uri)),
      MangaPageKind.memory => MemoryImage(page.bytes!),
    };
    return ResizeImage(base, width: cacheWidth);
  }

  void _recordAspectRatio(int pageIndex, double width, double height) {
    if (width <= 0 || height <= 0) {
      return;
    }
    final double ratio = width / height;
    final double? existing = _aspectRatios[pageIndex];
    if (existing != null && (existing - ratio).abs() < 0.01) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final double? latest = _aspectRatios[pageIndex];
      if (latest != null && (latest - ratio).abs() < 0.01) {
        return;
      }
      setState(() {
        _aspectRatios[pageIndex] = ratio;
      });
    });
  }

  void _probeAspectRatioIfNeeded(
    int pageIndex,
    MangaPageSource page,
    int cacheWidth,
  ) {
    if (_aspectRatios.containsKey(pageIndex) ||
        _probingAspectIndices.contains(pageIndex)) {
      return;
    }
    _probingAspectIndices.add(pageIndex);
    final int retryToken = _retryTokens[pageIndex] ?? 0;
    final ImageProvider<Object> provider = _providerForPage(
      page,
      cacheWidth,
      retryToken: retryToken,
    );
    final ImageStream stream = provider.resolve(
      createLocalImageConfiguration(context),
    );
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        stream.removeListener(listener);
        _recordAspectRatio(
          pageIndex,
          info.image.width.toDouble(),
          info.image.height.toDouble(),
        );
      },
      onError: (Object error, StackTrace? stackTrace) {
        stream.removeListener(listener);
        _probingAspectIndices.remove(pageIndex);
      },
    );
    stream.addListener(listener);
  }

  void _precacheNearby(
    int anchorIndex,
    ImageReaderSettings settings,
    int cacheWidth,
  ) {
    final List<MangaPageSource> pages = _pages;
    if (pages.isEmpty) {
      return;
    }
    final int start = math.max(0, anchorIndex - 1);
    final int end = math.min(
      pages.length - 1,
      anchorIndex + settings.preloadCount,
    );
    for (int i = start; i <= end; i++) {
      final MangaPageSource page = pages[i];
      final int retryToken = _retryTokens[i] ?? 0;
      final String key = '${page.id}_${cacheWidth}_$retryToken';
      if (!_precachedKeys.add(key)) {
        continue;
      }
      final ImageProvider<Object> provider = _providerForPage(
        page,
        cacheWidth,
        retryToken: retryToken,
      );
      precacheImage(provider, context, onError: (_, _) {});
      if (i <= anchorIndex + 2) {
        _probeAspectRatioIfNeeded(i, page, cacheWidth);
      }
    }
  }

  Widget _maybeInvert(Widget child, bool invertColors) {
    if (!invertColors) {
      return child;
    }
    return ColorFiltered(colorFilter: _invertColorFilter, child: child);
  }

  String _upscaleStateKey(MangaPageSource page, MangaUpscaleModel model) =>
      '${page.id}_${model.name}';

  void _maybeUpscaleNearby(int anchorIndex, ImageReaderSettings settings) {
    if (_upscalePumpRunning || !settings.upscaleModel.isEnabled) {
      return;
    }
    if (_pages.isEmpty) {
      return;
    }
    final MangaUpscaleModel model = settings.upscaleModel;
    final List<MangaPageSource> pages = _pages;
    final int anchor = anchorIndex.clamp(0, pages.length - 1);
    final int end = math.min(pages.length - 1, anchor + settings.preloadCount);
    bool hasWork = false;
    for (int i = anchor; i <= end; i++) {
      final String key = _upscaleStateKey(pages[i], model);
      if (!_upscaledPaths.containsKey(key) &&
          !_upscaleSkippedKeys.contains(key)) {
        hasWork = true;
        break;
      }
    }
    if (!hasWork) {
      return;
    }
    _upscaleRetryTimer?.cancel();
    _upscaleRetryTimer = null;
    _upscalePumpRunning = true;
    _runUpscalePump();
  }

  void _scheduleUpscaleRetry() {
    _upscaleRetryTimer?.cancel();
    _upscaleRetryTimer = Timer(const Duration(seconds: 2), () {
      _upscaleRetryTimer = null;
      if (!mounted) {
        return;
      }
      _maybeUpscaleNearby(
        _currentPageIndex,
        ref.read(imageReaderSettingsProvider),
      );
    });
  }

  Future<void> _runUpscalePump() async {
    try {
      while (mounted) {
        await _upscaleCachePreparation;
        if (!mounted) {
          return;
        }
        final ImageReaderSettings settings = ref.read(
          imageReaderSettingsProvider,
        );
        final MangaUpscaleModel model = settings.upscaleModel;
        if (!model.isEnabled) {
          return;
        }
        final List<MangaPageSource> pages = _pages;
        if (pages.isEmpty) {
          return;
        }
        final int anchor = _currentPageIndex.clamp(0, pages.length - 1);
        final int end = math.min(
          pages.length - 1,
          anchor + settings.preloadCount,
        );
        int? nextIndex;
        for (int i = anchor; i <= end; i++) {
          final String key = _upscaleStateKey(pages[i], model);
          if (!_upscaledPaths.containsKey(key) &&
              !_upscaleSkippedKeys.contains(key)) {
            nextIndex = i;
            break;
          }
        }
        if (nextIndex == null) {
          return;
        }
        final MangaPageSource targetPage = pages[nextIndex];
        final String targetKey = _upscaleStateKey(targetPage, model);
        _upscalingKeys.add(targetKey);
        if (nextIndex == anchor) {
          setState(() {});
        }
        String? path;
        try {
          path = await ref
              .read(mangaUpscalerServiceProvider)
              .upscalePage(page: targetPage, model: model);
        } catch (_) {
          _upscalingKeys.remove(targetKey);
          if (!mounted) {
            return;
          }
          if (ref.read(imageReaderSettingsProvider).upscaleModel != model) {
            continue;
          }
          final int attempts = (_upscaleAttempts[targetKey] ?? 0) + 1;
          _upscaleAttempts[targetKey] = attempts;
          if (attempts >= 2) {
            _upscaleSkippedKeys.add(targetKey);
            continue;
          }
          _scheduleUpscaleRetry();
          return;
        }
        _upscalingKeys.remove(targetKey);
        if (!mounted) {
          return;
        }
        if (ref.read(imageReaderSettingsProvider).upscaleModel != model) {
          continue;
        }
        if (path == null) {
          _upscaleSkippedKeys.add(targetKey);
          if (nextIndex == _currentPageIndex.clamp(0, _pages.length - 1)) {
            setState(() {});
          }
          continue;
        }
        _upscaleAttempts.remove(targetKey);
        final String upscaledPath = path;
        try {
          await precacheImage(FileImage(File(upscaledPath)), context);
        } catch (_) {}
        if (!mounted) {
          return;
        }
        ref.invalidate(mangaUpscalerCacheBytesProvider);
        setState(() {
          _upscaledPaths[targetKey] = upscaledPath;
        });
      }
    } finally {
      _upscalePumpRunning = false;
    }
  }

  Widget _buildUpscalingPill(
    ColorScheme scheme,
    TextTheme text, {
    required bool visible,
  }) {
    return Positioned(
      top: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: IgnorePointer(
          child: AnimatedPadding(
            duration: SuhamaMotion.medium,
            curve: SuhamaMotion.enter,
            padding: EdgeInsets.only(top: _chromeVisible ? 78 : 12, right: 16),
            child: AnimatedSwitcher(
              duration: SuhamaMotion.medium,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _readerFadeScaleTransition,
              child: visible
                  ? Material(
                      key: const ValueKey<String>('upscaling-visible'),
                      color: scheme.surfaceContainerHigh.withValues(alpha: 0.9),
                      borderRadius: SuhamaRadii.pill,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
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
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ExpressiveLoader(size: 16, color: scheme.primary),
                            const SizedBox(width: 8),
                            Text(
                              'Upscaling',
                              style: text.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(
                      key: ValueKey<String>('upscaling-hidden'),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPageImage(
    int pageIndex,
    MangaPageSource page, {
    required BoxFit fit,
    required Alignment alignment,
    required int cacheWidth,
    required bool invertColors,
    required MangaUpscaleModel upscaleModel,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int retryToken = _retryTokens[pageIndex] ?? 0;
    final String? upscaledPath = upscaleModel.isEnabled
        ? _upscaledPaths[_upscaleStateKey(page, upscaleModel)]
        : null;
    if (upscaledPath != null) {
      return Image(
        key: ValueKey('${page.id}_${upscaleModel.name}_upscaled'),
        image: FileImage(File(upscaledPath)),
        fit: fit,
        alignment: alignment,
        gaplessPlayback: true,
        frameBuilder:
            (
              BuildContext context,
              Widget child,
              int? frame,
              bool wasSynchronouslyLoaded,
            ) {
              final bool ready = frame != null || wasSynchronouslyLoaded;
              return AnimatedSwitcher(
                duration: SuhamaMotion.medium,
                switchInCurve: SuhamaMotion.enter,
                switchOutCurve: SuhamaMotion.exit,
                transitionBuilder: _readerFadeTransition,
                layoutBuilder:
                    (Widget? currentChild, List<Widget> previousChildren) =>
                        Stack(
                          fit: StackFit.expand,
                          alignment: Alignment.center,
                          children: [...previousChildren, ?currentChild],
                        ),
                child: ready
                    ? KeyedSubtree(
                        key: ValueKey<String>('upscaled-ready-${page.id}'),
                        child: _maybeInvert(child, invertColors),
                      )
                    : KeyedSubtree(
                        key: ValueKey<String>(
                          'upscaled-loading-${page.id}_$retryToken',
                        ),
                        child: Center(
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ),
              );
            },
      );
    }

    if (page.kind == MangaPageKind.network) {
      return CachedNetworkImage(
        key: ValueKey('${page.id}_$retryToken'),
        imageUrl: page.uri,
        httpHeaders: activeNetworkSettings.applyUserAgent(page.headers),
        cacheKey: retryToken == 0 ? null : '${page.id}_retry_$retryToken',
        memCacheWidth: cacheWidth,
        fit: fit,
        alignment: alignment,
        fadeInDuration: SuhamaMotion.medium,
        fadeOutDuration: SuhamaMotion.fast,
        fadeInCurve: SuhamaMotion.enter,
        imageBuilder: (BuildContext context, ImageProvider<Object> provider) {
          _probeAspectRatioIfNeeded(pageIndex, page, cacheWidth);
          return _maybeInvert(
            Image(image: provider, fit: fit, alignment: alignment),
            invertColors,
          );
        },
        placeholder: (BuildContext context, String url) => Center(
          child: SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: scheme.primary,
            ),
          ),
        ),
        errorWidget: (BuildContext context, String url, Object error) =>
            _PageErrorView(
              pageNumber: pageIndex + 1,
              onRetry: () {
                setState(() {
                  _retryTokens[pageIndex] = retryToken + 1;
                  _probingAspectIndices.remove(pageIndex);
                });
              },
            ),
      );
    }

    final ImageProvider<Object> provider = _providerForPage(
      page,
      cacheWidth,
      retryToken: retryToken,
    );

    return Image(
      key: ValueKey('${page.id}_$retryToken'),
      image: provider,
      fit: fit,
      alignment: alignment,
      gaplessPlayback: true,
      frameBuilder:
          (
            BuildContext context,
            Widget child,
            int? frame,
            bool wasSynchronouslyLoaded,
          ) {
            final bool ready = frame != null || wasSynchronouslyLoaded;
            if (ready) {
              _probeAspectRatioIfNeeded(pageIndex, page, cacheWidth);
            }
            return AnimatedSwitcher(
              duration: SuhamaMotion.medium,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _readerFadeTransition,
              layoutBuilder:
                  (Widget? currentChild, List<Widget> previousChildren) =>
                      Stack(
                        fit: StackFit.expand,
                        alignment: Alignment.center,
                        children: [...previousChildren, ?currentChild],
                      ),
              child: ready
                  ? KeyedSubtree(
                      key: ValueKey<String>(
                        'page-ready-${page.id}_$retryToken',
                      ),
                      child: _maybeInvert(child, invertColors),
                    )
                  : KeyedSubtree(
                      key: ValueKey<String>(
                        'page-loading-${page.id}_$retryToken',
                      ),
                      child: Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ),
            );
          },
      errorBuilder:
          (BuildContext context, Object error, StackTrace? stackTrace) =>
              _PageErrorView(
                pageNumber: pageIndex + 1,
                onRetry: () {
                  setState(() {
                    _retryTokens[pageIndex] = retryToken + 1;
                    _probingAspectIndices.remove(pageIndex);
                  });
                },
              ),
    );
  }

  Widget _buildSpreadWidget(
    ReaderSpread spread,
    ImageReaderSettings settings,
    int cacheWidth,
  ) {
    final List<MangaPageSource> pages = _pages;
    final BoxFit fit = settings.fitMode.boxFit;

    if (!spread.isDouble) {
      final int pageIndex = spread.pageIndices.first;
      return SizedBox.expand(
        child: _buildPageImage(
          pageIndex,
          pages[pageIndex],
          fit: fit,
          alignment: Alignment.center,
          cacheWidth: cacheWidth,
          invertColors: settings.invertColors,
          upscaleModel: settings.upscaleModel,
        ),
      );
    }

    final bool isRtl = settings.direction == ReaderDirection.rtl;
    final int leftIndex = isRtl ? spread.pageIndices[1] : spread.pageIndices[0];
    final int rightIndex = isRtl
        ? spread.pageIndices[0]
        : spread.pageIndices[1];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _buildPageImage(
            leftIndex,
            pages[leftIndex],
            fit: fit,
            alignment: Alignment.centerRight,
            cacheWidth: cacheWidth,
            invertColors: settings.invertColors,
            upscaleModel: settings.upscaleModel,
          ),
        ),
        Expanded(
          child: _buildPageImage(
            rightIndex,
            pages[rightIndex],
            fit: fit,
            alignment: Alignment.centerLeft,
            cacheWidth: cacheWidth,
            invertColors: settings.invertColors,
            upscaleModel: settings.upscaleModel,
          ),
        ),
      ],
    );
  }

  Widget _buildPagedReader(
    ImageReaderSettings settings,
    List<ReaderSpread> spreads,
    bool doublePageActive,
    int cacheWidth,
  ) {
    _syncPageControllerForSpreads(spreads, doublePageActive);

    return NotificationListener<ScrollEndNotification>(
      onNotification: (ScrollEndNotification notification) {
        _syncPageControllerForSpreads(spreads, doublePageActive);
        return false;
      },
      child: PageView.builder(
        controller: _pageController,
        scrollDirection: settings.direction.axis,
        reverse: settings.direction.isReversed,
        physics: _isZoomed
            ? const NeverScrollableScrollPhysics()
            : PageScrollPhysics(parent: suhamaScrollPhysics(context)),
        itemCount: spreads.length,
        onPageChanged: (int spreadIndex) {
          if (spreadIndex < 0 || spreadIndex >= spreads.length) {
            return;
          }
          final int firstPage = spreads[spreadIndex].pageIndices.first;
          setState(() {
            _currentPageIndex = firstPage;
            _isZoomed = false;
            _zoomResetToken += 1;
          });
          _emitProgress();
        },
        itemBuilder: (BuildContext context, int spreadIndex) {
          final ReaderSpread spread = spreads[spreadIndex];
          return _ZoomableViewport(
            resetToken: _zoomResetToken,
            zoomRequest: _zoomRequest,
            active: spread.pageIndices.contains(_currentPageIndex),
            onTap: _toggleChrome,
            onZoomChanged: (bool zoomed) {
              if (zoomed != _isZoomed && mounted) {
                setState(() => _isZoomed = zoomed);
              }
            },
            child: _buildSpreadWidget(spread, settings, cacheWidth),
          );
        },
      ),
    );
  }

  Widget _buildContinuousReader(
    ImageReaderSettings settings,
    Size viewportSize,
    int cacheWidth,
  ) {
    final List<MangaPageSource> pages = _pages;
    final bool isHorizontal = settings.direction.isHorizontal;
    final double gap = settings.pageGap;

    return LayoutBuilder(
      builder: (BuildContext viewportContext, BoxConstraints constraints) {
        return _ZoomableViewport(
          resetToken: _zoomResetToken,
          zoomRequest: _zoomRequest,
          active: true,
          onTap: _toggleChrome,
          onZoomChanged: (bool zoomed) {
            if (zoomed != _isZoomed && mounted) {
              setState(() => _isZoomed = zoomed);
            }
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (ScrollNotification notification) {
              if (notification is ScrollUpdateNotification ||
                  notification is ScrollEndNotification) {
                _updateCurrentPageFromContinuousScroll(
                  viewportContext,
                  settings,
                );
              }
              return false;
            },
            child: ListView.builder(
              controller: _scrollController,
              scrollDirection: settings.direction.axis,
              reverse: settings.direction.isReversed,
              physics: _isZoomed
                  ? const NeverScrollableScrollPhysics()
                  : suhamaAlwaysScrollablePhysics(context),
              padding: EdgeInsets.zero,
              itemCount: pages.length,
              itemBuilder: (BuildContext context, int index) {
                final GlobalKey itemKey = _continuousKeys.putIfAbsent(
                  index,
                  () => GlobalKey(),
                );
                final Widget imageWidget = _buildPageImage(
                  index,
                  pages[index],
                  fit: settings.fitMode.boxFit,
                  alignment: Alignment.center,
                  cacheWidth: cacheWidth,
                  invertColors: settings.invertColors,
                  upscaleModel: settings.upscaleModel,
                );
                final double extent = _continuousItemExtent(
                  index,
                  settings,
                  viewportSize,
                );
                final Widget sizedItem = isHorizontal
                    ? SizedBox(
                        width: extent,
                        height: viewportSize.height,
                        child: imageWidget,
                      )
                    : SizedBox(
                        width: viewportSize.width,
                        height: extent,
                        child: imageWidget,
                      );

                return Padding(
                  key: itemKey,
                  padding: EdgeInsets.only(
                    right: isHorizontal && index < pages.length - 1 ? gap : 0,
                    bottom: !isHorizontal && index < pages.length - 1 ? gap : 0,
                  ),
                  child: sizedItem,
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildFloatingHeader(
    ColorScheme scheme,
    TextTheme text,
    ImageReaderSettings settings,
    List<ReaderSpread> spreads,
  ) {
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
                                _activeChapterLabel,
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
                          tooltip: 'Save image',
                          onPressed: _pages.isEmpty || _savingImage
                              ? null
                              : () => _saveCurrentImage(settings, spreads),
                          icon: AnimatedSwitcher(
                            duration: SuhamaMotion.label,
                            switchInCurve: SuhamaMotion.enter,
                            switchOutCurve: SuhamaMotion.exit,
                            transitionBuilder: _readerFadeScaleTransition,
                            child: _savingImage
                                ? const SizedBox(
                                    key: ValueKey<String>('saving-image'),
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.download_rounded,
                                    key: ValueKey<String>('save-image-idle'),
                                  ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Source',
                          onPressed: () => showImageReaderSourceSheet(
                            context,
                            sources: _sources,
                            activeIndex: _activeSourceIndex,
                            onSelectSource: _selectSource,
                          ),
                          icon: const Icon(Icons.layers_rounded),
                        ),
                        IconButton(
                          tooltip: 'Settings',
                          onPressed: () =>
                              showImageReaderSettingsSheet(context),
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

  Widget _buildFloatingFooter(
    ColorScheme scheme,
    TextTheme text,
    ImageReaderSettings settings,
    List<ReaderSpread> spreads,
    Size viewportSize,
  ) {
    final int pageCount = _pages.length;
    final int safeCurrent = pageCount == 0
        ? 0
        : _currentPageIndex.clamp(0, pageCount - 1);
    final double maxSlider = math.max(1, pageCount - 1).toDouble();
    final bool sliderEnabled = pageCount > 1;
    final bool isRtl = settings.direction == ReaderDirection.rtl;
    final bool hasPrevious = _activeSourceIndex > 0;
    final bool hasNext = _activeSourceIndex < _sources.length - 1;

    Widget slider = Slider(
      value: sliderEnabled ? safeCurrent.toDouble().clamp(0, maxSlider) : 0,
      min: 0,
      max: maxSlider,
      divisions: sliderEnabled ? pageCount - 1 : null,
      onChanged: sliderEnabled
          ? (double value) {
              _jumpToPage(value.round(), settings, spreads, viewportSize);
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
                    padding: EdgeInsets.fromLTRB(
                      hasPrevious ? SuhamaSpacing.xs : SuhamaSpacing.md,
                      SuhamaSpacing.xs,
                      hasNext ? SuhamaSpacing.xs : SuhamaSpacing.lg,
                      SuhamaSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        if (hasPrevious)
                          IconButton(
                            tooltip: 'Previous chapter',
                            onPressed: _loadingSource
                                ? null
                                : () => _selectSource(_activeSourceIndex - 1),
                            icon: const Icon(Icons.skip_previous_rounded),
                          ),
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
                        if (hasNext)
                          IconButton(
                            tooltip: 'Next chapter',
                            onPressed: _loadingSource
                                ? null
                                : () => _selectSource(_activeSourceIndex + 1),
                            icon: const Icon(Icons.skip_next_rounded),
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
    final int pageCount = _pages.length;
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
      imageReaderSettingsProvider.select((settings) => settings.keepScreenOn),
      (bool? previous, bool next) {
        WakelockPlus.toggle(enable: next);
      },
    );
    ref.listen<MangaUpscaleModel>(
      imageReaderSettingsProvider.select((settings) => settings.upscaleModel),
      (MangaUpscaleModel? previous, MangaUpscaleModel next) {
        if (previous == null || previous == next) {
          return;
        }
        _handleUpscaleModelChanged(next);
      },
    );

    final ImageReaderSettings settings = ref.watch(imageReaderSettingsProvider);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final List<MangaPageSource> pages = _pages;
    final bool showPill =
        !_chromeVisible && settings.showPageCounter && pages.isNotEmpty;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: settings.background.resolve(scheme),
        body: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final Size viewportSize = Size(
              constraints.maxWidth,
              constraints.maxHeight,
            );
            _lastViewportSize = viewportSize;
            final bool doublePageActive =
                settings.doublePage &&
                settings.direction.isHorizontal &&
                constraints.maxWidth >= 600 &&
                constraints.maxWidth > constraints.maxHeight;
            final List<ReaderSpread> spreads = buildSpreads(
              pageCount: pages.length,
              doublePage: doublePageActive,
              aspectRatios: _aspectRatios,
            );
            final int cacheWidth = _computeCacheWidth(
              doublePageActive
                  ? constraints.maxWidth / 2
                  : constraints.maxWidth,
            );

            if (pages.isNotEmpty) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _precacheNearby(_currentPageIndex, settings, cacheWidth);
                  _maybeUpscaleNearby(_currentPageIndex, settings);
                }
              });
            }

            Widget body;
            if (_loadingSource) {
              body = const LoadingStateView(message: 'Loading chapter');
            } else if (_sourceError != null) {
              body = ErrorStateView(
                title: 'Could not load pages',
                message: _sourceError!,
                onRetry: _loadActiveSource,
              );
            } else if (pages.isEmpty) {
              body = GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleChrome,
                child: const EmptyStateView(
                  icon: Icons.menu_book_rounded,
                  title: 'No pages',
                  subtitle: 'No pages available for this chapter',
                ),
              );
            } else if (settings.layoutMode == ReaderLayoutMode.paged) {
              body = _buildPagedReader(
                settings,
                spreads,
                doublePageActive,
                cacheWidth,
              );
            } else {
              if (!_didRestoreContinuousInitialPage && _currentPageIndex > 0) {
                _didRestoreContinuousInitialPage = true;
                final int restorePage = _currentPageIndex;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    _jumpToPage(restorePage, settings, spreads, viewportSize);
                  }
                });
              }
              body = _buildContinuousReader(settings, viewportSize, cacheWidth);
            }

            final bool isUpscalingCurrent =
                settings.upscaleModel.isEnabled &&
                pages.isNotEmpty &&
                _upscalingKeys.contains(
                  _upscaleStateKey(
                    pages[_currentPageIndex.clamp(0, pages.length - 1)],
                    settings.upscaleModel,
                  ),
                );

            return Stack(
              fit: StackFit.expand,
              children: [
                body,
                _buildUpscalingPill(scheme, text, visible: isUpscalingCurrent),
                _buildCounterPill(scheme, text, visible: showPill),
                _buildFloatingHeader(scheme, text, settings, spreads),
                if (pages.isNotEmpty || _loadingSource || _sourceError != null)
                  _buildFloatingFooter(
                    scheme,
                    text,
                    settings,
                    spreads,
                    viewportSize,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ReaderScaleGestureRecognizer extends ScaleGestureRecognizer {
  _ReaderScaleGestureRecognizer({required this.allowSinglePointerPan});

  final bool Function() allowSinglePointerPan;

  @override
  void resolve(GestureDisposition disposition) {
    if (disposition == GestureDisposition.accepted &&
        pointerCount < 2 &&
        !allowSinglePointerPan()) {
      super.resolve(GestureDisposition.rejected);
      return;
    }
    super.resolve(disposition);
  }
}

class _ZoomableViewport extends StatefulWidget {
  const _ZoomableViewport({
    required this.resetToken,
    required this.zoomRequest,
    required this.active,
    required this.onTap,
    required this.onZoomChanged,
    required this.child,
  });

  final int resetToken;
  final ValueNotifier<_ReaderZoomRequest?> zoomRequest;
  final bool active;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoomChanged;
  final Widget child;

  @override
  State<_ZoomableViewport> createState() => _ZoomableViewportState();
}

class _ZoomableViewportState extends State<_ZoomableViewport>
    with SingleTickerProviderStateMixin {
  final TransformationController _controller = TransformationController();
  late final AnimationController _animationController;
  Animation<Matrix4>? _animation;
  TapDownDetails? _doubleTapDetails;
  bool _reportedZoomed = false;
  double _scaleStart = 1.0;
  Offset _referenceFocalPoint = Offset.zero;
  int _lastZoomRequestId = 0;

  static const double _minScale = 1.0;
  static const double _maxScale = 4.0;
  static const double _zoomThreshold = 1.05;
  static const double _snapBackThreshold = 1.08;

  @override
  void initState() {
    super.initState();
    _lastZoomRequestId = widget.zoomRequest.value?.id ?? 0;
    widget.zoomRequest.addListener(_handleZoomRequest);
    _animationController =
        AnimationController(vsync: this, duration: SuhamaMotion.medium)
          ..addListener(() {
            if (_animation != null) {
              _controller.value = _animation!.value;
            }
          });
    _controller.addListener(_handleTransformChange);
  }

  @override
  void didUpdateWidget(covariant _ZoomableViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.zoomRequest != widget.zoomRequest) {
      oldWidget.zoomRequest.removeListener(_handleZoomRequest);
      widget.zoomRequest.addListener(_handleZoomRequest);
      _lastZoomRequestId = widget.zoomRequest.value?.id ?? 0;
    }
    if (oldWidget.resetToken != widget.resetToken) {
      _animationController.stop();
      _reportedZoomed = false;
      _scaleStart = 1.0;
      _controller.removeListener(_handleTransformChange);
      _controller.value = Matrix4.identity();
      _controller.addListener(_handleTransformChange);
    }
  }

  @override
  void dispose() {
    widget.zoomRequest.removeListener(_handleZoomRequest);
    _controller.removeListener(_handleTransformChange);
    _controller.dispose();
    _animationController.dispose();
    super.dispose();
  }

  void _handleZoomRequest() {
    if (!widget.active) {
      return;
    }
    final _ReaderZoomRequest? request = widget.zoomRequest.value;
    if (request == null || request.id <= _lastZoomRequestId) {
      return;
    }
    _lastZoomRequestId = request.id;
    switch (request.action) {
      case _ReaderZoomAction.zoomIn:
        _zoomBy(1.5);
      case _ReaderZoomAction.zoomOut:
        _zoomBy(1 / 1.5);
      case _ReaderZoomAction.reset:
        _animateTo(Matrix4.identity());
    }
  }

  void _zoomBy(double factor) {
    final double currentScale = _controller.value.getMaxScaleOnAxis();
    final double targetScale = (currentScale * factor).clamp(
      _minScale,
      _maxScale,
    );
    if (targetScale <= _zoomThreshold) {
      _animateTo(Matrix4.identity());
      return;
    }
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    final Size size = box?.size ?? Size.zero;
    final Offset focalScene = _controller.toScene(size.center(Offset.zero));
    final double rawX = size.width / 2 - focalScene.dx * targetScale;
    final double rawY = size.height / 2 - focalScene.dy * targetScale;
    final double minX = size.width * (1 - targetScale);
    final double minY = size.height * (1 - targetScale);
    final double clampedX = size.width > 0 ? rawX.clamp(minX, 0.0) : rawX;
    final double clampedY = size.height > 0 ? rawY.clamp(minY, 0.0) : rawY;
    final Matrix4 target = Matrix4.identity()
      ..translateByDouble(clampedX, clampedY, 0, 1)
      ..scaleByDouble(targetScale, targetScale, 1, 1);
    _animateTo(target);
  }

  void _handleTransformChange() {
    final double scale = _controller.value.getMaxScaleOnAxis();
    _reportZoom(scale > _zoomThreshold);
  }

  void _reportZoom(bool zoomed) {
    if (_reportedZoomed == zoomed) {
      return;
    }
    if (mounted) {
      setState(() {
        _reportedZoomed = zoomed;
      });
    } else {
      _reportedZoomed = zoomed;
    }
    widget.onZoomChanged(zoomed);
  }

  void _animateTo(Matrix4 target) {
    _animation = Matrix4Tween(begin: _controller.value, end: target).animate(
      CurvedAnimation(parent: _animationController, curve: SuhamaMotion.enter),
    );
    _animationController
      ..reset()
      ..forward();
  }

  void _handleScaleStart(ScaleStartDetails details) {
    _animationController.stop();
    _scaleStart = _controller.value.getMaxScaleOnAxis();
    _referenceFocalPoint = _controller.toScene(details.localFocalPoint);
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    if (!_reportedZoomed && details.pointerCount < 2) {
      return;
    }
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    final Size size = box?.size ?? Size.zero;
    final double newScale = (_scaleStart * details.scale).clamp(
      _minScale,
      _maxScale,
    );
    if (newScale <= _minScale) {
      _controller.value = Matrix4.identity();
      _referenceFocalPoint = details.localFocalPoint;
      return;
    }
    final double rawX =
        details.localFocalPoint.dx - _referenceFocalPoint.dx * newScale;
    final double rawY =
        details.localFocalPoint.dy - _referenceFocalPoint.dy * newScale;
    final double minX = size.width * (1 - newScale);
    final double minY = size.height * (1 - newScale);
    final double clampedX = size.width > 0 ? rawX.clamp(minX, 0.0) : rawX;
    final double clampedY = size.height > 0 ? rawY.clamp(minY, 0.0) : rawY;
    _controller.value = Matrix4.identity()
      ..translateByDouble(clampedX, clampedY, 0, 1)
      ..scaleByDouble(newScale, newScale, 1, 1);
    if (clampedX != rawX || clampedY != rawY) {
      _referenceFocalPoint = Offset(
        (details.localFocalPoint.dx - clampedX) / newScale,
        (details.localFocalPoint.dy - clampedY) / newScale,
      );
    }
  }

  void _handleScaleEnd(ScaleEndDetails details) {
    final double scale = _controller.value.getMaxScaleOnAxis();
    if (scale > _minScale && scale < _snapBackThreshold) {
      _animateTo(Matrix4.identity());
    }
  }

  void _handleDoubleTap() {
    final double scale = _controller.value.getMaxScaleOnAxis();
    if (scale > _zoomThreshold) {
      _animateTo(Matrix4.identity());
      return;
    }
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    final Size size = box?.size ?? Size.zero;
    final Offset tapPosition =
        _doubleTapDetails?.localPosition ?? size.center(Offset.zero);
    const double targetScale = 2.0;

    final double rawX = -tapPosition.dx * (targetScale - 1);
    final double rawY = -tapPosition.dy * (targetScale - 1);
    final double minX = size.width * (1 - targetScale);
    final double minY = size.height * (1 - targetScale);
    final double clampedX = size.width > 0 ? rawX.clamp(minX, 0.0) : rawX;
    final double clampedY = size.height > 0 ? rawY.clamp(minY, 0.0) : rawY;

    final Matrix4 target = Matrix4.identity()
      ..translateByDouble(clampedX, clampedY, 0, 1)
      ..scaleByDouble(targetScale, targetScale, 1, 1);
    _animateTo(target);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: suhamaIsDesktop(context)
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onTap,
        onDoubleTapDown: (TapDownDetails details) {
          _doubleTapDetails = details;
        },
        onDoubleTap: _handleDoubleTap,
        child: RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          gestures: <Type, GestureRecognizerFactory>{
            _ReaderScaleGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  _ReaderScaleGestureRecognizer
                >(
                  () => _ReaderScaleGestureRecognizer(
                    allowSinglePointerPan: () => _reportedZoomed,
                  ),
                  (_ReaderScaleGestureRecognizer instance) {
                    instance
                      ..onStart = _handleScaleStart
                      ..onUpdate = _handleScaleUpdate
                      ..onEnd = _handleScaleEnd;
                  },
                ),
          },
          child: ClipRect(
            child: ValueListenableBuilder<Matrix4>(
              valueListenable: _controller,
              builder: (BuildContext context, Matrix4 matrix, Widget? child) {
                return Transform(transform: matrix, child: child);
              },
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _PageErrorView extends StatelessWidget {
  const _PageErrorView({required this.pageNumber, required this.onRetry});

  final int pageNumber;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_rounded,
              size: 40,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'Could not load page $pageNumber',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
