import 'package:flutter/material.dart';

import '../../core/settings/app_settings.dart';
import '../../core/theme/xiantu_colors.dart';

/// Day/Night lighting layer derived from the same base scene master
/// (per docs/ART_BIBLE.md: "昼夜从同母图派生，不随机重绘").
class LightingLayer extends StatelessWidget {
  const LightingLayer({
    super.key,
    required this.timeOfDay,
  });

  final TimeOfDayMode timeOfDay;

  @override
  Widget build(BuildContext context) {
    late final Gradient gradient;
    switch (timeOfDay) {
      case TimeOfDayMode.dawn:
        gradient = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: <Color>[
            XiantuColors.dawnGlow.withValues(alpha: 0.24),
            XiantuColors.xuanPaper.withValues(alpha: 0.04),
            XiantuColors.mineralBlue.withValues(alpha: 0.08),
          ],
        );
      case TimeOfDayMode.day:
        gradient = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            XiantuColors.warmSilk.withValues(alpha: 0.06),
            Colors.transparent,
            XiantuColors.pineInk.withValues(alpha: 0.04),
          ],
        );
      case TimeOfDayMode.dusk:
        gradient = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            XiantuColors.duskAmber.withValues(alpha: 0.34),
            XiantuColors.qiGold.withValues(alpha: 0.16),
            XiantuColors.deepInk.withValues(alpha: 0.36),
          ],
        );
      case TimeOfDayMode.night:
        gradient = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            XiantuColors.nightSky.withValues(alpha: 0.62),
            XiantuColors.mineralBlue.withValues(alpha: 0.32),
            XiantuColors.deepInk.withValues(alpha: 0.68),
          ],
        );
    }

    return IgnorePointer(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeInOut,
        decoration: BoxDecoration(gradient: gradient),
      ),
    );
  }
}
