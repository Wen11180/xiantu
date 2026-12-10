import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/assets/art_asset_registry.dart';
import '../core/assets/art_asset_slot.dart';
import '../core/settings/app_settings.dart';
import '../core/theme/xiantu_colors.dart';
import '../core/theme/xiantu_typography.dart';
import '../domain/models/cultivator.dart';
import '../domain/models/realm.dart';
import 'dojo_scene_anchors.dart';
import 'layers/dantian_aura_layer.dart';
import 'layers/lighting_layer.dart';
import 'layers/mist_layer.dart';
import 'layers/qi_particle_layer.dart';
import 'layers/weather_layer.dart';
import 'throttled_frame_driver.dart';

/// Multi-layer 9:16 scene composition engine for Xiantu (M1.1 / CODEX-002).
///
/// Key capabilities:
/// - Unified `BoxFit.cover` coordinate transform ([DojoSceneAnchors]) shared
///   identically across background, mist, contact shadow, character, Dantian
///   aura, and fixed foreground (zero parallax on foreground).
/// - Accepts real [cultivationProgress] (0.0..1.0) to drive qi particle density,
///   Dantian aura radiance, and Dojo mist resonance.
/// - Evicts inactive gender/realm character texture from [ImageCache] on switch
///   so only one character texture remains resident within the 36 MB budget.
/// - Uses [ThrottledFrameDriver] for genuine 30fps Ticker throttling in low-power mode.
/// - Pauses animation immediately when [isVisible] is false or app is backgrounded.
class SceneComposer extends StatefulWidget {
  const SceneComposer({
    super.key,
    required this.realmId,
    required this.gender,
    required this.cultivationProgress,
    required this.settings,
    required this.assetRegistry,
    this.isVisible = true,
    this.anchors = DojoSceneAnchors.mortalDojoDraft,
  });

  final RealmId realmId;
  final CultivatorGender gender;
  final double cultivationProgress;
  final AppSettings settings;
  final ArtAssetRegistry assetRegistry;
  final bool isVisible;
  final DojoSceneAnchors anchors;

  @override
  State<SceneComposer> createState() => _SceneComposerState();
}

class _SceneComposerState extends State<SceneComposer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final ThrottledFrameDriver _driver;
  bool _isAppForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _driver = ThrottledFrameDriver(
      vsync: this,
      cycleDuration: const Duration(seconds: 18),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncDriver();
  }

  @override
  void didUpdateWidget(covariant SceneComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.reducedMotion != widget.settings.reducedMotion ||
        oldWidget.settings.lowPowerMode != widget.settings.lowPowerMode ||
        oldWidget.isVisible != widget.isVisible) {
      _syncDriver();
    }

    // Evict previous character texture on gender/realm switch so male and female
    // 1080x1920 RGBA8 sprites are not kept resident simultaneously in ImageCache.
    if (oldWidget.gender != widget.gender ||
        oldWidget.realmId != widget.realmId) {
      final String oldCharId =
          oldWidget.gender.characterAssetId(oldWidget.realmId);
      final String newCharId = widget.gender.characterAssetId(widget.realmId);
      if (oldCharId != newCharId) {
        final ResolvedArtAsset oldResolved =
            oldWidget.assetRegistry.resolve(oldCharId, allowDevDraftPreview: true);
        final String? oldBundlePath = oldResolved.entry?.bundlePath;
        if (oldBundlePath != null) {
          AssetImage(oldBundlePath).evict();
        }
      }
    }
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
        widget.settings.reducedMotion || systemReduceMotion;
    final bool shouldRun =
        widget.isVisible && _isAppForeground && !effectiveReducedMotion;
    _driver.updateConfig(
      shouldRun: shouldRun,
      lowPowerMode: widget.settings.lowPowerMode,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _driver.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool systemReduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final bool effectiveReducedMotion =
        widget.settings.reducedMotion || systemReduceMotion;
    final bool allowDraft = widget.settings.effectiveDevDraftPreview;

    final RealmDefinition realm = RealmCatalog.byId(widget.realmId);
    final String bgAssetId = realm.sceneAssetId ?? 'mortal_scene';
    final String fgAssetId = realm.foregroundAssetId ?? 'mortal_foreground';
    final String characterAssetId =
        widget.gender.characterAssetId(widget.realmId);
    final bool isQi = widget.realmId != RealmId.mortal;
    final double clampedProgress = widget.cultivationProgress.clamp(0.0, 1.0);

    final ResolvedArtAsset bgResolved = widget.assetRegistry
        .resolve(bgAssetId, allowDevDraftPreview: allowDraft);
    final ResolvedArtAsset charResolved = widget.assetRegistry
        .resolve(characterAssetId, allowDevDraftPreview: allowDraft);
    final ResolvedArtAsset fgResolved = widget.assetRegistry
        .resolve(fgAssetId, allowDevDraftPreview: allowDraft);
    final ResolvedArtAsset mistResolved =
        widget.assetRegistry.resolve('mist', allowDevDraftPreview: allowDraft);

    final bool anyDraftPreview = bgResolved.isDraftPreview ||
        charResolved.isDraftPreview ||
        fgResolved.isDraftPreview ||
        mistResolved.isDraftPreview;

    // Cultivation-driven atmospheric resonance
    final double mistOpacity = (isQi ? 0.34 : 0.24) + clampedProgress * 0.14;
    final double qiIntensity = isQi
        ? (0.58 + clampedProgress * 0.42).clamp(0.58, 1.0)
        : (0.06 + clampedProgress * 0.54).clamp(0.06, 0.60);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size viewport = Size(
          constraints.maxWidth.isFinite ? constraints.maxWidth : 0,
          constraints.maxHeight.isFinite ? constraints.maxHeight : 0,
        );
        final Rect coveredRect =
            widget.anchors.computeCoveredSceneRect(viewport);
        final Rect charRect = widget.anchors.computeCharacterRect(coveredRect);
        final Rect shadowRect =
            widget.anchors.computeContactShadowRect(coveredRect);
        final Offset dantianCenter =
            widget.anchors.computeDantianCenter(coveredRect);

        // Local seated base anchor `0.92` maps to Alignment Y = 2*0.92 - 1 = 0.84,
        // keeping the cultivator's seat pinned to ny = 0.72 during breathing.
        final Alignment breathPivot = Alignment(
          0.0,
          widget.anchors.characterGroundLocalYNormalized * 2.0 - 1.0,
        );

        return AnimatedBuilder(
          animation: _driver,
          builder: (BuildContext context, Widget? child) {
            final double progress = _driver.phase;
            final double breathScale = effectiveReducedMotion
                ? 1.0
                : 1.0 + 0.012 * math.sin(progress * 2 * math.pi * 3.0);

            final bool anyRealArt = bgResolved.shouldRenderAssetFile ||
                charResolved.shouldRenderAssetFile ||
                fgResolved.shouldRenderAssetFile ||
                mistResolved.shouldRenderAssetFile;

            return Stack(
              fit: StackFit.expand,
              clipBehavior: anyRealArt ? Clip.hardEdge : Clip.none,
                children: <Widget>[
                  // Layer 1: Background Scene Master (unified BoxFit.cover rect when real art active)
                  if (bgResolved.shouldRenderAssetFile)
                    Positioned.fromRect(
                      key: const ValueKey<String>('scene_background_aligned'),
                      rect: coveredRect,
                      child: ArtAssetSlot(
                        assetId: bgAssetId,
                        registry: widget.assetRegistry,
                        kind: ArtSlotKind.sceneBackground,
                        fit: BoxFit.fill,
                        allowDevDraftPreview: allowDraft,
                        showDevAssetLabels: widget.settings.showDevAssetLabels,
                        showDraftWatermark: false,
                        accentTint: isQi
                            ? XiantuColors.mineralBlue
                            : XiantuColors.mountainGreen,
                      ),
                    )
                  else
                    ArtAssetSlot(
                      assetId: bgAssetId,
                      registry: widget.assetRegistry,
                      kind: ArtSlotKind.sceneBackground,
                      allowDevDraftPreview: allowDraft,
                      showDevAssetLabels: widget.settings.showDevAssetLabels,
                      showDraftWatermark: false,
                      accentTint: isQi
                          ? XiantuColors.mineralBlue
                          : XiantuColors.mountainGreen,
                    ),

                  // Layer 2: Slow-drifting Cloud & Mist (real mist.png tiled horizontally when active)
                  MistLayer(
                    progress: progress,
                    reducedMotion: effectiveReducedMotion,
                    opacity: mistOpacity,
                    mistBundlePath: mistResolved.shouldRenderAssetFile
                        ? mistResolved.entry!.bundlePath
                        : null,
                    coveredSceneRect: coveredRect,
                    anchors: widget.anchors,
                    cultivationProgress: clampedProgress,
                  ),

                  // Layer 2.5: Cultivation-reactive Dantian & Dojo Aura
                  DantianAuraLayer(
                    progress: progress,
                    cultivationProgress: clampedProgress,
                    isQiRealm: isQi,
                    reducedMotion: effectiveReducedMotion,
                    centerOverride: bgResolved.shouldRenderAssetFile ||
                            charResolved.shouldRenderAssetFile
                        ? dantianCenter
                        : null,
                    referenceExtentOverride: bgResolved.shouldRenderAssetFile ||
                            charResolved.shouldRenderAssetFile
                        ? math.min(coveredRect.width, coveredRect.height)
                        : null,
                  ),

                  // Layer 2.8: Soft Ground Contact Shadow under seated cultivator
                  if (charResolved.shouldRenderAssetFile)
                    Positioned.fromRect(
                      key: const ValueKey<String>('character_contact_shadow'),
                      rect: shadowRect,
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _ContactShadowPainter(
                            maxAlpha: widget.anchors.contactShadowMaxAlpha,
                          ),
                        ),
                      ),
                    ),

                  // Layer 3: Midground Cultivator Figure (aligned to stone platform ny=0.72)
                  if (charResolved.shouldRenderAssetFile)
                    Positioned.fromRect(
                      key: const ValueKey<String>('scene_character_aligned'),
                      rect: charRect,
                      child: Transform.scale(
                        scale: breathScale,
                        alignment: breathPivot,
                        child: ArtAssetSlot(
                          assetId: characterAssetId,
                          registry: widget.assetRegistry,
                          kind: ArtSlotKind.characterFigure,
                          fit: BoxFit.fill,
                          allowDevDraftPreview: allowDraft,
                          showDevAssetLabels:
                              widget.settings.showDevAssetLabels,
                          showDraftWatermark: false,
                        ),
                      ),
                    )
                  else
                    Align(
                      alignment: const Alignment(0.0, 0.34),
                      child: Transform.scale(
                        scale: breathScale,
                        child: ArtAssetSlot(
                          assetId: characterAssetId,
                          registry: widget.assetRegistry,
                          kind: ArtSlotKind.characterFigure,
                          fit: BoxFit.contain,
                          allowDevDraftPreview: allowDraft,
                          showDevAssetLabels:
                              widget.settings.showDevAssetLabels,
                          showDraftWatermark: false,
                        ),
                      ),
                    ),

                  // Layer 4: Fixed Foreground Overlay (identical BoxFit.cover rect, zero parallax)
                  if (fgResolved.shouldRenderAssetFile)
                    Positioned.fromRect(
                      key: const ValueKey<String>('scene_foreground_aligned'),
                      rect: coveredRect,
                      child: IgnorePointer(
                        child: ArtAssetSlot(
                          assetId: fgAssetId,
                          registry: widget.assetRegistry,
                          kind: ArtSlotKind.foregroundOverlay,
                          fit: BoxFit.fill,
                          allowDevDraftPreview: allowDraft,
                          showDevAssetLabels:
                              widget.settings.showDevAssetLabels,
                          showDraftWatermark: false,
                        ),
                      ),
                    )
                  else
                    ArtAssetSlot(
                      assetId: fgAssetId,
                      registry: widget.assetRegistry,
                      kind: ArtSlotKind.foregroundOverlay,
                      fit: BoxFit.cover,
                      allowDevDraftPreview: allowDraft,
                      showDevAssetLabels: widget.settings.showDevAssetLabels,
                      showDraftWatermark: false,
                    ),

                  // Layer 5: Spiritual Qi Particles (density scales with cultivation)
                  QiParticleLayer(
                    progress: progress,
                    intensity: qiIntensity,
                    reducedMotion: effectiveReducedMotion,
                  ),

                  // Layer 6a: Uniform Day/Night Lighting Layer across entire art stack (including foreground)
                  LightingLayer(timeOfDay: widget.settings.timeOfDay),

                  // Layer 6b: Independent Rain/Snow Weather Layer
                  WeatherLayer(
                    weather: widget.settings.weather,
                    progress: progress,
                    reducedMotion: effectiveReducedMotion,
                    lowPowerMode: widget.settings.lowPowerMode,
                  ),

                  // Single unified non-overlapping watermark when rendering unapproved draft assets
                  if (anyDraftPreview)
                    Positioned(
                      key: const ValueKey<String>('scene_draft_watermark'),
                      top: MediaQuery.paddingOf(context).top + 92,
                      right: 16,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color:
                                XiantuColors.cinnabarRed.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '开发预览 · 未审批 (draft)',
                            style: XiantuTypography.caption(
                              color: XiantuColors.warmSilk,
                            ).copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ContactShadowPainter extends CustomPainter {
  const _ContactShadowPainter({required this.maxAlpha});

  final double maxAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final Rect rect = Offset.zero & size;
    final Paint paint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          XiantuColors.deepInk.withValues(alpha: maxAlpha),
          XiantuColors.deepInk.withValues(alpha: maxAlpha * 0.45),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(rect);
    canvas.drawOval(rect, paint);
  }

  @override
  bool shouldRepaint(covariant _ContactShadowPainter oldDelegate) {
    return oldDelegate.maxAlpha != maxAlpha;
  }
}
