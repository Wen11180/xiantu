import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../domain/models/cultivator.dart';
import '../../domain/models/realm.dart';
import '../../state/xiantu_controller.dart';

/// 仙途 (Immortal Path): Scroll displaying all 11 canonical realms.
/// Mortal and Qi Refining are unlocked in M1; the remaining 9 realms are
/// preserved in data and clearly displayed as locked for future milestones.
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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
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
                      'M1 垂直切片开放「凡人 → 炼气」完整闭环；其余九境保留数据与锁定展示，不掉境界、无休息惩罚。',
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
                                '已成就「炼气」破境，可随时重温过场（不影响修为）',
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
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverList.separated(
                itemCount: RealmCatalog.all.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (BuildContext context, int index) {
                  final RealmDefinition realm = RealmCatalog.all[index];
                  final bool isCurrent = realm.id == st.realmId;
                  final bool isPassed = realm.order < currentOrder;
                  final bool isLocked = !realm.m1Unlocked;

                  return _RealmScrollCard(
                    realm: realm,
                    isCurrent: isCurrent,
                    isPassed: isPassed,
                    isLocked: isLocked,
                    currentCultivation: st.formattedCultivation,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RealmScrollCard extends StatelessWidget {
  const _RealmScrollCard({
    required this.realm,
    required this.isCurrent,
    required this.isPassed,
    required this.isLocked,
    required this.currentCultivation,
  });

  final RealmDefinition realm;
  final bool isCurrent;
  final bool isPassed;
  final bool isLocked;
  final String currentCultivation;

  @override
  Widget build(BuildContext context) {
    final Color accentColor = isCurrent
        ? XiantuColors.cinnabarRed
        : (isPassed
            ? XiantuColors.mountainGreen
            : (isLocked ? XiantuColors.mutedInk : XiantuColors.mineralBlue));

    return Opacity(
      opacity: isLocked ? 0.66 : 1.0,
      child: XuanPaperCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Realm Order Marker
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.55),
                  width: 0.9,
                ),
              ),
              child: isLocked
                  ? Icon(Icons.lock_outline, size: 16, color: accentColor)
                  : Text(
                      '${realm.order}',
                      style: XiantuTypography.metricNumber(
                        size: 15,
                        color: accentColor,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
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
                          style: XiantuTypography.caption(
                            color: XiantuColors.mutedInk,
                          ),
                        )
                      else
                        Text(
                          '待突破',
                          style: XiantuTypography.caption(
                            color: XiantuColors.mineralBlue,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '道场：${realm.sceneTitle} · 功法：${realm.techniqueName} · 效率 ${realm.efficiencyMultiplier.toStringAsFixed(2)}×',
                    style: XiantuTypography.caption(color: XiantuColors.pineInk),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    realm.sceneSummary,
                    style: XiantuTypography.caption(),
                  ),
                  if (isCurrent && realm.breakthroughThreshold != null) ...<Widget>[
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
          ],
        ),
      ),
    );
  }
}
