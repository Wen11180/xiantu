import 'package:flutter/material.dart';

import '../../core/assets/art_asset_slot.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../domain/models/cultivator.dart';
import '../../domain/models/realm.dart';
import '../../rendering/layers/dantian_aura_layer.dart';
import '../../state/xiantu_controller.dart';
import '../dev/developer_tools_screen.dart';

/// 吾身 (Self / Avatar): Large portrait showcase frame, cultivator identity
/// (male/female switch, editable Dao name), approved cumulative cultivation
/// stats, accessibility preferences, and a single separated entry to
/// [DeveloperToolsScreen].
///
/// Strictly excludes unapproved concept-art features (no 法宝/行囊/气血/真气/体魄/神识)
/// and keeps raw asset paths / pending status lists out of user-facing UI.
///
/// CODEX-002 portrait guard: DOJO-001 `male_mortal` / `female_mortal` drafts are
/// back-facing meditation silhouettes for the Dojo sanctuary only and MUST NOT
/// be reused as front-facing portraits on this page.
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

  void _openDeveloperTools(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext _) => DeveloperToolsScreen(
          controller: controller,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final CultivatorState st = controller.state;
    final RealmDefinition realm = st.realm;
    final AppSettings settings = controller.settings;
    final bool reducedMotion = settings.reducedMotion ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);

    // Guard: DOJO-001 back-facing meditation drafts (`male_mortal` / `female_mortal`)
    // must NOT be displayed as front-facing portraits on SelfProfilePage.
    final bool isBackFacingDojoDraft = st.realmId == RealmId.mortal &&
        settings.effectiveDevDraftPreview;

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

            // Large Portrait Showcase Frame (per UI_REFERENCE.md & ART_BIBLE.md)
            XuanPaperCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(
                    height: 290,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          // Subtle Song-paper scroll backdrop
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  XiantuColors.warmSilk,
                                  XiantuColors.xuanPaper,
                                  XiantuColors.mountainGreen
                                      .withValues(alpha: 0.14),
                                ],
                              ),
                            ),
                          ),
                          // Cultivation-reactive Dantian aura behind portrait
                          DantianAuraLayer(
                            progress: 0.35,
                            cultivationProgress: controller.cultivationProgress,
                            reducedMotion: reducedMotion,
                            isQiRealm: st.realmId != RealmId.mortal,
                          ),
                          // Dedicated full-height front portrait showcase slot
                          // (intentionally blocks back-facing Dojo draft assets)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 14, 22, 12),
                            child: ArtAssetSlot(
                              assetId: st.gender.characterAssetId(st.realmId),
                              registry: controller.assetRegistry,
                              kind: ArtSlotKind.portraitShowcase,
                              fit: BoxFit.contain,
                              allowDevDraftPreview: false,
                              showDevAssetLabels: settings.showDevAssetLabels,
                              overridePlaceholderSubtitle: isBackFacingDojoDraft
                                  ? '正面立绘待独立交付 · 当前道场背影草稿仅用于道场打坐'
                                  : null,
                            ),
                          ),
                          // Top-left realm seal
                          Positioned(
                            top: 10,
                            left: 10,
                            child: CinnabarSeal(
                              text: realm.name,
                              compact: true,
                            ),
                          ),
                          // Top-right gender seal
                          Positioned(
                            top: 10,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: XiantuColors.warmSilk
                                    .withValues(alpha: 0.88),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: XiantuColors.qiGold
                                      .withValues(alpha: 0.55),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                st.gender.label,
                                style: XiantuTypography.caption(
                                  color: XiantuColors.pineInk,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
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
                              '${realm.name}境 · 功法：${realm.techniqueName}',
                              style: XiantuTypography.body(
                                color: XiantuColors.mutedInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${realm.efficiencyMultiplier.toStringAsFixed(2)}×',
                        style: XiantuTypography.metricNumber(
                          size: 20,
                          color: XiantuColors.qiGold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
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
                      Text('修行录', style: XiantuTypography.sectionTitle()),
                      const SimulatedModeBadge(label: '本地存档'),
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
                    '所积修为永久留存，无掉境惩罚；所行每步皆入道心。',
                    style: XiantuTypography.caption(),
                  ),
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
                    child:
                        Text('体验与无障碍设置', style: XiantuTypography.sectionTitle()),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('减少动态模式', style: XiantuTypography.body()),
                    subtitle: Text(
                      '关闭云雾、灵气与光影动画，破境过场使用静态水墨呈现',
                      style: XiantuTypography.caption(),
                    ),
                    value: settings.reducedMotion,
                    onChanged: controller.setReducedMotion,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('低功耗模式（限帧 30fps）',
                        style: XiantuTypography.body()),
                    subtitle: Text(
                      '降低动效帧率以延长续航并减轻发热',
                      style: XiantuTypography.caption(),
                    ),
                    value: settings.lowPowerMode,
                    onChanged: controller.setLowPowerMode,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('环境音效静音', style: XiantuTypography.body()),
                    subtitle: Text(
                      '关闭道场与破境过场的环境音播放',
                      style: XiantuTypography.caption(),
                    ),
                    value: settings.audioMuted,
                    onChanged: controller.setAudioMuted,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Separated Developer & Asset Diagnostics Entry
            XuanPaperCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.tune_outlined,
                  color: XiantuColors.pineInk,
                ),
                title: Text(
                  '开发者与资产调试入口',
                  style: XiantuTypography.sectionTitle(),
                ),
                subtitle: Text(
                  '美术审批门禁清单、开发预览模式、事件幂等重放与存档诊断',
                  style: XiantuTypography.caption(),
                ),
                trailing: const Icon(
                  Icons.chevron_right,
                  color: XiantuColors.mutedInk,
                ),
                onTap: () => _openDeveloperTools(context),
              ),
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
