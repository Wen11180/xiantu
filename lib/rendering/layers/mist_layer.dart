import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';

/// Slow-drifting translucent mist layer composited between background mountains
/// and the midground character. Respects [reducedMotion] and [lowPowerMode].
class MistLayer extends StatelessWidget {
  const MistLayer({
    super.key,
    required this.progress,
    required this.reducedMotion,
    this.opacity = 0.32,
  });

  /// Normalized animation phase [0.0, 1.0).
  final double progress;
  final bool reducedMotion;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _MistPainter(
            phase: reducedMotion ? 0.18 : progress,
            opacity: opacity,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _MistPainter extends CustomPainter {
  const _MistPainter({
    required this.phase,
    required this.opacity,
  });

  final double phase;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final List<({double yFactor, double heightFactor, double speed, double alpha})>
        bands = <({double yFactor, double heightFactor, double speed, double alpha})>[
      (yFactor: 0.28, heightFactor: 0.14, speed: 1.0, alpha: 0.55),
      (yFactor: 0.46, heightFactor: 0.18, speed: -0.7, alpha: 0.48),
      (yFactor: 0.64, heightFactor: 0.16, speed: 0.5, alpha: 0.36),
    ];

    for (final band in bands) {
      final double dx =
          math.sin((phase * 2 * math.pi * band.speed)) * size.width * 0.12;
      final double centerY = size.height * band.yFactor;
      final double bandHeight = size.height * band.heightFactor;

      final Rect rect = Rect.fromCenter(
        center: Offset(size.width * 0.5 + dx, centerY),
        width: size.width * 1.45,
        height: bandHeight,
      );

      final Paint paint = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            XiantuColors.warmSilk.withValues(alpha: opacity * band.alpha),
            XiantuColors.softMist.withValues(alpha: opacity * band.alpha * 0.45),
            XiantuColors.warmSilk.withValues(alpha: 0.0),
          ],
          stops: const <double>[0.0, 0.52, 1.0],
        ).createShader(rect);

      canvas.drawOval(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MistPainter oldDelegate) {
    return oldDelegate.phase != phase || oldDelegate.opacity != opacity;
  }
}
