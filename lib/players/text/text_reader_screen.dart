import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../ai/ai_cache.dart';
import '../../ai/ai_chunking.dart';
import '../../ai/ai_client.dart';
import '../../ai/ai_job.dart';
import '../../ai/ai_settings.dart';
import '../../core/fullscreen.dart';
import '../../core/network.dart';
import '../../core/platform.dart';
import '../../discord/discord_models.dart';
import '../../discord/discord_providers.dart';
import '../../theme/custom_font.dart';
import '../../widgets/state_views.dart';
import 'text_ai_manager_sheet.dart';
import 'text_ai_settings_screen.dart';
import 'text_page_model.dart';
import 'text_reader_panels.dart';
import 'text_reader_settings.dart';
import '../../theme/suhama_scroll.dart';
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
  final List<ReaderTextSource> sources;
  final int initialSourceIndex;
  final int initialPageIndex;
  final void Function(int pageIndex, int pageCount)? onProgressChanged;
  final void Function(int chapterIndex, int pageIndex, int pageCount)?
  onChapterProgressChanged;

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
  final Map<int, AiTextJob> _aiJobs = {};
  bool _showAiText = false;
  String? _aiConfigurationError;
  bool _loadingSource = false;
  String? _sourceError;
  int _sourceLoadToken = 0;
  double? _pendingProgress;
  double? _aiSourceProgress;
  _TextLayoutContext? _lastLayoutContext;
  late final AiCacheStore _aiCacheStore;
  Timer? _aiCacheSaveTimer;
  bool _aiCacheChecked = false;
  Future<void> _aiCacheWriteQueue = Future<void>.value();
  late final DiscordPresenceController _discord;
  final Object _discordOwner = Object();
  final DateTime _discordStartedAt = DateTime.now();
  String? _lastDiscordKey;
  bool _disposing = false;

  ReaderTextSource? get _activeSource {
    if (_sources.isEmpty) {
      return null;
    }
    final int safeIndex = _activeSourceIndex.clamp(0, _sources.length - 1);
    return _sources[safeIndex];
  }

  AiTextJob? get _currentAiJob => _aiJobs[_activeSourceIndex];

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
    _aiCacheStore = ref.read(aiCacheStoreProvider);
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
    final int pageCount = _layout?.pages.length ?? 0;
    final String chapter = _activeSourceLabel.trim();
    final String progress = pageCount > 0
        ? '${_currentPageIndex.clamp(0, pageCount - 1) + 1}/$pageCount'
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
        kind: DiscordActivityKind.book,
        title: widget.title,
        subtitle: subtitle.isEmpty ? null : subtitle,
        coverUrl: widget.coverUrl,
        startedAt: _discordStartedAt,
      ),
    );
  }

  void _emitProgress() {
    final int pageCount = _layout?.pages.length ?? 0;
    if (pageCount <= 0) {
      widget.onChapterProgressChanged?.call(_activeSourceIndex, 0, 0);
      _updateDiscordPresence();
      return;
    }
    final int pageIndex = _currentPageIndex.clamp(0, pageCount - 1);
    widget.onProgressChanged?.call(pageIndex, pageCount);
    widget.onChapterProgressChanged?.call(
      _activeSourceIndex,
      pageIndex,
      pageCount,
    );
    _updateDiscordPresence();
  }

  @override
  void dispose() {
    _disposing = true;
    _discord.clearActivity(_discordOwner);
    _emitProgress();
    _cancelAiCacheTimer();
    final AiTextJob? job = _currentAiJob;
    final ReaderTextSource? source = _activeSource;
    if (job != null && source != null) {
      unawaited(
        _writeAiCacheEntry(
          _buildAiCacheEntry(job.settings, source.content, job),
        ),
      );
    }
    _clearAiJobs();
    WakelockPlus.disable();
    _pageController.dispose();
    _layout?.dispose();
    super.dispose();
  }

  Future<void> _selectSource(int index) async {
    if (index < 0 || index >= _sources.length) {
      return;
    }
    final ReaderTextSource source = _sources[index];
    _cancelAiCacheTimer();
    _clearAiJobs();
    unawaited(_clearStoredAiCache());
    _sourceLoadToken += 1;
    setState(() {
      _activeSourceIndex = index;
      _currentPageIndex = 0;
      _syncKey = null;
      _showAiText = false;
      _aiConfigurationError = null;
      _pendingProgress = null;
      _aiSourceProgress = null;
      _aiCacheChecked = false;
      _loadingSource = !source.isLoaded;
      _sourceError = null;
      _pageController.dispose();
      _pageController = PageController();
    });
    _emitProgress();
    if (!source.isLoaded) {
      await _loadActiveSource();
    }
  }

  Future<void> _loadActiveSource() async {
    if (_sources.isEmpty) {
      return;
    }
    final int index = _activeSourceIndex;
    final ReaderTextSource source = _sources[index];
    final ReaderTextSourceLoader? loader = source.load;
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
      final ReaderTextSource loaded = await loader();
      if (!mounted ||
          token != _sourceLoadToken ||
          index != _activeSourceIndex) {
        return;
      }
      if (loaded.content.trim().isEmpty) {
        throw Exception('Chapter content is empty');
      }
      setState(() {
        _sources[index] = loaded;
        _loadingSource = false;
        _sourceError = null;
        _syncKey = null;
      });
    } catch (error) {
      if (!mounted ||
          token != _sourceLoadToken ||
          index != _activeSourceIndex) {
        return;
      }
      setState(() {
        _loadingSource = false;
        _sourceError = 'Could not load chapter: ${describeAppError(error)}';
      });
    }
  }

  void _toggleChrome() {
    setState(() {
      _chromeVisible = !_chromeVisible;
    });
  }

  void _animateToSpread(List<TextSpread> spreads, int spreadIndex) {
    if (spreads.isEmpty || spreadIndex < 0 || spreadIndex >= spreads.length) {
      return;
    }
    final int targetPage = spreads[spreadIndex].pageIndices.first;
    setState(() {
      _pendingProgress = null;
      _currentPageIndex = targetPage;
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

  List<TextSpread> _textSpreads() {
    final _PagedTextLayout? layout = _layout;
    if (layout == null) {
      return const [];
    }
    return buildTextSpreads(
      pageCount: layout.pages.length,
      twoColumns: layout.doubleColumns,
    );
  }

  void _turnPage(int delta) {
    final _PagedTextLayout? layout = _layout;
    if (layout == null || layout.pages.isEmpty || delta == 0) {
      return;
    }
    final List<TextSpread> spreads = _textSpreads();
    if (spreads.isEmpty) {
      return;
    }
    final int currentSpread = _spreadIndexForPage(spreads, _currentPageIndex);
    _animateToSpread(
      spreads,
      (currentSpread + delta).clamp(0, spreads.length - 1),
    );
  }

  void _jumpToEdge(bool end) {
    final _PagedTextLayout? layout = _layout;
    if (layout == null || layout.pages.isEmpty) {
      return;
    }
    final List<TextSpread> spreads = _textSpreads();
    if (spreads.isEmpty) {
      return;
    }
    _animateToSpread(spreads, end ? spreads.length - 1 : 0);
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
    if (key == LogicalKeyboardKey.space) {
      _turnPage(keyboard.isShiftPressed ? -1 : 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageDown ||
        key == LogicalKeyboardKey.arrowDown) {
      _turnPage(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp || key == LogicalKeyboardKey.arrowUp) {
      _turnPage(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      final bool isRtl =
          ref.read(textReaderSettingsProvider).direction ==
          TextReaderDirection.rtl;
      _turnPage(isRtl ? -1 : 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      final bool isRtl =
          ref.read(textReaderSettingsProvider).direction ==
          TextReaderDirection.rtl;
      _turnPage(isRtl ? 1 : -1);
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

  void _onAiJobChanged() {
    if (!mounted) {
      return;
    }
    _scheduleAiCacheSave();
    setState(() {});
  }

  void _cancelAiCacheTimer() {
    _aiCacheSaveTimer?.cancel();
    _aiCacheSaveTimer = null;
  }

  void _scheduleAiCacheSave() {
    if (_aiCacheSaveTimer != null) {
      return;
    }
    _aiCacheSaveTimer = Timer(const Duration(milliseconds: 400), () {
      _aiCacheSaveTimer = null;
      unawaited(_saveAiCacheNow());
    });
  }

  Future<void> _saveAiCacheNow() async {
    final AiTextJob? job = _currentAiJob;
    final ReaderTextSource? source = _activeSource;
    if (job == null || source == null) {
      return;
    }
    await _writeAiCacheEntry(
      _buildAiCacheEntry(job.settings, source.content, job),
    );
  }

  AiCacheEntry _buildAiCacheEntry(
    AiSettings settings,
    String content,
    AiTextJob job,
  ) {
    return AiCacheEntry(
      configFingerprint: aiOutputConfigFingerprint(settings),
      chapterFingerprint: aiChapterFingerprint(content),
      units: job.toCachedUnits(),
    );
  }

  Future<void> _writeAiCacheEntry(AiCacheEntry entry) async {
    if (!entry.units.any((AiCachedUnit unit) => unit.result.isNotEmpty)) {
      return;
    }
    final Future<void> write = _aiCacheWriteQueue.then((_) async {
      try {
        await _aiCacheStore.write(entry);
      } catch (_) {}
    });
    _aiCacheWriteQueue = write;
    await write;
  }

  Future<void> _checkCachedChapter(String content) async {
    try {
      await _aiCacheWriteQueue;
      final AiCacheEntry? entry = await _aiCacheStore.read();
      if (entry == null) {
        return;
      }
      if (entry.chapterFingerprint != aiChapterFingerprint(content)) {
        await _clearStoredAiCache();
      }
    } catch (_) {}
  }

  Future<void> _clearStoredAiCache() async {
    final Future<void> clear = _aiCacheWriteQueue.then((_) async {
      try {
        await _aiCacheStore.clear();
      } catch (_) {}
    });
    _aiCacheWriteQueue = clear;
    await clear;
  }

  Future<void> _restoreAiCache(
    AiSettings settings,
    int sourceIndex,
    String content,
  ) async {
    try {
      await _aiCacheWriteQueue;
      final AiCacheEntry? entry = await _aiCacheStore.read();
      if (!mounted) {
        return;
      }
      if (_activeSourceIndex != sourceIndex ||
          _activeSource?.content != content) {
        return;
      }
      if (entry == null) {
        return;
      }
      final AiSettings current = ref.read(aiSettingsProvider);
      if (!current.enabled) {
        _aiCacheChecked = false;
        return;
      }
      if (entry.configFingerprint != aiOutputConfigFingerprint(current) ||
          entry.configFingerprint != aiOutputConfigFingerprint(settings) ||
          entry.chapterFingerprint != aiChapterFingerprint(content)) {
        await _clearStoredAiCache();
        return;
      }
      if (_aiJobs[sourceIndex] != null || entry.units.isEmpty) {
        return;
      }
      final List<AiTextUnitSpec> specs = [
        for (final AiCachedUnit unit in entry.units)
          AiTextUnitSpec(
            text: unit.sourceText,
            separatorAfter: unit.separatorAfter,
            label: unit.label,
          ),
      ];
      final AiTextJob job = AiTextJob(
        settings: current,
        client: ref.read(aiClientProvider),
        units: specs,
        signature: _aiJobSignature(current, content),
        rebuildUnits: () => _buildAiUnits(current, content),
        cachedUnits: entry.units,
      );
      job.addListener(_onAiJobChanged);
      _aiJobs[sourceIndex] = job;
      _aiCacheChecked = true;
      if (!mounted) {
        return;
      }
      setState(() {});
    } catch (_) {}
  }

  Future<void> _clearAiCacheAndJobs() async {
    final int pageCount = _layout?.pages.length ?? 0;
    final double? progress = pageCount > 1
        ? _currentPageIndex.clamp(0, pageCount - 1) / (pageCount - 1)
        : null;
    _cancelAiCacheTimer();
    _clearAiJobs();
    await _clearStoredAiCache();
    _aiCacheChecked = true;
    if (!mounted) {
      return;
    }
    setState(() {
      _showAiText = false;
      _aiConfigurationError = null;
      _pendingProgress = pageCount > 0 ? (progress ?? 0) : null;
      _aiSourceProgress = null;
    });
  }

  void _clearAiJobs() {
    _cancelAiCacheTimer();
    for (final AiTextJob job in _aiJobs.values) {
      job.removeListener(_onAiJobChanged);
      job.dispose();
    }
    _aiJobs.clear();
  }

  Object _aiJobSignature(AiSettings settings, String content) {
    return (aiOutputConfigFingerprint(settings), content);
  }

  List<AiTextUnitSpec> _buildAiUnits(AiSettings settings, String content) {
    switch (settings.requestStrategy) {
      case AiRequestStrategy.whole:
        return buildWholeChapterAiUnits(content);
      case AiRequestStrategy.chunked:
        return buildChunkedAiUnits(content, settings.chunkSize);
      case AiRequestStrategy.page:
        return _buildAiPageUnits(content);
    }
  }

  List<AiTextUnitSpec> _buildAiPageUnits(String content) {
    final _TextLayoutContext? context = _lastLayoutContext;
    if (context == null ||
        context.sourceContent != content ||
        context.columnWidth <= 0 ||
        context.contentHeight <= 0) {
      return buildChunkedAiUnits(content, defaultAiChunkSize);
    }
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: content,
        style: context.baseStyle.copyWith(
          color: context.foreground,
          fontSize: context.settings.fontSize,
          height: context.settings.lineHeight,
        ),
      ),
      textAlign: context.settings.textAlign.value,
      textDirection: context.settings.direction.textDirection,
      textScaler: context.textScaler,
    );
    try {
      painter.layout(maxWidth: context.columnWidth);
      final List<TextPageSlice> pages = paginateText(
        painter,
        pageHeight: context.contentHeight,
      );
      final List<int> starts = textLineStartOffsets(painter, content);
      final List<String> rawPages = [];
      for (final TextPageSlice page in pages) {
        final int start = page.lineStart < starts.length
            ? starts[page.lineStart]
            : content.length;
        final int end = page.lineEnd < starts.length
            ? starts[page.lineEnd]
            : content.length;
        rawPages.add(end > start ? content.substring(start, end) : '');
      }
      return buildPageAiUnits(rawPages);
    } finally {
      painter.dispose();
    }
  }

  void _ensureAiJob(AiSettings settings, {required bool start}) {
    final ReaderTextSource? source = _activeSource;
    if (source == null || source.content.trim().isEmpty) {
      return;
    }
    final int sourceIndex = _activeSourceIndex;
    final Object signature = _aiJobSignature(settings, source.content);
    final AiTextJob? existing = _aiJobs[sourceIndex];
    if (existing != null && existing.signature == signature) {
      if (start && existing.phase == AiJobPhase.idle) {
        existing.start();
      }
      return;
    }
    if (existing != null) {
      existing.removeListener(_onAiJobChanged);
      existing.dispose();
      _aiJobs.remove(sourceIndex);
    }
    final List<AiTextUnitSpec> units = _buildAiUnits(settings, source.content);
    if (units.isEmpty) {
      if (mounted) {
        setState(() {
          _aiConfigurationError =
              'Could not split the chapter text for AI processing';
        });
      }
      return;
    }
    final String content = source.content;
    final AiTextJob job = AiTextJob(
      settings: settings,
      client: ref.read(aiClientProvider),
      units: units,
      signature: signature,
      rebuildUnits: () => _buildAiUnits(settings, content),
    );
    job.addListener(_onAiJobChanged);
    _aiJobs[sourceIndex] = job;
    _aiCacheChecked = true;
    if (start) {
      job.start();
    }
  }

  void _toggleAiView() {
    final AiSettings settings = ref.read(aiSettingsProvider);
    if (!settings.enabled) {
      return;
    }
    final int pageCount = _layout?.pages.length ?? 0;
    final double progress = pageCount <= 1
        ? 0
        : _currentPageIndex.clamp(0, pageCount - 1) / (pageCount - 1);
    if (_showAiText) {
      final AiTextJob? aiJob = _currentAiJob;
      final bool aiDone = aiJob != null && aiJob.phase == AiJobPhase.done;
      final double restoreProgress = !aiDone && _aiSourceProgress != null
          ? _aiSourceProgress!
          : progress;
      setState(() {
        _showAiText = false;
        _aiConfigurationError = null;
        _pendingProgress = pageCount > 0 ? restoreProgress : null;
      });
      return;
    }
    final String? configurationError = settings.configurationError;
    if (configurationError != null) {
      setState(() {
        _showAiText = true;
        _aiConfigurationError = configurationError;
        _pendingProgress = null;
        _aiSourceProgress = progress;
      });
      return;
    }
    if ((_activeSource?.content.trim() ?? '').isEmpty) {
      setState(() {
        _showAiText = true;
        _aiConfigurationError = 'No chapter text available for AI processing';
        _pendingProgress = null;
        _aiSourceProgress = progress;
      });
      return;
    }
    final AiTextJob? existing = _currentAiJob;
    final bool preserveProgress =
        existing != null &&
        existing.signature ==
            _aiJobSignature(settings, _activeSource!.content) &&
        existing.phase == AiJobPhase.done;
    setState(() {
      _showAiText = true;
      _aiConfigurationError = null;
      _aiSourceProgress = progress;
      _pendingProgress = preserveProgress && pageCount > 0 ? progress : null;
    });
    _ensureAiJob(settings, start: true);
  }

  void _openAiSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TextAiSettingsScreen()),
    );
  }

  Future<void> _openAiManager() async {
    final bool? clearCache = await showTextAiManagerSheet(
      context,
      job: _currentAiJob,
      onStart: _toggleAiView,
      onOpenSettings: _openAiSettings,
    );
    if (clearCache == true && mounted) {
      await _clearAiCacheAndJobs();
    }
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
      _pendingProgress = null;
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
    return MouseRegion(
      cursor: suhamaIsDesktop(context)
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _toggleChrome,
        child: PageView.builder(
          controller: _pageController,
          scrollDirection: settings.direction.axis,
          reverse: settings.direction.isReversed,
          pageSnapping: !isContinuous,
          physics: isContinuous
              ? suhamaScrollPhysics(context)
              : PageScrollPhysics(parent: suhamaScrollPhysics(context)),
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
      ),
    );
  }

  Widget _buildFloatingHeader(
    ColorScheme scheme,
    TextTheme text, {
    required bool aiActive,
  }) {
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
                                aiActive
                                    ? 'AI text · $_activeSourceLabel'
                                    : _activeSourceLabel,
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

  Widget _buildAiFloatingBar(
    ColorScheme scheme, {
    required AiSettings aiSettings,
    required AiTextJob? aiJob,
  }) {
    final Widget managerIcon;
    if (aiJob == null) {
      managerIcon = const Icon(Icons.view_list_rounded);
    } else {
      managerIcon = switch (aiJob.phase) {
        AiJobPhase.running => const SizedBox(
          width: SuhamaSizes.iconSmall,
          height: SuhamaSizes.iconSmall,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        AiJobPhase.error => Icon(
          Icons.error_outline_rounded,
          color: scheme.error,
        ),
        AiJobPhase.stopped => const Icon(Icons.pause_circle_outline_rounded),
        _ => const Icon(Icons.view_list_rounded),
      };
    }
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 76,
      right: 12,
      child: IgnorePointer(
        ignoring: !_chromeVisible,
        child: AnimatedSlide(
          duration: SuhamaMotion.medium,
          curve: SuhamaMotion.enter,
          offset: _chromeVisible ? Offset.zero : const Offset(1.2, 0),
          child: AnimatedOpacity(
            duration: SuhamaMotion.label,
            opacity: _chromeVisible ? 1 : 0,
            child: Material(
              color: scheme.surfaceContainerHigh.withValues(alpha: 0.92),
              borderRadius: SuhamaRadii.pill,
              elevation: 3,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: SuhamaRadii.pill,
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                padding: const EdgeInsets.all(4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: _showAiText
                          ? 'Show original text'
                          : 'Show AI text',
                      onPressed: _toggleAiView,
                      icon: AnimatedSwitcher(
                        duration: SuhamaMotion.label,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        transitionBuilder: _readerFadeScaleTransition,
                        child: Icon(
                          _showAiText
                              ? Icons.auto_awesome_rounded
                              : Icons.auto_awesome_outlined,
                          key: ValueKey<bool>(_showAiText),
                          color: _showAiText ? scheme.primary : null,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'AI manager',
                      onPressed: _openAiManager,
                      icon: managerIcon,
                    ),
                  ],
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
    final bool hasPrevious = _activeSourceIndex > 0;
    final bool hasNext = _activeSourceIndex < _sources.length - 1;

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
    ref.listen<AiSettings>(aiSettingsProvider, (
      AiSettings? previous,
      AiSettings next,
    ) {
      if (previous == null || previous == next) {
        return;
      }
      final bool initialLoad = previous == const AiSettings();
      if (initialLoad) {
        _aiCacheChecked = false;
        if (mounted) {
          setState(() {});
        }
        return;
      }
      final bool outputChanged = !previous.hasSameOutputConfig(next);
      final bool enabledChanged = previous.enabled != next.enabled;
      if (outputChanged) {
        final int pageCount = _layout?.pages.length ?? 0;
        final double? progress = pageCount > 1
            ? _currentPageIndex.clamp(0, pageCount - 1) / (pageCount - 1)
            : null;
        _clearAiJobs();
        unawaited(_clearStoredAiCache());
        _aiCacheChecked = true;
        if (!mounted) {
          return;
        }
        setState(() {
          _showAiText = false;
          _aiConfigurationError = null;
          _pendingProgress = pageCount > 0 ? (progress ?? 0) : null;
          _aiSourceProgress = null;
        });
        return;
      }
      if (enabledChanged) {
        if (!next.enabled) {
          final AiTextJob? job = _currentAiJob;
          final ReaderTextSource? source = _activeSource;
          if (job != null && source != null) {
            unawaited(
              _writeAiCacheEntry(
                _buildAiCacheEntry(job.settings, source.content, job),
              ),
            );
          }
          _cancelAiCacheTimer();
          _clearAiJobs();
          final int pageCount = _layout?.pages.length ?? 0;
          final double? progress = pageCount > 1
              ? _currentPageIndex.clamp(0, pageCount - 1) / (pageCount - 1)
              : null;
          _aiCacheChecked = false;
          if (!mounted) {
            return;
          }
          setState(() {
            _showAiText = false;
            _aiConfigurationError = null;
            _pendingProgress = pageCount > 0 ? (progress ?? 0) : null;
            _aiSourceProgress = null;
          });
        } else {
          _aiCacheChecked = false;
          if (mounted) {
            setState(() {});
          }
        }
        return;
      }
      for (final AiTextJob job in _aiJobs.values) {
        job.setConcurrency(next.maxConcurrency);
        job.setStreaming(next.streamResponses);
      }
    });

    final TextReaderSettings settings = ref.watch(textReaderSettingsProvider);
    final AiSettings aiSettings = ref.watch(aiSettingsProvider);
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
    final String sourceContent = _activeSource?.content ?? '';
    final AiTextJob? aiJob = _currentAiJob;
    if (!_aiCacheChecked && sourceContent.trim().isNotEmpty && aiJob == null) {
      _aiCacheChecked = true;
      if (aiSettings.enabled) {
        unawaited(
          _restoreAiCache(aiSettings, _activeSourceIndex, sourceContent),
        );
      } else {
        unawaited(_checkCachedChapter(sourceContent));
      }
    }
    final bool aiActive = _showAiText && aiSettings.enabled;
    String aiDisplayContent = sourceContent;
    String? aiSetupError;
    String? aiJobError;
    bool aiLoading = false;
    bool aiThinking = false;
    bool aiStopped = false;
    VoidCallback? aiRetry;
    if (aiActive) {
      final String? configError =
          _aiConfigurationError ?? aiSettings.configurationError;
      final String jobText = aiJob?.displayText ?? '';
      final bool hasJobText = jobText.trim().isNotEmpty;
      if (configError != null) {
        aiDisplayContent = '';
        aiSetupError = configError;
      } else if (aiJob == null) {
        aiDisplayContent = '';
        aiSetupError = 'AI processing is not ready';
      } else if (hasJobText) {
        aiDisplayContent = jobText;
      } else {
        aiDisplayContent = '';
        switch (aiJob.phase) {
          case AiJobPhase.idle:
            aiLoading = true;
          case AiJobPhase.running:
            aiLoading = true;
            aiThinking = aiJob.units.any(
              (AiTextUnit unit) =>
                  unit.status == AiUnitStatus.running &&
                  unit.reasoning.trim().isNotEmpty,
            );
          case AiJobPhase.done:
            aiJobError = 'The model returned an empty response';
            aiRetry = aiJob.regenerateAll;
          case AiJobPhase.stopped:
            aiStopped = true;
          case AiJobPhase.error:
            aiJobError = aiJob.errorMessage ?? 'AI request failed';
            aiRetry = aiJob.start;
        }
      }
    }
    final String displayContent = aiActive ? aiDisplayContent : sourceContent;
    Widget? aiStateWidget;
    if (aiActive) {
      if (aiSetupError != null) {
        aiStateWidget = EmptyStateView(
          icon: Icons.auto_awesome_outlined,
          title: 'AI is not ready',
          subtitle: aiSetupError,
          actionLabel: 'Open AI settings',
          onAction: _openAiSettings,
        );
      } else if (aiJobError != null) {
        aiStateWidget = ErrorStateView(
          title: 'Could not generate AI text',
          message: aiJobError,
          onRetry: aiRetry ?? () {},
        );
      } else if (aiStopped) {
        aiStateWidget = EmptyStateView(
          icon: Icons.pause_circle_outline_rounded,
          title: 'AI processing stopped',
          subtitle: 'Resume or regenerate from the AI manager',
          actionLabel: 'Resume',
          onAction: () {
            aiJob?.start();
          },
        );
      } else if (aiLoading) {
        aiStateWidget = LoadingStateView(
          message: aiThinking ? 'Thinking' : 'Generating AI text',
        );
      }
    }
    final String layoutContent = aiStateWidget != null
        ? sourceContent
        : displayContent;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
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
            final bool continuous =
                settings.layoutMode == TextReaderLayoutMode.continuous;
            final bool doubleColumns =
                settings.twoColumns &&
                constraints.maxWidth >= 600 &&
                contentWidth > 0;
            const double gutter = 32;
            final double columnWidth = doubleColumns
                ? math.max(
                    0,
                    (contentWidth -
                            (continuous && settings.direction.isHorizontal
                                ? gutter * 2
                                : gutter)) /
                        2,
                  )
                : contentWidth;
            _lastLayoutContext = _TextLayoutContext(
              sourceContent: sourceContent,
              settings: settings,
              baseStyle: baseStyle,
              foreground: palette.foreground,
              textScaler: textScaler,
              columnWidth: columnWidth,
              contentHeight: contentHeight,
            );
            final double contentLeft =
                continuous && settings.direction.isHorizontal
                ? (doubleColumns ? gutter / 2 : 0)
                : safePadding.left + settings.textPadding;
            final double contentTop =
                continuous && !settings.direction.isHorizontal
                ? 0
                : safePadding.top + settings.textPadding;
            final Object layoutKey = (
              layoutContent,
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
                content: layoutContent,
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
            if (_pendingProgress != null && layout.pages.isNotEmpty) {
              final double progress = _pendingProgress!;
              _pendingProgress = null;
              final int target =
                  (progress * math.max(0, layout.pages.length - 1)).round();
              _currentPageIndex = target.clamp(0, layout.pages.length - 1);
            }
            final List<TextSpread> spreads = buildTextSpreads(
              pageCount: pageCount,
              twoColumns: layout.doubleColumns,
            );
            final Object syncKey = (
              layoutContent,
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
                !_chromeVisible &&
                settings.showPageCounter &&
                pageCount > 0 &&
                aiStateWidget == null;

            Widget body;
            if (_loadingSource) {
              body = const LoadingStateView(message: 'Loading chapter');
            } else if (_sourceError != null) {
              body = ErrorStateView(
                title: 'Could not load chapter',
                message: _sourceError!,
                onRetry: _loadActiveSource,
              );
            } else if (aiStateWidget != null) {
              body = GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleChrome,
                child: aiStateWidget,
              );
            } else if (pageCount == 0) {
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
              final Widget reader = _buildPagedReader(
                settings: settings,
                layout: layout,
                spreads: spreads,
              );
              if (!continuous) {
                body = reader;
              } else if (settings.direction.isHorizontal) {
                body = Padding(
                  padding: EdgeInsets.only(
                    left: safePadding.left + settings.textPadding,
                    right: safePadding.right + settings.textPadding,
                  ),
                  child: reader,
                );
              } else {
                body = Padding(
                  padding: EdgeInsets.only(
                    top: safePadding.top + settings.textPadding,
                    bottom: safePadding.bottom + settings.textPadding,
                  ),
                  child: reader,
                );
              }
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                body,
                _buildCounterPill(scheme, text, visible: showPill),
                _buildFloatingHeader(scheme, text, aiActive: aiActive),
                if (aiSettings.enabled)
                  _buildAiFloatingBar(
                    scheme,
                    aiSettings: aiSettings,
                    aiJob: aiJob,
                  ),
                if ((pageCount > 0 && aiStateWidget == null) ||
                    _loadingSource ||
                    _sourceError != null)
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
      ),
    );
  }
}

class _TextLayoutContext {
  const _TextLayoutContext({
    required this.sourceContent,
    required this.settings,
    required this.baseStyle,
    required this.foreground,
    required this.textScaler,
    required this.columnWidth,
    required this.contentHeight,
  });

  final String sourceContent;
  final TextReaderSettings settings;
  final TextStyle baseStyle;
  final Color foreground;
  final TextScaler textScaler;
  final double columnWidth;
  final double contentHeight;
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
