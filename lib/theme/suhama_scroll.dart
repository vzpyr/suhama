import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/platform.dart';

ScrollPhysics suhamaScrollPhysics(BuildContext context) {
  final TargetPlatform platform = Theme.of(context).platform;
  if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) {
    return const BouncingScrollPhysics();
  }
  return const ClampingScrollPhysics();
}

ScrollPhysics suhamaAlwaysScrollablePhysics(BuildContext context) {
  return AlwaysScrollableScrollPhysics(parent: suhamaScrollPhysics(context));
}

class SuhamaScrollBehavior extends MaterialScrollBehavior {
  const SuhamaScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    final TargetPlatform platform = getPlatform(context);
    if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) {
      return const BouncingScrollPhysics();
    }
    return const ClampingScrollPhysics();
  }

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (!suhamaPlatformIsDesktop(getPlatform(context))) {
      return child;
    }
    if (axisDirectionToAxis(details.direction) != Axis.vertical) {
      return child;
    }
    final ScrollController? controller = details.controller;
    if (controller == null) {
      return child;
    }
    return Scrollbar(controller: controller, child: child);
  }
}

class SuhamaHorizontalScroll extends StatefulWidget {
  const SuhamaHorizontalScroll({super.key, required this.builder});

  final Widget Function(BuildContext context, ScrollController controller)
  builder;

  @override
  State<SuhamaHorizontalScroll> createState() => _SuhamaHorizontalScrollState();
}

class _SuhamaHorizontalScrollState extends State<SuhamaHorizontalScroll> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_controller.hasClients) {
      return;
    }
    if (!HardwareKeyboard.instance.isShiftPressed) {
      return;
    }
    final double dy = event.scrollDelta.dy;
    if (dy == 0) {
      return;
    }
    final ScrollPosition position = _controller.position;
    final double target = (position.pixels + dy).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      position.pointerScroll(dy);
      event.respond(allowPlatformDefault: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final Widget child = widget.builder(context, _controller);
    return Listener(
      onPointerSignal: _handlePointerSignal,
      child: suhamaIsDesktop(context)
          ? Scrollbar(
              controller: _controller,
              thumbVisibility: false,
              child: child,
            )
          : child,
    );
  }
}
