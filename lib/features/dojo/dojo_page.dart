import 'package:flutter/material.dart';

import '../../core/settings/app_settings.dart';
import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../domain/engine/cultivation_engine.dart';
import '../../domain/models/cultivator.dart';
import '../../domain/models/realm.dart';
import '../../rendering/scene_composer.dart';
import '../../state/xiantu_controller.dart';

/// 道场 (Dojo / Sanctuary): Full-screen multi-layer scene prioritized,
/// with restrained Guofeng top status bar and bottom cultivation HUD.
class DojoPage extends StatelessWidget {
  const DojoPage({
    super.key,
    required this.controller,
    required this.onStartPracticeTab,
  });

  final XiantuController controller;
  final VoidCallback onStartPracticeTab;

  void _openEnvironmentSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: XiantuColors.warmSilk,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext sheetContext) {
        return AnimatedBuilder(
          animation: controller,
          builder: (BuildContext context, _) {
            final AppSettings s = controller.settings;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text('天时与渲染演示', style: XiantuTypography.sectionTitle()),
                        const SimulatedModeBadge(label: '同母图分层派生'),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text('昼夜光影', style: XiantuTypography.caption()),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: TimeOfDayMode.values.map((TimeOfDayMode mode) {
                        final bool selected = s.timeOfDay == mode;
                        return ChoiceChip(
                          label: Text(mode.label),
                          selected: selected,
                          selectedColor:
                              XiantuColors.pineInk.withValues(alpha: 0.16),
                          onSelected: (_) => controller.setTimeOfDay(mode),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Text('雨雪天气', style: XiantuTypography.caption()),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: WeatherMode.values.map((WeatherMode mode) {
                        final bool selected = s.weather == mode;
                        return ChoiceChip(
                          label: Text(mode.label),
                          selected: selected,
                          selectedColor:
                              XiantuColors.mineralBlue.withValues(alpha: 0.2),
                          onSelected: (_) => controller.setWeather(mode),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('减少动态模式', style: XiantuTypography.body()),
                      subtitle: Text(
                        '静止云雾、呼吸与粒子，避免眩晕',
                        style: XiantuTypography.caption(),
                      ),
                      value: s.reducedMotion,
                      onChanged: controller.setReducedMotion,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('低功耗模式（降帧省电）', style: XiantuTypography.body()),
                      value: s.lowPowerMode,
                      onChanged: controller.setLowPowerMode,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final CultivatorState st = controller.state;
    final RealmDefinition realm = st.realm;
    final bool isDarkLighting =
        controller.settings.timeOfDay == TimeOfDayMode.night ||
            controller.settings.timeOfDay == TimeOfDayMode.dusk;
    final int todaySteps = controller.todaySteps;
    final bool isDiminished =
        todaySteps >= CultivationEngine.dailyDiminishingStepThreshold;

    final double progressRatio = st.realmId == RealmId.mortal
        ? (st.cultivation / 100.0).clamp(0.0, 1.0)
        : 1.0;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Full-screen 9:16 multi-layer scene
        SceneComposer(
          realmId: st.realmId,
          gender: st.gender,
          settings: controller.settings,
          assetRegistry: controller.assetRegistry,
        ),

        // Top & bottom safe-area HUD
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Top Header Bar
                XuanPaperCard(
                  translucent: true,
                  darkTone: isDarkLighting,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: <Widget>[
                      CinnabarSeal(text: realm.name),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '${st.daoName} · ${realm.sceneTitle}',
                              overflow: TextOverflow.ellipsis,
                              style: XiantuTypography.sectionTitle(
                                color: isDarkLighting
                                    ? XiantuColors.warmSilk
                                    : XiantuColors.pineInk,
                              ),
                            ),
                            Text(
                              '功法：${realm.techniqueName} · ${controller.settings.timeOfDay.label}/${controller.settings.weather.label}',
                              overflow: TextOverflow.ellipsis,
                              style: XiantuTypography.caption(
                                color: isDarkLighting
                                    ? XiantuColors.warmSilk
                                        .withValues(alpha: 0.78)
                                    : XiantuColors.mutedInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '天时与环境演示',
                        onPressed: () => _openEnvironmentSheet(context),
                        icon: Icon(
                          Icons.wb_twilight_outlined,
                          color: isDarkLighting
                              ? XiantuColors.qiGold
                              : XiantuColors.pineInk,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // Honest Simulated Indicator Row
                Row(
                  children: <Widget>[
                    SimulatedModeBadge(
                      label: 'M1 模拟运动源',
                      darkSurface: isDarkLighting,
                    ),
                    const SizedBox(width: 8),
                    if (controller.settings.reducedMotion)
                      SimulatedModeBadge(
                        label: '减少动态',
                        darkSurface: isDarkLighting,
                      ),
                  ],
                ),

                const Spacer(),

                // Subtle feedback toast banner if present
                if (controller.lastFeedbackMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: XiantuColors.deepInk.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: XiantuColors.qiGold.withValues(alpha: 0.45),
                          width: 0.7,
                        ),
                      ),
                      child: Text(
                        controller.lastFeedbackMessage!,
                        style: XiantuTypography.caption(
                          color: XiantuColors.warmSilk,
                        ),
                      ),
                    ),
                  ),

                // Bottom Cultivation & Action Panel
                XuanPaperCard(
                  translucent: true,
                  darkTone: isDarkLighting,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  st.realmId == RealmId.mortal
                                      ? '当前修为（凡人→炼气阈值 100）'
                                      : '当前修为（炼气效率 1.15×）',
                                  style: XiantuTypography.caption(
                                    color: isDarkLighting
                                        ? XiantuColors.warmSilk
                                            .withValues(alpha: 0.80)
                                        : XiantuColors.mutedInk,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: <Widget>[
                                    Text(
                                      st.formattedCultivation,
                                      style: XiantuTypography.metricNumber(
                                        size: 26,
                                        color: isDarkLighting
                                            ? XiantuColors.warmSilk
                                            : XiantuColors.pineInk,
                                      ),
                                    ),
                                    if (st.realmId == RealmId.mortal) ...<Widget>[
                                      const SizedBox(width: 4),
                                      Text(
                                        '/ 100',
                                        style: XiantuTypography.caption(
                                          color: isDarkLighting
                                              ? XiantuColors.qiGold
                                              : XiantuColors.mutedInk,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              Text(
                                '今日步数',
                                style: XiantuTypography.caption(
                                  color: isDarkLighting
                                      ? XiantuColors.warmSilk
                                          .withValues(alpha: 0.80)
                                      : XiantuColors.mutedInk,
                                ),
                              ),
                              Text(
                                '$todaySteps',
                                style: XiantuTypography.metricNumber(
                                  size: 20,
                                  color: isDarkLighting
                                      ? XiantuColors.qiGold
                                      : XiantuColors.pineInk,
                                ),
                              ),
                              if (isDiminished)
                                Text(
                                  '超8000步递减(0.45×)',
                                  style: XiantuTypography.caption(
                                    color: XiantuColors.qiGold,
                                  ).copyWith(fontSize: 10),
                                ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progressRatio,
                          minHeight: 6,
                          backgroundColor: isDarkLighting
                              ? XiantuColors.warmSilk.withValues(alpha: 0.16)
                              : XiantuColors.agedPaper,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            XiantuColors.qiGold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: GuofengButton(
                              label: '模拟 +1000步',
                              compact: true,
                              variant: GuofengButtonVariant.secondaryPaper,
                              icon: Icons.directions_walk,
                              onPressed: () => controller
                                  .recordSimulatedWalking(steps: 1000),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GuofengButton(
                              label: '开始修炼',
                              compact: true,
                              variant: GuofengButtonVariant.primaryInk,
                              icon: Icons.self_improvement,
                              onPressed: onStartPracticeTab,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
