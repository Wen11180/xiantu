import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';

/// Restrained pale-gold spiritual qi particle layer.
/// Never flashes; subtly drifts or converges toward Dantian in Qi Refining / Practice.
class QiParticleLayer extends StatelessWidget {
  const QiParticleLayer({
    super.key,
    required this.progress,
    required this.intensity,
    required this.reducedMotion,
    this.convergeToCenter = false,
  });

  final double progress;

  /// 0.0 (none/minimal in Mortal) to 1.0 (active Qi Refining / Breakthrough).
  final double intensity;
  final bool reducedMotion;
  final bool convergeToCenter;

  @override
  Widget build(BuildContext context) {
    if (intensity <= 0.01) {
      return const SizedBox.shrink();
    }
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _QiParticlePainter(
            phase: reducedMotion ? 0.35 : progress,
            intensity: intensity,
            convergeToCenter: convergeToCenter,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _QiParticlePainter extends CustomPainter {
  const _QiParticlePainter({
    required this.phase,
    required this.intensity,
    required this.convergeToCenter,
  });

  final double phase;
  final double intensity;
  final bool convergeToCenter;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final int count = (12 + (18 * intensity)).round();
    final Offset target = Offset(size.width * 0.5, size.height * 0.66);

    for (int i = 0; i < count; i++) {
      final double seed = (i + 1) * 0.61803398875;
      final double localPhase = (phase + seed) % 1.0;

      late final Offset pos;
      late final double alpha;

      if (convergeToCenter) {
        final double angle = seed * 2 * math.pi * 3.0;
        final double startRadius =
            math.min(size.width, size.height) * (0.28 + (i % 5) * 0.05);
        final double radius = startRadius * (1.0 - localPhase);
        pos = Offset(
          target.dx + math.cos(angle + localPhase * 1.2) * radius,
          target.dy + math.sin(angle + localPhase * 1.2) * radius * 0.85,
        );
        alpha = math.sin(localPhase * math.pi) * 0.72 * intensity;
      } else {
        final double xBase = ((seed * 7.13) % 1.0) * size.width;
        final double drift = math.sin(localPhase * 2 * math.pi + i) * 14.0;
        final double y = size.height * (0.82 - localPhase * 0.52);
        pos = Offset(xBase + drift, y);
        alpha = math.sin(localPhase * math.pi) * 0.55 * intensity;
      }

      final double radius = 1.6 + (i % 3) * 0.9;
      final Paint glowPaint = Paint()
        ..color = XiantuColors.qiGold.withValues(alpha: alpha * 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      final Paint corePaint = Paint()
        ..color = XiantuColors.warmSilk.withValues(alpha: alpha);

      canvas.drawCircle(pos, radius * 2.2, glowPaint);
      canvas.drawCircle(pos, radius, corePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _QiParticlePainter oldDelegate) {
    return oldDelegate.phase != phase ||
        oldDelegate.intensity != intensity ||
        oldDelegate.convergeToCenter != convergeToCenter;
  }
}
