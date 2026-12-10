import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';

/// Restrained pale-gold Dantian & Dojo resonance halo behind the cultivator.
/// Intensity and radius scale organically with real [cultivationProgress] (0.0..1.0).
///
/// When [centerOverride] is provided (e.g. from `DojoSceneAnchors.computeDantianCenter`),
/// anchors the aura directly inside the shared `BoxFit.cover` scene coordinate space.
class DantianAuraLayer extends StatelessWidget {
  const DantianAuraLayer({
    super.key,
    required this.progress,
    required this.cultivationProgress,
    required this.isQiRealm,
    required this.reducedMotion,
    this.centerOverride,
    this.referenceExtentOverride,
  });

  final double progress;
  final double cultivationProgress;
  final bool isQiRealm;
  final bool reducedMotion;
  final Offset? centerOverride;
  final double? referenceExtentOverride;

  @override
  Widget build(BuildContext context) {
    final double effectiveResonance =
        (isQiRealm ? 0.45 : 0.12) + cultivationProgress * (isQiRealm ? 0.55 : 0.65);

    if (effectiveResonance <= 0.13) {
      return const SizedBox.shrink();
    }

    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _DantianAuraPainter(
            phase: reducedMotion ? 0.25 : progress,
            resonance: effectiveResonance.clamp(0.0, 1.0),
            isQiRealm: isQiRealm,
            centerOverride: centerOverride,
            referenceExtentOverride: referenceExtentOverride,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _DantianAuraPainter extends CustomPainter {
  const _DantianAuraPainter({
    required this.phase,
    required this.resonance,
    required this.isQiRealm,
    this.centerOverride,
    this.referenceExtentOverride,
  });

  final double phase;
  final double resonance;
  final bool isQiRealm;
  final Offset? centerOverride;
  final double? referenceExtentOverride;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final Offset center =
        centerOverride ?? Offset(size.width * 0.5, size.height * 0.67);
    final double breathe = 1.0 + 0.05 * math.sin(phase * 2 * math.pi * 2.0);
    final double refExtent =
        referenceExtentOverride ?? math.min(size.width, size.height);
    final double baseRadius = refExtent * (0.18 + 0.18 * resonance) * breathe;

    final Paint outerHalo = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          XiantuColors.qiGold.withValues(alpha: 0.22 * resonance),
          (isQiRealm ? XiantuColors.mineralBlue : XiantuColors.mountainGreen)
              .withValues(alpha: 0.12 * resonance),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: baseRadius));

    canvas.drawCircle(center, baseRadius, outerHalo);

    // Subtle core Dantian radiance
    final double coreRadius = baseRadius * 0.34;
    final Paint coreGlow = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          XiantuColors.warmSilk.withValues(alpha: 0.30 * resonance),
          XiantuColors.qiGold.withValues(alpha: 0.16 * resonance),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: coreRadius));

    canvas.drawCircle(center, coreRadius, coreGlow);
  }

  @override
  bool shouldRepaint(covariant _DantianAuraPainter oldDelegate) {
    return oldDelegate.phase != phase ||
        oldDelegate.resonance != resonance ||
        oldDelegate.isQiRealm != isQiRealm ||
        oldDelegate.centerOverride != centerOverride ||
        oldDelegate.referenceExtentOverride != referenceExtentOverride;
  }
}
