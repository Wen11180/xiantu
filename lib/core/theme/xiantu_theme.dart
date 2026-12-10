import 'package:flutter/material.dart';

import 'xiantu_colors.dart';
import 'xiantu_typography.dart';

class XiantuTheme {
  const XiantuTheme._();

  static ThemeData build() {
    final ColorScheme scheme = ColorScheme(
      brightness: Brightness.light,
      primary: XiantuColors.pineInk,
      onPrimary: XiantuColors.warmSilk,
      secondary: XiantuColors.mountainGreen,
      onSecondary: XiantuColors.warmSilk,
      tertiary: XiantuColors.qiGold,
      onTertiary: XiantuColors.deepInk,
      error: XiantuColors.cinnabarRed,
      onError: XiantuColors.warmSilk,
      surface: XiantuColors.xuanPaper,
      onSurface: XiantuColors.pineInk,
      surfaceContainerHighest: XiantuColors.agedPaper,
      onSurfaceVariant: XiantuColors.mutedInk,
      outline: XiantuColors.goldBorder,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: XiantuColors.xuanPaper,
      textTheme: TextTheme(
        headlineMedium: XiantuTypography.displayTitle(),
        titleLarge: XiantuTypography.realmTitle(),
        titleMedium: XiantuTypography.sectionTitle(),
        bodyMedium: XiantuTypography.body(),
        bodySmall: XiantuTypography.caption(),
      ),
      dividerTheme: DividerThemeData(
        color: XiantuColors.qiGold.withValues(alpha: 0.35),
        thickness: 0.8,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>((Set<WidgetState> s) {
          return s.contains(WidgetState.selected)
              ? XiantuColors.warmSilk
              : XiantuColors.mutedInk;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color>((Set<WidgetState> s) {
          return s.contains(WidgetState.selected)
              ? XiantuColors.mountainGreen
              : XiantuColors.agedPaper;
        }),
      ),
    );
  }
}
