import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/suhama_tokens.dart';

Widget _pinFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

final List<RoundedPolygon> expressivePinPolygons = [
  MaterialShapes.softBurst,
  MaterialShapes.clover4Leaf,
  MaterialShapes.clover8Leaf,
  MaterialShapes.arch,
  MaterialShapes.square,
  MaterialShapes.slanted,
  MaterialShapes.pentagon,
  MaterialShapes.diamond,
  MaterialShapes.gem,
  MaterialShapes.cookie4Sided,
  MaterialShapes.cookie6Sided,
  MaterialShapes.cookie7Sided,
  MaterialShapes.cookie9Sided,
  MaterialShapes.flower,
  MaterialShapes.puffy,
  MaterialShapes.puffyDiamond,
  MaterialShapes.heart,
  MaterialShapes.sunny,
  MaterialShapes.triangle,
  MaterialShapes.ghostish,
];

RoundedPolygon pickRandomPinPolygon(math.Random random, RoundedPolygon? avoid) {
  if (expressivePinPolygons.length <= 1 || avoid == null) {
    return expressivePinPolygons[random.nextInt(expressivePinPolygons.length)];
  }
  RoundedPolygon picked =
      expressivePinPolygons[random.nextInt(expressivePinPolygons.length)];
  while (picked == avoid) {
    picked =
        expressivePinPolygons[random.nextInt(expressivePinPolygons.length)];
  }
  return picked;
}

class ExpressivePinBadge extends StatelessWidget {
  const ExpressivePinBadge({
    super.key,
    required this.icon,
    required this.isError,
  });

  final IconData icon;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color bgColor = isError
        ? scheme.errorContainer
        : scheme.primaryContainer;
    final Color fgColor = isError
        ? scheme.onErrorContainer
        : scheme.onPrimaryContainer;
    return AnimatedContainer(
      duration: SuhamaMotion.label,
      curve: SuhamaMotion.enter,
      width: SuhamaSizes.pinBadgeSize,
      height: SuhamaSizes.pinBadgeSize,
      decoration: ShapeDecoration(
        color: bgColor,
        shape: MaterialShapeBorder(
          shape: isError
              ? MaterialShapes.softBurst
              : MaterialShapes.cookie9Sided,
        ),
      ),
      child: Center(
        child: AnimatedSwitcher(
          duration: SuhamaMotion.label,
          switchInCurve: SuhamaMotion.enter,
          switchOutCurve: SuhamaMotion.exit,
          child: Icon(
            icon,
            key: ValueKey<String>('${icon.codePoint}_$isError'),
            size: SuhamaSizes.iconLarge + SuhamaSpacing.xs,
            color: fgColor,
          ),
        ),
      ),
    );
  }
}

class ExpressivePinIndicator extends StatefulWidget {
  const ExpressivePinIndicator({
    super.key,
    required this.length,
    required this.filledCount,
    required this.isError,
    required this.errorCount,
    required this.shapes,
  });

  final int length;
  final int filledCount;
  final bool isError;
  final int errorCount;
  final List<RoundedPolygon> shapes;

  @override
  State<ExpressivePinIndicator> createState() => _ExpressivePinIndicatorState();
}

class _ExpressivePinIndicatorState extends State<ExpressivePinIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shakeController;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: SuhamaMotion.slide,
    );
  }

  @override
  void didUpdateWidget(covariant ExpressivePinIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.errorCount != oldWidget.errorCount && widget.errorCount > 0) {
      _shakeController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _shakeController,
      builder: (BuildContext context, Widget? child) {
        final double progress = _shakeController.value;
        final double decay = 1 - progress;
        final double dx = math.sin(progress * math.pi * 6) * 14 * decay;
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (int i = 0; i < widget.length; i++) ...[
            if (i > 0) const SizedBox(width: SuhamaSpacing.md),
            _PinShapeSlot(
              filled: i < widget.filledCount,
              isError: widget.isError,
              polygon: i < widget.shapes.length ? widget.shapes[i] : null,
              activeColor: widget.isError ? scheme.error : scheme.primary,
              emptyBorderColor: widget.isError
                  ? scheme.error
                  : scheme.outlineVariant,
            ),
          ],
        ],
      ),
    );
  }
}

class _PinShapeSlot extends StatefulWidget {
  const _PinShapeSlot({
    required this.filled,
    required this.isError,
    required this.polygon,
    required this.activeColor,
    required this.emptyBorderColor,
  });

  final bool filled;
  final bool isError;
  final RoundedPolygon? polygon;
  final Color activeColor;
  final Color emptyBorderColor;

  @override
  State<_PinShapeSlot> createState() => _PinShapeSlotState();
}

class _PinShapeSlotState extends State<_PinShapeSlot> {
  RoundedPolygon _displayPolygon = expressivePinPolygons.first;

  @override
  void initState() {
    super.initState();
    if (widget.polygon != null) {
      _displayPolygon = widget.polygon!;
    }
  }

  @override
  void didUpdateWidget(covariant _PinShapeSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.polygon != null) {
      _displayPolygon = widget.polygon!;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: SuhamaSizes.pinIndicatorSlot,
      height: SuhamaSizes.pinIndicatorSlot,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedOpacity(
            opacity: widget.filled ? 0 : 1,
            duration: SuhamaMotion.fast,
            curve: SuhamaMotion.enter,
            child: Container(
              width: SuhamaSizes.pinDotSize,
              height: SuhamaSizes.pinDotSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.emptyBorderColor,
                  width: widget.isError ? 2 : 1.5,
                ),
              ),
            ),
          ),
          AnimatedScale(
            scale: widget.filled ? 1 : 0,
            duration: widget.filled ? SuhamaMotion.fast : SuhamaMotion.label,
            curve: widget.filled ? SuhamaMotion.press : SuhamaMotion.exit,
            child: AnimatedRotation(
              turns: widget.filled ? 0 : -0.1,
              duration: SuhamaMotion.fast,
              curve: SuhamaMotion.enter,
              child: SizedBox(
                width: SuhamaSizes.pinShapeSize,
                height: SuhamaSizes.pinShapeSize,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: widget.activeColor,
                    shape: MaterialShapeBorder(shape: _displayPolygon),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ExpressivePinKeypad extends StatelessWidget {
  const ExpressivePinKeypad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    required this.onClear,
    required this.canBackspace,
    required this.enabled,
    this.onBiometric,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final bool canBackspace;
  final bool enabled;
  final VoidCallback? onBiometric;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: SuhamaSizes.pinMaxWidth),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildRow(['1', '2', '3']),
          const SizedBox(height: SuhamaSpacing.md),
          _buildRow(['4', '5', '6']),
          const SizedBox(height: SuhamaSpacing.md),
          _buildRow(['7', '8', '9']),
          const SizedBox(height: SuhamaSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(
                width: SuhamaSizes.pinKeySize,
                height: SuhamaSizes.pinKeySize,
                child: AnimatedSwitcher(
                  duration: SuhamaMotion.label,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  transitionBuilder: _pinFadeScaleTransition,
                  child: onBiometric == null
                      ? const SizedBox.shrink(
                          key: ValueKey<String>('biometric-hidden'),
                        )
                      : _KeypadActionButton(
                          key: const ValueKey<String>('biometric-visible'),
                          icon: Icons.fingerprint_rounded,
                          tooltip: 'Use biometrics',
                          backgroundColor: scheme.secondaryContainer,
                          foregroundColor: scheme.onSecondaryContainer,
                          onTap: enabled ? onBiometric : null,
                        ),
                ),
              ),
              _KeypadDigitButton(
                digit: '0',
                onTap: enabled ? () => onDigit('0') : null,
              ),
              SizedBox(
                width: SuhamaSizes.pinKeySize,
                height: SuhamaSizes.pinKeySize,
                child: _KeypadActionButton(
                  icon: Icons.backspace_outlined,
                  tooltip: 'Delete digit',
                  backgroundColor: scheme.surfaceContainerHighest,
                  foregroundColor: scheme.onSurfaceVariant,
                  onTap: enabled && canBackspace ? onBackspace : null,
                  onLongPress: enabled && canBackspace ? onClear : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final String digit in digits)
          _KeypadDigitButton(
            digit: digit,
            onTap: enabled ? () => onDigit(digit) : null,
          ),
      ],
    );
  }
}

class _KeypadDigitButton extends StatefulWidget {
  const _KeypadDigitButton({required this.digit, required this.onTap});

  final String digit;
  final VoidCallback? onTap;

  @override
  State<_KeypadDigitButton> createState() => _KeypadDigitButtonState();
}

class _KeypadDigitButtonState extends State<_KeypadDigitButton> {
  bool _pressed = false;
  bool _hovered = false;

  void _setPressed(bool value) {
    if (_pressed == value) {
      return;
    }
    setState(() => _pressed = value);
  }

  void _setHovered(bool value) {
    if (_hovered == value) {
      return;
    }
    setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final BorderRadius radius = _pressed ? SuhamaRadii.xl : SuhamaRadii.pill;

    return AnimatedScale(
      scale: _pressed
          ? 0.92
          : _hovered
          ? 1.03
          : 1,
      duration: SuhamaMotion.fast,
      curve: _pressed ? SuhamaMotion.enter : SuhamaMotion.press,
      child: AnimatedContainer(
        duration: SuhamaMotion.fast,
        curve: SuhamaMotion.enter,
        width: SuhamaSizes.pinKeySize,
        height: SuhamaSizes.pinKeySize,
        decoration: BoxDecoration(
          color: _pressed
              ? scheme.primaryContainer
              : scheme.surfaceContainerHigh,
          borderRadius: radius,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: radius,
            onHighlightChanged: _setPressed,
            onHover: _setHovered,
            onTap: widget.onTap == null
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    widget.onTap!();
                  },
            child: Center(
              child: Text(
                widget.digit,
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: _pressed
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeypadActionButton extends StatefulWidget {
  const _KeypadActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
    this.onLongPress,
  });

  final IconData icon;
  final String tooltip;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<_KeypadActionButton> createState() => _KeypadActionButtonState();
}

class _KeypadActionButtonState extends State<_KeypadActionButton> {
  bool _pressed = false;
  bool _hovered = false;

  void _setPressed(bool value) {
    if (_pressed == value) {
      return;
    }
    setState(() => _pressed = value);
  }

  void _setHovered(bool value) {
    if (_hovered == value) {
      return;
    }
    setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onTap != null;
    final BorderRadius radius = _pressed ? SuhamaRadii.xl : SuhamaRadii.pill;

    return Tooltip(
      message: widget.tooltip,
      child: AnimatedOpacity(
        opacity: enabled ? 1 : 0.38,
        duration: SuhamaMotion.fast,
        curve: SuhamaMotion.enter,
        child: AnimatedScale(
          scale: _pressed
              ? 0.92
              : _hovered
              ? 1.03
              : 1,
          duration: SuhamaMotion.fast,
          curve: _pressed ? SuhamaMotion.enter : SuhamaMotion.press,
          child: AnimatedContainer(
            duration: SuhamaMotion.fast,
            curve: SuhamaMotion.enter,
            width: SuhamaSizes.pinKeySize,
            height: SuhamaSizes.pinKeySize,
            decoration: BoxDecoration(
              color: widget.backgroundColor,
              borderRadius: radius,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: radius,
                onHighlightChanged: _setPressed,
                onHover: _setHovered,
                onTap: widget.onTap == null
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        widget.onTap!();
                      },
                onLongPress: widget.onLongPress == null
                    ? null
                    : () {
                        HapticFeedback.mediumImpact();
                        widget.onLongPress!();
                      },
                child: Center(
                  child: Icon(
                    widget.icon,
                    size: SuhamaSizes.iconLarge,
                    color: widget.foregroundColor,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
