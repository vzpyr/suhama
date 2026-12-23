import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/network.dart';
import '../theme/suhama_tokens.dart';
import '../widgets/expressive_loader.dart';
import 'simkl_tracker_client.dart';
import 'simkl_tracker_models.dart';
import 'simkl_tracker_providers.dart';

Widget _simklFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.94, end: 1).animate(animation),
      child: child,
    ),
  );
}

typedef SimklOAuthLauncher = Future<bool> Function(Uri uri);

Future<bool> _defaultSimklLauncher(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

Future<SimklViewer?> showSimklAuthSheet(
  BuildContext context, {
  SimklOAuthLauncher? launcher,
}) {
  return showModalBottomSheet<SimklViewer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) {
      return SimklAuthSheet(launcher: launcher);
    },
  );
}

class SimklAuthSheet extends ConsumerStatefulWidget {
  const SimklAuthSheet({super.key, this.launcher});

  final SimklOAuthLauncher? launcher;

  @override
  ConsumerState<SimklAuthSheet> createState() => _SimklAuthSheetState();
}

class _SimklAuthSheetState extends ConsumerState<SimklAuthSheet>
    with WidgetsBindingObserver {
  SimklDeviceCode? _deviceCode;
  bool _loadingCode = true;
  bool _polling = false;
  bool _completing = false;
  bool _codeExpiredOrDenied = false;
  bool _isInForeground = true;
  bool _copied = false;
  String? _error;
  Timer? _pollTimer;
  Timer? _copyTimer;
  int _intervalSeconds = 5;
  DateTime? _expiresAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startFlow();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _copyTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isInForeground = true;
      if (_deviceCode != null && !_codeExpiredOrDenied && !_completing) {
        _pollOnce();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _isInForeground = false;
      _pollTimer?.cancel();
    }
  }

  Future<void> _startFlow() async {
    _pollTimer?.cancel();
    setState(() {
      _loadingCode = true;
      _polling = false;
      _codeExpiredOrDenied = false;
      _error = null;
      _copied = false;
      _deviceCode = null;
    });
    try {
      final SimklTrackerClient client = ref.read(simklTrackerClientProvider);
      final SimklDeviceCode code = await client.requestDeviceCode();
      if (!mounted) {
        return;
      }
      setState(() {
        _deviceCode = code;
        _loadingCode = false;
        _intervalSeconds = code.intervalSeconds;
        _expiresAt = DateTime.now().toUtc().add(
          Duration(seconds: code.expiresInSeconds),
        );
      });
      _scheduleNextPoll();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingCode = false;
        _error = describeAppError(error);
      });
    }
  }

  void _scheduleNextPoll() {
    _pollTimer?.cancel();
    if (!mounted ||
        !_isInForeground ||
        _deviceCode == null ||
        _codeExpiredOrDenied ||
        _completing) {
      return;
    }
    _pollTimer = Timer(Duration(seconds: _intervalSeconds), _pollOnce);
  }

  Future<void> _pollOnce() async {
    final SimklDeviceCode? code = _deviceCode;
    if (!mounted ||
        code == null ||
        _polling ||
        _completing ||
        _codeExpiredOrDenied) {
      return;
    }
    if (_expiresAt != null && DateTime.now().toUtc().isAfter(_expiresAt!)) {
      _pollTimer?.cancel();
      setState(() {
        _codeExpiredOrDenied = true;
        _error = 'Code expired';
      });
      return;
    }
    _pollTimer?.cancel();
    setState(() => _polling = true);
    try {
      final SimklTrackerClient client = ref.read(simklTrackerClientProvider);
      final SimklSessionTokens tokens = await client.pollDeviceToken(
        code.deviceCode,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _polling = false;
        _completing = true;
        _error = null;
      });
      final SimklViewer viewer = await ref
          .read(simklAuthProvider.notifier)
          .completeLogin(tokens);
      if (mounted) {
        Navigator.of(context).pop(viewer);
      }
    } on SimklDevicePollPending catch (pending) {
      if (!mounted) {
        return;
      }
      if (pending.slowDown) {
        _intervalSeconds = (_intervalSeconds + 5).clamp(1, 30);
      }
      setState(() {
        _polling = false;
        _error = null;
      });
      _scheduleNextPoll();
    } on SimklDeviceCodeTerminalException catch (error) {
      if (!mounted) {
        return;
      }
      _pollTimer?.cancel();
      setState(() {
        _polling = false;
        _codeExpiredOrDenied = true;
        _error = describeAppError(error);
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _polling = false;
        _completing = false;
        _error = describeAppError(error);
      });
      _scheduleNextPoll();
    }
  }

  Future<void> _copyCode() async {
    final SimklDeviceCode? code = _deviceCode;
    if (code == null) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: code.userCode));
    if (!mounted) {
      return;
    }
    _copyTimer?.cancel();
    setState(() => _copied = true);
    _copyTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
  }

  Future<void> _openBrowser() async {
    final SimklDeviceCode? code = _deviceCode;
    if (code == null) {
      return;
    }
    final Uri? uri = Uri.tryParse(code.openUrl);
    if (uri == null) {
      setState(() => _error = 'Could not open browser');
      return;
    }
    final SimklOAuthLauncher launcher =
        widget.launcher ?? _defaultSimklLauncher;
    final bool ok = await launcher(uri);
    if (!ok && mounted) {
      setState(() => _error = 'Could not open browser');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SimklDeviceCode? code = _deviceCode;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        SuhamaSpacing.xl,
        0,
        SuhamaSpacing.xl,
        SuhamaSpacing.xxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Log in to Simkl', style: theme.textTheme.headlineSmall),
          const SizedBox(height: SuhamaSpacing.sm),
          AnimatedSwitcher(
            duration: SuhamaMotion.medium,
            switchInCurve: SuhamaMotion.enter,
            switchOutCurve: SuhamaMotion.exit,
            transitionBuilder: _simklFadeScaleTransition,
            child: _loadingCode
                ? const Padding(
                    key: ValueKey<String>('simkl-loading'),
                    padding: EdgeInsets.symmetric(vertical: SuhamaSpacing.xxxl),
                    child: Center(child: ExpressiveLoader(contained: true)),
                  )
                : code == null
                ? Column(
                    key: const ValueKey<String>('simkl-code-error'),
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Could not start Simkl login: ${_error ?? 'network error'}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                      const SizedBox(height: SuhamaSpacing.xl),
                      FilledButton(
                        onPressed: _startFlow,
                        child: const Text('Retry'),
                      ),
                    ],
                  )
                : Column(
                    key: const ValueKey<String>('simkl-code-ready'),
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Open Simkl in your browser and enter this code to authorize Suhama.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: SuhamaSpacing.lg),
                      Material(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: SuhamaRadii.xl,
                        clipBehavior: Clip.antiAlias,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: SuhamaSpacing.lg,
                            vertical: SuhamaSpacing.md,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: SelectableText(
                                  code.userCode,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineMedium
                                      ?.copyWith(
                                        letterSpacing: 3,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ),
                              IconButton(
                                tooltip: _copied ? 'Copied' : 'Copy code',
                                onPressed: _copyCode,
                                icon: AnimatedSwitcher(
                                  duration: SuhamaMotion.label,
                                  switchInCurve: SuhamaMotion.enter,
                                  switchOutCurve: SuhamaMotion.exit,
                                  transitionBuilder: _simklFadeScaleTransition,
                                  child: Icon(
                                    _copied
                                        ? Icons.check_rounded
                                        : Icons.copy_rounded,
                                    key: ValueKey<bool>(_copied),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: SuhamaSpacing.lg),
                      FilledButton.icon(
                        onPressed: _completing ? null : _openBrowser,
                        icon: const Icon(Icons.open_in_new_rounded),
                        label: const Text('Open in browser'),
                      ),
                      const SizedBox(height: SuhamaSpacing.sm),
                      AnimatedSwitcher(
                        duration: SuhamaMotion.label,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        transitionBuilder: _simklFadeScaleTransition,
                        child: !_codeExpiredOrDenied
                            ? FilledButton.tonal(
                                key: const ValueKey<String>('simkl-check'),
                                onPressed: _completing || _polling
                                    ? null
                                    : _pollOnce,
                                child: AnimatedSwitcher(
                                  duration: SuhamaMotion.label,
                                  switchInCurve: SuhamaMotion.enter,
                                  switchOutCurve: SuhamaMotion.exit,
                                  transitionBuilder: _simklFadeScaleTransition,
                                  child: Text(
                                    _polling ? 'Checking' : 'Check now',
                                    key: ValueKey<bool>(_polling),
                                  ),
                                ),
                              )
                            : FilledButton.tonal(
                                key: const ValueKey<String>('simkl-new-code'),
                                onPressed: _startFlow,
                                child: const Text('Get new code'),
                              ),
                      ),
                      const SizedBox(height: SuhamaSpacing.md),
                      AnimatedSwitcher(
                        duration: SuhamaMotion.label,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        transitionBuilder: _simklFadeScaleTransition,
                        child: _error != null
                            ? Text(
                                _codeExpiredOrDenied
                                    ? _error!
                                    : 'Could not check status: $_error',
                                key: const ValueKey<String>('simkl-error'),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.error,
                                ),
                              )
                            : Row(
                                key: const ValueKey<String>('simkl-waiting'),
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: ExpressiveLoader(),
                                  ),
                                  const SizedBox(width: SuhamaSpacing.sm),
                                  AnimatedSwitcher(
                                    duration: SuhamaMotion.label,
                                    switchInCurve: SuhamaMotion.enter,
                                    switchOutCurve: SuhamaMotion.exit,
                                    transitionBuilder:
                                        _simklFadeScaleTransition,
                                    child: Text(
                                      _completing
                                          ? 'Completing login'
                                          : _polling
                                          ? 'Checking approval'
                                          : 'Waiting for approval',
                                      key: ValueKey<bool>(_polling),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
