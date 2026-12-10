import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';
import '../dojo_scene_anchors.dart';

/// Slow-drifting translucent mist layer composited between background mountains
/// and the midground character.
///
/// When [mistBundlePath] and [coveredSceneRect] are provided (active draft preview
/// or approved `mist.png`), renders the actual seamlessly horizontally tiled
/// mist texture (`tile_x: true`) aligned to [anchors] (`y = 550/2560`,
/// `h = 810/2560`). Supports independent multi-period active time ([activeSeconds]
/// / [periodSeconds]: 42s dawn, 54s night) and cultivation-mapped alpha multiplier.
class MistLayer extends StatelessWidget {
  const MistLayer({
    super.key,
    required this.progress,
    required this.reducedMotion,
    this.opacity = 0.32,
    this.mistBundlePath,
    this.coveredSceneRect,
    this.anchors = DojoSceneAnchors.mortalDojoDraft,
    this.cultivationProgress = 0.0,
    this.colorFilter,
    this.activeSeconds,
    this.periodSeconds = 42.0,
    this.alphaMultiplierOverride,
  });

  /// Normalized animation phase [0.0, 1.0) (used for procedural fallback).
  final double progress;
  final bool reducedMotion;
  final double opacity;

  /// Optional bundled mist texture path (`assets/shared/mist.png`) when active.
  final String? mistBundlePath;

  /// Shared `BoxFit.cover` scene rectangle so mist stays locked to the mountains.
  final Rect? coveredSceneRect;

  /// Anchor spec providing mist vertical band and alpha multiplier.
  final DojoSceneAnchors anchors;

  /// Real cultivation progress [0.0, 1.0] for subtle atmospheric resonance.
  final double cultivationProgress;

  /// Optional independent color filter (used in dedicated night-pair mode so
  /// mist matches moonlit palette without tinting the baked night background).
  final ColorFilter? colorFilter;

  /// Continuous accumulated active seconds for incommensurate 42s/54s drift.
  final double? activeSeconds;
  final double periodSeconds;

  /// Optional exact cultivation-mapped mist alpha multiplier (`0.378..0.479`).
  final double? alphaMultiplierOverride;

  @override
  Widget build(BuildContext context) {
    if (mistBundlePath != null &&
        coveredSceneRect != null &&
        !coveredSceneRect!.isEmpty) {
      return _buildTexturedMist(
        bundlePath: mistBundlePath!,
        sceneRect: coveredSceneRect!,
      );
    }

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

  Widget _buildTexturedMist({
    required String bundlePath,
    required Rect sceneRect,
  }) {
    final Rect bandRect = anchors.computeMistBandRect(sceneRect);
    final double tileWidth = bandRect.height; // 1024x1024 square seamless tile
    final double rawPhase = activeSeconds != null && periodSeconds > 0
        ? (activeSeconds! / periodSeconds) % 1.0
        : (progress % 1.0);
    final double phase = reducedMotion ? 0.0 : rawPhase;
    final double shiftX = -phase * tileWidth;
    final int tileCount = (bandRect.width / tileWidth).ceil() + 2;

    final double baseAlpha = alphaMultiplierOverride ??
        (anchors.mistAlphaMultiplier *
            (0.90 + 0.24 * cultivationProgress.clamp(0.0, 1.0)));
    // Very low-amplitude alpha breathing when active; static in reducedMotion.
    final double breathMod = reducedMotion || activeSeconds == null
        ? 0.0
        : 0.015 * math.sin((activeSeconds! / periodSeconds) * 2.0 * math.pi);
    final double effectiveAlpha = (baseAlpha + breathMod).clamp(0.28, 0.56);

    Widget tiledStack = Stack(
      clipBehavior: Clip.hardEdge,
      children: List<Widget>.generate(tileCount, (int index) {
        return Positioned(
          left: shiftX + index * tileWidth,
          top: 0,
          width: tileWidth,
          height: bandRect.height,
          child: Image.asset(
            bundlePath,
            key: index == 0
                ? const ValueKey<String>('mist_texture_tile_0')
                : null,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          ),
        );
      }),
    );

    if (colorFilter != null) {
      tiledStack = ColorFiltered(
        key: const ValueKey<String>('mist_night_color_filter'),
        colorFilter: colorFilter!,
        child: tiledStack,
      );
    }

    return RepaintBoundary(
      child: IgnorePointer(
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned.fromRect(
              rect: bandRect,
              child: ClipRect(
                child: Opacity(
                  opacity: effectiveAlpha,
                  child: tiledStack,
                ),
              ),
            ),
          ],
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
