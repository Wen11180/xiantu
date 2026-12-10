import 'package:flutter/material.dart';

import '../../core/assets/art_asset_slot.dart';
import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../domain/models/realm.dart';
import '../../rendering/layers/meridian_flow_layer.dart';
import '../../rendering/layers/qi_particle_layer.dart';
import '../../state/xiantu_controller.dart';

/// 修炼 (Practice / ZhouTian): Meridian & Dantian view with active practice
/// session controls. Timer alone grants 0 cultivation; active steps grant ×2
/// and are committed atomically on finish without double counting.
class PracticePage extends StatefulWidget {
  const PracticePage({
    super.key,
    required this.controller,
  });

  final XiantuController controller;

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flowController;

  @override
  void initState() {
    super.initState();
    _flowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _flowController.dispose();
    super.dispose();
  }

  String _formatDuration(int totalSeconds) {
    final int minutes = totalSeconds ~/ 60;
    final int seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final XiantuController ctrl = widget.controller;
    final ActivePracticeSession session = ctrl.practiceSession;
    final RealmDefinition realm = ctrl.state.realm;
    final bool reducedMotion = ctrl.settings.reducedMotion ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);

    return Scaffold(
      backgroundColor: XiantuColors.xuanPaper,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Header
              Row(
                children: <Widget>[
                  const CinnabarSeal(text: '周天', compact: true),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '主动修炼 · ${realm.techniqueName}',
                          style: XiantuTypography.sectionTitle(),
                        ),
                        Text(
                          '主动运动 ×2 加成 · 结束时归气丹田 · 不与日常重复计步',
                          style: XiantuTypography.caption(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Align(
                alignment: Alignment.centerLeft,
                child: SimulatedModeBadge(label: '模拟步履输入 · 计时本身不增修为'),
              ),
              const SizedBox(height: 14),

              // Meridian & Dantian Stage
              XuanPaperCard(
                padding: EdgeInsets.zero,
                child: SizedBox(
                  height: 310,
                  child: AnimatedBuilder(
                    animation: _flowController,
                    builder: (BuildContext context, _) {
                      return Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          // Subtle warm xuan-paper backdrop
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: RadialGradient(
                                center: const Alignment(0, 0.15),
                                radius: 0.9,
                                colors: <Color>[
                                  XiantuColors.warmSilk,
                                  XiantuColors.xuanPaper,
                                  XiantuColors.agedPaper,
                                ],
                              ),
                            ),
                          ),
                          // Character meridian base slot (separate from golden lines)
                          Center(
                            child: ArtAssetSlot(
                              assetId: 'meridian_base',
                              registry: ctrl.assetRegistry,
                              kind: ArtSlotKind.meridianFigure,
                              fit: BoxFit.contain,
                              showPlaceholderBadge:
                                  ctrl.settings.showPlaceholderBadges,
                            ),
                          ),
                          // Separated golden meridian & Dantian glow layer
                          MeridianFlowLayer(
                            progress: _flowController.value,
                            isActive: session.isActive,
                            isPaused: session.isPaused,
                            reducedMotion: reducedMotion,
                          ),
                          if (session.isRunning)
                            QiParticleLayer(
                              progress: _flowController.value,
                              intensity: 0.72,
                              reducedMotion: reducedMotion,
                              convergeToCenter: true,
                            ),
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 10,
                            child: Text(
                              '虚构修仙经脉意象 · 非医学标注',
                              textAlign: TextAlign.center,
                              style: XiantuTypography.caption()
                                  .copyWith(fontSize: 10),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Session Telemetry
              XuanPaperCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: _MetricColumn(
                        label: '运转时长',
                        value: _formatDuration(session.elapsedSeconds),
                        hint: '计时不增修为',
                      ),
                    ),
                    Container(
                      width: 0.8,
                      height: 40,
                      color: XiantuColors.goldBorder,
                    ),
                    Expanded(
                      child: _MetricColumn(
                        label: '本次步数',
                        value: '${session.accumulatedSteps}',
                        hint: '主动 ×2 加成',
                      ),
                    ),
                    Container(
                      width: 0.8,
                      height: 40,
                      color: XiantuColors.goldBorder,
                    ),
                    Expanded(
                      child: _MetricColumn(
                        label: '当前总修为',
                        value: ctrl.state.formattedCultivation,
                        hint: realm.name,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Controls
              if (!session.isActive) ...<Widget>[
                GuofengButton(
                  label: '开启周天修炼',
                  icon: Icons.play_arrow,
                  expanded: true,
                  onPressed: ctrl.startPracticeSession,
                ),
              ] else ...<Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: GuofengButton(
                        label: '模拟步履 +500步',
                        compact: true,
                        variant: GuofengButtonVariant.secondaryPaper,
                        icon: Icons.directions_walk,
                        onPressed: session.isRunning
                            ? () => ctrl.addSimulatedPracticeSteps(500)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GuofengButton(
                        label: '模拟步履 +1000步',
                        compact: true,
                        variant: GuofengButtonVariant.secondaryPaper,
                        icon: Icons.directions_run,
                        onPressed: session.isRunning
                            ? () => ctrl.addSimulatedPracticeSteps(1000)
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: GuofengButton(
                        label: session.isPaused ? '继续修炼' : '暂停（不扣修为）',
                        compact: true,
                        variant: GuofengButtonVariant.subtleOutline,
                        icon: session.isPaused ? Icons.play_arrow : Icons.pause,
                        onPressed: session.isPaused
                            ? ctrl.resumePracticeSession
                            : ctrl.pausePracticeSession,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GuofengButton(
                        label: '收功归气丹田',
                        compact: true,
                        variant: GuofengButtonVariant.primaryInk,
                        icon: Icons.check_circle_outline,
                        onPressed: () => ctrl.finishPracticeSession(),
                      ),
                    ),
                  ],
                ),
              ],
              if (ctrl.lastFeedbackMessage != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  ctrl.lastFeedbackMessage!,
                  textAlign: TextAlign.center,
                  style: XiantuTypography.caption(color: XiantuColors.pineInk),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricColumn extends StatelessWidget {
  const _MetricColumn({
    required this.label,
    required this.value,
    required this.hint,
  });

  final String label;
  final String value;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Text(label, style: XiantuTypography.caption()),
        const SizedBox(height: 4),
        Text(value, style: XiantuTypography.metricNumber(size: 20)),
        const SizedBox(height: 2),
        Text(hint, style: XiantuTypography.caption().copyWith(fontSize: 10)),
      ],
    );
  }
}
