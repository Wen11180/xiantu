import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';

/// Restrained pale-gold Dantian & Dojo resonance halo behind the cultivator.
/// Intensity and radius scale organically with real [cultivationProgress] (0.0..1.0).
///
/// When [outerAlphaOverride] & [radiusSceneWidthOverride] are provided (CODEX-003
/// Mortal Dojo live motion), follows the exact MOTION-001 cultivation tier table
/// (`0/25/65/100%`), synchronized with the 5.6s/5.2s breathing [inhaleAmount]
/// and real cultivation-growth feedback [feedbackAlphaBoost].
class DantianAuraLayer extends StatelessWidget {
  const DantianAuraLayer({
    super.key,
    required this.progress,
    required this.cultivationProgress,
    required this.isQiRealm,
    required this.reducedMotion,
    this.centerOverride,
    this.referenceExtentOverride,
    this.outerAlphaOverride,
    this.radiusSceneWidthOverride,
    this.coveredSceneWidth,
    this.inhaleAmount = 0.0,
    this.feedbackAlphaBoost = 0.0,
    this.intensityMultiplier = 1.0,
  });

  final double progress;
  final double cultivationProgress;
  final bool isQiRealm;
  final bool reducedMotion;
  final Offset? centerOverride;
  final double? referenceExtentOverride;

  /// MOTION-001 cultivation-mapped outer aura alpha (`0.04..0.24`).
  final double? outerAlphaOverride;

  /// MOTION-001 cultivation-mapped radius as fraction of covered scene width (`0.10..0.18`).
  final double? radiusSceneWidthOverride;
  final double? coveredSceneWidth;

  /// Breathing inhale depth [0.0, 1.0] in phase with character breathing.
  final double inhaleAmount;

  /// Temporary +0.06 alpha boost on real cultivation progress increase (1.8s).
  final double feedbackAlphaBoost;

  /// Active cultivation multiplier (1.00 idle -> 1.18 active practice).
  final double intensityMultiplier;

  @override
  Widget build(BuildContext context) {
    if (outerAlphaOverride != null && radiusSceneWidthOverride != null) {
      final double alpha =
          ((outerAlphaOverride! * intensityMultiplier) + feedbackAlphaBoost)
              .clamp(0.0, 0.45);
      if (alpha <= 0.005) {
        return const SizedBox.shrink();
      }
      return RepaintBoundary(
        child: IgnorePointer(
          child: CustomPaint(
            painter: _MotionSpecDantianPainter(
              centerOverride: centerOverride,
              coveredSceneWidth: coveredSceneWidth,
              outerAlpha: alpha,
              radiusFraction: radiusSceneWidthOverride!,
              inhaleAmount: reducedMotion ? 0.0 : inhaleAmount,
              isQiRealm: isQiRealm,
            ),
            size: Size.infinite,
          ),
        ),
      );
    }

    final double effectiveResonance = (isQiRealm ? 0.45 : 0.12) +
        cultivationProgress * (isQiRealm ? 0.55 : 0.65);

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

class _MotionSpecDantianPainter extends CustomPainter {
  const _MotionSpecDantianPainter({
    required this.centerOverride,
    required this.coveredSceneWidth,
    required this.outerAlpha,
    required this.radiusFraction,
    required this.inhaleAmount,
    required this.isQiRealm,
  });

  final Offset? centerOverride;
  final double? coveredSceneWidth;
  final double outerAlpha;
  final double radiusFraction;
  final double inhaleAmount;
  final bool isQiRealm;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final Offset center =
        centerOverride ?? Offset(size.width * 0.5, size.height * 0.65);
    final double sceneWidth = coveredSceneWidth ?? size.width;
    final double breatheScale = 1.0 + 0.045 * inhaleAmount;
    final double outerRadius = sceneWidth * radiusFraction * breatheScale;

    final Paint outerHalo = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          XiantuColors.qiGold.withValues(alpha: outerAlpha),
          (isQiRealm ? XiantuColors.mineralBlue : XiantuColors.qiGold)
              .withValues(alpha: outerAlpha * 0.48),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.52, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: outerRadius));

    canvas.drawCircle(center, outerRadius, outerHalo);

    // Localized lower-Dantian warm core (strengthens progressively with cultivation).
    final double coreRadius = outerRadius * 0.40;
    final double coreAlpha = (outerAlpha * 1.45).clamp(0.0, 0.50);
    final Paint coreGlow = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          XiantuColors.warmSilk.withValues(alpha: coreAlpha),
          XiantuColors.qiGold.withValues(alpha: coreAlpha * 0.62),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: coreRadius));

    canvas.drawCircle(center, coreRadius, coreGlow);
  }

  @override
  bool shouldRepaint(covariant _MotionSpecDantianPainter oldDelegate) {
    return oldDelegate.centerOverride != centerOverride ||
        oldDelegate.coveredSceneWidth != coveredSceneWidth ||
        oldDelegate.outerAlpha != outerAlpha ||
        oldDelegate.radiusFraction != radiusFraction ||
        oldDelegate.inhaleAmount != inhaleAmount ||
        oldDelegate.isQiRealm != isQiRealm;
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
