import 'package:flutter/material.dart';

import 'xiantu_colors.dart';
import 'xiantu_typography.dart';

/// Restrained cinnabar seal stamp (朱砂印章) for realm titles or chapter marks.
class CinnabarSeal extends StatelessWidget {
  const CinnabarSeal({
    super.key,
    required this.text,
    this.compact = false,
  });

  final String text;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: XiantuColors.cinnabarRed.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: XiantuColors.warmSilk.withValues(alpha: 0.35),
          width: 0.75,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: XiantuColors.warmSilk,
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w600,
          letterSpacing: compact ? 1.0 : 1.8,
          height: 1.2,
          fontFamilyFallback: XiantuTypography.displayFontFallback,
        ),
      ),
    );
  }
}

/// Warm xuan-paper container with delicate qi-gold hairline border.
/// Provides a transparent [Material] surface so nested [ListTile] / [InkWell]
/// splashes render cleanly without framework assertions.
class XuanPaperCard extends StatelessWidget {
  const XuanPaperCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.translucent = false,
    this.darkTone = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool translucent;
  final bool darkTone;

  @override
  Widget build(BuildContext context) {
    final Color background = darkTone
        ? XiantuColors.deepInk.withValues(alpha: translucent ? 0.72 : 0.88)
        : XiantuColors.warmSilk.withValues(alpha: translucent ? 0.86 : 0.96);

    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: darkTone
              ? XiantuColors.qiGold.withValues(alpha: 0.42)
              : XiantuColors.qiGold.withValues(alpha: 0.52),
          width: 0.9,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: XiantuColors.deepInk.withValues(alpha: darkTone ? 0.25 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

enum GuofengButtonVariant {
  primaryInk,
  secondaryPaper,
  subtleOutline,
  cinnabarAccent,
}

class GuofengButton extends StatelessWidget {
  const GuofengButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = GuofengButtonVariant.primaryInk,
    this.compact = false,
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final GuofengButtonVariant variant;
  final bool compact;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null;

    Color bg;
    Color fg;
    Color border;

    switch (variant) {
      case GuofengButtonVariant.primaryInk:
        bg = XiantuColors.pineInk;
        fg = XiantuColors.warmSilk;
        border = XiantuColors.qiGold.withValues(alpha: 0.65);
      case GuofengButtonVariant.secondaryPaper:
        bg = XiantuColors.warmSilk.withValues(alpha: 0.92);
        fg = XiantuColors.pineInk;
        border = XiantuColors.qiGold.withValues(alpha: 0.70);
      case GuofengButtonVariant.subtleOutline:
        bg = XiantuColors.xuanPaper.withValues(alpha: 0.68);
        fg = XiantuColors.pineInk;
        border = XiantuColors.pineInk.withValues(alpha: 0.24);
      case GuofengButtonVariant.cinnabarAccent:
        bg = XiantuColors.cinnabarRed;
        fg = XiantuColors.warmSilk;
        border = XiantuColors.qiGold.withValues(alpha: 0.55);
    }

    if (!enabled) {
      bg = bg.withValues(alpha: 0.45);
      fg = fg.withValues(alpha: 0.6);
    }

    final Widget content = Row(
      mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: compact ? 16 : 18, color: fg),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: compact ? 13 : 14,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.4,
              fontFamilyFallback: XiantuTypography.displayFontFallback,
            ),
          ),
        ),
      ],
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Ink(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 18,
            vertical: compact ? 9 : 12,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: border, width: 0.9),
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Clear indicator required by docs/VERTICAL_SLICE.md & AGENTS.md so simulated
/// movement data is never mistaken for real sensor input.
class SimulatedModeBadge extends StatelessWidget {
  const SimulatedModeBadge({
    super.key,
    this.label = 'M1 模拟数据',
    this.darkSurface = false,
  });

  final String label;
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '当前为模拟运动数据演示模式',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: darkSurface
              ? XiantuColors.deepInk.withValues(alpha: 0.78)
              : XiantuColors.warmSilk.withValues(alpha: 0.90),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: XiantuColors.qiGold.withValues(alpha: 0.65),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: XiantuColors.qiGold,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.4,
                color: darkSurface
                    ? XiantuColors.warmSilk
                    : XiantuColors.pineInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Unified 4-tab Guofeng bottom navigation: 道场、修炼、仙途、吾身.
class GuofengBottomNav extends StatelessWidget {
  const GuofengBottomNav({
    super.key,
    required this.currentIndex,
    required this.onSelected,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;

  static const List<({String label, IconData icon, IconData activeIcon})>
      items = <({String label, IconData icon, IconData activeIcon})>[
    (
      label: '道场',
      icon: Icons.landscape_outlined,
      activeIcon: Icons.landscape,
    ),
    (
      label: '修炼',
      icon: Icons.self_improvement_outlined,
      activeIcon: Icons.self_improvement,
    ),
    (
      label: '仙途',
      icon: Icons.auto_stories_outlined,
      activeIcon: Icons.auto_stories,
    ),
    (
      label: '吾身',
      icon: Icons.person_outline,
      activeIcon: Icons.person,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: XiantuColors.warmSilk.withValues(alpha: 0.96),
        border: Border(
          top: BorderSide(
            color: XiantuColors.qiGold.withValues(alpha: 0.50),
            width: 0.9,
          ),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: XiantuColors.deepInk.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 62,
            child: Row(
              children: List<Widget>.generate(items.length, (int index) {
                final item = items[index];
                final bool selected = index == currentIndex;
                return Expanded(
                  child: Semantics(
                    selected: selected,
                    button: true,
                    label: item.label,
                    child: InkWell(
                      onTap: () => onSelected(index),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: selected ? 20 : 0,
                            height: 2,
                            margin: const EdgeInsets.only(bottom: 4),
                            decoration: BoxDecoration(
                              color: XiantuColors.cinnabarRed,
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                          Icon(
                            selected ? item.activeIcon : item.icon,
                            size: 21,
                            color: selected
                                ? XiantuColors.pineInk
                                : XiantuColors.mutedInk,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 12,
                              letterSpacing: 1.5,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w400,
                              color: selected
                                  ? XiantuColors.pineInk
                                  : XiantuColors.mutedInk,
                              fontFamilyFallback:
                                  XiantuTypography.displayFontFallback,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
