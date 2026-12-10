import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Machine-readable visual parameters interpolated from MOTION-001
/// `layer_spec.json` (`0.0 / 0.25 / 0.65 / 1.0` cultivation tiers).
///
/// NOTE: `progress == 1.0` is strictly a visual test tier; it NEVER alters
/// realm breakthrough rules in `CultivationEngine`.
@immutable
class CultivationVisualTier {
  const CultivationVisualTier({
    required this.progress,
    required this.mistAlphaMultiplier,
    required this.auraOuterAlpha,
    required this.auraRadiusSceneWidth,
    required this.qiMotes,
    required this.qiPeakAlpha,
  });

  final double progress;
  final double mistAlphaMultiplier;
  final double auraOuterAlpha;
  final double auraRadiusSceneWidth;
  final int qiMotes;
  final double qiPeakAlpha;

  static const List<CultivationVisualTier> stops = <CultivationVisualTier>[
    CultivationVisualTier(
      progress: 0.0,
      mistAlphaMultiplier: 0.378,
      auraOuterAlpha: 0.040,
      auraRadiusSceneWidth: 0.100,
      qiMotes: 2,
      qiPeakAlpha: 0.100,
    ),
    CultivationVisualTier(
      progress: 0.25,
      mistAlphaMultiplier: 0.403,
      auraOuterAlpha: 0.090,
      auraRadiusSceneWidth: 0.120,
      qiMotes: 7,
      qiPeakAlpha: 0.175,
    ),
    CultivationVisualTier(
      progress: 0.65,
      mistAlphaMultiplier: 0.444,
      auraOuterAlpha: 0.170,
      auraRadiusSceneWidth: 0.152,
      qiMotes: 15,
      qiPeakAlpha: 0.295,
    ),
    CultivationVisualTier(
      progress: 1.0,
      mistAlphaMultiplier: 0.479,
      auraOuterAlpha: 0.240,
      auraRadiusSceneWidth: 0.180,
      qiMotes: 22,
      qiPeakAlpha: 0.400,
    ),
  ];

  static CultivationVisualTier sample(double rawProgress) {
    final double p = rawProgress.clamp(0.0, 1.0);
    for (int i = 0; i < stops.length - 1; i++) {
      final CultivationVisualTier a = stops[i];
      final CultivationVisualTier b = stops[i + 1];
      if (p <= b.progress) {
        final double span = b.progress - a.progress;
        final double t = span <= 0 ? 0.0 : ((p - a.progress) / span).clamp(0.0, 1.0);
        return CultivationVisualTier(
          progress: p,
          mistAlphaMultiplier: _lerp(a.mistAlphaMultiplier, b.mistAlphaMultiplier, t),
          auraOuterAlpha: _lerp(a.auraOuterAlpha, b.auraOuterAlpha, t),
          auraRadiusSceneWidth: _lerp(a.auraRadiusSceneWidth, b.auraRadiusSceneWidth, t),
          qiMotes: _lerp(a.qiMotes.toDouble(), b.qiMotes.toDouble(), t).round(),
          qiPeakAlpha: _lerp(a.qiPeakAlpha, b.qiPeakAlpha, t),
        );
      }
    }
    return stops.last;
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}

/// Restrained whole-figure breathing evaluation per MOTION-001 `motion_spec.md`:
/// - Period: 5.6s idle / 5.2s active cultivation.
/// - Inhale fraction: 42%, exhale fraction: 58%, smooth cosine shaping.
/// - Vertical scale: 1.000..1.008 (idle) / 1.009 (active).
/// - Horizontal scale delta <= 55% of vertical scale delta (avoids lateral bloat).
/// - Contact shadow alpha decreases by at most 0.012 on inhale.
@immutable
class BreathSample {
  const BreathSample({
    required this.inhaleAmount,
    required this.scaleX,
    required this.scaleY,
    required this.shadowAlphaDelta,
  });

  static const BreathSample rest = BreathSample(
    inhaleAmount: 0.0,
    scaleX: 1.0,
    scaleY: 1.0,
    shadowAlphaDelta: 0.0,
  );

  /// Normalized inhale depth [0.0, 1.0].
  final double inhaleAmount;
  final double scaleX;
  final double scaleY;

  /// Non-positive delta subtracted from contact shadow max alpha (<= 0.012).
  final double shadowAlphaDelta;

  static const double idlePeriodSeconds = 5.6;
  static const double activePeriodSeconds = 5.2;
  static const double inhaleFraction = 0.42;
  static const double idleMaxScaleY = 1.008;
  static const double activeMaxScaleY = 1.009;
  static const double horizontalScaleRatio = 0.55;
  static const double maxShadowAlphaReduction = 0.012;

  static BreathSample evaluate({
    required double activeSeconds,
    required bool reducedMotion,
    double activeBlend = 0.0,
  }) {
    if (reducedMotion) {
      return rest;
    }
    final double blend = activeBlend.clamp(0.0, 1.0);
    final double period = idlePeriodSeconds +
        (activePeriodSeconds - idlePeriodSeconds) * blend;
    final double maxScaleY =
        idleMaxScaleY + (activeMaxScaleY - idleMaxScaleY) * blend;

    final double cyclePos = ((activeSeconds % period) / period).clamp(0.0, 1.0);
    final double inhaleAmount;
    if (cyclePos < inhaleFraction) {
      final double u = cyclePos / inhaleFraction;
      inhaleAmount = 0.5 * (1.0 - math.cos(math.pi * u));
    } else {
      final double u = (cyclePos - inhaleFraction) / (1.0 - inhaleFraction);
      inhaleAmount = 0.5 * (1.0 + math.cos(math.pi * u));
    }

    final double dy = (maxScaleY - 1.0) * inhaleAmount;
    final double dx = dy * horizontalScaleRatio;
    return BreathSample(
      inhaleAmount: inhaleAmount,
      scaleX: 1.0 + dx,
      scaleY: 1.0 + dy,
      shadowAlphaDelta: -maxShadowAlphaReduction * inhaleAmount,
    );
  }
}

/// Real cultivation-growth visual pulse envelope (1.8s duration, 4.0s cooldown,
/// +0.06 temporary Dantian aura alpha, triggered ONLY by actual cultivation gain).
class CultivationFeedbackTracker {
  static const double pulseDurationSeconds = 1.8;
  static const double cooldownSeconds = 4.0;
  static const double maxAuraAlphaBoost = 0.06;

  double? _lastPulseStartActiveSeconds;

  /// Records a real cultivation increase event if not on cooldown.
  bool triggerIfReady(double currentActiveSeconds) {
    if (_lastPulseStartActiveSeconds != null &&
        (currentActiveSeconds - _lastPulseStartActiveSeconds!) <
            cooldownSeconds) {
      return false;
    }
    _lastPulseStartActiveSeconds = currentActiveSeconds;
    return true;
  }

  /// Returns normalized pulse envelope [0.0, 1.0] (smooth rise & decay) at [currentActiveSeconds].
  double envelopeAt(double currentActiveSeconds) {
    final double? start = _lastPulseStartActiveSeconds;
    if (start == null) return 0.0;
    final double dt = currentActiveSeconds - start;
    if (dt < 0 || dt >= pulseDurationSeconds) return 0.0;
    return math.sin((dt / pulseDurationSeconds) * math.pi).clamp(0.0, 1.0);
  }

  double auraAlphaBoostAt(double currentActiveSeconds) =>
      maxAuraAlphaBoost * envelopeAt(currentActiveSeconds);
}

/// Smooth active-cultivation intensity ramp (1.00 -> 1.18 over 2.4s on start,
/// 1.18 -> 1.00 over 3.6s on stop) driven by accumulated active time.
class ActiveCultivationRamp {
  static const double startRampSeconds = 2.4;
  static const double stopRampSeconds = 3.6;
  static const double maxMultiplier = 1.18;

  double _blend = 0.0; // 0.0 = idle, 1.0 = active
  double _lastEvaluatedSeconds = 0.0;

  double get blend => _blend;
  double get multiplier => 1.0 + (maxMultiplier - 1.0) * _blend;

  double advanceTo({
    required double activeSeconds,
    required bool isActivePractice,
    required bool reducedMotion,
  }) {
    if (reducedMotion) {
      _blend = isActivePractice ? 1.0 : 0.0;
      _lastEvaluatedSeconds = activeSeconds;
      return multiplier;
    }
    final double dt = (activeSeconds - _lastEvaluatedSeconds).clamp(0.0, 1.0);
    _lastEvaluatedSeconds = activeSeconds;
    if (isActivePractice) {
      _blend = (_blend + dt / startRampSeconds).clamp(0.0, 1.0);
    } else {
      _blend = (_blend - dt / stopRampSeconds).clamp(0.0, 1.0);
    }
    return multiplier;
  }
}
