import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/assets/art_asset_registry.dart';
import '../core/assets/art_asset_slot.dart';
import '../core/settings/app_settings.dart';
import '../core/theme/xiantu_colors.dart';
import '../domain/models/cultivator.dart';
import '../domain/models/realm.dart';
import 'layers/dantian_aura_layer.dart';
import 'layers/lighting_layer.dart';
import 'layers/mist_layer.dart';
import 'layers/qi_particle_layer.dart';
import 'layers/weather_layer.dart';
import 'throttled_frame_driver.dart';

/// Multi-layer 9:16 scene composition engine for Xiantu (M1.1).
///
/// Key M1.1 upgrades:
/// - Accepts real [cultivationProgress] (0.0..1.0) to drive qi particle density,
///   Dantian aura radiance, and Dojo mist resonance.
/// - Uses [ThrottledFrameDriver] for genuine 30fps Ticker throttling in low-power mode.
/// - Pauses animation immediately when [isVisible] is false (tab hidden or
///   covered by overlay) or when app enters background via [WidgetsBindingObserver].
class SceneComposer extends StatefulWidget {
  const SceneComposer({
    super.key,
    required this.realmId,
    required this.gender,
    required this.cultivationProgress,
    required this.settings,
    required this.assetRegistry,
    this.isVisible = true,
  });

  final RealmId realmId;
  final CultivatorGender gender;
  final double cultivationProgress;
  final AppSettings settings;
  final ArtAssetRegistry assetRegistry;
  final bool isVisible;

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

    final RealmDefinition realm = RealmCatalog.byId(widget.realmId);
    final String bgAssetId = realm.sceneAssetId ?? 'mortal_scene';
    final String fgAssetId = realm.foregroundAssetId ?? 'mortal_foreground';
    final String characterAssetId =
        widget.gender.characterAssetId(widget.realmId);
    final bool isQi = widget.realmId != RealmId.mortal;
    final double clampedProgress = widget.cultivationProgress.clamp(0.0, 1.0);

    // Cultivation-driven atmospheric resonance
    final double mistOpacity =
        (isQi ? 0.34 : 0.24) + clampedProgress * 0.14;
    final double qiIntensity = isQi
        ? (0.58 + clampedProgress * 0.42).clamp(0.58, 1.0)
        : (0.06 + clampedProgress * 0.54).clamp(0.06, 0.60);

    return AnimatedBuilder(
      animation: _driver,
      builder: (BuildContext context, Widget? child) {
        final double progress = _driver.phase;
        final double breathScale = effectiveReducedMotion
            ? 1.0
            : 1.0 + 0.012 * math.sin(progress * 2 * math.pi * 3.0);

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Layer 1: Background Scene Master
            ArtAssetSlot(
              assetId: bgAssetId,
              registry: widget.assetRegistry,
              kind: ArtSlotKind.sceneBackground,
              allowDevDraftPreview: widget.settings.effectiveDevDraftPreview,
              showDevAssetLabels: widget.settings.showDevAssetLabels,
              accentTint: isQi
                  ? XiantuColors.mineralBlue
                  : XiantuColors.mountainGreen,
            ),

            // Layer 2: Slow-drifting Cloud & Mist (resonates with cultivation)
            MistLayer(
              progress: progress,
              reducedMotion: effectiveReducedMotion,
              opacity: mistOpacity,
            ),

            // Layer 2.5: Cultivation-reactive Dantian & Dojo Aura
            DantianAuraLayer(
              progress: progress,
              cultivationProgress: clampedProgress,
              isQiRealm: isQi,
              reducedMotion: effectiveReducedMotion,
            ),

            // Layer 3: Midground Cultivator Figure (65%–75% height band)
            Align(
              alignment: const Alignment(0.0, 0.34),
              child: Transform.scale(
                scale: breathScale,
                child: ArtAssetSlot(
                  assetId: characterAssetId,
                  registry: widget.assetRegistry,
                  kind: ArtSlotKind.characterFigure,
                  fit: BoxFit.contain,
                  allowDevDraftPreview:
                      widget.settings.effectiveDevDraftPreview,
                  showDevAssetLabels: widget.settings.showDevAssetLabels,
                ),
              ),
            ),

            // Layer 4: Foreground Overlay
            ArtAssetSlot(
              assetId: fgAssetId,
              registry: widget.assetRegistry,
              kind: ArtSlotKind.foregroundOverlay,
              fit: BoxFit.cover,
              allowDevDraftPreview: widget.settings.effectiveDevDraftPreview,
              showDevAssetLabels: widget.settings.showDevAssetLabels,
            ),

            // Layer 5: Spiritual Qi Particles (density scales with cultivation)
            QiParticleLayer(
              progress: progress,
              intensity: qiIntensity,
              reducedMotion: effectiveReducedMotion,
            ),

            // Layer 6a: Derived Day/Night Lighting Layer
            LightingLayer(timeOfDay: widget.settings.timeOfDay),

            // Layer 6b: Independent Rain/Snow Weather Layer
            WeatherLayer(
              weather: widget.settings.weather,
              progress: progress,
              reducedMotion: effectiveReducedMotion,
              lowPowerMode: widget.settings.lowPowerMode,
            ),
          ],
        );
      },
    );
  }
}
