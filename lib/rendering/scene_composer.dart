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
import 'layers/ambient_motion_overlays.dart';
import 'layers/dantian_aura_layer.dart';
import 'layers/lighting_layer.dart';
import 'layers/mist_layer.dart';
import 'layers/qi_particle_layer.dart';
import 'layers/weather_layer.dart';
import 'motion_curves.dart';
import 'throttled_frame_driver.dart';

/// Restrained moonlit ink-blue color matrix applied ONLY to the character sprite
/// when the dedicated baked night background + paired night foreground are active
/// (where global [LightingLayer] night tinting is strictly disabled).
const ColorFilter _kNightCharacterColorFilter = ColorFilter.matrix(<double>[
  0.64, 0.0, 0.0, 0.0, -4.0,
  0.0, 0.70, 0.0, 0.0, 0.0,
  0.0, 0.0, 0.84, 0.0, 10.0,
  0.0, 0.0, 0.0, 1.0, 0.0,
]);

/// Restrained moonlit tint applied ONLY to the mist texture when the dedicated
/// baked night pair is active.
const ColorFilter _kNightMistColorFilter = ColorFilter.matrix(<double>[
  0.58, 0.0, 0.0, 0.0, 0.0,
  0.0, 0.66, 0.0, 0.0, 6.0,
  0.0, 0.0, 0.86, 0.0, 18.0,
  0.0, 0.0, 0.0, 0.88, 0.0,
]);

/// Multi-layer 9:16 scene composition engine for Xiantu (M1.1 / CODEX-002 / CODEX-003).
///
/// Layer order (CODEX-003 / MOTION-001):
/// 0. `background_pair` (`mortal_scene` or `mortal_scene_night`, `BoxFit.cover`)
/// 1. `mist` (`assets/shared/mist.png`, 42s dawn / 54s night)
/// 2. `water_shimmer` (`assets/mortal/water_shimmer.png`, 2 shared-texture instances)
/// 3. `foliage_dapple` (`assets/mortal/foliage_dapple.png`, disabled in low-power)
/// 4. `contact_shadow` (fixed rect, <= 0.012 alpha reduction on inhale)
/// 5. `dantian_aura` (gender-specific covered-scene anchor, breath-coupled)
/// 6. `character_breath` (5.6s idle / 5.2s active, 42% inhale, scaleY <= 1.008/1.009)
/// 7. `qi_motes` (covered-scene bounds `0.16..0.84 x 0.32..0.80`, behind foreground)
/// 8. `foreground_pair` (zero parallax, strictly occludes particles)
/// 9. `[conditional LightingLayer]` (skipped in dedicated night-pair mode)
/// 10. `WeatherLayer`
/// 11. Single non-overlapping draft watermark
class SceneComposer extends StatefulWidget {
  const SceneComposer({
    super.key,
    required this.realmId,
    required this.gender,
    required this.cultivationProgress,
    required this.settings,
    required this.assetRegistry,
    this.isVisible = true,
    this.isActivePractice = false,
    this.anchors = DojoSceneAnchors.mortalDojoDraft,
    this.initialActiveTime = Duration.zero,
  });

  final RealmId realmId;
  final CultivatorGender gender;
  final double cultivationProgress;
  final AppSettings settings;
  final ArtAssetRegistry assetRegistry;
  final bool isVisible;
  final bool isActivePractice;
  final DojoSceneAnchors anchors;
  final Duration initialActiveTime;

  static const String mortalNightSceneAssetId = 'mortal_scene_night';
  static const String mortalNightForegroundAssetId = 'mortal_foreground_night';
  static const String mortalWaterShimmerAssetId = 'mortal_water_shimmer';
  static const String mortalFoliageDappleAssetId = 'mortal_foliage_dapple';

  /// Returns true ONLY when Mortal Dojo is in night mode AND both paired night
  /// assets (`mortal_scene_night` + `mortal_foreground_night`) are renderable.
  static bool usesDedicatedNightPair({
    required RealmId realmId,
    required AppSettings settings,
    required ArtAssetRegistry registry,
  }) {
    if (realmId != RealmId.mortal ||
        settings.timeOfDay != TimeOfDayMode.night) {
      return false;
    }
    final bool allowDraft = settings.effectiveDevDraftPreview;
    final ResolvedArtAsset nightBg = registry.resolve(
      mortalNightSceneAssetId,
      allowDevDraftPreview: allowDraft,
    );
    final ResolvedArtAsset nightFg = registry.resolve(
      mortalNightForegroundAssetId,
      allowDevDraftPreview: allowDraft,
    );
    return nightBg.shouldRenderAssetFile && nightFg.shouldRenderAssetFile;
  }

  @override
  State<SceneComposer> createState() => _SceneComposerState();
}

class _SceneComposerState extends State<SceneComposer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final ThrottledFrameDriver _driver;
  final CultivationFeedbackTracker _feedbackTracker =
      CultivationFeedbackTracker();
  final ActiveCultivationRamp _activeRamp = ActiveCultivationRamp();
  bool _isAppForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _driver = ThrottledFrameDriver(
      vsync: this,
      cycleDuration: const Duration(seconds: 18),
      initialActiveTime: widget.initialActiveTime,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncDriver();
  }

  void _evictAssetById(ArtAssetRegistry registry, String assetId) {
    final ResolvedArtAsset resolved =
        registry.resolve(assetId, allowDevDraftPreview: true);
    final String? bundlePath = resolved.entry?.bundlePath;
    if (bundlePath != null) {
      AssetImage(bundlePath).evict();
    }
  }

  @override
  void didUpdateWidget(covariant SceneComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.reducedMotion != widget.settings.reducedMotion ||
        oldWidget.settings.lowPowerMode != widget.settings.lowPowerMode ||
        oldWidget.isVisible != widget.isVisible) {
      _syncDriver();
    }

    // Trigger restrained 1.8s Dantian growth pulse ONLY on real cultivation increase.
    if (widget.cultivationProgress > oldWidget.cultivationProgress + 0.0001) {
      _feedbackTracker.triggerIfReady(_driver.activeSeconds);
    }

    // Evict foliage overlay when entering low-power mode (disabled in low power).
    if (!oldWidget.settings.lowPowerMode && widget.settings.lowPowerMode) {
      _evictAssetById(
        oldWidget.assetRegistry,
        SceneComposer.mortalFoliageDappleAssetId,
      );
    }

    // 1. Evict previous character texture on gender/realm switch so male and
    // female 1080x1920 RGBA8 sprites are not kept permanently resident together.
    if (oldWidget.gender != widget.gender ||
        oldWidget.realmId != widget.realmId) {
      final String oldCharId =
          oldWidget.gender.characterAssetId(oldWidget.realmId);
      final String newCharId = widget.gender.characterAssetId(widget.realmId);
      if (oldCharId != newCharId) {
        _evictAssetById(oldWidget.assetRegistry, oldCharId);
      }
    }

    // 2. Evict previous day/night paired background & foreground AND temporary
    // motion overlays on pair switch (MOTION-001 switch-peak mitigation).
    final bool oldNightPair = SceneComposer.usesDedicatedNightPair(
      realmId: oldWidget.realmId,
      settings: oldWidget.settings,
      registry: oldWidget.assetRegistry,
    );
    final bool newNightPair = SceneComposer.usesDedicatedNightPair(
      realmId: widget.realmId,
      settings: widget.settings,
      registry: widget.assetRegistry,
    );
    if (oldNightPair != newNightPair) {
      _evictAssetById(
        oldWidget.assetRegistry,
        SceneComposer.mortalWaterShimmerAssetId,
      );
      _evictAssetById(
        oldWidget.assetRegistry,
        SceneComposer.mortalFoliageDappleAssetId,
      );
      if (oldNightPair) {
        _evictAssetById(
          oldWidget.assetRegistry,
          SceneComposer.mortalNightSceneAssetId,
        );
        _evictAssetById(
          oldWidget.assetRegistry,
          SceneComposer.mortalNightForegroundAssetId,
        );
      } else {
        final RealmDefinition oldRealm = RealmCatalog.byId(oldWidget.realmId);
        _evictAssetById(
          oldWidget.assetRegistry,
          oldRealm.sceneAssetId ?? 'mortal_scene',
        );
        _evictAssetById(
          oldWidget.assetRegistry,
          oldRealm.foregroundAssetId ?? 'mortal_foreground',
        );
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
    final bool useDedicatedNightPair = SceneComposer.usesDedicatedNightPair(
      realmId: widget.realmId,
      settings: widget.settings,
      registry: widget.assetRegistry,
    );

    final String bgAssetId = useDedicatedNightPair
        ? SceneComposer.mortalNightSceneAssetId
        : (realm.sceneAssetId ?? 'mortal_scene');
    final String fgAssetId = useDedicatedNightPair
        ? SceneComposer.mortalNightForegroundAssetId
        : (realm.foregroundAssetId ?? 'mortal_foreground');
    final String characterAssetId =
        widget.gender.characterAssetId(widget.realmId);
    final bool isQi = widget.realmId != RealmId.mortal;
    final bool isNight = widget.settings.timeOfDay == TimeOfDayMode.night;
    final double clampedProgress = widget.cultivationProgress.clamp(0.0, 1.0);

    final ResolvedArtAsset bgResolved = widget.assetRegistry
        .resolve(bgAssetId, allowDevDraftPreview: allowDraft);
    final ResolvedArtAsset charResolved = widget.assetRegistry
        .resolve(characterAssetId, allowDevDraftPreview: allowDraft);
    final ResolvedArtAsset fgResolved = widget.assetRegistry
        .resolve(fgAssetId, allowDevDraftPreview: allowDraft);
    final ResolvedArtAsset mistResolved =
        widget.assetRegistry.resolve('mist', allowDevDraftPreview: allowDraft);
    final ResolvedArtAsset waterResolved = !isQi
        ? widget.assetRegistry.resolve(
            SceneComposer.mortalWaterShimmerAssetId,
            allowDevDraftPreview: allowDraft,
          )
        : const ResolvedArtAsset(
            assetId: SceneComposer.mortalWaterShimmerAssetId,
            mode: ResolvedAssetMode.placeholder,
            entry: null,
            report: null,
          );
    final ResolvedArtAsset foliageResolved = !isQi
        ? widget.assetRegistry.resolve(
            SceneComposer.mortalFoliageDappleAssetId,
            allowDevDraftPreview: allowDraft,
          )
        : const ResolvedArtAsset(
            assetId: SceneComposer.mortalFoliageDappleAssetId,
            mode: ResolvedAssetMode.placeholder,
            entry: null,
            report: null,
          );

    final bool anyDraftPreview = bgResolved.isDraftPreview ||
        charResolved.isDraftPreview ||
        fgResolved.isDraftPreview ||
        mistResolved.isDraftPreview ||
        waterResolved.isDraftPreview ||
        foliageResolved.isDraftPreview;

    final bool useCoveredMotionSpec =
        !isQi && (bgResolved.shouldRenderAssetFile || charResolved.shouldRenderAssetFile);

    final CultivationVisualTier visualTier =
        CultivationVisualTier.sample(clampedProgress);

    // Fallback procedural atmospheric resonance (used when no real art is active)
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
        final Rect waterRect =
            widget.anchors.computeWaterShimmerRect(coveredRect);
        final Rect foliageRect =
            widget.anchors.computeFoliageDappleRect(coveredRect);
        final Rect qiBoundsRect =
            widget.anchors.computeQiMoteBoundsRect(coveredRect);

        // Local seated base anchor `1766/1920` maps to Alignment Y = 2*localY - 1,
        // keeping both genders' seated base pinned to ny = 0.72 during breathing.
        final Alignment breathPivot = Alignment(
          0.0,
          widget.anchors.characterGroundLocalYNormalized * 2.0 - 1.0,
        );

        return AnimatedBuilder(
          animation: _driver,
          builder: (BuildContext context, Widget? child) {
            final double progress = _driver.phase;
            final double activeSeconds = _driver.activeSeconds;

            final double activeMultiplier = _activeRamp.advanceTo(
              activeSeconds: activeSeconds,
              isActivePractice: widget.isActivePractice,
              reducedMotion: effectiveReducedMotion,
            );
            final BreathSample breath = BreathSample.evaluate(
              activeSeconds: activeSeconds,
              reducedMotion: effectiveReducedMotion,
              activeBlend: _activeRamp.blend,
            );
            final double feedbackEnvelope = effectiveReducedMotion
                ? 0.0
                : _feedbackTracker.envelopeAt(activeSeconds);
            final double feedbackAlphaBoost = effectiveReducedMotion
                ? 0.0
                : _feedbackTracker.auraAlphaBoostAt(activeSeconds);

            // Breath-coupled, gender-specific lower-Dantian anchor in covered scene space.
            final Offset dantianCenter = widget.anchors.computeDantianCenter(
              coveredRect,
              gender: widget.gender,
              breathScale: breath.scaleY,
              breathScaleX: breath.scaleX,
            );

            final bool anyRealArt = bgResolved.shouldRenderAssetFile ||
                charResolved.shouldRenderAssetFile ||
                fgResolved.shouldRenderAssetFile ||
                mistResolved.shouldRenderAssetFile ||
                waterResolved.shouldRenderAssetFile ||
                foliageResolved.shouldRenderAssetFile;

            Widget characterWidget = ArtAssetSlot(
              assetId: characterAssetId,
              registry: widget.assetRegistry,
              kind: ArtSlotKind.characterFigure,
              fit: BoxFit.fill,
              allowDevDraftPreview: allowDraft,
              showDevAssetLabels: widget.settings.showDevAssetLabels,
              showDraftWatermark: false,
            );
            if (useDedicatedNightPair) {
              characterWidget = ColorFiltered(
                key: const ValueKey<String>('character_night_color_filter'),
                colorFilter: _kNightCharacterColorFilter,
                child: characterWidget,
              );
            }

            final double effectiveShadowAlpha =
                (widget.anchors.contactShadowMaxAlpha + breath.shadowAlphaDelta)
                    .clamp(0.0, widget.anchors.contactShadowMaxAlpha);

            return Stack(
              fit: StackFit.expand,
              clipBehavior: anyRealArt ? Clip.hardEdge : Clip.none,
              children: <Widget>[
                // Layer 0: Background Scene Variant (dawn or dedicated moonlit night pair)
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

                // Layer 1: Slow-drifting Cloud & Mist (42s dawn / 54s night)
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
                  colorFilter:
                      useDedicatedNightPair ? _kNightMistColorFilter : null,
                  activeSeconds: useCoveredMotionSpec ? activeSeconds : null,
                  periodSeconds: isNight ? 54.0 : 42.0,
                  alphaMultiplierOverride:
                      useCoveredMotionSpec ? visualTier.mistAlphaMultiplier : null,
                ),

                // Layer 2: Shared-texture Water Shimmer Overlay (Mortal Dojo)
                if (waterResolved.shouldRenderAssetFile)
                  WaterShimmerLayer(
                    bundlePath: waterResolved.entry!.bundlePath,
                    coveredSceneRect: coveredRect,
                    overlayRect: waterRect,
                    activeSeconds: activeSeconds,
                    isNight: isNight,
                    reducedMotion: effectiveReducedMotion,
                    lowPowerMode: widget.settings.lowPowerMode,
                  ),

                // Layer 3: Subtle Canopy & Bamboo Foliage Dapple Overlay (disabled in low power)
                if (foliageResolved.shouldRenderAssetFile)
                  FoliageDappleLayer(
                    bundlePath: foliageResolved.entry!.bundlePath,
                    coveredSceneRect: coveredRect,
                    overlayRect: foliageRect,
                    activeSeconds: activeSeconds,
                    isNight: isNight,
                    reducedMotion: effectiveReducedMotion,
                    lowPowerMode: widget.settings.lowPowerMode,
                  ),

                // Layer 4: Soft Ground Contact Shadow under seated cultivator
                if (charResolved.shouldRenderAssetFile)
                  Positioned.fromRect(
                    key: const ValueKey<String>('character_contact_shadow'),
                    rect: shadowRect,
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _ContactShadowPainter(
                          maxAlpha: effectiveShadowAlpha,
                        ),
                      ),
                    ),
                  ),

                // Layer 5: Breath-coupled, gender-specific lower-Dantian Aura
                DantianAuraLayer(
                  key: const ValueKey<String>('scene_dantian_aura'),
                  progress: progress,
                  cultivationProgress: clampedProgress,
                  isQiRealm: isQi,
                  reducedMotion: effectiveReducedMotion,
                  centerOverride: useCoveredMotionSpec ? dantianCenter : null,
                  referenceExtentOverride: useCoveredMotionSpec
                      ? math.min(coveredRect.width, coveredRect.height)
                      : null,
                  outerAlphaOverride:
                      useCoveredMotionSpec ? visualTier.auraOuterAlpha : null,
                  radiusSceneWidthOverride: useCoveredMotionSpec
                      ? visualTier.auraRadiusSceneWidth
                      : null,
                  coveredSceneWidth:
                      useCoveredMotionSpec ? coveredRect.width : null,
                  inhaleAmount: useCoveredMotionSpec ? breath.inhaleAmount : 0.0,
                  feedbackAlphaBoost: feedbackAlphaBoost,
                  intensityMultiplier: activeMultiplier,
                  isNight: isNight,
                ),

                // Layer 6: Midground Cultivator Figure (anisotropic breath around ny=0.72)
                if (charResolved.shouldRenderAssetFile)
                  Positioned.fromRect(
                    key: const ValueKey<String>('scene_character_aligned'),
                    rect: charRect,
                    child: Transform(
                      alignment: breathPivot,
                      transform: Matrix4.diagonal3Values(
                        breath.scaleX,
                        breath.scaleY,
                        1.0,
                      ),
                      child: characterWidget,
                    ),
                  )
                else
                  Align(
                    alignment: const Alignment(0.0, 0.34),
                    child: Transform.scale(
                      scale: effectiveReducedMotion
                          ? 1.0
                          : 1.0 + 0.012 * math.sin(progress * 2.0 * math.pi * 3.0),
                      child: ArtAssetSlot(
                        assetId: characterAssetId,
                        registry: widget.assetRegistry,
                        kind: ArtSlotKind.characterFigure,
                        fit: BoxFit.contain,
                        allowDevDraftPreview: allowDraft,
                        showDevAssetLabels: widget.settings.showDevAssetLabels,
                        showDraftWatermark: false,
                      ),
                    ),
                  ),

                // Non-draft fallback vignette (preserves M1.2 baseline when no real foreground art is loaded)
                if (!fgResolved.shouldRenderAssetFile)
                  ArtAssetSlot(
                    assetId: fgAssetId,
                    registry: widget.assetRegistry,
                    kind: ArtSlotKind.foregroundOverlay,
                    fit: BoxFit.cover,
                    allowDevDraftPreview: allowDraft,
                    showDevAssetLabels: widget.settings.showDevAssetLabels,
                    showDraftWatermark: false,
                  ),

                // Layer 6b: Restrained Foreground Lower-Dantian Veil (ABOVE opaque back-view
                // figure so 0/25/65/100% tiers & 1.8s pulse are legible; STRICTLY BELOW
                // QiParticleLayer & fixed foreground overlay).
                if (useCoveredMotionSpec && charResolved.shouldRenderAssetFile)
                  DantianForegroundVeilLayer(
                    key: const ValueKey<String>('scene_dantian_foreground_veil'),
                    center: dantianCenter,
                    coveredSceneWidth: coveredRect.width,
                    cultivationProgress: clampedProgress,
                    reducedMotion: effectiveReducedMotion,
                    inhaleAmount: breath.inhaleAmount,
                    feedbackEnvelope: feedbackEnvelope,
                    intensityMultiplier: activeMultiplier,
                    isNight: isNight,
                  ),

                // Layer 7: Spiritual Qi Motes (STRICTLY BEFORE fixed foreground so
                // pine/plum branches properly occlude particles per MOTION-001 review)
                QiParticleLayer(
                  key: const ValueKey<String>('scene_qi_particles'),
                  progress: progress,
                  intensity: qiIntensity,
                  reducedMotion: effectiveReducedMotion,
                  activeSeconds: useCoveredMotionSpec ? activeSeconds : null,
                  boundsRect: useCoveredMotionSpec ? qiBoundsRect : null,
                  targetAnchor: useCoveredMotionSpec ? dantianCenter : null,
                  moteCountOverride:
                      useCoveredMotionSpec ? visualTier.qiMotes : null,
                  peakAlphaOverride:
                      useCoveredMotionSpec ? visualTier.qiPeakAlpha : null,
                  lowPowerMode: widget.settings.lowPowerMode,
                  isNight: useCoveredMotionSpec && isNight,
                  feedbackPulse: useCoveredMotionSpec ? feedbackEnvelope : 0.0,
                  activeMultiplier: activeMultiplier,
                ),

                // Layer 8: Paired Fixed Foreground Overlay (identical BoxFit.cover rect,
                // zero parallax, strictly above QiParticleLayer)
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
                        showDevAssetLabels: widget.settings.showDevAssetLabels,
                        showDraftWatermark: false,
                      ),
                    ),
                  ),

                // Layer 9a: Global Day/Night Lighting Layer — strictly SKIPPED when
                // dedicated baked night background + paired night foreground are active
                // (`apply_global_night_tint_again: false`).
                if (!useDedicatedNightPair)
                  LightingLayer(
                    key: const ValueKey<String>('scene_global_lighting_layer'),
                    timeOfDay: widget.settings.timeOfDay,
                  ),

                // Layer 9b: Independent Rain/Snow Weather Layer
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
