import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';

/// Programmatic golden Dantian & meridian circulation flow layered over
/// `meridian_base` (separated from character artwork per docs/ART_BIBLE.md).
/// Fictional cultivation imagery only — no medical annotations or claims.
class MeridianFlowLayer extends StatelessWidget {
  const MeridianFlowLayer({
    super.key,
    required this.progress,
    required this.isActive,
    required this.isPaused,
    required this.reducedMotion,
  });

  final double progress;
  final bool isActive;
  final bool isPaused;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _MeridianFlowPainter(
            phase: (reducedMotion || isPaused || !isActive) ? 0.25 : progress,
            intensity: !isActive
                ? 0.25
                : (isPaused ? 0.42 : 0.92),
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _MeridianFlowPainter extends CustomPainter {
  const _MeridianFlowPainter({
    required this.phase,
    required this.intensity,
  });

  final double phase;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final Offset dantian = Offset(size.width * 0.5, size.height * 0.62);
    final Offset crown = Offset(size.width * 0.5, size.height * 0.16);

    // Subtle central golden meridian line from Dantian to crown and limbs.
    final Paint linePaint = Paint()
      ..color = XiantuColors.qiGold.withValues(alpha: 0.36 * intensity)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    final Path centerPath = Path()
      ..moveTo(dantian.dx, dantian.dy)
      ..lineTo(crown.dx, crown.dy);
    canvas.drawPath(centerPath, linePaint);

    final Path leftLoop = Path()
      ..moveTo(dantian.dx, dantian.dy)
      ..cubicTo(
        size.width * 0.24,
        size.height * 0.54,
        size.width * 0.26,
        size.height * 0.28,
        crown.dx,
        crown.dy,
      );
    final Path rightLoop = Path()
      ..moveTo(dantian.dx, dantian.dy)
      ..cubicTo(
        size.width * 0.76,
        size.height * 0.54,
        size.width * 0.74,
        size.height * 0.28,
        crown.dx,
        crown.dy,
      );

    canvas.drawPath(leftLoop, linePaint);
    canvas.drawPath(rightLoop, linePaint);

    // Soft Dantian glow
    final double pulse = 0.88 + 0.12 * math.sin(phase * 2 * math.pi);
    final Paint dantianGlow = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          XiantuColors.qiGold.withValues(alpha: 0.52 * intensity),
          XiantuColors.qiGold.withValues(alpha: 0.14 * intensity),
          XiantuColors.qiGold.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: dantian, radius: 34 * pulse));
    canvas.drawCircle(dantian, 34 * pulse, dantianGlow);

    // Traveling light bead along the central channel
    final double beadY =
        dantian.dy - (dantian.dy - crown.dy) * phase;
    final Paint beadPaint = Paint()
      ..color = XiantuColors.warmSilk.withValues(alpha: 0.88 * intensity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    canvas.drawCircle(Offset(dantian.dx, beadY), 3.0, beadPaint);
  }

  @override
  bool shouldRepaint(covariant _MeridianFlowPainter oldDelegate) {
    return oldDelegate.phase != phase || oldDelegate.intensity != intensity;
  }
}
