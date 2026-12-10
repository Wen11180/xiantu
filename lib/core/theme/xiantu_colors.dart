import 'package:flutter/material.dart';

/// Core color tokens defined in docs/ART_BIBLE.md V1.0.
/// Song-dynasty shanshui bone, blue-green mineral pigment, new oriental ink soul.
class XiantuColors {
  const XiantuColors._();

  // --- Official Art Bible Palette ---
  /// 宣纸白 - Primary warm paper ground
  static const Color xuanPaper = Color(0xFFEEE9DA);

  /// 松烟墨 - Primary ink text & deep shadows
  static const Color pineInk = Color(0xFF283B32);

  /// 苍山绿 - Secondary mountain celadon green
  static const Color mountainGreen = Color(0xFF718F79);

  /// 石青 - Mineral azurite blue-green
  static const Color mineralBlue = Color(0xFF4C7180);

  /// 灵气金 - Subtle spiritual gold hairlines & qi glow
  static const Color qiGold = Color(0xFFC3A16A);

  /// 朱砂红 - Cinnabar seal stamp & restrained accent
  static const Color cinnabarRed = Color(0xFFA04B3D);

  // --- Derived Paper & Ink Surface Tones (same mineral family) ---
  static const Color warmSilk = Color(0xFFF6F2E7);
  static const Color agedPaper = Color(0xFFE3DCC8);
  static const Color deepInk = Color(0xFF1A2822);
  static const Color mutedInk = Color(0xFF53665C);
  static const Color softMist = Color(0xFFDDE3DC);
  static const Color nightSky = Color(0xFF17252B);
  static const Color duskAmber = Color(0xFF7A5645);
  static const Color dawnGlow = Color(0xFFE8D8B8);

  // --- Hairline & Scrim Tokens ---
  static Color goldBorder = qiGold.withValues(alpha: 0.48);
  static Color inkBorder = pineInk.withValues(alpha: 0.14);
  static Color paperOverlay = xuanPaper.withValues(alpha: 0.88);
  static Color paperOverlayStrong = warmSilk.withValues(alpha: 0.94);
  static Color darkOverlay = deepInk.withValues(alpha: 0.72);
}
