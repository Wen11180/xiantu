import 'package:flutter/material.dart';

import 'xiantu_colors.dart';

/// Restrained Guofeng typography scale.
/// Short titles use serif fallback for Song-dynasty inscription feel; body uses
/// crisp system Chinese sans/serif for high readability and accessibility.
class XiantuTypography {
  const XiantuTypography._();

  static const List<String> displayFontFallback = <String>[
    'Songti SC',
    'STSong',
    'Noto Serif CJK SC',
    'Source Han Serif SC',
    'SimSun',
    'serif',
  ];

  static const List<String> bodyFontFallback = <String>[
    'PingFang SC',
    'Noto Sans CJK SC',
    'Microsoft YaHei',
    'sans-serif',
  ];

  static TextStyle displayTitle({Color color = XiantuColors.pineInk}) {
    return TextStyle(
      fontSize: 28,
      height: 1.25,
      letterSpacing: 4.0,
      fontWeight: FontWeight.w600,
      color: color,
      fontFamilyFallback: displayFontFallback,
    );
  }

  static TextStyle realmTitle({Color color = XiantuColors.pineInk}) {
    return TextStyle(
      fontSize: 22,
      height: 1.25,
      letterSpacing: 3.0,
      fontWeight: FontWeight.w600,
      color: color,
      fontFamilyFallback: displayFontFallback,
    );
  }

  static TextStyle sectionTitle({Color color = XiantuColors.pineInk}) {
    return TextStyle(
      fontSize: 16,
      height: 1.35,
      letterSpacing: 1.4,
      fontWeight: FontWeight.w600,
      color: color,
      fontFamilyFallback: displayFontFallback,
    );
  }

  static TextStyle body({Color color = XiantuColors.pineInk}) {
    return TextStyle(
      fontSize: 14,
      height: 1.55,
      letterSpacing: 0.3,
      fontWeight: FontWeight.w400,
      color: color,
      fontFamilyFallback: bodyFontFallback,
    );
  }

  static TextStyle caption({Color color = XiantuColors.mutedInk}) {
    return TextStyle(
      fontSize: 12,
      height: 1.4,
      letterSpacing: 0.3,
      fontWeight: FontWeight.w400,
      color: color,
      fontFamilyFallback: bodyFontFallback,
    );
  }

  static TextStyle metricNumber({
    double size = 24,
    Color color = XiantuColors.pineInk,
  }) {
    return TextStyle(
      fontSize: size,
      height: 1.15,
      letterSpacing: 0.5,
      fontWeight: FontWeight.w600,
      color: color,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      fontFamilyFallback: bodyFontFallback,
    );
  }
}
