import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/settings/app_settings.dart';
import '../../core/theme/xiantu_colors.dart';

/// Independent Rain / Snow particle layer (per docs/ART_BIBLE.md).
/// Supports [reducedMotion] (renders calm static atmosphere) and [lowPowerMode]
/// (reduces particle density).
class WeatherLayer extends StatelessWidget {
  const WeatherLayer({
    super.key,
    required this.weather,
    required this.progress,
    required this.reducedMotion,
    required this.lowPowerMode,
  });

  final WeatherMode weather;
  final double progress;
  final bool reducedMotion;
  final bool lowPowerMode;

  @override
  Widget build(BuildContext context) {
    if (weather == WeatherMode.clear) {
      return const SizedBox.shrink();
    }
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _WeatherPainter(
            weather: weather,
            phase: reducedMotion ? 0.25 : progress,
            lowPowerMode: lowPowerMode,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _WeatherPainter extends CustomPainter {
  const _WeatherPainter({
    required this.weather,
    required this.phase,
    required this.lowPowerMode,
  });

  final WeatherMode weather;
  final double phase;
  final bool lowPowerMode;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    if (weather == WeatherMode.rain) {
      final int count = lowPowerMode ? 24 : 48;
      final Paint paint = Paint()
        ..color = XiantuColors.mineralBlue.withValues(alpha: 0.34)
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round;

      for (int i = 0; i < count; i++) {
        final double seed = (i + 1) * 0.3719;
        final double t = (phase * 2.4 + seed) % 1.0;
        final double x = ((seed * 13.37) % 1.0) * size.width;
        final double y = t * (size.height + 40) - 20;
        final double length = 14.0 + (i % 4) * 4.5;
        canvas.drawLine(
          Offset(x, y),
          Offset(x - 4.0, y + length),
          paint,
        );
      }
    } else if (weather == WeatherMode.snow) {
      final int count = lowPowerMode ? 20 : 40;
      for (int i = 0; i < count; i++) {
        final double seed = (i + 1) * 0.5173;
        final double t = (phase + seed) % 1.0;
        final double baseX = ((seed * 11.17) % 1.0) * size.width;
        final double sway = math.sin(t * 2 * math.pi + i) * 18.0;
        final double y = t * (size.height + 24) - 12;
        final double radius = 1.4 + (i % 3) * 0.9;
        final Paint paint = Paint()
          ..color = XiantuColors.warmSilk.withValues(alpha: 0.66);
        canvas.drawCircle(Offset(baseX + sway, y), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WeatherPainter oldDelegate) {
    return oldDelegate.weather != weather ||
        oldDelegate.phase != phase ||
        oldDelegate.lowPowerMode != lowPowerMode;
  }
}
