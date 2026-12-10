import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../domain/models/cultivator.dart';
import '../../domain/models/realm.dart';
import '../../state/xiantu_controller.dart';

/// 仙途 (Immortal Path): Continuous Song-dynasty scroll composition connecting
/// all 11 canonical realms (`凡人` -> `飞升成仙`) along an ink-gold spine with
/// scroll end-rollers, preserving true long-scroll layout for future M4 art.
class ImmortalPathPage extends StatelessWidget {
  const ImmortalPathPage({
    super.key,
    required this.controller,
  });

  final XiantuController controller;

  @override
  Widget build(BuildContext context) {
    final CultivatorState st = controller.state;
    final int currentOrder = st.realm.order;
    final bool hasQiBreakthrough = st.hasBrokenThroughTo(RealmId.qiRefining);

    return Scaffold(
      backgroundColor: XiantuColors.xuanPaper,
      body: SafeArea(
        child: CustomScrollView(
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const CinnabarSeal(text: '仙途', compact: true),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '十一重境界长卷',
                            style: XiantuTypography.realmTitle(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '凡人起步，步履不辍，不掉境界，无休息惩罚。当前开放「凡人 → 炼气」，其余九境保留长卷脉络与锁定画位。',
                      style: XiantuTypography.caption(),
                    ),
                    if (hasQiBreakthrough) ...<Widget>[
                      const SizedBox(height: 10),
                      XuanPaperCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: <Widget>[
                            const Icon(
                              Icons.auto_awesome,
                              size: 18,
                              color: XiantuColors.qiGold,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '已成就「炼气」破境，可重温水墨过场（不影响修为）',
                                style: XiantuTypography.caption(
                                  color: XiantuColors.pineInk,
                                ),
                              ),
                            ),
                            GuofengButton(
                              label: '重温破境',
                              compact: true,
                              variant: GuofengButtonVariant.secondaryPaper,
                              onPressed: () => controller
                                  .replayBreakthroughCeremony(RealmId.qiRefining),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Top Scroll Roller
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: _ScrollRollerBar(label: '卷首 · 凡尘初启'),
              ),
            ),

            // Continuous Scroll Body with Connected Ink-Gold Path Spine
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.builder(
                itemCount: RealmCatalog.all.length,
                itemBuilder: (BuildContext context, int index) {
                  final RealmDefinition realm = RealmCatalog.all[index];
                  final bool isCurrent = realm.id == st.realmId;
                  final bool isPassed = realm.order < currentOrder;
                  final bool isLocked = !realm.m1Unlocked;
                  final bool isFirst = index == 0;
                  final bool isLast = index == RealmCatalog.all.length - 1;

                  return _ScrollPathNode(
                    realm: realm,
                    isCurrent: isCurrent,
                    isPassed: isPassed,
                    isLocked: isLocked,
                    isFirst: isFirst,
                    isLast: isLast,
                    currentCultivation: st.formattedCultivation,
                  );
                },
              ),
            ),

            // Bottom Scroll Roller
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: _ScrollRollerBar(label: '卷尾 · 沧溟飞升'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScrollRollerBar extends StatelessWidget {
  const _ScrollRollerBar({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
      decoration: BoxDecoration(
        color: XiantuColors.pineInk,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: XiantuColors.qiGold.withValues(alpha: 0.72),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 18,
            height: 1.0,
            color: XiantuColors.qiGold.withValues(alpha: 0.7),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: XiantuTypography.caption(color: XiantuColors.warmSilk)
                .copyWith(
              letterSpacing: 2.4,
              fontFamilyFallback: XiantuTypography.displayFontFallback,
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 18,
            height: 1.0,
            color: XiantuColors.qiGold.withValues(alpha: 0.7),
          ),
        ],
      ),
    );
  }
}

class _ScrollPathNode extends StatelessWidget {
  const _ScrollPathNode({
    required this.realm,
    required this.isCurrent,
    required this.isPassed,
    required this.isLocked,
    required this.isFirst,
    required this.isLast,
    required this.currentCultivation,
  });

  final RealmDefinition realm;
  final bool isCurrent;
  final bool isPassed;
  final bool isLocked;
  final bool isFirst;
  final bool isLast;
  final String currentCultivation;

  @override
  Widget build(BuildContext context) {
    final Color nodeColor = isCurrent
        ? XiantuColors.cinnabarRed
        : (isPassed
            ? XiantuColors.mountainGreen
            : (isLocked ? XiantuColors.mutedInk : XiantuColors.mineralBlue));

    return Container(
      decoration: BoxDecoration(
        color: XiantuColors.warmSilk.withValues(alpha: isLocked ? 0.62 : 0.94),
        border: Border(
          left: BorderSide(color: XiantuColors.goldBorder, width: 1.0),
          right: BorderSide(color: XiantuColors.goldBorder, width: 1.0),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Left Continuous Ink-Gold Scroll Spine
            SizedBox(
              width: 48,
              child: Column(
                children: <Widget>[
                  Expanded(
                    child: Container(
                      width: 1.6,
                      color: isFirst
                          ? Colors.transparent
                          : (isPassed || isCurrent
                              ? XiantuColors.qiGold
                              : XiantuColors.pineInk.withValues(alpha: 0.16)),
                    ),
                  ),
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isCurrent
                          ? XiantuColors.cinnabarRed
                          : XiantuColors.warmSilk,
                      border: Border.all(color: nodeColor, width: 1.4),
                    ),
                    child: isLocked
                        ? Icon(Icons.lock_outline, size: 13, color: nodeColor)
                        : Text(
                            '${realm.order}',
                            style: XiantuTypography.caption(
                              color: isCurrent
                                  ? XiantuColors.warmSilk
                                  : nodeColor,
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                  ),
                  Expanded(
                    child: Container(
                      width: 1.6,
                      color: isLast
                          ? Colors.transparent
                          : (isPassed
                              ? XiantuColors.qiGold
                              : XiantuColors.pineInk.withValues(alpha: 0.16)),
                    ),
                  ),
                ],
              ),
            ),

            // Right Scroll Chapter Panel
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 14, 12),
                child: Opacity(
                  opacity: isLocked ? 0.65 : 1.0,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? XiantuColors.xuanPaper
                          : XiantuColors.warmSilk.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isCurrent
                            ? XiantuColors.cinnabarRed.withValues(alpha: 0.45)
                            : XiantuColors.qiGold.withValues(alpha: 0.32),
                        width: isCurrent ? 1.1 : 0.75,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Text(
                              realm.name,
                              style: XiantuTypography.sectionTitle(),
                            ),
                            const SizedBox(width: 8),
                            if (isCurrent)
                              const CinnabarSeal(text: '当前境界', compact: true)
                            else if (isPassed)
                              Text(
                                '已历',
                                style: XiantuTypography.caption(
                                  color: XiantuColors.mountainGreen,
                                ),
                              )
                            else if (isLocked)
                              Text(
                                '后续版本解锁',
                                style: XiantuTypography.caption(),
                              )
                            else
                              Text(
                                '待破境',
                                style: XiantuTypography.caption(
                                  color: XiantuColors.mineralBlue,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '道场：${realm.sceneTitle} · 功法：${realm.techniqueName} · 效率 ${realm.efficiencyMultiplier.toStringAsFixed(2)}×',
                          style: XiantuTypography.caption(
                            color: XiantuColors.pineInk,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '「${realm.poetryLine}」',
                          style: XiantuTypography.caption(
                            color: XiantuColors.mutedInk,
                          ).copyWith(
                            fontFamilyFallback:
                                XiantuTypography.displayFontFallback,
                          ),
                        ),
                        if (isCurrent &&
                            realm.breakthroughThreshold != null) ...<Widget>[
                          const SizedBox(height: 6),
                          Text(
                            '当前进度：$currentCultivation / ${realm.breakthroughThreshold}（满值自动突破）',
                            style: XiantuTypography.caption(
                              color: XiantuColors.cinnabarRed,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
