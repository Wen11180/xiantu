import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_manifest.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/rendering/media/ambient_audio_service.dart';
import 'package:xiantu/rendering/scene_composer.dart';
import 'package:xiantu/rendering/throttled_frame_driver.dart';

class _DriverHarness extends StatefulWidget {
  const _DriverHarness({
    super.key,
    required this.shouldRun,
    required this.lowPowerMode,
    required this.onDriverCreated,
  });

  final bool shouldRun;
  final bool lowPowerMode;
  final ValueChanged<ThrottledFrameDriver> onDriverCreated;

  @override
  State<_DriverHarness> createState() => _DriverHarnessState();
}

class _DriverHarnessState extends State<_DriverHarness>
    with SingleTickerProviderStateMixin {
  late final ThrottledFrameDriver _driver;

  @override
  void initState() {
    super.initState();
    _driver = ThrottledFrameDriver(
      vsync: this,
      cycleDuration: const Duration(seconds: 6),
    );
    widget.onDriverCreated(_driver);
    _driver.updateConfig(
      shouldRun: widget.shouldRun,
      lowPowerMode: widget.lowPowerMode,
    );
  }

  @override
  void didUpdateWidget(covariant _DriverHarness oldWidget) {
    super.didUpdateWidget(oldWidget);
    _driver.updateConfig(
      shouldRun: widget.shouldRun,
      lowPowerMode: widget.lowPowerMode,
    );
  }

  @override
  void dispose() {
    _driver.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _driver,
      builder: (BuildContext context, _) => const SizedBox(width: 10, height: 10),
    );
  }
}

void main() {
  group('Immersive rendering, real 30fps throttling & lifecycle pause (M1.1)',
      () {
    testWidgets(
        'ThrottledFrameDriver genuinely throttles frame emissions in low-power mode and pauses when hidden',
        (WidgetTester tester) async {
      late ThrottledFrameDriver normalDriver;
      await tester.pumpWidget(
        _DriverHarness(
          shouldRun: true,
          lowPowerMode: false,
          onDriverCreated: (ThrottledFrameDriver d) => normalDriver = d,
        ),
      );
      // Simulate 60 frames at ~16.6ms (1 second total).
      for (int i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final int normalFrames = normalDriver.emittedFrames;

      // Now test low-power 30fps mode over the exact same 60 x 16ms ticks.
      late ThrottledFrameDriver lowPowerDriver;
      await tester.pumpWidget(
        _DriverHarness(
          key: const ValueKey<String>('low_power'),
          shouldRun: true,
          lowPowerMode: true,
          onDriverCreated: (ThrottledFrameDriver d) => lowPowerDriver = d,
        ),
      );
      for (int i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final int lowPowerFrames = lowPowerDriver.emittedFrames;

      expect(normalFrames, greaterThanOrEqualTo(55));
      expect(lowPowerFrames, lessThanOrEqualTo(35));
      expect(lowPowerFrames, lessThan(normalFrames * 0.65));

      // Pause driver (simulating hidden tab or backgrounded app) -> 0 additional frames.
      await tester.pumpWidget(
        _DriverHarness(
          key: const ValueKey<String>('low_power'),
          shouldRun: false,
          lowPowerMode: true,
          onDriverCreated: (_) {},
        ),
      );
      final int pausedSnapshot = lowPowerDriver.emittedFrames;
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 33));
      }
      expect(lowPowerDriver.emittedFrames, pausedSnapshot);
      expect(lowPowerDriver.isRunning, isFalse);
    });

    testWidgets(
        'SceneComposer accepts real cultivationProgress, visibility pause, and reducedMotion',
        (WidgetTester tester) async {
      final ArtAssetRegistry registry =
          ArtAssetRegistry(ArtAssetManifest.empty());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SceneComposer(
              realmId: RealmId.mortal,
              gender: CultivatorGender.female,
              cultivationProgress: 0.78,
              isVisible: true,
              settings: const AppSettings(
                timeOfDay: TimeOfDayMode.dusk,
                weather: WeatherMode.rain,
                lowPowerMode: true,
              ),
              assetRegistry: registry,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SceneComposer), findsOneWidget);

      // Hide scene (tab switched away) & verify clean rebuild without error.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SceneComposer(
              realmId: RealmId.qiRefining,
              gender: CultivatorGender.female,
              cultivationProgress: 1.0,
              isVisible: false,
              settings: const AppSettings(reducedMotion: true),
              assetRegistry: registry,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SceneComposer), findsOneWidget);
    });

    test('AmbientAudioCoordinator respects pending assets, mute, and lifecycle',
        () {
      final ArtAssetRegistry emptyRegistry =
          ArtAssetRegistry(ArtAssetManifest.empty());
      final AmbientAudioCoordinator coordinator =
          AmbientAudioCoordinator(assetRegistry: emptyRegistry);

      expect(coordinator.hasApprovedAmbientAudio, isFalse);
      expect(coordinator.hasApprovedBreakthroughVideo, isFalse);
      expect(
        coordinator.ambientPlaybackState,
        MediaPlaybackState.unavailablePendingAsset,
      );

      coordinator.setMuted(false);
      expect(coordinator.isMuted, isFalse);
      coordinator.setAppForeground(false);
      expect(coordinator.isAppForeground, isFalse);
      coordinator.dispose();
    });
  });
}
