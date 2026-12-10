import 'package:flutter/material.dart';

import '../../core/assets/art_asset_manifest.dart';
import '../../core/assets/art_asset_registry.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../domain/models/cultivator.dart';
import '../../domain/models/realm.dart';
import '../../state/xiantu_controller.dart';

/// 吾身 (Self / Avatar): Cultivator identity (male/female switch, Dao name),
/// unlocked technique, cumulative movement stats, standardized AI art manifest
/// status viewer, and accessibility/demo controls.
///
/// Strictly excludes unapproved concept-art features (no 法宝/行囊/气血/真气/体魄/神识).
class SelfProfilePage extends StatelessWidget {
  const SelfProfilePage({
    super.key,
    required this.controller,
  });

  final XiantuController controller;

  Future<void> _editDaoName(BuildContext context) async {
    final TextEditingController textCtrl =
        TextEditingController(text: controller.state.daoName);
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: XiantuColors.warmSilk,
          title: Text('修改道号', style: XiantuTypography.sectionTitle()),
          content: TextField(
            controller: textCtrl,
            maxLength: 12,
            autofocus: true,
            decoration: const InputDecoration(hintText: '输入新道号'),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(textCtrl.text.trim()),
              child: const Text('确认'),
            ),
          ],
        );
      },
    );
    textCtrl.dispose();
    if (result != null && result.isNotEmpty) {
      await controller.setDaoName(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final CultivatorState st = controller.state;
    final RealmDefinition realm = st.realm;
    final AppSettings settings = controller.settings;
    final ArtAssetRegistry registry = controller.assetRegistry;
    final int approvedCount = registry.approvedAssets.length;
    final int totalAssets = registry.allAssets.length;

    return Scaffold(
      backgroundColor: XiantuColors.xuanPaper,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: <Widget>[
            // Header
            Row(
              children: <Widget>[
                const CinnabarSeal(text: '吾身', compact: true),
                const SizedBox(width: 10),
                Text('化身与修行录', style: XiantuTypography.realmTitle()),
              ],
            ),
            const SizedBox(height: 12),

            // Identity Card
            XuanPaperCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Text(
                                  st.daoName,
                                  style: XiantuTypography.realmTitle(),
                                ),
                                IconButton(
                                  tooltip: '修改道号',
                                  onPressed: () => _editDaoName(context),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: XiantuColors.mutedInk,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '当前境界：${realm.name} · 功法：${realm.techniqueName}',
                              style: XiantuTypography.body(
                                color: XiantuColors.mutedInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      CinnabarSeal(text: st.gender.label),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('化身切换（同步更新道场人物槽位）', style: XiantuTypography.caption()),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: GuofengButton(
                          label: '男修',
                          compact: true,
                          variant: st.gender == CultivatorGender.male
                              ? GuofengButtonVariant.primaryInk
                              : GuofengButtonVariant.subtleOutline,
                          onPressed: () =>
                              controller.setGender(CultivatorGender.male),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GuofengButton(
                          label: '女修',
                          compact: true,
                          variant: st.gender == CultivatorGender.female
                              ? GuofengButtonVariant.primaryInk
                              : GuofengButtonVariant.subtleOutline,
                          onPressed: () =>
                              controller.setGender(CultivatorGender.female),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Cumulative Stats Card (strictly approved metrics only)
            XuanPaperCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text('修行统计', style: XiantuTypography.sectionTitle()),
                      const SimulatedModeBadge(label: '本地持久化'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _StatTile(
                          label: '累计修为',
                          value: st.formattedCultivation,
                        ),
                      ),
                      Expanded(
                        child: _StatTile(
                          label: '累计步数',
                          value: '${st.totalSteps}',
                        ),
                      ),
                      Expanded(
                        child: _StatTile(
                          label: '主动修炼',
                          value: '${st.activeSessionsCompleted} 次',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '已处理唯一运动事件：${st.processedEventIds.length} 条 · 永久保留修为，无掉境惩罚',
                    style: XiantuTypography.caption(),
                  ),
                  if (controller.lastSimulatedEvent != null) ...<Widget>[
                    const SizedBox(height: 10),
                    GuofengButton(
                      label: '重放上次事件（验证幂等去重）',
                      compact: true,
                      expanded: true,
                      variant: GuofengButtonVariant.subtleOutline,
                      icon: Icons.replay,
                      onPressed: () => controller.replayLastEvent(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Accessibility & Rendering Preferences
            XuanPaperCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 4),
                    child: Text('体验与无障碍设置', style: XiantuTypography.sectionTitle()),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('减少动态模式', style: XiantuTypography.body()),
                    subtitle: Text(
                      '关闭云雾/呼吸/粒子动画，突破过场使用静态呈现',
                      style: XiantuTypography.caption(),
                    ),
                    value: settings.reducedMotion,
                    onChanged: controller.setReducedMotion,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('低功耗模式（降帧 30fps）', style: XiantuTypography.body()),
                    value: settings.lowPowerMode,
                    onChanged: controller.setLowPowerMode,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('环境音效静音', style: XiantuTypography.body()),
                    subtitle: Text(
                      'shared/ambient.mp3 当前为 pending 占位',
                      style: XiantuTypography.caption(),
                    ),
                    value: settings.audioMuted,
                    onChanged: controller.setAudioMuted,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('显示美术占位标注', style: XiantuTypography.body()),
                    subtitle: Text(
                      '默认开启，明确区分待接入正式 AI 美术槽位',
                      style: XiantuTypography.caption(),
                    ),
                    value: settings.showPlaceholderBadges,
                    onChanged: controller.setShowPlaceholderBadges,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Standardized AI Art Asset Manifest Inspector
            XuanPaperCard(
              padding: const EdgeInsets.all(14),
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(top: 8),
                  title: Text(
                    'AI 美术资产清单（已批准 $approvedCount / $totalAssets）',
                    style: XiantuTypography.sectionTitle(),
                  ),
                  subtitle: Text(
                    '绑定 assets/manifest.json · 未人工审查不得标记 approved',
                    style: XiantuTypography.caption(),
                  ),
                  children: registry.allAssets.map((ArtAssetEntry entry) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            margin: const EdgeInsets.only(top: 4),
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: entry.isApproved
                                  ? XiantuColors.mountainGreen
                                  : XiantuColors.cinnabarRed,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '${ArtAssetRegistry.displayTitleFor(entry.id)} [${entry.status.name}]',
                                  style: XiantuTypography.body()
                                      .copyWith(fontSize: 13),
                                ),
                                Text(
                                  '${entry.path} · ${ArtAssetRegistry.specSummaryFor(entry.id)}',
                                  style: XiantuTypography.caption()
                                      .copyWith(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Reset M1 Demo Progress
            GuofengButton(
              label: '重置 M1 演示数据（恢复凡人 0 修为）',
              variant: GuofengButtonVariant.subtleOutline,
              expanded: true,
              icon: Icons.restart_alt,
              onPressed: () => controller.resetDemoProgress(),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: XiantuTypography.caption()),
        const SizedBox(height: 4),
        Text(value, style: XiantuTypography.metricNumber(size: 20)),
      ],
    );
  }
}
