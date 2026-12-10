import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/assets/art_asset_registry.dart';
import '../../core/assets/art_asset_slot.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/xiantu_colors.dart';
import '../../domain/models/cultivator.dart';
import '../../domain/models/realm.dart';
import 'layers/lighting_layer.dart';
import 'layers/mist_layer.dart';
import 'layers/qi_particle_layer.dart';
import 'layers/weather_layer.dart';

/// Multi-layer 9:16 scene composition engine for Xiantu.
///
/// Layer stack (bottom to top, per docs/ART_BIBLE.md):
/// 1. Background realm master (`mortal_scene` / `qi_scene`)
/// 2. Slow-drifting cloud/mist (`MistLayer`)
/// 3. Midground cultivator character (`male_mortal` / `female_mortal` / `male_qi` / `female_qi`)
///    positioned near 65%–75% height with subtle breathing animation
/// 4. Foreground mask (`mortal_foreground` / `qi_foreground`)
/// 5. Spiritual qi particles (`QiParticleLayer`)
/// 6. Derived Day/Night lighting (`LightingLayer`) & Weather particles (`WeatherLayer`)
class SceneComposer extends StatefulWidget {
  const SceneComposer({
    super.key,
    required this.realmId,
    required this.gender,
    required this.settings,
    required this.assetRegistry,
  });

  final RealmId realmId;
  final CultivatorGender gender;
  final AppSettings settings;
  final ArtAssetRegistry assetRegistry;

  @override
  State<SceneComposer> createState() => _SceneComposerState();
}

class _SceneComposerState extends State<SceneComposer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    _syncAnimationState();
  }

  @override
  void didUpdateWidget(covariant SceneComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.reducedMotion != widget.settings.reducedMotion ||
        oldWidget.settings.lowPowerMode != widget.settings.lowPowerMode) {
      _syncAnimationState();
    }
  }

  void _syncAnimationState() {
    if (widget.settings.reducedMotion) {
      _controller.stop();
      return;
    }
    _controller.duration = widget.settings.lowPowerMode
        ? const Duration(seconds: 28)
        : const Duration(seconds: 18);
    if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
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
    final String characterAssetId = widget.gender.characterAssetId(widget.realmId);
    final bool isQi = widget.realmId != RealmId.mortal;

    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        final double rawProgress = _controller.value;
        // In low-power mode, quantize phase updates for lighter repaint cadence (~30fps feel).
        final double progress = widget.settings.lowPowerMode
            ? (rawProgress * 180).floor() / 180.0
            : rawProgress;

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
              showPlaceholderBadge: widget.settings.showPlaceholderBadges,
              accentTint: isQi
                  ? XiantuColors.mineralBlue
                  : XiantuColors.mountainGreen,
            ),

            // Layer 2: Slow-drifting Cloud & Mist
            MistLayer(
              progress: progress,
              reducedMotion: effectiveReducedMotion,
              opacity: isQi ? 0.38 : 0.28,
            ),

            // Layer 3: Midground Cultivator Figure (65%–75% height band)
            Align(
              alignment: const Alignment(0.0, 0.36),
              child: Transform.scale(
                scale: breathScale,
                child: ArtAssetSlot(
                  assetId: characterAssetId,
                  registry: widget.assetRegistry,
                  kind: ArtSlotKind.characterFigure,
                  fit: BoxFit.contain,
                  showPlaceholderBadge: widget.settings.showPlaceholderBadges,
                ),
              ),
            ),

            // Layer 4: Foreground Overlay
            ArtAssetSlot(
              assetId: fgAssetId,
              registry: widget.assetRegistry,
              kind: ArtSlotKind.foregroundOverlay,
              fit: BoxFit.cover,
              showPlaceholderBadge: widget.settings.showPlaceholderBadges,
            ),

            // Layer 5: Spiritual Qi Particles
            QiParticleLayer(
              progress: progress,
              intensity: isQi ? 0.85 : 0.16,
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
