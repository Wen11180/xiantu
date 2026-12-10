import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/core/theme/xiantu_theme.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/rendering/layers/ambient_motion_overlays.dart';
import 'package:xiantu/rendering/layers/dantian_aura_layer.dart';
import 'package:xiantu/rendering/layers/qi_particle_layer.dart';
import 'package:xiantu/rendering/media/ambient_audio_service.dart';
import 'package:xiantu/rendering/motion_curves.dart';
import 'package:xiantu/rendering/scene_composer.dart';
import 'package:xiantu/rendering/throttled_frame_driver.dart';

/// Controllable-delay fake audio backend that tracks physical player state and
/// enforces strict single-flight serialization (concurrency <= 1).
class _ControllableDelayAudioBackend implements AmbientAudioBackend {
  final List<String> log = <String>[];
  final List<double> volumes = <double>[];

  int _inFlight = 0;
  int maxConcurrentCalls = 0;

  bool physicallyPlaying = false;
  bool physicallyPaused = false;
  String? loadedPath;
  double volume = 0.0;
  bool looping = false;
  bool disposed = false;

  bool shouldThrowOnPlay = false;
  bool shouldThrowOnSetVolume = false;

  Completer<void>? playGate;
  Completer<void>? playStarted;
  Completer<void>? stopGate;
  Completer<void>? setVolumeGate;
  Duration? artificialDelay;

  Future<T> _guarded<T>(String op, Future<T> Function() body) async {
    _inFlight++;
    if (_inFlight > maxConcurrentCalls) {
      maxConcurrentCalls = _inFlight;
    }
    try {
      if (artificialDelay != null && artificialDelay! > Duration.zero) {
        await Future<void>.delayed(artificialDelay!);
      }
      return await body();
    } finally {
      _inFlight--;
    }
  }

  @override
  Future<void> setLooping(bool loop) => _guarded<void>('loop', () async {
        looping = loop;
        log.add('loop:$loop');
      });

  @override
  Future<void> setVolume(double v) => _guarded<void>('volume', () async {
        if (setVolumeGate != null && !setVolumeGate!.isCompleted) {
          await setVolumeGate!.future;
        }
        if (shouldThrowOnSetVolume) {
          throw StateError('Simulated setVolume failure');
        }
        volume = v;
        volumes.add(v);
      });

  @override
  Future<void> playAsset(String assetRelativePath) =>
      _guarded<void>('play', () async {
        log.add('play_start:$assetRelativePath');
        if (playStarted != null && !playStarted!.isCompleted) {
          playStarted!.complete();
        }
        if (playGate != null && !playGate!.isCompleted) {
          await playGate!.future;
        }
        if (shouldThrowOnPlay) {
          throw StateError('Simulated audio backend failure');
        }
        loadedPath = assetRelativePath;
        physicallyPlaying = true;
        physicallyPaused = false;
        log.add('play:$assetRelativePath');
      });

  @override
  Future<void> pause() => _guarded<void>('pause', () async {
        physicallyPlaying = false;
        physicallyPaused = loadedPath != null;
        log.add('pause');
      });

  @override
  Future<void> resume() => _guarded<void>('resume', () async {
        if (loadedPath != null) {
          physicallyPlaying = true;
          physicallyPaused = false;
        }
        log.add('resume');
      });

  @override
  Future<void> stop() => _guarded<void>('stop', () async {
        if (stopGate != null && !stopGate!.isCompleted) {
          await stopGate!.future;
        }
        physicallyPlaying = false;
        physicallyPaused = false;
        loadedPath = null;
        log.add('stop');
      });

  @override
  Future<void> dispose() => _guarded<void>('dispose', () async {
        physicallyPlaying = false;
        physicallyPaused = false;
        loadedPath = null;
        disposed = true;
        log.add('dispose');
      });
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

    // DEVICE-001 regression: the low-power gate used to reject any tick whose
    // delta from the last *accepted* tick was below 33.33ms, which quantises the
    // cadence to whole vsync ticks. At 16ms ticks that needed 3 ticks (48ms) per
    // frame => 20.83fps, a 31% shortfall versus the documented 30fps budget that
    // reads as stutter. The accumulator must hit the target on average.
    testWidgets(
      'DEVICE-001 low-power cadence converges to the 30fps budget on a 60Hz tick stream',
      (WidgetTester tester) async {
        Future<int> measure(bool lowPower) async {
          late ThrottledFrameDriver d;
          await tester.pumpWidget(
            _CadenceHarness(
              key: ValueKey<bool>(lowPower),
              lowPower: lowPower,
              onCreated: (ThrottledFrameDriver created) => d = created,
            ),
          );
          // 187 ticks of 16ms = 2.992s. 30fps over that window = ~89 frames.
          for (int i = 0; i < 187; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          return d.emittedFrames;
        }

        final int normal = await measure(false);
        final int lowPower = await measure(true);

        final double normalFps = normal / 2.992;
        final double lowPowerFps = lowPower / 2.992;

        // ignore: avoid_print
        print('DEVICE-001 cadence: normal=${normalFps.toStringAsFixed(2)}fps '
            '($normal frames), low-power=${lowPowerFps.toStringAsFixed(2)}fps '
            '($lowPower frames) over 2.992s');

        // Normal mode must track the 60Hz stream.
        expect(normalFps, greaterThan(55.0));
        // Low-power must land on the 30fps budget, not on a quantised subset.
        expect(lowPowerFps, greaterThan(28.5));
        expect(lowPowerFps, lessThan(31.5));
        // And it must still be a genuine halving, not a passthrough.
        expect(lowPower, lessThan(normal * 0.6));
        // Cadence must never exceed one frame per tick.
        expect(lowPower, lessThanOrEqualTo(187));

        // The harness widgets own their driver lifecycle; replacing the tree
        // disposes them. Do not dispose them here as well.
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group('CODEX-003-R1 SceneComposer live motion, Dantian veil, occlusion & cache audit', () {
    testWidgets(
      'renders WaterShimmer (shared texture), FoliageDapple, DantianForegroundVeil ABOVE character and STRICTLY BEFORE Qi & fixed foreground',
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

        // 2. Foliage dapple & foreground Dantian veil are rendered
        expect(find.byType(FoliageDappleLayer), findsOneWidget);
        expect(find.byType(DantianForegroundVeilLayer), findsOneWidget);

        // 3. CRITICAL layer ordering:
        //    character < foreground Dantian veil < QiParticleLayer < fixed foreground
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
        final int charIndex = sceneStack.children.indexWhere(
          (Widget w) =>
              w.key == const ValueKey<String>('scene_character_aligned'),
        );
        final int veilIndex = sceneStack.children.indexWhere(
          (Widget w) =>
              w.key == const ValueKey<String>('scene_dantian_foreground_veil'),
        );
        final int qiIndex = sceneStack.children.indexWhere(
          (Widget w) => w.key == const ValueKey<String>('scene_qi_particles'),
        );
        final int fgIndex = sceneStack.children.indexWhere(
          (Widget w) =>
              w.key == const ValueKey<String>('scene_foreground_aligned'),
        );
        expect(charIndex, greaterThanOrEqualTo(0));
        expect(veilIndex, greaterThan(charIndex));
        expect(qiIndex, greaterThan(veilIndex));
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
      'low-power mode disables FoliageDapple, reduces WaterShimmer to 1 instance, and keeps Dantian veil visible at 65% night',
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
        expect(
          find.byKey(const ValueKey<String>('scene_dantian_foreground_veil')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'audits ImageCache keepAlive/live eviction across day/night and gender switches',
      (WidgetTester tester) async {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();

        Widget buildScene(TimeOfDayMode timeOfDay, CultivatorGender gender) =>
            MaterialApp(
              theme: XiantuTheme.build(),
              home: SizedBox(
                width: 390,
                height: 693,
                child: SceneComposer(
                  realmId: RealmId.mortal,
                  gender: gender,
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

        await tester.pumpWidget(
          buildScene(TimeOfDayMode.dawn, CultivatorGender.male),
        );
        await tester.runAsync(() async {
          final BuildContext ctx = tester.element(find.byType(SceneComposer));
          await Future.wait(<Future<void>>[
            precacheImage(const AssetImage('assets/mortal/background.webp'), ctx),
            precacheImage(const AssetImage('assets/mortal/foreground.png'), ctx),
            precacheImage(
              const AssetImage('assets/mortal/water_shimmer.png'),
              ctx,
            ),
            precacheImage(
              const AssetImage('assets/mortal/foliage_dapple.png'),
              ctx,
            ),
            precacheImage(
              const AssetImage('assets/characters/male_mortal.png'),
              ctx,
            ),
          ]);
        });
        await tester.pump();

        late Object dawnBgKey;
        late Object dawnFgKey;
        late Object waterKey;
        late Object foliageKey;
        late Object maleKey;
        await tester.runAsync(() async {
          dawnBgKey = await const AssetImage('assets/mortal/background.webp')
              .obtainKey(ImageConfiguration.empty);
          dawnFgKey = await const AssetImage('assets/mortal/foreground.png')
              .obtainKey(ImageConfiguration.empty);
          waterKey = await const AssetImage('assets/mortal/water_shimmer.png')
              .obtainKey(ImageConfiguration.empty);
          foliageKey =
              await const AssetImage('assets/mortal/foliage_dapple.png')
                  .obtainKey(ImageConfiguration.empty);
          maleKey = await const AssetImage('assets/characters/male_mortal.png')
              .obtainKey(ImageConfiguration.empty);
        });

        expect(
          PaintingBinding.instance.imageCache.statusForKey(dawnBgKey).keepAlive,
          isTrue,
        );
        expect(
          PaintingBinding.instance.imageCache.statusForKey(maleKey).keepAlive,
          isTrue,
        );

        // Switch Dawn -> Night and Male -> Female
        await tester.pumpWidget(
          buildScene(TimeOfDayMode.night, CultivatorGender.female),
        );
        await tester.pump();

        // Inactive dawn pair, old gender, and motion overlays must all be evicted from keepAlive
        expect(
          PaintingBinding.instance.imageCache.statusForKey(dawnBgKey).keepAlive,
          isFalse,
        );
        expect(
          PaintingBinding.instance.imageCache.statusForKey(dawnFgKey).keepAlive,
          isFalse,
        );
        expect(
          PaintingBinding.instance.imageCache.statusForKey(maleKey).keepAlive,
          isFalse,
        );
        expect(
          PaintingBinding.instance.imageCache.statusForKey(waterKey).keepAlive,
          isFalse,
        );
        expect(
          PaintingBinding.instance.imageCache
              .statusForKey(foliageKey)
              .keepAlive,
          isFalse,
        );
      },
    );
  });

  group('CODEX-003-R1 P1 AmbientAudioCoordinator serialized latest-intent concurrency & race tests', () {
    test(
      '1. mute during pending initial playAsset never leaks playing audio and settles muted at volume 0',
      () async {
        final _ControllableDelayAudioBackend backend =
            _ControllableDelayAudioBackend()
              ..playStarted = Completer<void>()
              ..playGate = Completer<void>();
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: const Duration(milliseconds: 10),
        );

        await coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.dawn,
        );

        // Start initial playback; it will suspend inside backend.playAsset(...)
        final Future<void> unmuteFuture = coord.setMuted(false);
        await backend.playStarted!.future;

        // While initial playAsset is still in flight, user mutes!
        final Future<void> muteFuture = coord.setMuted(true);

        // Release playAsset; serialized loop must immediately pause & mute it.
        backend.playGate!.complete();
        await Future.wait(<Future<void>>[unmuteFuture, muteFuture]);

        expect(backend.maxConcurrentCalls, 1);
        expect(coord.ambientPlaybackState, MediaPlaybackState.muted);
        expect(coord.backendPhase, BackendPlayerPhase.paused);
        expect(backend.physicallyPlaying, isFalse);
        expect(backend.volume, closeTo(0.0, 1e-6));
        await coord.disposeAsync();
      },
    );

    test(
      '2. background during pending initial playAsset enforces highest priority (pausedByLifecycle, volume 0)',
      () async {
        final _ControllableDelayAudioBackend backend =
            _ControllableDelayAudioBackend()
              ..playStarted = Completer<void>()
              ..playGate = Completer<void>();
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: const Duration(milliseconds: 10),
        );

        await coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.dawn,
        );

        final Future<void> unmuteFuture = coord.setMuted(false);
        await backend.playStarted!.future;

        // App goes to background while playAsset is still loading.
        final Future<void> bgFuture = coord.setAppForeground(false);
        backend.playGate!.complete();
        await Future.wait(<Future<void>>[unmuteFuture, bgFuture]);

        expect(backend.maxConcurrentCalls, 1);
        expect(
          coord.ambientPlaybackState,
          MediaPlaybackState.pausedByLifecycle,
        );
        expect(backend.physicallyPlaying, isFalse);
        expect(backend.volume, closeTo(0.0, 1e-6));
        await coord.disposeAsync();
      },
    );

    test(
      '3. rapid dawn -> night -> dawn with non-zero fades settles cleanly on dawn at full volume without stale night play',
      () async {
        final _ControllableDelayAudioBackend backend =
            _ControllableDelayAudioBackend()
              ..artificialDelay = const Duration(milliseconds: 4);
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: const Duration(milliseconds: 15),
        );

        await coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.dawn,
          muted: false,
        );
        expect(backend.loadedPath, 'assets/shared/ambient_mortal_dawn_loop.mp3');
        expect(backend.volume, closeTo(0.65, 1e-6));

        // Rapidly switch dawn -> night -> dawn mid-fadeout!
        final Future<void> toNight = coord.setTimeOfDay(TimeOfDayMode.night);
        await Future<void>.delayed(const Duration(milliseconds: 25));
        final Future<void> backToDawn = coord.setTimeOfDay(TimeOfDayMode.dawn);
        await Future.wait(<Future<void>>[toNight, backToDawn]);

        expect(backend.maxConcurrentCalls, 1);
        expect(coord.ambientPlaybackState, MediaPlaybackState.playing);
        expect(backend.physicallyPlaying, isTrue);
        expect(backend.loadedPath, 'assets/shared/ambient_mortal_dawn_loop.mp3');
        expect(backend.volume, closeTo(0.65, 1e-6));
        // Night track must never have been left active or played after returning to dawn
        expect(
          backend.log.where((String s) => s.contains('night_loop.mp3')),
          isEmpty,
        );
        await coord.disposeAsync();
      },
    );

    test(
      '4. mute then rapid unmute mid-fade NEVER leaves half-volume or paused state',
      () async {
        final _ControllableDelayAudioBackend backend =
            _ControllableDelayAudioBackend()
              ..artificialDelay = const Duration(milliseconds: 4);
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: const Duration(milliseconds: 15),
        );

        await coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.dawn,
          muted: false,
        );
        expect(backend.volume, closeTo(0.65, 1e-6));

        // Trigger mute (starts non-zero fade-out), then immediately unmute mid-fade!
        final Future<void> fMute = coord.setMuted(true);
        await Future<void>.delayed(const Duration(milliseconds: 25));
        final Future<void> fUnmute = coord.setMuted(false);
        await Future.wait(<Future<void>>[fMute, fUnmute]);

        expect(backend.maxConcurrentCalls, 1);
        expect(coord.ambientPlaybackState, MediaPlaybackState.playing);
        expect(backend.physicallyPlaying, isTrue);
        expect(backend.physicallyPaused, isFalse);
        expect(backend.volume, closeTo(0.65, 1e-6));
        expect(coord.currentVolume, closeTo(0.65, 1e-6));
        await coord.disposeAsync();
      },
    );

    test(
      '5. repeated syncPlayback & atomic applyIntent are idempotent (never restart playing track)',
      () async {
        final _ControllableDelayAudioBackend backend =
            _ControllableDelayAudioBackend();
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: const Duration(milliseconds: 5),
        );

        await coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.dawn,
          pageVisible: true,
          muted: false,
        );
        final int playCountBefore =
            backend.log.where((String s) => s.startsWith('play:')).length;

        // Fire concurrent duplicate syncs & atomic intents (simulating rapid widget rebuilds)
        await Future.wait(<Future<void>>[
          coord.syncPlayback(),
          coord.applyIntent(
            allowDevDraftPreview: true,
            timeOfDay: TimeOfDayMode.dawn,
            pageVisible: true,
            muted: false,
          ),
          coord.syncPlayback(),
        ]);

        expect(backend.maxConcurrentCalls, 1);
        expect(
          backend.log.where((String s) => s.startsWith('play:')).length,
          playCountBefore,
        );
        expect(backend.volume, closeTo(0.65, 1e-6));
        await coord.disposeAsync();
      },
    );

    test(
      '6. page hidden pauses cleanly with non-zero fade and visible restores full volume',
      () async {
        final _ControllableDelayAudioBackend backend =
            _ControllableDelayAudioBackend();
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: const Duration(milliseconds: 10),
        );

        await coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.night,
          muted: false,
        );
        expect(backend.loadedPath, 'assets/shared/ambient_mortal_night_loop.mp3');
        expect(backend.volume, closeTo(0.65, 1e-6));

        await coord.setPageVisible(false);
        expect(
          coord.ambientPlaybackState,
          MediaPlaybackState.pausedByVisibility,
        );
        expect(backend.physicallyPlaying, isFalse);
        expect(backend.volume, closeTo(0.0, 1e-6));

        await coord.setPageVisible(true);
        expect(coord.ambientPlaybackState, MediaPlaybackState.playing);
        expect(backend.physicallyPlaying, isTrue);
        expect(backend.volume, closeTo(0.65, 1e-6));
        expect(backend.maxConcurrentCalls, 1);
        await coord.disposeAsync();
      },
    );

    test(
      '7. backend error stops/mutes safely, clears loadedPath, and recovers cleanly on retry',
      () async {
        final _ControllableDelayAudioBackend backend =
            _ControllableDelayAudioBackend()..shouldThrowOnPlay = true;
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: const Duration(milliseconds: 5),
        );

        await coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.dawn,
          muted: false,
        );
        expect(coord.ambientPlaybackState, MediaPlaybackState.errorFallback);
        expect(coord.lastError, isNotNull);
        expect(coord.activeBundlePath, isNull);
        expect(backend.physicallyPlaying, isFalse);
        expect(backend.volume, closeTo(0.0, 1e-6));
        expect(backend.log, contains('stop'));

        // Clear fault and retry via syncPlayback -> must recover cleanly
        backend.shouldThrowOnPlay = false;
        await coord.syncPlayback();
        expect(coord.ambientPlaybackState, MediaPlaybackState.playing);
        expect(coord.lastError, isNull);
        expect(backend.physicallyPlaying, isTrue);
        expect(backend.loadedPath, 'assets/shared/ambient_mortal_dawn_loop.mp3');
        expect(backend.volume, closeTo(0.65, 1e-6));
        expect(backend.maxConcurrentCalls, 1);
        await coord.disposeAsync();
      },
    );

    test(
      '8. dispose during in-flight playAsset drains sequentially without concurrent backend calls or uncaught exceptions',
      () async {
        final _ControllableDelayAudioBackend backend =
            _ControllableDelayAudioBackend()
              ..playStarted = Completer<void>()
              ..playGate = Completer<void>();
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: const Duration(milliseconds: 10),
        );

        await coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.dawn,
        );
        final Future<void> playFuture = coord.setMuted(false);
        await backend.playStarted!.future;

        // Dispose while playAsset is still suspended!
        final Future<void> disposeFuture = coord.disposeAsync();
        backend.playGate!.complete();
        await Future.wait(<Future<void>>[playFuture, disposeFuture]);

        expect(backend.maxConcurrentCalls, 1);
        expect(backend.disposed, isTrue);
        expect(backend.physicallyPlaying, isFalse);
        expect(backend.volume, closeTo(0.0, 1e-6));
        expect(backend.log.last, 'dispose');
        final int stopIdx = backend.log.lastIndexOf('stop');
        final int disposeIdx = backend.log.lastIndexOf('dispose');
        expect(stopIdx, greaterThanOrEqualTo(0));
        expect(disposeIdx, greaterThan(stopIdx));
      },
    );

    test(
      '9. release build strictly blocks both draft MP3 candidates regardless of intent',
      () async {
        final _ControllableDelayAudioBackend relBackend =
            _ControllableDelayAudioBackend();
        final AmbientAudioCoordinator relCoord = AmbientAudioCoordinator(
          assetRegistry: releaseRegistry,
          backend: relBackend,
          fadeStepInterval: const Duration(milliseconds: 10),
        );
        await relCoord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.dawn,
          muted: false,
        );
        expect(
          relCoord.ambientPlaybackState,
          MediaPlaybackState.unavailablePendingAsset,
        );
        expect(relBackend.log, isEmpty);
        await relCoord.disposeAsync();
      },
    );

    // DEVICE-001 regression: the CODEX-003-R1 review flagged (without
    // reproducing) that "连续相同意图重建可能重复抢占淡入". `MainShell.build()`
    // calls `applyIntent(...)` on EVERY rebuild, so a widget rebuild storm
    // re-submits an identical intent while the 1200ms fade-in is still running.
    test(
      '10. identical intent rebuild storm never preempts an in-flight fade-in (DEVICE-001)',
      () async {
        final _ControllableDelayAudioBackend backend =
            _ControllableDelayAudioBackend();
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: const Duration(milliseconds: 20),
        );

        // Kick off the first play (1200ms fade-in = 24 steps of 50ms).
        final Future<void> first = coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.dawn,
          pageVisible: true,
          muted: false,
        );

        // Rebuild storm: 40 identical intents every 10ms = 400ms of pressure,
        // exactly like `MainShell.build()` during scrolling / tab churn.
        for (int i = 0; i < 40; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          // ignore: unawaited_futures
          coord.applyIntent(
            allowDevDraftPreview: true,
            timeOfDay: TimeOfDayMode.dawn,
            pageVisible: true,
            muted: false,
          );
        }

        // Give the fade a bounded window to actually finish.
        await first;
        await Future<void>.delayed(const Duration(milliseconds: 900));

        // ignore: avoid_print
        print('DEVICE-001 fade-in setVolume call count: ${backend.volumes.length}');
        // ignore: avoid_print
        print('DEVICE-001 fade-in volume trail: ${backend.volumes.join(",")}');

        expect(backend.maxConcurrentCalls, 1);
        expect(coord.ambientPlaybackState, MediaPlaybackState.playing);
        expect(backend.physicallyPlaying, isTrue);
        expect(
          backend.loadedPath,
          'assets/shared/ambient_mortal_dawn_loop.mp3',
        );
        // The whole point: the ramp must reach the target volume, not stall at
        // a partial value because every rebuild restarted it.
        expect(backend.volume, closeTo(0.65, 1e-6));
        expect(coord.currentVolume, closeTo(0.65, 1e-6));
        // No track restart, no stale play.
        expect(
          backend.log.where((String s) => s.startsWith('play:')).length,
          1,
        );
        // Nominal, preemption-free ramp for a 1200ms fade at 20ms steps is
        // 1 initial `setVolume(0)` + 24 ramp steps. Allow a small margin, but a
        // re-arming implementation blows far past it (each rebuild adds 24).
        expect(backend.volumes.length, lessThanOrEqualTo(26));
        await coord.disposeAsync();
      },
    );

    test(
      '11. identical intent rebuild storm during a switch fade keeps single play + full volume (DEVICE-001)',
      () async {
        final _ControllableDelayAudioBackend backend =
            _ControllableDelayAudioBackend();
        final AmbientAudioCoordinator coord = AmbientAudioCoordinator(
          assetRegistry: devRegistry,
          backend: backend,
          fadeStepInterval: const Duration(milliseconds: 20),
        );

        await coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.dawn,
          pageVisible: true,
          muted: false,
        );
        expect(backend.volume, closeTo(0.65, 1e-6));

        // Switch to night; then hammer with identical night intents mid-fade.
        final Future<void> toNight = coord.applyIntent(
          allowDevDraftPreview: true,
          timeOfDay: TimeOfDayMode.night,
          pageVisible: true,
          muted: false,
        );
        for (int i = 0; i < 60; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          // ignore: unawaited_futures
          coord.applyIntent(
            allowDevDraftPreview: true,
            timeOfDay: TimeOfDayMode.night,
            pageVisible: true,
            muted: false,
          );
        }
        await toNight;
        await Future<void>.delayed(const Duration(milliseconds: 1800));

        expect(backend.maxConcurrentCalls, 1);
        expect(coord.ambientPlaybackState, MediaPlaybackState.playing);
        expect(
          backend.loadedPath,
          'assets/shared/ambient_mortal_night_loop.mp3',
        );
        expect(backend.physicallyPlaying, isTrue);
        expect(backend.volume, closeTo(0.65, 1e-6));
        // Exactly one play of the night track: the storm must not restart it.
        expect(
          backend.log
              .where((String s) =>
                  s == 'play:assets/shared/ambient_mortal_night_loop.mp3')
              .length,
          1,
        );
        await coord.disposeAsync();
      },
    );
  });
}

/// Hosts a real [ThrottledFrameDriver] so cadence can be counted per mode.
class _CadenceHarness extends StatefulWidget {
  const _CadenceHarness({
    super.key,
    required this.lowPower,
    required this.onCreated,
  });

  final bool lowPower;
  final ValueChanged<ThrottledFrameDriver> onCreated;

  @override
  State<_CadenceHarness> createState() => _CadenceHarnessState();
}

class _CadenceHarnessState extends State<_CadenceHarness>
    with SingleTickerProviderStateMixin {
  late final ThrottledFrameDriver _driver;

  @override
  void initState() {
    super.initState();
    _driver = ThrottledFrameDriver(vsync: this);
    widget.onCreated(_driver);
    _driver.updateConfig(shouldRun: true, lowPowerMode: widget.lowPower);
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
      builder: (BuildContext context, Widget? child) => const SizedBox.shrink(),
    );
  }
}
