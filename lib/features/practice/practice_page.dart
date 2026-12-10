import 'package:flutter/material.dart';

import '../../core/assets/art_asset_slot.dart';
import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../domain/models/practice_session.dart';
import '../../domain/models/realm.dart';
import '../../rendering/layers/dantian_aura_layer.dart';
import '../../rendering/layers/meridian_flow_layer.dart';
import '../../rendering/layers/qi_particle_layer.dart';
import '../../rendering/throttled_frame_driver.dart';
import '../../state/xiantu_controller.dart';

/// 修炼 (Practice / ZhouTian): Independent character (`meridian_base`) and
/// separated golden meridian/Dantian effect composition, with lifecycle-aware
/// throttled animation and crash-recovered active session settlement.
class PracticePage extends StatefulWidget {
  const PracticePage({
    super.key,
    required this.controller,
    required this.isVisible,
  });

  final XiantuController controller;
  final bool isVisible;

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final ThrottledFrameDriver _driver;
  bool _isAppForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _driver = ThrottledFrameDriver(
      vsync: this,
      cycleDuration: const Duration(seconds: 6),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncDriver();
  }

  @override
  void didUpdateWidget(covariant PracticePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncDriver();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool foreground = state == AppLifecycleState.resumed;
    if (_isAppForeground != foreground) {
      _isAppForeground = foreground;
      _syncDriver();
    }
  }

  void _syncDriver() {
    final bool systemReduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final bool effectiveReducedMotion =
        widget.controller.settings.reducedMotion || systemReduceMotion;
    final bool shouldRun =
        widget.isVisible && _isAppForeground && !effectiveReducedMotion;
    _driver.updateConfig(
      shouldRun: shouldRun,
      lowPowerMode: widget.controller.settings.lowPowerMode,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _driver.dispose();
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
                          '主动步履 ×2 加成 · 结束归气丹田 · 不重复计步',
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

              if (session.recoveredFromCrash) ...<Widget>[
                const SizedBox(height: 10),
                XuanPaperCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.restore,
                        size: 16,
                        color: XiantuColors.cinnabarRed,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '已从异常退出恢复上次修炼（已积 ${session.accumulatedSteps} 步），可继续或直接收功幂等结算。',
                          style: XiantuTypography.caption(
                            color: XiantuColors.pineInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // Independent Character + Meridian & Dantian Effect Composition Stage
              XuanPaperCard(
                padding: EdgeInsets.zero,
                child: SizedBox(
                  height: 320,
                  child: AnimatedBuilder(
                    animation: _driver,
                    builder: (BuildContext context, _) {
                      final double phase = _driver.phase;
                      return Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: RadialGradient(
                                center: const Alignment(0, 0.14),
                                radius: 0.92,
                                colors: <Color>[
                                  XiantuColors.warmSilk,
                                  XiantuColors.xuanPaper,
                                  XiantuColors.agedPaper,
                                ],
                              ),
                            ),
                          ),
                          // Background Dantian aura scaled with cultivation
                          DantianAuraLayer(
                            progress: phase,
                            cultivationProgress: ctrl.cultivationProgress,
                            isQiRealm: ctrl.state.realmId != RealmId.mortal,
                            reducedMotion: reducedMotion,
                          ),
                          // Independent Character Figure (`meridian_base`)
                          Center(
                            child: ArtAssetSlot(
                              assetId: 'meridian_base',
                              registry: ctrl.assetRegistry,
                              kind: ArtSlotKind.meridianFigure,
                              fit: BoxFit.contain,
                              allowDevDraftPreview:
                                  ctrl.settings.effectiveDevDraftPreview,
                              showDevAssetLabels:
                                  ctrl.settings.showDevAssetLabels,
                            ),
                          ),
                          // Separated Golden Meridian & Dantian Flow Layer
                          MeridianFlowLayer(
                            progress: phase,
                            isActive: session.isActive,
                            isPaused: session.isPaused,
                            reducedMotion: reducedMotion,
                          ),
                          if (session.isRunning)
                            QiParticleLayer(
                              progress: phase,
                              intensity:
                                  (0.45 + ctrl.cultivationProgress * 0.55)
                                      .clamp(0.45, 1.0),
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
                  onPressed: () => ctrl.startPracticeSession(),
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
                            ? () => ctrl.resumePracticeSession()
                            : () => ctrl.pausePracticeSession(),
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
