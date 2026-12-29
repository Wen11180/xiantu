// DEVICE-001 · opt-in host sampling of the Mortal Dojo ImageCache.
// PowerShell:
//   $env:XIANTU_DEVICE001_PROBE='1'
//   flutter test --concurrency=1 test/rendering/device_001_switch_peak_probe_test.dart
// Each run writes a fresh directory under build/device-001/cache/.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/core/theme/xiantu_theme.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/rendering/scene_composer.dart';

import 'device_001_cache_observation.dart';

const _viewport = Size(390, 844);
const _budgetBytes = 36000000;
const _rounds = 10;
final _enabled = Platform.environment['XIANTU_DEVICE001_PROBE'] == '1';

class _ProbeBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  ImageCache createImageCache() => ObservingImageCache();
}

enum _Scene {
  dawnMale(TimeOfDayMode.dawn, CultivatorGender.male),
  dawnFemale(TimeOfDayMode.dawn, CultivatorGender.female),
  nightMale(TimeOfDayMode.night, CultivatorGender.male),
  nightFemale(TimeOfDayMode.night, CultivatorGender.female);

  const _Scene(this.time, this.gender);
  final TimeOfDayMode time;
  final CultivatorGender gender;

  Set<String> get assets => {
    time == TimeOfDayMode.night
        ? 'assets/mortal/background_night.webp'
        : 'assets/mortal/background.webp',
    time == TimeOfDayMode.night
        ? 'assets/mortal/foreground_night.png'
        : 'assets/mortal/foreground.png',
    gender == CultivatorGender.male
        ? 'assets/characters/male_mortal.png'
        : 'assets/characters/female_mortal.png',
    'assets/shared/mist.png',
    'assets/mortal/water_shimmer.png',
    'assets/mortal/foliage_dapple.png',
  };
}

typedef _Dimensions = ({int width, int height});

// Decode separately for pixel arithmetic, outside the switch timeline.
// No provider resolution or ImageCache population here.
Future<_Dimensions> _decode(AssetBundleImageKey key) async {
  final data = await key.bundle.load(key.name);
  final codec = await ui.instantiateImageCodec(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      return (width: image.width, height: image.height);
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Map<String, Object> _summary(List<CacheObservation> samples) {
  int maximum(int Function(CacheObservation) value) =>
      samples.map(value).reduce(math.max);
  return {
    'samples': samples.length,
    'max_sampled_cache_bytes': maximum((s) => s.cacheBytes),
    'max_sampled_keep_alive_rgba8_bytes': maximum((s) => s.keepAliveBytes),
    'max_sampled_pending_rgba8_if_decoded': maximum((s) => s.pendingIfDecoded),
    'max_sampled_live_only_rgba8_if_decoded': maximum(
      (s) => s.liveOnlyIfDecoded,
    ),
    'max_sampled_pending_images': maximum((s) => s.pendingImages),
    'max_sampled_live_images': maximum((s) => s.liveImages),
    'samples_with_pending': samples.where((s) => s.pendingImages > 0).length,
    'cache_samples_above_budget': samples
        .where((s) => s.cacheBytes > _budgetBytes)
        .length,
    'start_cache_bytes': samples.first.cacheBytes,
    'end_cache_bytes': samples.last.cacheBytes,
    'end_pending_images': samples.last.pendingImages,
    'end_minus_start_cache_bytes':
        samples.last.cacheBytes - samples.first.cacheBytes,
  };
}

void main() {
  if (_enabled) _ProbeBinding();

  testWidgets(
    'DEVICE-001 probe: sampled ImageCache during actual scene changes',
    (tester) async {
      tester.view.physicalSize = _viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cache = PaintingBinding.instance.imageCache as ObservingImageCache;
      final registry = await ArtAssetRegistry.loadFromBundle();
      final paths = _Scene.values.expand((scene) => scene.assets).toSet();
      final dimensions = <String, _Dimensions>{};
      final sizes = <AssetBundleImageKey, int>{};
      await tester.runAsync(() async {
        for (final path in paths) {
          final key = await AssetImage(path).obtainKey(
            ImageConfiguration(devicePixelRatio: tester.view.devicePixelRatio),
          );
          final d = await _decode(key);
          dimensions[key.name] = d;
          sizes[key] = d.width * d.height * 4;
        }
      });
      expect(sizes.length, 9);
      expect(dimensions.keys, unorderedEquals(paths));

      Widget buildScene(_Scene scene) => MaterialApp(
        theme: XiantuTheme.build(),
        home: SceneComposer(
          realmId: RealmId.mortal,
          gender: scene.gender,
          cultivationProgress: 0.65,
          settings: AppSettings(
            devDraftPreviewEnabled: true,
            timeOfDay: scene.time,
            weather: WeatherMode.clear,
            reducedMotion: true,
          ),
          assetRegistry: registry,
        ),
      );

      // Check the images in the widget tree, including shared mist tiles.
      // A cache hit alone is insufficient. Do not retain or clone the images.
      bool targetReady(_Scene scene) {
        if (cache.pendingImageCount != 0) return false;
        final loaded = <String>{};
        for (final widget in tester.widgetList<RawImage>(
          find.byType(RawImage),
        )) {
          final image = widget.image;
          final path = widget.debugImageLabel;
          if (image == null || path == null) return false;
          if (dimensions[path] != (width: image.width, height: image.height)) {
            return false;
          }
          loaded.add(path);
        }
        return setEquals(loaded, scene.assets);
      }

      Future<void> resetScene() async {
        // Clearing live tracking under a mounted tree invalidates observations.
        await tester.pumpWidget(const SizedBox.shrink());
        cache.clear();
        cache.clearLiveImages();
        await tester.pumpWidget(const SizedBox.shrink());
      }

      // Pump advances the test clock. Yield separately to let native decoders
      // run, then pump to flush fake-zone work and apply the resulting frames.
      Future<void> advance(void Function(String)? sample) async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
        sample?.call('after_async_yield');
        await tester.pump(const Duration(milliseconds: 16));
        sample?.call('after_pump');
      }

      Future<void> waitForTarget(
        _Scene target, [
        void Function(String)? sample,
      ]) async {
        final timeout = Stopwatch()..start();
        while (!targetReady(target)) {
          if (timeout.elapsed > const Duration(seconds: 10)) {
            fail(
              'Target ${target.name} did not load, pending=${cache.pendingImageCount}',
            );
          }
          await advance(sample);
        }
      }

      void checkMounted(_Scene scene) {
        final widget = tester.widget<SceneComposer>(find.byType(SceneComposer));
        expect(widget.gender, scene.gender);
        expect(widget.settings.timeOfDay, scene.time);
      }

      final total = Stopwatch()..start();
      final cases = <String, List<CacheObservation>>{};
      final rows = <Map<String, Object>>[];
      final switches = <Map<String, Object?>>[];

      Future<void> runPair(
        _Scene a,
        _Scene b,
        String forward,
        String reverse, {
        bool rapid = false,
      }) async {
        await resetScene();
        await tester.pumpWidget(buildScene(a));
        await waitForTarget(a);
        for (var round = 1; round <= _rounds; round++) {
          for (var leg = 1; leg <= 2; leg++) {
            final from = leg == 1 ? a : b;
            final to = leg == 1 ? b : a;
            final name = leg == 1 ? forward : reverse;
            final samples = cases.putIfAbsent(name, () => []);
            final start = samples.length;
            final watch = Stopwatch();
            final id = {
              'scenario': name,
              'round': round,
              'leg': leg,
              'from': from.name,
              'to': to.name,
            };
            void sample(String point, [Object? key]) {
              final runUs = total.elapsedMicroseconds;
              final us = watch.elapsedMicroseconds;
              final observation = CacheObservation(cache, sizes);
              samples.add(observation);
              rows.add({
                ...id,
                'run_us': runUs,
                'leg_us': us,
                'point': point,
                'event_asset': key is AssetBundleImageKey ? key.name : '',
                ...observation.columns,
              });
            }

            checkMounted(from);
            final wait = !rapid || (round == _rounds && leg == 2);
            int? readyUs;
            watch.start();
            sample('before_switch');
            cache.onSample = sample;
            try {
              await tester.pumpWidget(buildScene(to));
              sample('after_pump_widget');
              checkMounted(to);
              await advance(sample);
              if (wait) {
                await waitForTarget(to, sample);
                sample('target_ready');
                readyUs = rows.last['leg_us'] as int;
                // Observe one further yield/pump after the first ready check.
                await advance(sample);
              }
            } finally {
              cache.onSample = null;
            }
            final readyAtEnd = targetReady(to);
            if (wait) expect(readyAtEnd, isTrue, reason: '$name round $round');
            switches.add({
              ...id,
              'waited_for_target': wait,
              'target_ready_at_end': readyAtEnd,
              'observed_ready_by_leg_us': readyUs,
              ..._summary(samples.sublist(start)),
            });
          }
        }
      }

      await runPair(
        _Scene.dawnMale,
        _Scene.dawnFemale,
        'gender_male_to_female',
        'gender_female_to_male',
      );
      await runPair(
        _Scene.dawnMale,
        _Scene.nightMale,
        'daynight_dawn_to_night',
        'daynight_night_to_dawn',
      );
      await runPair(
        _Scene.dawnMale,
        _Scene.nightFemale,
        'combined_dawn_male_to_night_female',
        'combined_night_female_to_dawn_male',
      );
      await runPair(
        _Scene.dawnMale,
        _Scene.nightFemale,
        'rapid_roundtrip_10x',
        'rapid_roundtrip_10x',
        rapid: true,
      );
      total.stop();

      // Positive controls only. Intentionally preload both sets into an
      // empty cache with no scene mounted. These are not production switches.
      final controls = <String, Object>{};
      for (final other in [
        _Scene.dawnFemale,
        _Scene.nightMale,
        _Scene.nightFemale,
      ]) {
        await resetScene();
        final context = tester.element(find.byType(SizedBox));
        final union = {..._Scene.dawnMale.assets, ...other.assets};
        await tester.runAsync(() async {
          for (final path in union) {
            await precacheImage(AssetImage(path), context);
          }
        });
        await tester.pumpWidget(const SizedBox.shrink());
        final snapshot = CacheObservation(cache, sizes);
        expect(snapshot.keepAlive, unorderedEquals(union));
        expect(snapshot.pendingImages, 0);
        expect(snapshot.cacheBytes, snapshot.keepAliveBytes);
        controls['dawnMale_plus_${other.name}'] = snapshot.columns;
      }
      await resetScene();

      final summary = cases.map(
        (name, samples) => MapEntry(name, _summary(samples)),
      );
      final payload = <String, Object?>{
        'probe': 'DEVICE-001-B ImageCache observations',
        'generated_at_utc': DateTime.now().toUtc().toIso8601String(),
        'host_os': Platform.operatingSystem,
        'dart_version': Platform.version,
        'flutter_version': FlutterVersion.version,
        'framework_revision': FlutterVersion.frameworkRevision,
        'engine_revision': FlutterVersion.engineRevision,
        'scope_warning':
            'Discrete host test observations. Transitions between samples, evicted '
            'but referenced images and decoder buffers may be invisible. No true '
            'peak or upper bound, GPU residency, RSS/PSS or device timing measured.',
        'accounting':
            'cache_bytes is global currentSizeBytes. keep_alive_rgba8_bytes is '
            'a per-key pixel estimate. Live overlaps keepAlive or pending. '
            'Live-only and pending projections are separate, never added.',
        'sampling':
            'Stopwatch microseconds on host. A round is A to B to A. Each leg '
            'includes a 2 ms real yield and a 16 ms virtual pump. Repeat until '
            'all target RawImages match and no pending cache entries remain, '
            'then check again after one more yield/pump. Only the last rapid '
            'leg waits for readiness. Run time includes setup between pairs.',
        'budget_bytes': _budgetBytes,
        'budget_verdict': 'blocked',
        'viewport_logical': {
          'width': _viewport.width,
          'height': _viewport.height,
        },
        'device_pixel_ratio': tester.view.devicePixelRatio,
        'reduced_motion': true,
        'cultivation_progress_fixture': 0.65,
        'image_cache_limits': {
          'maximum_size': cache.maximumSize,
          'maximum_size_bytes': cache.maximumSizeBytes,
        },
        'switch_run_us': total.elapsedMicroseconds,
        'decoded_assets': [
          for (final entry in sizes.entries)
            {
              'asset': entry.key.name,
              'width': dimensions[entry.key.name]!.width,
              'height': dimensions[entry.key.name]!.height,
              'rgba8_bytes': entry.value,
            },
        ],
        'scenario_summary': summary,
        'switches': switches,
        'synthetic_preload_controls': controls,
      };

      final base = Directory('build/device-001/cache')
        ..createSync(recursive: true);
      final dir = base.createTempSync('run-');
      final prefix = '${dir.path}/switch_peak_imagecache';
      final csv = StringBuffer()..writeln(rows.first.keys.join(','));
      for (final row in rows) {
        csv.writeln(row.values.join(','));
      }
      File('$prefix.csv').writeAsStringSync(csv.toString());
      File(
        '$prefix.json',
      ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(payload));
      debugPrint(
        'DEVICE-001-B ${switches.length} switches, ${rows.length} samples, ${dir.path}',
      );
      summary.forEach((name, s) {
        debugPrint(
          '  $name sampled cache max ${s['max_sampled_cache_bytes']} B, '
          'pending max ${s['max_sampled_pending_images']}',
        );
      });

      expect(switches.length, 4 * _rounds * 2);
      expect(cases.length, 7);
      for (final change in switches) {
        expect(change['from'], isNot(change['to']));
        expect(
          change['samples_with_pending'],
          greaterThan(0),
          reason: '$change',
        );
      }
      for (final samples in cases.values) {
        expect(samples.last.pendingImages, 0);
        for (final sample in samples) {
          // The isolated fixture only resolves these nine keys. A new asset
          // or variant must be identified before trusting the breakdown.
          expect(sample.pending.length, sample.pendingImages);
          expect(sample.keepAlive.length, sample.cacheEntries);
          expect(sample.live.length, sample.liveImages);
          expect(sample.keepAliveBytes, sample.cacheBytes);
        }
      }
    },
    skip: !_enabled,
    timeout: const Timeout(Duration(minutes: 20)),
  );
}
