// DEVICE-001 · switching-peak probe (opt-in).
//
// Measures the REAL Flutter engine `ImageCache` accounting while the Mortal
// Dojo scene switches gender / day-night pairs, and emits JSON + CSV evidence.
//
// Deliberately:
//   * opt-in (`XIANTU_DEVICE001_PROBE=1`) so the normal CI gate is unchanged;
//   * measurement-only (no pass/fail assertions that could flake);
//   * explicit about scope: `ImageCache` is the *decode-cache* layer. It is NOT
//     GPU texture residency, NOT process RSS/PSS, and NOT a physical-device
//     frame-time measurement. Those remain device-only items and are reported
//     separately as not_run in `agents/reports/DEVICE-001.md`.
//
// Usage (host, Flutter test VM):
//   Windows PowerShell:
//     $env:XIANTU_DEVICE001_PROBE='1'
//     flutter test test/rendering/device_001_switch_peak_probe_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/core/theme/xiantu_theme.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/rendering/scene_composer.dart';

const Size _kViewport = Size(390, 844);
const String _kEvidenceDir = 'docs/verification/device-001/data';
const int _kWarmIterations = 9;

final bool _kProbeEnabled =
    Platform.environment['XIANTU_DEVICE001_PROBE'] == '1';

class _DecodedAsset {
  const _DecodedAsset({
    required this.assetPath,
    required this.width,
    required this.height,
  });

  final String assetPath;
  final int width;
  final int height;

  int get rgba8Bytes => width * height * 4;

  Map<String, Object?> toJson() => <String, Object?>{
        'asset': assetPath,
        'width': width,
        'height': height,
        'rgba8_bytes': rgba8Bytes,
        'rgba8_mb': double.parse((rgba8Bytes / 1000000).toStringAsFixed(4)),
      };
}

Future<_DecodedAsset> _probeDecode(String assetPath) async {
  final ByteData data = await rootBundle.load(assetPath);
  final ui.Codec codec =
      await ui.instantiateImageCodec(data.buffer.asUint8List());
  final ui.FrameInfo frame = await codec.getNextFrame();
  final int width = frame.image.width;
  final int height = frame.image.height;
  frame.image.dispose();
  codec.dispose();
  return _DecodedAsset(assetPath: assetPath, width: width, height: height);
}

int _cacheBytes() => PaintingBinding.instance.imageCache.currentSizeBytes;
int _cacheEntries() => PaintingBinding.instance.imageCache.currentSize;
int _liveImages() => PaintingBinding.instance.imageCache.liveImageCount;
int _pendingImages() => PaintingBinding.instance.imageCache.pendingImageCount;

/// Per-asset residency snapshot.
///
/// Flutter's [ImageCache.currentSizeBytes] counts only images still *tracked by
/// the cache*. A texture that was evicted while a widget still holds it stays
/// alive (`ImageCacheStatus.live == true`, `tracked == false`) and is therefore
/// invisible to `currentSizeBytes`. Summing the RGBA8 size of those live-but-
/// untracked textures is the only way to measure the real instantaneous decode
/// residency during a switch.
class _Residency {
  const _Residency({
    required this.trackedBytes,
    required this.liveUntrackedBytes,
    required this.pendingBytes,
    required this.liveUntrackedAssets,
  });

  final int trackedBytes;
  final int liveUntrackedBytes;
  final int pendingBytes;
  final List<String> liveUntrackedAssets;

  int get totalBytes => trackedBytes + liveUntrackedBytes + pendingBytes;

  double get totalMb => double.parse((totalBytes / 1000000).toStringAsFixed(4));

  Map<String, Object?> toJson() => <String, Object?>{
        'imagecache_tracked_bytes': trackedBytes,
        'live_untracked_bytes': liveUntrackedBytes,
        'pending_bytes': pendingBytes,
        'total_decode_residency_bytes': totalBytes,
        'total_decode_residency_mb': totalMb,
        'live_untracked_assets': liveUntrackedAssets,
      };
}

/// Resolves the real cache key of every participating asset once, so the probe
/// can query [ImageCache.statusForKey] without recreating providers per frame.
Future<Map<String, Object>> _resolveKeys(
  List<_DecodedAsset> assets,
) async {
  final Map<String, Object> keys = <String, Object>{};
  for (final _DecodedAsset a in assets) {
    keys[a.assetPath] =
        await AssetImage(a.assetPath).obtainKey(ImageConfiguration.empty);
  }
  return keys;
}

_Residency _residency(
  Map<String, Object> keys,
  Map<String, int> bytesByPath,
) {
  final ImageCache cache = PaintingBinding.instance.imageCache;
  int tracked = 0;
  int liveUntracked = 0;
  int pending = 0;
  final List<String> liveUntrackedAssets = <String>[];
  keys.forEach((String path, Object key) {
    final ImageCacheStatus status = cache.statusForKey(key);
    final int size = bytesByPath[path] ?? 0;
    if (status.tracked) {
      tracked += size;
    } else if (status.live) {
      liveUntracked += size;
      liveUntrackedAssets.add(path);
    } else if (status.pending) {
      pending += size;
    }
  });
  return _Residency(
    trackedBytes: tracked,
    liveUntrackedBytes: liveUntracked,
    pendingBytes: pending,
    liveUntrackedAssets: liveUntrackedAssets,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'DEVICE-001 probe: Flutter ImageCache switch peaks (gender / day-night / combined / rapid)',
    (WidgetTester tester) async {
      final ArtAssetRegistry registry =
          await ArtAssetRegistry.loadFromBundle(isReleaseBuild: false);

      tester.view.physicalSize = _kViewport;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // ---- real decode sizes (ground truth for the RGBA8 arithmetic) ----
      // NOTE: asset decode must run inside `runAsync`, otherwise the fake-async
      // test zone deadlocks on the platform channel reply.
      final List<_DecodedAsset> decoded = <_DecodedAsset>[];
      await tester.runAsync(() async {
        for (final String p in <String>[
          'assets/mortal/background.webp',
          'assets/mortal/foreground.png',
          'assets/mortal/background_night.webp',
          'assets/mortal/foreground_night.png',
          'assets/characters/male_mortal.png',
          'assets/characters/female_mortal.png',
          'assets/shared/mist.png',
          'assets/mortal/water_shimmer.png',
          'assets/mortal/foliage_dapple.png',
        ]) {
          decoded.add(await _probeDecode(p));
        }
      });

      final Map<String, Object> keys = <String, Object>{};
      final Map<String, int> bytesByPath = <String, int>{};
      await tester.runAsync(() async {
        final Map<String, Object> resolved = await _resolveKeys(decoded);
        keys.addAll(resolved);
        for (final _DecodedAsset d in decoded) {
          bytesByPath[d.assetPath] = d.rgba8Bytes;
        }
      });

      Widget buildScene(TimeOfDayMode timeOfDay, CultivatorGender gender) {
        return MaterialApp(
          theme: XiantuTheme.build(),
          home: SizedBox(
            width: _kViewport.width,
            height: _kViewport.height,
            child: SceneComposer(
              realmId: RealmId.mortal,
              gender: gender,
              cultivationProgress: 0.65,
              settings: AppSettings(
                devDraftPreviewEnabled: true,
                timeOfDay: timeOfDay,
                weather: WeatherMode.clear,
                // Motion frozen: measures texture churn only, deterministic.
                reducedMotion: true,
              ),
              assetRegistry: registry,
              isVisible: true,
            ),
          ),
        );
      }

      List<String> pathsFor(TimeOfDayMode time, CultivatorGender gender) {
        final bool night = time == TimeOfDayMode.night;
        return <String>[
          night
              ? 'assets/mortal/background_night.webp'
              : 'assets/mortal/background.webp',
          night
              ? 'assets/mortal/foreground_night.png'
              : 'assets/mortal/foreground.png',
          gender == CultivatorGender.male
              ? 'assets/characters/male_mortal.png'
              : 'assets/characters/female_mortal.png',
          'assets/shared/mist.png',
          'assets/mortal/water_shimmer.png',
          'assets/mortal/foliage_dapple.png',
        ];
      }

      Future<void> precache(
        TimeOfDayMode time,
        CultivatorGender gender, {
        required Set<String> only,
      }) async {
        final BuildContext ctx = tester.element(find.byType(SceneComposer));
        await tester.runAsync(() async {
          for (final String p in only) {
            await precacheImage(AssetImage(p), ctx);
          }
        });
      }

      Future<void> settle(TimeOfDayMode time, CultivatorGender gender) async {
        await precache(time, gender, only: pathsFor(time, gender).toSet());
        await tester.pump();
      }

      final Map<String, Object?> scenarioSummary = <String, Object?>{};
      final Map<String, List<List<Object?>>> scenarioSamples =
          <String, List<List<Object?>>>{};

      Future<void> runScenario(
        String name,
        TimeOfDayMode fromTime,
        CultivatorGender fromGender,
        TimeOfDayMode toTime,
        CultivatorGender toGender, {
        required int iterations,
        required int rapidLegs,
      }) async {
        final List<int> peaks = <int>[];
        final List<int> residencyPeaks = <int>[];
        final List<int> livePeaks = <int>[];
        final List<double> settleMs = <double>[];
        final List<List<Object?>> rows = <List<Object?>>[];

        for (int iteration = 0; iteration < iterations; iteration++) {
          if (iteration == 0) {
            PaintingBinding.instance.imageCache.clear();
            PaintingBinding.instance.imageCache.clearLiveImages();
            await tester.pumpWidget(buildScene(fromTime, fromGender));
            await tester.pump();
            await settle(fromTime, fromGender);
          }

          final Stopwatch sw = Stopwatch()..start();
          int peak = _cacheBytes();
          int peakResidency = _residency(keys, bytesByPath).totalBytes;
          int livePeak = _liveImages();
          final int legs = rapidLegs <= 0 ? 1 : rapidLegs;
          int legIndex = 0;

          for (int leg = 0; leg < legs; leg++) {
            final bool toB = leg.isEven;
            final TimeOfDayMode t = toB ? toTime : fromTime;
            final CultivatorGender g = toB ? toGender : fromGender;
            await tester.pumpWidget(buildScene(t, g));
            legIndex++;

            // Frames immediately after the switch (old + new may briefly coexist).
            for (int f = 0; f < 3; f++) {
              await tester.pump(const Duration(milliseconds: 16));
              final int b = _cacheBytes();
              peak = b > peak ? b : peak;
              final _Residency r = _residency(keys, bytesByPath);
              peakResidency =
                  r.totalBytes > peakResidency ? r.totalBytes : peakResidency;
              final int l = _liveImages();
              livePeak = l > livePeak ? l : livePeak;
              rows.add(<Object?>[
                name, iteration, legIndex, f,
                double.parse((sw.elapsedMicroseconds / 1000.0).toStringAsFixed(2)),
                b, _cacheEntries(), l, _pendingImages(),
                r.trackedBytes, r.liveUntrackedBytes, r.pendingBytes,
                r.totalBytes, r.totalMb, r.liveUntrackedAssets.join('|'),
              ]);
            }

            // Real loader pass for the incoming payload.
            await precache(
              t,
              g,
              only: {
                if (legIndex == 1 || legs == 1) ...pathsFor(t, g),
              },
            );
            await tester.pump();
            for (int f = 0; f < 2; f++) {
              await tester.pump(const Duration(milliseconds: 16));
              final int b = _cacheBytes();
              peak = b > peak ? b : peak;
              final _Residency r = _residency(keys, bytesByPath);
              peakResidency =
                  r.totalBytes > peakResidency ? r.totalBytes : peakResidency;
              final int l = _liveImages();
              livePeak = l > livePeak ? l : livePeak;
              rows.add(<Object?>[
                name, iteration, legIndex, 3 + f,
                double.parse((sw.elapsedMicroseconds / 1000.0).toStringAsFixed(2)),
                b, _cacheEntries(), l, _pendingImages(),
                r.trackedBytes, r.liveUntrackedBytes, r.pendingBytes,
                r.totalBytes, r.totalMb, r.liveUntrackedAssets.join('|'),
              ]);
            }
          }
          sw.stop();

          peaks.add(peak);
          residencyPeaks.add(peakResidency);
          livePeaks.add(livePeak);
          settleMs.add(sw.elapsedMicroseconds / 1000.0);
        }

        final int firstIterationPeak = peaks.first;
        final List<int> warm = peaks.skip(1).toList()..sort();
        peaks.sort();
        residencyPeaks.sort();
        settleMs.sort();

        scenarioSamples[name] = rows;
        scenarioSummary[name] = <String, Object?>{
          'from': '${fromTime.name}/${fromGender.name}',
          'to': '${toTime.name}/${toGender.name}',
          'iterations': iterations,
          'rapid_legs': rapidLegs,
          'peak_cache_bytes_worst': peaks.last,
          'peak_cache_bytes_median': peaks[peaks.length ~/ 2],
          'peak_cache_mb_worst':
              double.parse((peaks.last / 1000000).toStringAsFixed(4)),
          'peak_cache_mb_median': double.parse(
              (peaks[peaks.length ~/ 2] / 1000000).toStringAsFixed(4)),
          'peak_cache_bytes_first_switch': firstIterationPeak,
          'peak_cache_bytes_warm_max': warm.isEmpty ? null : warm.last,
          'peak_total_decode_residency_bytes_worst': residencyPeaks.last,
          'peak_total_decode_residency_mb_worst': double.parse(
              (residencyPeaks.last / 1000000).toStringAsFixed(4)),
          'peak_live_images_worst': livePeaks.reduce((a, b) => a > b ? a : b),
          'settle_ms_median':
              double.parse(settleMs[settleMs.length ~/ 2].toStringAsFixed(2)),
        };
      }

      final Stopwatch total = Stopwatch()..start();

      await runScenario('gender_male_to_female', TimeOfDayMode.dawn,
          CultivatorGender.male, TimeOfDayMode.dawn, CultivatorGender.female,
          iterations: 1 + _kWarmIterations, rapidLegs: 1);

      await runScenario('gender_female_to_male', TimeOfDayMode.dawn,
          CultivatorGender.female, TimeOfDayMode.dawn, CultivatorGender.male,
          iterations: 1 + _kWarmIterations, rapidLegs: 1);

      await runScenario('daynight_dawn_to_night', TimeOfDayMode.dawn,
          CultivatorGender.male, TimeOfDayMode.night, CultivatorGender.male,
          iterations: 1 + _kWarmIterations, rapidLegs: 1);

      await runScenario('daynight_night_to_dawn', TimeOfDayMode.night,
          CultivatorGender.male, TimeOfDayMode.dawn, CultivatorGender.male,
          iterations: 1 + _kWarmIterations, rapidLegs: 1);

      await runScenario('combined_dawn_male_to_night_female', TimeOfDayMode.dawn,
          CultivatorGender.male, TimeOfDayMode.night, CultivatorGender.female,
          iterations: 1 + _kWarmIterations, rapidLegs: 1);

      await runScenario('rapid_roundtrip_10x', TimeOfDayMode.dawn,
          CultivatorGender.male, TimeOfDayMode.night, CultivatorGender.female,
          iterations: 3, rapidLegs: 10);

      // ---- counterfactual A/B -------------------------------------------
      // If the `didUpdateWidget` eviction contract were removed, the outgoing
      // and incoming textures would both stay in the decode cache at the same
      // instant. Measuring that state gives the *arithmetic* upper bound the
      // M1.4 report estimated (41.16 MB / 49.35-51.30 MB) and lets the
      // eviction mitigation be compared against a real number instead of a
      // model.
      //
      // The counterfactual is produced by pre-caching BOTH states before the
      // switch, i.e. exactly the residency an un-evicting implementation would
      // hold. Project code is not modified.
      Future<void> measureCounterfactual(
        String name,
        TimeOfDayMode aTime,
        CultivatorGender aGender,
        TimeOfDayMode bTime,
        CultivatorGender bGender,
      ) async {
        final List<int> totals = <int>[];
        final List<List<String>> untracked = <List<String>>[];
        for (int iteration = 0; iteration < _kWarmIterations; iteration++) {
          PaintingBinding.instance.imageCache.clear();
          PaintingBinding.instance.imageCache.clearLiveImages();
          await tester.pumpWidget(buildScene(aTime, aGender));
          await tester.pump();
          await settle(aTime, aGender);

          // Hold BOTH states resident (no eviction applied) - the counterfactual.
          await precache(
            bTime,
            bGender,
            only: <String>{
              ...pathsFor(aTime, aGender),
              ...pathsFor(bTime, bGender),
            },
          );
          await tester.pump();
          final _Residency r = _residency(keys, bytesByPath);
          totals.add(r.totalBytes);
          untracked.add(r.liveUntrackedAssets);
        }
        totals.sort();
        scenarioSummary[name] = <String, Object?>{
          'kind': 'counterfactual_no_eviction',
          'from': '${aTime.name}/${aGender.name}',
          'to': '${bTime.name}/${bGender.name}',
          'iterations': _kWarmIterations,
          'peak_cache_bytes_worst': totals.last,
          'peak_total_decode_residency_bytes_worst': totals.last,
          'peak_total_decode_residency_mb_worst':
              double.parse((totals.last / 1000000).toStringAsFixed(4)),
          'peak_live_images_worst': _liveImages(),
        };
      }

      await measureCounterfactual('counterfactual_gender_switch',
          TimeOfDayMode.dawn, CultivatorGender.male,
          TimeOfDayMode.dawn, CultivatorGender.female);

      await measureCounterfactual('counterfactual_daynight_switch',
          TimeOfDayMode.dawn, CultivatorGender.male,
          TimeOfDayMode.night, CultivatorGender.male);

      await measureCounterfactual('counterfactual_combined_switch',
          TimeOfDayMode.dawn, CultivatorGender.male,
          TimeOfDayMode.night, CultivatorGender.female);

      total.stop();

      final Map<String, Object?> payload = <String, Object?>{
        'probe': 'DEVICE-001 switch peak (Flutter engine ImageCache)',
        'generated_at_local': DateTime.now().toIso8601String(),
        'host': 'Windows 10 22H2 x64 (Intel i5-14400F); Flutter test VM (flutter_tester, Skia host renderer)',
        'scope_warning':
            'ImageCache decode-cache accounting only. NOT GPU texture residency, NOT process RSS/PSS, NOT physical-device frame timing.',
        'dart_version': Platform.version,
        'viewport_logical': <String, double>{
          'width': _kViewport.width,
          'height': _kViewport.height,
        },
        'device_pixel_ratio': 1.0,
        'image_cache_limits': <String, Object?>{
          'maximum_size': PaintingBinding.instance.imageCache.maximumSize,
          'maximum_size_bytes':
              PaintingBinding.instance.imageCache.maximumSizeBytes,
        },
        'total_probe_ms':
            double.parse((total.elapsedMicroseconds / 1000.0).toStringAsFixed(1)),
        'decoded_assets':
            decoded.map((d) => d.toJson()).toList(growable: false),
        'scenario_summary': scenarioSummary,
      };

      final Directory dir = Directory(_kEvidenceDir);
      dir.createSync(recursive: true);
      File('$_kEvidenceDir/switch_peak_imagecache.json')
          .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(payload));

      final StringBuffer csv = StringBuffer()
        ..writeln('scenario,iteration,leg,frame,elapsed_ms,cache_bytes,'
            'cache_entries,live_images,pending_images,tracked_bytes,'
            'live_untracked_bytes,pending_bytes,total_decode_residency_bytes,'
            'total_decode_residency_mb,live_untracked_assets');
      scenarioSamples.forEach((String scenario, List<List<Object?>> rows) {
        for (final List<Object?> r in rows) {
          csv.writeln(r.map((Object? v) => '$v').join(','));
        }
      });
      File('$_kEvidenceDir/switch_peak_imagecache.csv')
          .writeAsStringSync(csv.toString());

      // ignore: avoid_print
      print('DEVICE-001 probe written to $_kEvidenceDir '
          '(total ${(total.elapsedMicroseconds / 1000.0).toStringAsFixed(0)} ms)');
      scenarioSummary.forEach((String name, Object? value) {
        final Map<String, Object?> s = value! as Map<String, Object?>;
        // ignore: avoid_print
        print('  $name: worst=${s['peak_cache_mb_worst']}MB '
            'median=${s['peak_cache_mb_median']}MB '
            'residency=${s['peak_total_decode_residency_mb_worst']}MB '
            'first=${s['peak_cache_bytes_first_switch']}B '
            'warmmax=${s['peak_cache_bytes_warm_max']}B '
            'live=${s['peak_live_images_worst']} '
            'settle=${s['settle_ms_median']}ms');
      });

      expect(scenarioSummary.length, 9);
      expect(decoded.every((d) => d.width > 0 && d.height > 0), isTrue);
    },
    skip: !_kProbeEnabled,
    timeout: const Timeout(Duration(minutes: 20)),
  );
}