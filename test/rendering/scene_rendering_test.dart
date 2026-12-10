import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_manifest.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/assets/art_asset_slot.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/rendering/media/ambient_audio_service.dart';
import 'package:xiantu/rendering/media/breakthrough_video_player.dart';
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

class _FakeAudioBackend implements AmbientAudioBackend {
  bool looping = false;
  double volume = 1.0;
  String? lastPlayedAsset;
  int playCount = 0;
  int pauseCount = 0;
  int resumeCount = 0;
  int stopCount = 0;
  bool disposed = false;

  @override
  Future<void> setLooping(bool loop) async => looping = loop;

  @override
  Future<void> setVolume(double v) async => volume = v;

  @override
  Future<void> playAsset(String assetRelativePath) async {
    lastPlayedAsset = assetRelativePath;
    playCount += 1;
  }

  @override
  Future<void> pause() async => pauseCount += 1;

  @override
  Future<void> resume() async => resumeCount += 1;

  @override
  Future<void> stop() async => stopCount += 1;

  @override
  Future<void> dispose() async => disposed = true;
}

class _FakeMediaAssetBundle extends CachingAssetBundle {
  _FakeMediaAssetBundle(this.files);
  final Map<String, Uint8List> files;

  @override
  Future<ByteData> load(String key) async {
    final Uint8List? bytes = files[key];
    if (bytes == null) throw Exception('missing $key');
    return ByteData.sublistView(bytes);
  }
}

void main() {
  group('Immersive rendering, real 30fps throttling & real media playback (M1.2)',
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
      for (int i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final int normalFrames = normalDriver.emittedFrames;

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

    test(
        'AmbientAudioCoordinator plays looping MP3 when approved and respects mute, lifecycle, visibility & dispose',
        () async {
      final Uint8List mp3Bytes = Uint8List.fromList(<int>[73, 68, 51, 3, 0, 0]);
      final String mp3Sha = sha256.convert(mp3Bytes).toString();
      final String manifestJson = jsonEncode(<String, dynamic>{
        'schema_version': 1,
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'ambient_audio',
            'type': 'audio',
            'path': 'shared/ambient.mp3',
            'status': 'approved',
            'license': 'Internal Commercial',
            'sha256': mp3Sha,
          },
        ],
      });

      final ArtAssetRegistry registry = await ArtAssetRegistry.loadFromBundle(
        bundle: _FakeMediaAssetBundle(<String, Uint8List>{
          ArtAssetRegistry.manifestBundlePath:
              Uint8List.fromList(utf8.encode(manifestJson)),
          'assets/shared/ambient.mp3': mp3Bytes,
        }),
      );

      final _FakeAudioBackend backend = _FakeAudioBackend();
      final AmbientAudioCoordinator coordinator = AmbientAudioCoordinator(
        assetRegistry: registry,
        backend: backend,
      );

      // Unmute -> starts real looping MP3 playback.
      await coordinator.setMuted(false);
      expect(coordinator.ambientPlaybackState, MediaPlaybackState.playing);
      expect(backend.looping, isTrue);
      expect(backend.lastPlayedAsset, 'assets/shared/ambient.mp3');
      expect(backend.playCount, 1);

      // App background -> pauses playback.
      await coordinator.setAppForeground(false);
      expect(
        coordinator.ambientPlaybackState,
        MediaPlaybackState.pausedByLifecycle,
      );
      expect(backend.pauseCount, 1);

      // App foreground -> resumes playback.
      await coordinator.setAppForeground(true);
      expect(coordinator.ambientPlaybackState, MediaPlaybackState.playing);
      expect(backend.resumeCount, 1);

      // Page hidden -> pauses playback.
      await coordinator.setPageVisible(false);
      expect(
        coordinator.ambientPlaybackState,
        MediaPlaybackState.pausedByVisibility,
      );
      expect(backend.pauseCount, 2);

      // Mute -> mutes volume to 0.0 and stays muted.
      await coordinator.setPageVisible(true);
      await coordinator.setMuted(true);
      expect(coordinator.ambientPlaybackState, MediaPlaybackState.muted);
      expect(backend.volume, 0.0);

      // Dispose releases player resources cleanly.
      await coordinator.disposeAsync();
      expect(backend.stopCount, greaterThanOrEqualTo(1));
      expect(backend.disposed, isTrue);
    });

    testWidgets(
        'ArtAssetSlot NEVER hands video assets to Image.asset and BreakthroughVideoSurface falls back cleanly',
        (WidgetTester tester) async {
      final Uint8List mp4Bytes = Uint8List.fromList(<int>[0, 0, 0, 24, 102, 116, 121, 112]);
      final String mp4Sha = sha256.convert(mp4Bytes).toString();
      final String manifestJson = jsonEncode(<String, dynamic>{
        'schema_version': 1,
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'breakthrough_qi',
            'type': 'video',
            'path': 'breakthrough/qi.mp4',
            'status': 'approved',
            'license': 'Internal Commercial',
            'sha256': mp4Sha,
          },
        ],
      });

      final ArtAssetRegistry registry = await ArtAssetRegistry.loadFromBundle(
        bundle: _FakeMediaAssetBundle(<String, Uint8List>{
          ArtAssetRegistry.manifestBundlePath:
              Uint8List.fromList(utf8.encode(manifestJson)),
          'assets/breakthrough/qi.mp4': mp4Bytes,
        }),
      );

      // Even if someone mistakenly passes a video ID to ArtAssetSlot, Image MUST NOT be rendered.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArtAssetSlot(
              assetId: 'breakthrough_qi',
              registry: registry,
              kind: ArtSlotKind.breakthroughMedia,
            ),
          ),
        ),
      );
      expect(find.byType(Image), findsNothing);

      // BreakthroughVideoSurface respects reducedMotion and renders static fallback cleanly.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreakthroughVideoSurface(
              assetRegistry: registry,
              reducedMotion: true,
              audioMuted: true,
              allowDevDraftPreview: false,
              fallbackBuilder: (_) => const Text('STATIC_FALLBACK'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('STATIC_FALLBACK'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });
}
