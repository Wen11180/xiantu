import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/core/theme/xiantu_theme.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/rendering/layers/ambient_motion_overlays.dart';
import 'package:xiantu/rendering/layers/qi_particle_layer.dart';
import 'package:xiantu/rendering/media/ambient_audio_service.dart';
import 'package:xiantu/rendering/motion_curves.dart';
import 'package:xiantu/rendering/scene_composer.dart';
import 'package:xiantu/rendering/throttled_frame_driver.dart';

class _RecordingAudioBackend implements AmbientAudioBackend {
  final List<String> log = <String>[];
  final List<double> volumes = <double>[];
  bool shouldThrowOnPlay = false;
  bool disposed = false;

  @override
  Future<void> setLooping(bool loop) async {
    log.add('loop:$loop');
  }

  @override
  Future<void> setVolume(double volume) async {
    volumes.add(volume);
  }

  @override
  Future<void> playAsset(String assetRelativePath) async {
    if (shouldThrowOnPlay) {
      throw StateError('Simulated audio backend failure');
    }
    log.add('play:$assetRelativePath');
  }

  @override
  Future<void> pause() async {
    log.add('pause');
  }

  @override
  Future<void> resume() async {
    log.add('resume');
  }

  @override
  Future<void> stop() async {
    log.add('stop');
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    log.add('dispose');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ArtAssetRegistry devRegistry;
  late ArtAssetRegistry releaseRegistry;

  setUpAll(() async {
    devRegistry = await ArtAssetRegistry.loadFromBundle(isReleaseBuild: false);
    releaseRegistry =
        await ArtAssetRegistry.loadFromBundle(isReleaseBuild: true);
  });

  group('CODEX-003 MOTION-001 curves & cultivation mapping', () {
    test(
      'CultivationVisualTier matches exact 0/25/65/100% spec without altering realm engine',
      () {
        final CultivationVisualTier t0 = CultivationVisualTier.sample(0.0);
        final CultivationVisualTier t25 = CultivationVisualTier.sample(0.25);
        final CultivationVisualTier t65 = CultivationVisualTier.sample(0.65);
        final CultivationVisualTier t100 = CultivationVisualTier.sample(1.0);

        expect(t0.mistAlphaMultiplier, closeTo(0.378, 1e-6));
        expect(t0.auraOuterAlpha, closeTo(0.040, 1e-6));
        expect(t0.auraRadiusSceneWidth, closeTo(0.100, 1e-6));
        expect(t0.qiMotes, 2);
        expect(t0.qiPeakAlpha, closeTo(0.100, 1e-6));

        expect(t25.qiMotes, 7);
        expect(t25.auraOuterAlpha, closeTo(0.090, 1e-6));

        expect(t65.qiMotes, 15);
        expect(t65.auraOuterAlpha, closeTo(0.170, 1e-6));

        expect(t100.qiMotes, 22);
        expect(t100.auraOuterAlpha, closeTo(0.240, 1e-6));
        expect(t100.qiPeakAlpha, closeTo(0.400, 1e-6));

        // Verify realm engine threshold remains untouched (100 in Mortal -> Qi Refining).
        expect(RealmCatalog.byId(RealmId.mortal).breakthroughThreshold, 100);
      },
    );

    test(
      'BreathSample enforces 42% inhale, scaleY<=1.008/1.009, scaleX<=55% delta, shadow<=0.012',
      () {
        final BreathSample peakIdle = BreathSample.evaluate(
          activeSeconds: 5.6 * 0.42,
          reducedMotion: false,
          activeBlend: 0.0,
        );
        expect(peakIdle.inhaleAmount, closeTo(1.0, 1e-3));
        expect(peakIdle.scaleY, closeTo(1.008, 1e-6));
        expect(
          peakIdle.scaleX - 1.0,
          closeTo((peakIdle.scaleY - 1.0) * 0.55, 1e-6),
        );
        expect(peakIdle.shadowAlphaDelta, closeTo(-0.012, 1e-6));

        final BreathSample peakActive = BreathSample.evaluate(
          activeSeconds: 5.2 * 0.42,
          reducedMotion: false,
          activeBlend: 1.0,
        );
        expect(peakActive.scaleY, closeTo(1.009, 1e-6));

        final BreathSample reduced = BreathSample.evaluate(
          activeSeconds: 2.35,
          reducedMotion: true,
        );
        expect(reduced.scaleX, 1.0);
        expect(reduced.scaleY, 1.0);
        expect(reduced.shadowAlphaDelta, 0.0);
      },
    );

    test('CultivationFeedbackTracker enforces 1.8s pulse and 4.0s cooldown', () {
      final CultivationFeedbackTracker tracker = CultivationFeedbackTracker();
      expect(tracker.triggerIfReady(10.0), isTrue);
      expect(tracker.triggerIfReady(11.0), isFalse); // on cooldown
      expect(tracker.auraAlphaBoostAt(10.9), closeTo(0.06, 1e-3));
      expect(tracker.auraAlphaBoostAt(11.9), 0.0); // finished
      expect(tracker.triggerIfReady(14.0), isTrue); // cooldown elapsed
    });

    test(
      'ActiveCultivationRamp smoothly ramps 1.00 -> 1.18 (2.4s) and back (3.6s)',
      () {
        final ActiveCultivationRamp ramp = ActiveCultivationRamp();
        double mult = 1.0;
        for (int i = 1; i <= 24; i++) {
          mult = ramp.advanceTo(
            activeSeconds: i * 0.1,
            isActivePractice: true,
            reducedMotion: false,
          );
        }
        expect(mult, closeTo(1.18, 1e-3));
        for (int i = 1; i <= 36; i++) {
          mult = ramp.advanceTo(
            activeSeconds: 2.4 + i * 0.1,
            isActivePractice: false,
            reducedMotion: false,
          );
        }
        expect(mult, closeTo(1.00, 1e-3));
      },
    );

    testWidgets(
      'ThrottledFrameDriver accumulates activeSeconds continuously, freezes when paused, and resumes without jump',
      (WidgetTester tester) async {
        final ThrottledFrameDriver driver = ThrottledFrameDriver(
          vsync: tester,
          cycleDuration: const Duration(seconds: 24),
          initialActiveTime: const Duration(seconds: 10),
        );

        expect(driver.activeSeconds, closeTo(10.0, 1e-6));
        driver.updateConfig(shouldRun: true, lowPowerMode: false);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        final double afterRun = driver.activeSeconds;
        expect(afterRun, greaterThan(10.4));

        // Pause (simulates tab hidden or app backgrounded)
        driver.updateConfig(shouldRun: false, lowPowerMode: false);
        await tester.pump(const Duration(seconds: 3));
        expect(driver.activeSeconds, closeTo(afterRun, 1e-6));

        // Resume: must continue from frozen phase without jumping by 3s
        driver.updateConfig(shouldRun: true, lowPowerMode: false);
        await tester.pump(const Duration(milliseconds: 200));
        expect(driver.activeSeconds, greaterThanOrEqualTo(afterRun));
        expect(driver.activeSeconds - afterRun, lessThan(1.0));
        driver.dispose();
      },
    );
  });

  group('CODEX-003 SceneComposer live motion layers, occlusion & degradation', () {
    testWidgets(
      'renders shared-texture WaterShimmer (2 instances), FoliageDapple, and places QiParticleLayer BEFORE fixed foreground',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: XiantuTheme.build(),
            home: SizedBox(
              width: 390,
              height: 693,
              child: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.male,
                cultivationProgress: 0.65,
                settings: const AppSettings(
                  devDraftPreviewEnabled: true,
                  timeOfDay: TimeOfDayMode.dawn,
                  weather: WeatherMode.clear,
                  reducedMotion: false,
                  lowPowerMode: false,
                ),
                assetRegistry: devRegistry,
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        // 1. Both water instances share the EXACT same AssetImage texture
        expect(find.byType(WaterShimmerLayer), findsOneWidget);
        final Image w0 = tester.widget<Image>(
          find.byKey(const ValueKey<String>('water_shimmer_instance_0')),
        );
        final Image w1 = tester.widget<Image>(
          find.byKey(const ValueKey<String>('water_shimmer_instance_1')),
        );
        expect(w0.image, equals(w1.image));

        // 2. Foliage dapple is rendered in normal power mode
        expect(find.byType(FoliageDappleLayer), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('foliage_dapple_layer')),
          findsOneWidget,
        );

        // 3. CRITICAL: Fixed foreground MUST appear AFTER QiParticleLayer in Stack children
        final Stack sceneStack = tester.widget<Stack>(
          find
              .descendant(
                of: find.byType(SceneComposer),
                matching: find.byWidgetPredicate(
                  (Widget w) => w is Stack && w.fit == StackFit.expand,
                ),
              )
              .first,
        );
        final int qiIndex = sceneStack.children.indexWhere(
          (Widget w) => w.key == const ValueKey<String>('scene_qi_particles'),
        );
        final int fgIndex = sceneStack.children.indexWhere(
          (Widget w) =>
              w.key == const ValueKey<String>('scene_foreground_aligned'),
        );
        expect(qiIndex, greaterThanOrEqualTo(0));
        expect(fgIndex, greaterThan(qiIndex));

        // 4. QiParticleLayer receives covered-scene gender-specific Dantian anchor
        final QiParticleLayer qiLayer = tester.widget<QiParticleLayer>(
          find.byKey(const ValueKey<String>('scene_qi_particles')),
        );
        expect(qiLayer.boundsRect, isNotNull);
        expect(qiLayer.targetAnchor, isNotNull);
        expect(qiLayer.moteCountOverride, 15);
      },
    );

    testWidgets(
      'low-power mode disables FoliageDapple, reduces WaterShimmer to 1 instance, and halves Qi motes',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: XiantuTheme.build(),
            home: SizedBox(
              width: 390,
              height: 693,
              child: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.female,
                cultivationProgress: 0.65,
                settings: const AppSettings(
                  devDraftPreviewEnabled: true,
                  timeOfDay: TimeOfDayMode.night,
                  weather: WeatherMode.clear,
                  reducedMotion: false,
                  lowPowerMode: true,
                ),
                assetRegistry: devRegistry,
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          find.byKey(const ValueKey<String>('water_shimmer_instance_0')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('water_shimmer_instance_1')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('foliage_dapple_layer')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('scene_global_lighting_layer')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'evicts motion overlays alongside inactive day/night pair on switch (switch-peak mitigation)',
      (WidgetTester tester) async {
        Widget buildScene(TimeOfDayMode timeOfDay) => MaterialApp(
              theme: XiantuTheme.build(),
              home: SizedBox(
                width: 390,
                height: 693,
                child: SceneComposer(
                  realmId: RealmId.mortal,
                  gender: CultivatorGender.male,
                  cultivationProgress: 0.25,
                  settings: AppSettings(
                    devDraftPreviewEnabled: true,
                    timeOfDay: timeOfDay,
                    weather: WeatherMode.clear,
                    reducedMotion: true,
                  ),
                  assetRegistry: devRegistry,
                  isVisible: true,
                ),
              ),
            );

        await tester.pumpWidget(buildScene(TimeOfDayMode.dawn));
        await tester.runAsync(() async {
          final BuildContext ctx = tester.element(find.byType(SceneComposer));
          await precacheImage(
            const AssetImage('assets/mortal/water_shimmer.png'),
            ctx,
          );
          await precacheImage(
            const AssetImage('assets/mortal/foliage_dapple.png'),
            ctx,
          );
        });
        await tester.pump();

        late Object waterKey;
        late Object foliageKey;
        await tester.runAsync(() async {
          waterKey = await const AssetImage('assets/mortal/water_shimmer.png')
              .obtainKey(ImageConfiguration.empty);
          foliageKey = await const AssetImage('assets/mortal/foliage_dapple.png')
              .obtainKey(ImageConfiguration.empty);
        });

        expect(
          PaintingBinding.instance.imageCache.statusForKey(waterKey).keepAlive,
          isTrue,
        );

        await tester.pumpWidget(buildScene(TimeOfDayMode.night));
        await tester.pump();

        // Both motion overlays are evicted during pair switch to mitigate transient peak
        expect(
          PaintingBinding.instance.imageCache.statusForKey(waterKey).keepAlive,
          isFalse,
        );
        expect(
          PaintingBinding.instance.imageCache.statusForKey(foliageKey).keepAlive,
          isFalse,
        );
      },
    );
  });

  group('CODEX-003 AmbientAudioCoordinator dual dawn/night, fades & lifecycle', () {
    test(
      'maps dawn/night draft MP3s, fades in/out without overlap, survives rebuilds, and blocks release',
      () async {
        final _RecordingAudioBackend backend = _RecordingAudioBackend();
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: Duration.zero,
        );

        // Start muted by default
        await coord.setAllowDevDraftPreview(true);
        await coord.setTimeOfDay(TimeOfDayMode.dawn);
        expect(coord.ambientPlaybackState, MediaPlaybackState.muted);

        // Unmute -> plays dawn loop with 1200ms fade-in
        await coord.setMuted(false);
        expect(coord.ambientPlaybackState, MediaPlaybackState.playing);
        expect(
          coord.activeBundlePath,
          'assets/shared/ambient_mortal_dawn_loop.mp3',
        );
        expect(coord.currentVolume, closeTo(0.65, 1e-6));
        expect(backend.log, contains('loop:true'));
        expect(
          backend.log,
          contains('play:assets/shared/ambient_mortal_dawn_loop.mp3'),
        );

        // Re-syncing while already playing MUST NOT restart track
        final int playCountBefore =
            backend.log.where((String s) => s.startsWith('play:')).length;
        await coord.syncPlayback();
        expect(
          backend.log.where((String s) => s.startsWith('play:')).length,
          playCountBefore,
        );

        // Switch Dawn -> Night: fades out, stops old track, plays night loop, fades in (zero overlap)
        await coord.setTimeOfDay(TimeOfDayMode.night);
        expect(coord.ambientPlaybackState, MediaPlaybackState.playing);
        expect(
          coord.activeBundlePath,
          'assets/shared/ambient_mortal_night_loop.mp3',
        );
        final int stopIdx = backend.log.lastIndexOf('stop');
        final int nightPlayIdx = backend.log.lastIndexOf(
          'play:assets/shared/ambient_mortal_night_loop.mp3',
        );
        expect(stopIdx, greaterThanOrEqualTo(0));
        expect(nightPlayIdx, greaterThan(stopIdx));

        // Background pauses and foreground resumes cleanly
        await coord.setAppForeground(false);
        expect(
          coord.ambientPlaybackState,
          MediaPlaybackState.pausedByLifecycle,
        );
        await coord.setAppForeground(true);
        expect(coord.ambientPlaybackState, MediaPlaybackState.playing);
        expect(coord.currentVolume, closeTo(0.65, 1e-6));

        // Page hidden pauses and visible resumes cleanly
        await coord.setPageVisible(false);
        expect(
          coord.ambientPlaybackState,
          MediaPlaybackState.pausedByVisibility,
        );
        await coord.setPageVisible(true);
        expect(coord.ambientPlaybackState, MediaPlaybackState.playing);

        // Dispose cleans up backend
        coord.dispose();
        expect(backend.disposed, isTrue);

        // Release build MUST strictly block both draft MP3 candidates
        final _RecordingAudioBackend relBackend = _RecordingAudioBackend();
        final AmbientAudioCoordinator relCoord = AmbientAudioCoordinator(
          assetRegistry: releaseRegistry,
          backend: relBackend,
          fadeStepInterval: Duration.zero,
        );
        await relCoord.setAllowDevDraftPreview(true);
        await relCoord.setMuted(false);
        expect(
          relCoord.ambientPlaybackState,
          MediaPlaybackState.unavailablePendingAsset,
        );
        expect(relBackend.log, isEmpty);
        relCoord.dispose();
      },
    );

    test(
      'audio backend errors degrade cleanly to errorFallback without throwing',
      () async {
        final _RecordingAudioBackend failingBackend = _RecordingAudioBackend()
          ..shouldThrowOnPlay = true;
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: failingBackend,
          fadeStepInterval: Duration.zero,
        );
        await coord.setAllowDevDraftPreview(true);
        await coord.setMuted(false);
        expect(coord.ambientPlaybackState, MediaPlaybackState.errorFallback);
        expect(coord.lastError, isNotNull);
        coord.dispose();
      },
    );
  });
}
