import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../security/app_lock_models.dart';
import '../../security/app_lock_providers.dart';
import '../../theme/suhama_tokens.dart';
import 'pin_screen.dart';

class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _opacity;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final AppLockState initial = ref.read(appLockProvider);
    final bool locked = initial.settings.enabled && initial.isLocked;
    _controller = AnimationController(
      vsync: this,
      duration: SuhamaMotion.medium,
      value: locked ? 1 : 0,
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: SuhamaMotion.enter,
      reverseCurve: SuhamaMotion.exit,
    );
    _controller.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.dismissed && mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _opacity.dispose();
    _controller.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final AppLockNotifier notifier = ref.read(appLockProvider.notifier);
    if (state == AppLifecycleState.paused) {
      notifier.lock();
      if (ref.read(appLockProvider).isLocked && _controller.value < 1) {
        _controller.value = 1;
      }
    } else if (state == AppLifecycleState.resumed) {
      notifier.refreshBiometrics();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AppLockState>(appLockProvider, (prev, next) {
      final bool locked = next.settings.enabled && next.isLocked;
      if (locked) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
    final AppLockState lockState = ref.watch(appLockProvider);
    final bool locked = lockState.settings.enabled && lockState.isLocked;
    final bool showLock = locked || _controller.value > 0;

    return Stack(
      children: [
        ExcludeSemantics(
          excluding: locked,
          child: ExcludeFocus(
            excluding: locked,
            child: IgnorePointer(ignoring: locked, child: widget.child),
          ),
        ),
        if (showLock)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !locked,
              child: FadeTransition(
                opacity: _opacity,
                child: const _LockScreenHost(),
              ),
            ),
          ),
      ],
    );
  }
}

class _LockScreenHost extends StatefulWidget {
  const _LockScreenHost();

  @override
  State<_LockScreenHost> createState() => _LockScreenHostState();
}

class _LockScreenHostState extends State<_LockScreenHost> {
  late final OverlayEntry _entry;

  @override
  void initState() {
    super.initState();
    _entry = OverlayEntry(
      builder: (_) => const PinScreen(mode: PinScreenMode.unlock),
    );
  }

  @override
  void dispose() {
    _entry.remove();
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Overlay(initialEntries: [_entry]);
  }
}
