import 'dart:math' as math;

import 'package:m3e_loading_indicator/m3e_loading_indicator.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tsuzuri_tokens.dart';

class ExpressiveLoader extends StatelessWidget {
  const ExpressiveLoader({
    super.key,
    this.contained = false,
    this.size = 48,
    this.color,
  });

  final bool contained;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color activeColor = color ?? scheme.primary;

    if (contained) {
      return M3EContainedLoadingIndicator(
        width: size + 20,
        height: size + 20,
        padding: EdgeInsets.all((size * 0.22).clamp(6.0, 14.0)),
        containerColor: scheme.surfaceContainerHigh,
        indicatorColor: activeColor,
        borderRadius: TsuzuriRadii.xl,
      );
    }

    return SizedBox(
      width: size,
      height: size,
      child: FittedBox(
        fit: BoxFit.contain,
        child: M3ELoadingIndicator(color: activeColor),
      ),
    );
  }
}

class ExpressiveWavyBar extends StatefulWidget {
  const ExpressiveWavyBar({super.key, this.value, this.color});

  final double? value;
  final Color? color;

  @override
  State<ExpressiveWavyBar> createState() => _ExpressiveWavyBarState();
}

class _ExpressiveWavyBarState extends State<ExpressiveWavyBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: TsuzuriMotion.loader,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color indicatorColor = widget.color ?? scheme.primary;
    final Color trackColor = scheme.surfaceContainerHighest;

    return SizedBox(
      height: 10,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? child) {
          return CustomPaint(
            painter: _WavyBarPainter(
              progress: widget.value,
              phase: _controller.value,
              indicatorColor: indicatorColor,
              trackColor: trackColor,
            ),
          );
        },
      ),
    );
  }
}

class _WavyBarPainter extends CustomPainter {
  const _WavyBarPainter({
    required this.progress,
    required this.phase,
    required this.indicatorColor,
    required this.trackColor,
  });

  final double? progress;
  final double phase;
  final Color indicatorColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const double strokeWidth = 4;
    const double wavelength = 36;
    final double amplitude = (size.height - strokeWidth) / 2;
    final double centerY = size.height / 2;
    final double phaseShift = phase * 2 * math.pi;

    final Paint trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final Paint activePaint = Paint()
      ..color = indicatorColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    Path buildWave(double startX, double endX) {
      final Path path = Path();
      final double span = math.max(0, endX - startX);
      final int steps = math.max(12, (span / 2).ceil());
      for (int i = 0; i <= steps; i++) {
        final double x = startX + (span * i / steps);
        final double y =
            centerY +
            amplitude * math.sin((x / wavelength) * 2 * math.pi - phaseShift);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      return path;
    }

    if (progress == null) {
      canvas.drawPath(buildWave(0, size.width), trackPaint);
      final double segmentWidth = size.width * 0.42;
      final double head = (phase * (size.width + segmentWidth)) - segmentWidth;
      final double start = head.clamp(0.0, size.width);
      final double end = (head + segmentWidth).clamp(0.0, size.width);
      if (end > start) {
        canvas.drawPath(buildWave(start, end), activePaint);
      }
      return;
    }

    final double clamped = progress!.clamp(0.0, 1.0);
    final double activeEnd = size.width * clamped;
    canvas.drawPath(
      buildWave(math.min(size.width, activeEnd + 6), size.width),
      trackPaint,
    );
    if (activeEnd > 0) {
      canvas.drawPath(buildWave(0, activeEnd), activePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WavyBarPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.phase != phase ||
        oldDelegate.indicatorColor != indicatorColor ||
        oldDelegate.trackColor != trackColor;
  }
}
