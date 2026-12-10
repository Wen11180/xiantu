import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Restrained moonlit RGB multiplier for `water_shimmer.png` (`[0.62, 0.72, 0.92]`).
const ColorFilter _kWaterNightFilter = ColorFilter.matrix(<double>[
  0.62, 0.0, 0.0, 0.0, 0.0,
  0.0, 0.72, 0.0, 0.0, 0.0,
  0.0, 0.0, 0.92, 0.0, 0.0,
  0.0, 0.0, 0.0, 1.0, 0.0,
]);

/// Restrained moonlit RGB multiplier for `foliage_dapple.png` (`[0.55, 0.68, 0.88]`).
const ColorFilter _kFoliageNightFilter = ColorFilter.matrix(<double>[
  0.55, 0.0, 0.0, 0.0, 0.0,
  0.0, 0.68, 0.0, 0.0, 0.0,
  0.0, 0.0, 0.88, 0.0, 0.0,
  0.0, 0.0, 0.0, 1.0, 0.0,
]);

/// Shared-texture dual-instance cross-fading stream shimmer overlay
/// (`assets/mortal/water_shimmer.png`, 384x640 RGBA, 983,040 B decoded).
///
/// Both instances reuse the EXACT same [AssetImage] provider so Flutter's
/// `ImageCache` holds only a single decoded texture (`shared_texture_required: true`).
class WaterShimmerLayer extends StatelessWidget {
  const WaterShimmerLayer({
    super.key,
    required this.bundlePath,
    required this.coveredSceneRect,
    required this.overlayRect,
    required this.activeSeconds,
    required this.isNight,
    required this.reducedMotion,
    required this.lowPowerMode,
  });

  final String bundlePath;
  final Rect coveredSceneRect;
  final Rect overlayRect;
  final double activeSeconds;
  final bool isNight;
  final bool reducedMotion;
  final bool lowPowerMode;

  static const double dawnPeriodSeconds = 7.3;
  static const double nightPeriodSeconds = 8.9;
  static const double maxAlpha = 0.34;
  static const double reducedMotionAlpha = 0.14;

  @override
  Widget build(BuildContext context) {
    if (coveredSceneRect.isEmpty || overlayRect.isEmpty) {
      return const SizedBox.shrink();
    }

    // Single shared ImageProvider across 1 or 2 instances.
    final AssetImage sharedProvider = AssetImage(bundlePath);
    final double scaleX = coveredSceneRect.width / 1440.0;
    final double scaleY = coveredSceneRect.height / 2560.0;

    Widget buildInstance({
      required Key instanceKey,
      required double alpha,
      required double dxMasterPx,
      required double dyMasterPx,
    }) {
      Widget img = Image(
        key: instanceKey,
        image: sharedProvider,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
      );
      if (isNight) {
        img = ColorFiltered(
          colorFilter: _kWaterNightFilter,
          child: img,
        );
      }
      return Positioned.fromRect(
        rect: overlayRect.shift(Offset(dxMasterPx * scaleX, dyMasterPx * scaleY)),
        child: IgnorePointer(
          child: Opacity(
            opacity: alpha.clamp(0.0, 1.0),
            child: img,
          ),
        ),
      );
    }

    if (reducedMotion) {
      return Stack(
        key: const ValueKey<String>('water_shimmer_layer'),
        clipBehavior: Clip.none,
        children: <Widget>[
          buildInstance(
            instanceKey: const ValueKey<String>('water_shimmer_instance_0'),
            alpha: reducedMotionAlpha,
            dxMasterPx: 0.0,
            dyMasterPx: 0.0,
          ),
        ],
      );
    }

    final double period = isNight ? nightPeriodSeconds : dawnPeriodSeconds;
    final double p0 = (activeSeconds % period) / period;
    final double p1 = ((activeSeconds / period) + 0.5) % 1.0;

    final double a0 = math.sin(p0 * math.pi) * maxAlpha;
    final double a1 = math.sin(p1 * math.pi) * maxAlpha;

    return Stack(
      key: const ValueKey<String>('water_shimmer_layer'),
      clipBehavior: Clip.none,
      children: <Widget>[
        buildInstance(
          instanceKey: const ValueKey<String>('water_shimmer_instance_0'),
          alpha: a0,
          dxMasterPx: -2.0 * p0,
          dyMasterPx: 5.0 * p0,
        ),
        if (!lowPowerMode)
          buildInstance(
            instanceKey: const ValueKey<String>('water_shimmer_instance_1'),
            alpha: a1,
            dxMasterPx: -2.0 * p1,
            dyMasterPx: 5.0 * p1,
          ),
      ],
    );
  }
}

/// Subtle canopy & bamboo light-dapple overlay
/// (`assets/mortal/foliage_dapple.png`, 512x472 RGBA, 966,656 B decoded).
///
/// Disabled automatically in [lowPowerMode] and frozen at static alpha 0.12 in
/// [reducedMotion]. Never applies parallax to the fixed foreground.
class FoliageDappleLayer extends StatelessWidget {
  const FoliageDappleLayer({
    super.key,
    required this.bundlePath,
    required this.coveredSceneRect,
    required this.overlayRect,
    required this.activeSeconds,
    required this.isNight,
    required this.reducedMotion,
    required this.lowPowerMode,
  });

  final String bundlePath;
  final Rect coveredSceneRect;
  final Rect overlayRect;
  final double activeSeconds;
  final bool isNight;
  final bool reducedMotion;
  final bool lowPowerMode;

  static const double dawnPeriodSeconds = 11.7;
  static const double nightPeriodSeconds = 14.3;
  static const double minAlpha = 0.10;
  static const double maxAlpha = 0.26;
  static const double reducedMotionAlpha = 0.12;

  @override
  Widget build(BuildContext context) {
    if (lowPowerMode || coveredSceneRect.isEmpty || overlayRect.isEmpty) {
      return const SizedBox.shrink();
    }

    final double scaleX = coveredSceneRect.width / 1440.0;
    final double period = isNight ? nightPeriodSeconds : dawnPeriodSeconds;
    final double wave = reducedMotion
        ? 0.0
        : math.sin((activeSeconds / period) * 2.0 * math.pi);
    final double alpha = reducedMotion
        ? reducedMotionAlpha
        : minAlpha + (maxAlpha - minAlpha) * (0.5 + 0.5 * wave);
    final double dxMasterPx = reducedMotion ? 0.0 : 2.0 * wave;

    Widget img = Image.asset(
      bundlePath,
      key: const ValueKey<String>('foliage_dapple_image'),
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
    if (isNight) {
      img = ColorFiltered(
        colorFilter: _kFoliageNightFilter,
        child: img,
      );
    }

    return Positioned.fromRect(
      key: const ValueKey<String>('foliage_dapple_layer'),
      rect: overlayRect.shift(Offset(dxMasterPx * scaleX, 0.0)),
      child: IgnorePointer(
        child: Opacity(
          opacity: alpha.clamp(0.0, 1.0),
          child: img,
        ),
      ),
    );
  }
}
