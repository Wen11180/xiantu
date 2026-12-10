import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/assets/art_asset_manifest.dart';
import '../../core/assets/art_asset_registry.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../state/xiantu_controller.dart';

/// Dedicated engineering & asset diagnostics entry (separated from user-facing
/// Guofeng UI per M1.1 review).
class DeveloperToolsScreen extends StatelessWidget {
  const DeveloperToolsScreen({
    super.key,
    required this.controller,
  });

  final XiantuController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: XiantuColors.xuanPaper,
      appBar: AppBar(
        backgroundColor: XiantuColors.warmSilk,
        foregroundColor: XiantuColors.pineInk,
        elevation: 0,
        title: Text(
          '开发者与资产调试入口',
          style: XiantuTypography.sectionTitle(),
        ),
      ),
      body: AnimatedBuilder(
        animation: controller,
        builder: (BuildContext context, _) {
          final ArtAssetRegistry registry = controller.assetRegistry;
          final AppSettings settings = controller.settings;
          final int approvedCount = registry.approvedReadyAssets.length;
          final int draftCount =
              registry.assetsByStatus(ArtAssetStatus.draft).length;
          final int pendingCount =
              registry.assetsByStatus(ArtAssetStatus.pending).length;
          final int rejectedCount =
              registry.assetsByStatus(ArtAssetStatus.rejected).length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            children: <Widget>[
              // Dev Preview & Labels Card
              XuanPaperCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text('开发预览与审批门禁', style: XiantuTypography.sectionTitle()),
                        const SimulatedModeBadge(
                          label: kReleaseMode ? 'RELEASE 锁定' : 'DEBUG / DEV',
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '未审批素材（pending/draft/rejected）严格禁止进入正式发布版本；仅非 Release 构建支持预览已打包的 draft 素材。',
                      style: XiantuTypography.caption(),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('开发预览模式（允许预览 draft）',
                          style: XiantuTypography.body()),
                      subtitle: Text(
                        kReleaseMode
                            ? '当前为 Release 构建，已强制禁用'
                            : '开启后仅预览状态为 draft 且已打包的素材，并强制叠加未审批水印',
                        style: XiantuTypography.caption(),
                      ),
                      value: settings.effectiveDevDraftPreview,
                      onChanged: kReleaseMode
                          ? null
                          : controller.setDevDraftPreviewEnabled,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('叠加技术资产路径标注', style: XiantuTypography.body()),
                      subtitle: Text(
                        '在场景与人物槽位上显示 assetId、文件路径与 manifest 状态',
                        style: XiantuTypography.caption(),
                      ),
                      value: settings.showDevAssetLabels,
                      onChanged: kReleaseMode
                          ? null
                          : controller.setShowDevAssetLabels,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Storage & Idempotency Diagnostics
              XuanPaperCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('数据可靠性与幂等调试', style: XiantuTypography.sectionTitle()),
                    const SizedBox(height: 8),
                    Text(
                      '存档状态：${controller.loadStatus.name}\n'
                      '已处理唯一事件数：${controller.state.processedEventIds.length}\n'
                      '当前修炼进度共鸣：${(controller.cultivationProgress * 100).toStringAsFixed(1)}%\n'
                      '主动修炼持久化状态：${controller.practiceSession.status.name}'
                      '${controller.practiceSession.sessionEventId != null ? ' (${controller.practiceSession.sessionEventId})' : ''}',
                      style: XiantuTypography.caption(color: XiantuColors.pineInk),
                    ),
                    if (controller.persistenceError != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        controller.persistenceError!,
                        style: XiantuTypography.caption(
                          color: XiantuColors.cinnabarRed,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: GuofengButton(
                            label: '重放上次事件',
                            compact: true,
                            variant: GuofengButtonVariant.secondaryPaper,
                            icon: Icons.replay,
                            onPressed: controller.lastSimulatedEvent == null
                                ? null
                                : () => controller.replayLastEvent(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GuofengButton(
                            label: '重置演示修为',
                            compact: true,
                            variant: GuofengButtonVariant.subtleOutline,
                            icon: Icons.restart_alt,
                            onPressed: () => controller.resetDemoProgress(),
                          ),
                        ),
                      ],
                    ),
                    if (controller.lastFeedbackMessage != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        '最近回执：${controller.lastFeedbackMessage!}',
                        style: XiantuTypography.caption(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Full AI Art Asset Manifest Validation Report
              XuanPaperCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'AI 美术资产审批门禁清单（总计 ${registry.allAssets.length}）',
                      style: XiantuTypography.sectionTitle(),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'approved(通过全部校验): $approvedCount · draft: $draftCount · pending: $pendingCount · rejected: $rejectedCount',
                      style: XiantuTypography.caption(),
                    ),
                    const SizedBox(height: 12),
                    ...registry.allAssets.map((ArtAssetEntry entry) {
                      final AssetValidationReport? report =
                          registry.reportFor(entry.id);
                      final bool ready = report?.isProductionReady ?? false;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: XiantuColors.xuanPaper.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: ready
                                  ? XiantuColors.mountainGreen
                                  : XiantuColors.qiGold.withValues(alpha: 0.45),
                              width: 0.8,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: ready
                                          ? XiantuColors.mountainGreen
                                          : XiantuColors.cinnabarRed,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${ArtAssetRegistry.displayTitleFor(entry.id)} [${entry.status.name}]',
                                      style: XiantuTypography.body()
                                          .copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'ID: ${entry.id} · 路径: ${entry.path}',
                                style: XiantuTypography.caption()
                                    .copyWith(fontSize: 11),
                              ),
                              Text(
                                '规格: ${ArtAssetRegistry.specSummaryFor(entry.id)}',
                                style: XiantuTypography.caption()
                                    .copyWith(fontSize: 11),
                              ),
                              if (report != null && report.issues.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 4),
                                Text(
                                  '门禁未通过项：${report.issues.map(ArtAssetRegistry.issueLabel).join('、')}',
                                  style: XiantuTypography.caption(
                                    color: XiantuColors.cinnabarRed,
                                  ).copyWith(fontSize: 11),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
