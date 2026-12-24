import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../security/app_lock_models.dart';
import '../../security/app_lock_providers.dart';
import '../../theme/suhama_tokens.dart';
import 'expressive_pin_shapes.dart';

enum PinScreenMode { unlock, setup, verify, change }

class PinScreen extends ConsumerStatefulWidget {
  const PinScreen({
    super.key,
    required this.mode,
    this.autoPromptBiometrics = true,
    this.onUnlocked,
  });

  final PinScreenMode mode;
  final bool autoPromptBiometrics;
  final VoidCallback? onUnlocked;

  @override
  ConsumerState<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends ConsumerState<PinScreen> {
  final math.Random _random = math.Random();
  final List<RoundedPolygon> _enteredShapes = [];
  String _pin = '';
  String? _firstPin;
  String? _errorMessage;
  int _errorCount = 0;
  bool _busy = false;
  bool _isError = false;
  bool _didAutoPromptBiometrics = false;
  Timer? _resetTimer;

  bool get _isSetupLike =>
      widget.mode == PinScreenMode.setup || widget.mode == PinScreenMode.change;

  bool get _isConfirming => _isSetupLike && _firstPin != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _maybeAutoPromptBiometrics(ref.read(appLockProvider));
    });
  }

  void _maybeAutoPromptBiometrics(AppLockState state) {
    if (_didAutoPromptBiometrics ||
        widget.mode != PinScreenMode.unlock ||
        !widget.autoPromptBiometrics ||
        !state.canUseBiometrics) {
      return;
    }
    _didAutoPromptBiometrics = true;
    unawaited(_triggerBiometrics(silentIfUnavailable: true));
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  void _onDigit(String digit) {
    if (_busy || _isError || _pin.length >= AppLockSettings.pinLength) {
      return;
    }
    final RoundedPolygon? previous = _enteredShapes.isEmpty
        ? null
        : _enteredShapes.last;
    setState(() {
      _pin += digit;
      _enteredShapes.add(pickRandomPinPolygon(_random, previous));
      _errorMessage = null;
    });
    if (_pin.length == AppLockSettings.pinLength) {
      unawaited(_handleComplete(_pin));
    }
  }

  void _onBackspace() {
    if (_busy || _isError || _pin.isEmpty) {
      return;
    }
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      if (_enteredShapes.isNotEmpty) {
        _enteredShapes.removeLast();
      }
      _errorMessage = null;
    });
  }

  void _onClear() {
    if (_busy || _isError || _pin.isEmpty) {
      return;
    }
    setState(() {
      _pin = '';
      _enteredShapes.clear();
      _errorMessage = null;
    });
  }

  String? _digitForKey(LogicalKeyboardKey key) {
    return switch (key) {
      LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0 => '0',
      LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => '1',
      LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => '2',
      LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => '3',
      LogicalKeyboardKey.digit4 || LogicalKeyboardKey.numpad4 => '4',
      LogicalKeyboardKey.digit5 || LogicalKeyboardKey.numpad5 => '5',
      LogicalKeyboardKey.digit6 || LogicalKeyboardKey.numpad6 => '6',
      LogicalKeyboardKey.digit7 || LogicalKeyboardKey.numpad7 => '7',
      LogicalKeyboardKey.digit8 || LogicalKeyboardKey.numpad8 => '8',
      LogicalKeyboardKey.digit9 || LogicalKeyboardKey.numpad9 => '9',
      _ => null,
    };
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final LogicalKeyboardKey key = event.logicalKey;
    final String? digit = _digitForKey(key);
    if (digit != null) {
      _onDigit(digit);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      _onBackspace();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final AppLockState lockState = ref.read(appLockProvider);
      final bool showBiometric =
          (widget.mode == PinScreenMode.unlock ||
              widget.mode == PinScreenMode.verify) &&
          lockState.canUseBiometrics;
      if (showBiometric) {
        unawaited(_triggerBiometrics());
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (widget.mode != PinScreenMode.unlock) {
        Navigator.of(context).maybePop();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _handleComplete(String entered) async {
    if (_isSetupLike) {
      if (!_isConfirming) {
        setState(() {
          _firstPin = entered;
          _pin = '';
          _enteredShapes.clear();
        });
        return;
      }
      if (entered == _firstPin) {
        Navigator.of(context).pop(entered);
        return;
      }
      _showError('PINs do not match', resetSetup: true);
      return;
    }

    setState(() => _busy = true);
    final bool valid = await ref
        .read(appLockProvider.notifier)
        .verifyPin(entered);
    if (!mounted) {
      return;
    }
    if (valid) {
      if (widget.mode == PinScreenMode.unlock) {
        ref.read(appLockProvider.notifier).unlock();
        widget.onUnlocked?.call();
      } else {
        Navigator.of(context).pop(true);
      }
      return;
    }
    setState(() => _busy = false);
    _showError('Incorrect PIN');
  }

  void _showError(String message, {bool resetSetup = false}) {
    HapticFeedback.heavyImpact();
    _resetTimer?.cancel();
    setState(() {
      _isError = true;
      _errorMessage = message;
      _errorCount += 1;
    });
    _resetTimer = Timer(SuhamaMotion.slide + SuhamaMotion.label, () {
      if (!mounted) {
        return;
      }
      setState(() {
        _isError = false;
        _pin = '';
        _enteredShapes.clear();
        if (resetSetup) {
          _firstPin = null;
        }
      });
    });
  }

  Future<void> _triggerBiometrics({bool silentIfUnavailable = false}) async {
    if (_busy) {
      return;
    }
    final AppLockNotifier notifier = ref.read(appLockProvider.notifier);
    final String reason = widget.mode == PinScreenMode.verify
        ? 'Confirm your identity'
        : 'Unlock Suhama';
    final BiometricAuthResult result = await notifier
        .authenticateWithBiometrics(reason: reason);
    if (!mounted) {
      return;
    }
    switch (result) {
      case BiometricAuthResult.success:
        if (widget.mode == PinScreenMode.unlock) {
          notifier.unlock();
          widget.onUnlocked?.call();
        } else {
          Navigator.of(context).pop(true);
        }
      case BiometricAuthResult.canceled:
        break;
      case BiometricAuthResult.lockedOut:
        setState(() => _errorMessage = 'Biometrics locked. Enter your PIN.');
      case BiometricAuthResult.unavailable:
        if (!silentIfUnavailable) {
          setState(() => _errorMessage = 'Biometrics unavailable');
        }
      case BiometricAuthResult.failed:
        setState(() => _errorMessage = 'Biometric unlock failed');
    }
  }

  String get _title {
    return switch (widget.mode) {
      PinScreenMode.unlock => 'Enter PIN',
      PinScreenMode.verify => 'Enter current PIN',
      PinScreenMode.setup =>
        _isConfirming ? 'Confirm PIN' : 'Set a 6-digit PIN',
      PinScreenMode.change =>
        _isConfirming ? 'Confirm new PIN' : 'Set a new 6-digit PIN',
    };
  }

  String get _subtitle {
    return switch (widget.mode) {
      PinScreenMode.unlock => 'Unlock Suhama',
      PinScreenMode.verify => 'Verify your identity to continue',
      PinScreenMode.setup =>
        _isConfirming
            ? 'Enter the same 6 digits again'
            : 'Used to unlock Suhama',
      PinScreenMode.change =>
        _isConfirming
            ? 'Enter the same 6 digits again'
            : 'Choose a new 6-digit PIN',
    };
  }

  IconData get _badgeIcon {
    if (_isError) {
      return Icons.lock_outline_rounded;
    }
    return switch (widget.mode) {
      PinScreenMode.unlock => Icons.lock_outline_rounded,
      PinScreenMode.verify => Icons.verified_user_outlined,
      PinScreenMode.setup || PinScreenMode.change => Icons.pin_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AppLockState>(appLockProvider, (prev, next) {
      if (next.canUseBiometrics) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }
          _maybeAutoPromptBiometrics(next);
        });
      }
    });
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLockState lockState = ref.watch(appLockProvider);
    final bool showBiometric =
        (widget.mode == PinScreenMode.unlock ||
            widget.mode == PinScreenMode.verify) &&
        lockState.canUseBiometrics;
    final bool canPop = widget.mode != PinScreenMode.unlock;

    return PopScope(
      canPop: canPop,
      child: Focus(
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
          backgroundColor: scheme.surface,
          appBar: canPop
              ? AppBar(
                  leading: IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                )
              : null,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double minHeight =
                    constraints.maxHeight > SuhamaSpacing.lg * 2
                    ? constraints.maxHeight - SuhamaSpacing.lg * 2
                    : 0;
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SuhamaSpacing.xxl,
                    vertical: SuhamaSpacing.lg,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: minHeight),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ExpressivePinBadge(icon: _badgeIcon, isError: _isError),
                        const SizedBox(height: SuhamaSpacing.md),
                        AnimatedSwitcher(
                          duration: SuhamaMotion.label,
                          switchInCurve: SuhamaMotion.enter,
                          switchOutCurve: SuhamaMotion.exit,
                          child: Column(
                            key: ValueKey<String>('$_title-$_subtitle'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _title,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall,
                              ),
                              const SizedBox(height: SuhamaSpacing.xs),
                              Text(
                                _subtitle,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: SuhamaSpacing.lg),
                        ExpressivePinIndicator(
                          length: AppLockSettings.pinLength,
                          filledCount: _pin.length,
                          isError: _isError,
                          errorCount: _errorCount,
                          shapes: _enteredShapes,
                        ),
                        const SizedBox(height: SuhamaSpacing.sm),
                        SizedBox(
                          height: SuhamaSpacing.xl,
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: SuhamaMotion.fast,
                              switchInCurve: SuhamaMotion.enter,
                              switchOutCurve: SuhamaMotion.exit,
                              child: _errorMessage == null
                                  ? const SizedBox.shrink()
                                  : Text(
                                      _errorMessage!,
                                      key: ValueKey<String>(
                                        '$_errorMessage-$_errorCount',
                                      ),
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: scheme.error),
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: SuhamaSpacing.md),
                        ExpressivePinKeypad(
                          onDigit: _onDigit,
                          onBackspace: _onBackspace,
                          onClear: _onClear,
                          canBackspace: _pin.isNotEmpty,
                          enabled: !_busy && !_isError,
                          onBiometric: showBiometric
                              ? () => unawaited(_triggerBiometrics())
                              : null,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
