import 'package:flutter/material.dart';

import '../../core/assets/art_asset_registry.dart';
import '../../core/assets/art_asset_slot.dart';
import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../domain/models/realm.dart';
import '../../rendering/layers/dantian_aura_layer.dart';
import '../../rendering/layers/mist_layer.dart';
import '../../rendering/layers/qi_particle_layer.dart';
import '../../rendering/media/ambient_audio_service.dart';

/// 8-second Mortal -> Qi Refining breakthrough ceremony per docs/ART_BIBLE.md:
/// 0–2s: Thin mist gathers
/// 2–4s: Pale-gold ink-dots converge
/// 4–6s: Dantian subtle glow
/// 6–8s: Ink-wash transition into bamboo forest + programmatic realm stamp.
///
/// M1.1 enhancements:
/// - App lifecycle pause/resume via [WidgetsBindingObserver]
/// - Formal video readiness check via [AmbientAudioCoordinator] with clean
///   static/ink-wash fallback when `reducedMotion` is enabled or asset is pending
/// - Respects `audioMuted`, `allowDevDraftPreview`, and `showDevAssetLabels`
class BreakthroughOverlay extends StatefulWidget {
  const BreakthroughOverlay({
    super.key,
    required this.targetRealm,
    required this.reducedMotion,
    required this.audioMuted,
    required this.isReplay,
    required this.assetRegistry,
    required this.audioCoordinator,
    required this.allowDevDraftPreview,
    required this.showDevAssetLabels,
    required this.onComplete,
  });

  final RealmId targetRealm;
  final bool reducedMotion;
  final bool audioMuted;
  final bool isReplay;
  final ArtAssetRegistry assetRegistry;
  final AmbientAudioCoordinator audioCoordinator;
  final bool allowDevDraftPreview;
  final bool showDevAssetLabels;
  final VoidCallback onComplete;

  @override
  State<BreakthroughOverlay> createState() => _BreakthroughOverlayState();
}

class _BreakthroughOverlayState extends State<BreakthroughOverlay>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
    if (widget.reducedMotion) {
      _controller.value = 1.0;
    } else {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant BreakthroughOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reducedMotion != widget.reducedMotion) {
      if (widget.reducedMotion) {
        _controller.stop();
        _controller.value = 1.0;
      } else if (_controller.value < 1.0) {
        _controller.forward();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.reducedMotion) return;
    if (state == AppLifecycleState.resumed) {
      if (_controller.value < 1.0 && !_controller.isAnimating) {
        _controller.forward();
      }
    } else {
      _controller.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  String _stageCaption(double t) {
    if (t < 0.25) return '山岚起薄雾，尘心渐澄明';
    if (t < 0.50) return '天地淡金墨点，缓缓向身收束';
    if (t < 0.75) return '丹田微亮，第一缕真气初生';
    return '水墨晕染移景，踏入幽静竹林';
  }

  @override
  Widget build(BuildContext context) {
    final RealmDefinition realm = RealmCatalog.byId(widget.targetRealm);
    final bool hasApprovedVideo =
        widget.audioCoordinator.hasApprovedBreakthroughVideo;

    return Material(
      color: XiantuColors.deepInk.withValues(alpha: 0.94),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? child) {
          final double t = _controller.value;
          final bool finished = t >= 0.98;
          final double qiIntensity = t < 0.25
              ? t * 1.6
              : (t < 0.75 ? 0.95 : 0.75);
          final double dantianGlow =
              t >= 0.45 ? ((t - 0.45) / 0.30).clamp(0.0, 1.0) : 0.0;
          final double revealOpacity =
              t >= 0.70 ? ((t - 0.70) / 0.30).clamp(0.0, 1.0) : 0.0;

          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // Ink-wash transition backdrop (also serves as calm static fallback)
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Color.lerp(
                        XiantuColors.deepInk,
                        XiantuColors.mineralBlue,
                        revealOpacity * 0.45,
                      )!,
                      Color.lerp(
                        XiantuColors.pineInk,
                        XiantuColors.mountainGreen,
                        revealOpacity * 0.35,
                      )!,
                      XiantuColors.deepInk,
                    ],
                  ),
                ),
              ),

              // 0-2s Thin mist
              MistLayer(
                progress: t,
                reducedMotion: widget.reducedMotion,
                opacity: 0.36,
              ),

              // 2-4s Pale gold convergence
              QiParticleLayer(
                progress: t,
                intensity: qiIntensity,
                reducedMotion: widget.reducedMotion,
                convergeToCenter: t < 0.75,
              ),

              // 4-6s Dantian subtle glow (no harsh flashing)
              if (dantianGlow > 0)
                DantianAuraLayer(
                  progress: t,
                  cultivationProgress: dantianGlow,
                  reducedMotion: widget.reducedMotion,
                  isQiRealm: true,
                                  ),

              SafeArea(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Column(
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          if (widget.isReplay)
                            const SimulatedModeBadge(
                              label: '重温过场 · 不影响修为数值',
                              darkSurface: true,
                            )
                          else
                            const CinnabarSeal(text: '破境', compact: true),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                widget.audioMuted
                                    ? Icons.volume_off_outlined
                                    : Icons.volume_up_outlined,
                                size: 16,
                                color: XiantuColors.warmSilk
                                    .withValues(alpha: 0.72),
                              ),
                              const SizedBox(width: 4),
                              TextButton(
                                onPressed: widget.onComplete,
                                child: Text(
                                  '跳过过场',
                                  style: XiantuTypography.caption(
                                    color: XiantuColors.warmSilk
                                        .withValues(alpha: 0.86),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (hasApprovedVideo || widget.showDevAssetLabels) ...<Widget>[
                        const SizedBox(height: 8),
                        ArtAssetSlot(
                          assetId: 'breakthrough_qi',
                          registry: widget.assetRegistry,
                          kind: ArtSlotKind.breakthroughMedia,
                          allowDevDraftPreview: widget.allowDevDraftPreview,
                          showDevAssetLabels: widget.showDevAssetLabels,
                        ),
                      ],
                      const Spacer(),
                      AnimatedOpacity(
                        opacity: widget.reducedMotion
                            ? 1.0
                            : (0.4 + 0.6 * revealOpacity),
                        duration: const Duration(milliseconds: 250),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            CinnabarSeal(text: realm.name),
                            const SizedBox(height: 16),
                            Text(
                              '晋入${realm.name}境',
                              style: XiantuTypography.displayTitle(
                                color: XiantuColors.warmSilk,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              widget.reducedMotion
                                  ? '已启用减少动态模式 · 以静态水墨礼成'
                                  : _stageCaption(t),
                              textAlign: TextAlign.center,
                              style: XiantuTypography.body(
                                color: XiantuColors.warmSilk
                                    .withValues(alpha: 0.86),
                              ),
                            ),
                            const SizedBox(height: 18),
                            XuanPaperCard(
                              darkTone: true,
                              translucent: true,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              child: Column(
                                children: <Widget>[
                                  Text(
                                    '功法自动解锁 · ${realm.techniqueName}',
                                    style: XiantuTypography.sectionTitle(
                                      color: XiantuColors.qiGold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '道场移景：${realm.sceneTitle} · 修炼效率 ${realm.efficiencyMultiplier.toStringAsFixed(2)}×',
                                    style: XiantuTypography.caption(
                                      color: XiantuColors.warmSilk
                                          .withValues(alpha: 0.85),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      GuofengButton(
                        label: finished || widget.reducedMotion
                            ? '步入${realm.sceneTitle}'
                            : '立即进入道场',
                        variant: GuofengButtonVariant.secondaryPaper,
                        expanded: true,
                        onPressed: widget.onComplete,
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
