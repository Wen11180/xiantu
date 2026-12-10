import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';

/// Restrained pale-gold spiritual qi particle layer.
///
/// In CODEX-003 covered-scene mode ([boundsRect] & [targetAnchor] provided):
/// - Constrains all motes to `nx 0.16–0.84, ny 0.32–0.80` inside the shared
///   `BoxFit.cover` scene rect (never enters top HUD `ny < 0.18`).
/// - Targets the gender-specific lower-Dantian anchor in covered-scene space.
/// - Follows exact MOTION-001 mote counts (`2 / 7 / 15 / 22`) and peak alphas
///   (`0.10 / 0.175 / 0.295 / 0.400`), halved in [lowPowerMode].
/// - Avoids bright night firefly look by softening halo/core luminance at night.
/// - Gently draws 3 motes inward toward [targetAnchor] during real cultivation
///   increase feedback ([feedbackPulse] in `0..1`).
class QiParticleLayer extends StatelessWidget {
  const QiParticleLayer({
    super.key,
    required this.progress,
    required this.intensity,
    required this.reducedMotion,
    this.convergeToCenter = false,
    this.activeSeconds,
    this.boundsRect,
    this.targetAnchor,
    this.moteCountOverride,
    this.peakAlphaOverride,
    this.lowPowerMode = false,
    this.isNight = false,
    this.feedbackPulse = 0.0,
    this.activeMultiplier = 1.0,
  });

  final double progress;

  /// 0.0 (none/minimal in Mortal) to 1.0 (active Qi Refining / Breakthrough).
  final double intensity;
  final bool reducedMotion;
  final bool convergeToCenter;

  final double? activeSeconds;
  final Rect? boundsRect;
  final Offset? targetAnchor;
  final int? moteCountOverride;
  final double? peakAlphaOverride;
  final bool lowPowerMode;
  final bool isNight;
  final double feedbackPulse;
  final double activeMultiplier;

  @override
  Widget build(BuildContext context) {
    if (boundsRect != null &&
        targetAnchor != null &&
        moteCountOverride != null &&
        peakAlphaOverride != null) {
      final int effectiveCount = lowPowerMode
          ? math.max(1, (moteCountOverride! / 2).round())
          : moteCountOverride!;
      if (effectiveCount <= 0 || peakAlphaOverride! <= 0.005) {
        return const SizedBox.shrink();
      }
      return RepaintBoundary(
        child: IgnorePointer(
          child: CustomPaint(
            painter: _CoveredSceneQiPainter(
              activeSeconds: reducedMotion ? 0.0 : (activeSeconds ?? 0.0),
              boundsRect: boundsRect!,
              targetAnchor: targetAnchor!,
              moteCount: effectiveCount,
              peakAlpha:
                  (peakAlphaOverride! * activeMultiplier).clamp(0.0, 0.48),
              reducedMotion: reducedMotion,
              isNight: isNight,
              feedbackPulse: reducedMotion ? 0.0 : feedbackPulse,
            ),
            size: Size.infinite,
          ),
        ),
      );
    }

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

class _CoveredSceneQiPainter extends CustomPainter {
  const _CoveredSceneQiPainter({
    required this.activeSeconds,
    required this.boundsRect,
    required this.targetAnchor,
    required this.moteCount,
    required this.peakAlpha,
    required this.reducedMotion,
    required this.isNight,
    required this.feedbackPulse,
  });

  final double activeSeconds;
  final Rect boundsRect;
  final Offset targetAnchor;
  final int moteCount;
  final double peakAlpha;
  final bool reducedMotion;
  final bool isNight;
  final double feedbackPulse;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || boundsRect.isEmpty) return;

    // Restrained night attenuation so motes read as soft misty qi, not fireflies.
    final double nightFactor = isNight ? 0.84 : 1.0;

    for (int i = 0; i < moteCount; i++) {
      final double seed = (i + 1) * 0.61803398875;
      final double lifetime = 9.0 + (i % 7); // 9..15 seconds per mote
      final double localPhase = reducedMotion
          ? ((seed * 3.17) % 0.68) + 0.16
          : ((activeSeconds / lifetime) + seed) % 1.0;

      // Concentrate motes organically around the lower-Dantian / mid-courtyard corridor.
      final double angle = seed * 2.0 * math.pi * 2.7;
      final double spreadX = boundsRect.width * (0.14 + ((seed * 5.3) % 0.34));
      final double spreadY = boundsRect.height * (0.12 + ((seed * 3.9) % 0.32));

      double x = targetAnchor.dx +
          math.cos(angle) * spreadX +
          math.sin(localPhase * 2.0 * math.pi + i) * 6.0;
      double y = targetAnchor.dy +
          math.sin(angle) * spreadY -
          (localPhase - 0.5) * boundsRect.height * 0.24;

      // Real cultivation increase feedback: gently pull first 3 motes toward Dantian.
      if (feedbackPulse > 0.01 && i < 3) {
        final double pull = 0.42 * feedbackPulse;
        x = x + (targetAnchor.dx - x) * pull;
        y = y + (targetAnchor.dy - y) * pull;
      }

      x = x.clamp(boundsRect.left, boundsRect.right);
      y = y.clamp(boundsRect.top, boundsRect.bottom);

      final double envelope = math.sin(localPhase * math.pi).clamp(0.0, 1.0);
      final double alpha =
          (envelope * peakAlpha * nightFactor).clamp(0.0, 0.45);
      if (alpha <= 0.005) continue;

      final Offset pos = Offset(x, y);
      final double radius = 1.45 + (i % 3) * 0.55;

      // Soft low-alpha radial halo (no trails, no harsh sparkle).
      final Paint haloPaint = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            XiantuColors.qiGold.withValues(alpha: (alpha * 0.72).clamp(0.0, 0.42)),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: pos, radius: radius * 3.0));
      final Paint corePaint = Paint()
        ..color = XiantuColors.warmSilk.withValues(alpha: (alpha * 0.95).clamp(0.0, 0.55));

      canvas.drawCircle(pos, radius * 3.0, haloPaint);
      canvas.drawCircle(pos, radius, corePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CoveredSceneQiPainter oldDelegate) {
    return oldDelegate.activeSeconds != activeSeconds ||
        oldDelegate.boundsRect != boundsRect ||
        oldDelegate.targetAnchor != targetAnchor ||
        oldDelegate.moteCount != moteCount ||
        oldDelegate.peakAlpha != peakAlpha ||
        oldDelegate.reducedMotion != reducedMotion ||
        oldDelegate.isNight != isNight ||
        oldDelegate.feedbackPulse != feedbackPulse;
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
