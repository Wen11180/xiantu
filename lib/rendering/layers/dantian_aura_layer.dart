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
    this.isNight = false,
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

  final bool isNight;

  @override
  Widget build(BuildContext context) {
    if (outerAlphaOverride != null && radiusSceneWidthOverride != null) {
      final double alpha =
          ((outerAlphaOverride! * intensityMultiplier) + feedbackAlphaBoost)
              .clamp(0.0, 0.52);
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
              isNight: isNight,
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

/// Restrained translucent foreground breath/Dantian glow rendered strictly
/// ABOVE the opaque seated back-view figure and strictly BELOW the Qi particles
/// and fixed pine/plum foreground (CODEX-003-R1 P2).
///
/// Solves back-view figure occlusion so 0% / 25% / 65% / 100% cultivation tiers
/// and real 1.8s cultivation-gain pulses remain legibly distinguishable while
/// staying whisper-soft, localized to the lower-Dantian anchor, and free of
/// harsh gamey rings or HUD contamination.
class DantianForegroundVeilLayer extends StatelessWidget {
  const DantianForegroundVeilLayer({
    super.key,
    required this.center,
    required this.coveredSceneWidth,
    required this.cultivationProgress,
    required this.reducedMotion,
    required this.inhaleAmount,
    required this.feedbackEnvelope,
    required this.intensityMultiplier,
    required this.isNight,
  });

  final Offset center;
  final double coveredSceneWidth;
  final double cultivationProgress;
  final bool reducedMotion;
  final double inhaleAmount;
  final double feedbackEnvelope;
  final double intensityMultiplier;
  final bool isNight;

  @override
  Widget build(BuildContext context) {
    final double clamped = cultivationProgress.clamp(0.0, 1.0);
    // Keep 0% completely unadorned (素净凡人初境); clear, refined progression across 25/65/100%.
    final double tierVeil = clamped <= 0.01
        ? 0.0
        : (0.095 + math.pow(clamped, 0.88).toDouble() * 0.345);
    final double pulseAdd = reducedMotion ? 0.0 : feedbackEnvelope * 0.26;
    final double breathLift =
        reducedMotion ? 0.0 : (inhaleAmount * 0.040 * (0.35 + 0.65 * clamped));
    final double nightBalance = isNight ? 1.18 : 1.0;
    final double alpha =
        ((tierVeil * intensityMultiplier + pulseAdd + breathLift) *
                nightBalance)
            .clamp(0.0, 0.62);

    if (alpha <= 0.008) {
      return const SizedBox.shrink();
    }

    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _ForegroundDantianVeilPainter(
            center: center,
            coveredSceneWidth: coveredSceneWidth,
            cultivationProgress: clamped,
            alpha: alpha,
            feedbackEnvelope: reducedMotion ? 0.0 : feedbackEnvelope,
            inhaleAmount: reducedMotion ? 0.0 : inhaleAmount,
            isNight: isNight,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _ForegroundDantianVeilPainter extends CustomPainter {
  const _ForegroundDantianVeilPainter({
    required this.center,
    required this.coveredSceneWidth,
    required this.cultivationProgress,
    required this.alpha,
    required this.feedbackEnvelope,
    required this.inhaleAmount,
    required this.isNight,
  });

  final Offset center;
  final double coveredSceneWidth;
  final double cultivationProgress;
  final double alpha;
  final double feedbackEnvelope;
  final double inhaleAmount;
  final bool isNight;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || coveredSceneWidth <= 0) return;

    // Localized lower-Dantian warm ink-gold radiance (strictly bounded to torso/waist silhouette).
    final double baseRadius = coveredSceneWidth *
        (0.064 + 0.082 * cultivationProgress) *
        (1.0 + 0.05 * inhaleAmount + 0.18 * feedbackEnvelope);

    final Color warmCenter =
        isNight ? const Color(0xFFFFF6DC) : const Color(0xFFFFF5D6);
    final Color midGold =
        isNight ? const Color(0xFFE8C87A) : const Color(0xFFD9AE59);

    // 1. Soft translucent warm-gold aura over lower-Dantian (srcOver preserves warm hue on light robes).
    final Paint veilPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          warmCenter.withValues(alpha: (alpha * 0.95).clamp(0.0, 0.56)),
          midGold.withValues(alpha: (alpha * 0.68).clamp(0.0, 0.42)),
          midGold.withValues(alpha: (alpha * 0.20).clamp(0.0, 0.16)),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.36, 0.72, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: baseRadius));
    canvas.drawCircle(center, baseRadius, veilPaint);

    // 2. Tiny serene warm-jade Dantian heart dot (legible across 25/65/100%, whisper-soft).
    final double heartRadius =
        coveredSceneWidth * (0.016 + 0.022 * cultivationProgress);
    final Paint heartPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          warmCenter.withValues(alpha: (alpha * 1.15).clamp(0.0, 0.68)),
          midGold.withValues(alpha: (alpha * 0.45).clamp(0.0, 0.32)),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.48, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: heartRadius));
    canvas.drawCircle(center, heartRadius, heartPaint);

    // 3. Soft feathered ink-gold breath ripple expanding gently only during real cultivation gain pulse.
    if (feedbackEnvelope > 0.01) {
      final double rippleRadius =
          baseRadius * (0.95 + 0.72 * (1.0 - feedbackEnvelope * 0.40));
      final double rippleAlpha = (feedbackEnvelope * 0.34).clamp(0.0, 0.34);
      final Paint ripplePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 + 1.8 * feedbackEnvelope
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0)
        ..color = warmCenter.withValues(alpha: rippleAlpha);
      canvas.drawCircle(center, rippleRadius, ripplePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ForegroundDantianVeilPainter oldDelegate) {
    return oldDelegate.center != center ||
        oldDelegate.coveredSceneWidth != coveredSceneWidth ||
        oldDelegate.cultivationProgress != cultivationProgress ||
        oldDelegate.alpha != alpha ||
        oldDelegate.feedbackEnvelope != feedbackEnvelope ||
        oldDelegate.inhaleAmount != inhaleAmount ||
        oldDelegate.isNight != isNight;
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
    required this.isNight,
  });

  final Offset? centerOverride;
  final double? coveredSceneWidth;
  final double outerAlpha;
  final double radiusFraction;
  final double inhaleAmount;
  final bool isQiRealm;
  final bool isNight;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final Offset center =
        centerOverride ?? Offset(size.width * 0.5, size.height * 0.65);
    final double sceneWidth = coveredSceneWidth ?? size.width;
    final double breatheScale = 1.0 + 0.055 * inhaleAmount;
    // Extend outer silhouette halo slightly beyond shoulders so back-view seated figure
    // frames a serene warm-gold rim aura that scales legibly across 0/25/65/100%.
    final double outerRadius = sceneWidth * radiusFraction * 1.42 * breatheScale;
    final double nightLift = isNight ? 1.15 : 1.0;
    final double effectiveOuter = (outerAlpha * 1.25 * nightLift).clamp(0.0, 0.42);

    final Paint outerHalo = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          XiantuColors.warmSilk.withValues(alpha: effectiveOuter),
          (isQiRealm ? XiantuColors.mineralBlue : XiantuColors.qiGold)
              .withValues(alpha: effectiveOuter * 0.62),
          XiantuColors.qiGold.withValues(alpha: effectiveOuter * 0.18),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.42, 0.74, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: outerRadius));

    canvas.drawCircle(center, outerRadius, outerHalo);

    // Localized lower-Dantian warm core behind silhouette.
    final double coreRadius = outerRadius * 0.46;
    final double coreAlpha = (effectiveOuter * 1.30).clamp(0.0, 0.50);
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
        oldDelegate.isQiRealm != isQiRealm ||
        oldDelegate.isNight != isNight;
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
