// DEVICE-001 · host frame-cost probe (opt-in).
//
// Host-only wall-clock costs for four scene states (pump and software
// rasterisation) plus driver notifications over a simulated two seconds.
// Phone UI/raster times and presented frames require a device profile trace.
// Usage:
//   $env:XIANTU_DEVICE001_FRAME_PROBE='1'
//   flutter test test/rendering/device_001_host_frame_cost_probe_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/core/theme/xiantu_theme.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/rendering/scene_composer.dart';

import 'device_001_cadence.dart';

const Size _kViewport = Size(390, 844);
const String _kEvidenceDir = 'build/device-001/frames';
const int _kWarmPumps = 20;
const int _kMeasuredPumps = 120;
const _pumpInterval = Duration(milliseconds: 16);
const int _kRasterSamples = 5;

final bool _kProbeEnabled =
    Platform.environment['XIANTU_DEVICE001_FRAME_PROBE'] == '1';

double _pct(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0;
  final int idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
  return sorted[idx];
}

Map<String, Object?> _stats(String label, List<double> samplesMs) {
  final List<double> s = List<double>.of(samplesMs)..sort();
  if (s.isEmpty) {
    return <String, Object?>{'label': label, 'samples': 0};
  }
  final double sum = s.fold<double>(0, (double a, double b) => a + b);
  return <String, Object?>{
    'label': label,
    'samples': s.length,
    'mean_ms': double.parse((sum / s.length).toStringAsFixed(4)),
    'p50_ms': double.parse(_pct(s, 0.50).toStringAsFixed(4)),
    'p95_ms': double.parse(_pct(s, 0.95).toStringAsFixed(4)),
    'p99_ms': double.parse(_pct(s, 0.99).toStringAsFixed(4)),
    'max_ms': double.parse(s.last.toStringAsFixed(4)),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'DEVICE-001 host probe: pump cost, software raster cost, low-power cadence',
    (WidgetTester tester) async {
      final ArtAssetRegistry registry =
          await ArtAssetRegistry.loadFromBundle(isReleaseBuild: false);

      tester.view.physicalSize = _kViewport;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final GlobalKey sceneBoundaryKey = GlobalKey();

      Widget buildScene({
        required TimeOfDayMode timeOfDay,
        required CultivatorGender gender,
        required bool lowPower,
        required bool reducedMotion,
      }) {
        return MaterialApp(
          theme: XiantuTheme.build(),
          home: RepaintBoundary(
            key: sceneBoundaryKey,
            child: SizedBox(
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
                  reducedMotion: reducedMotion,
                  lowPowerMode: lowPower,
                ),
                assetRegistry: registry,
                isVisible: true,
              ),
            ),
          ),
        );
      }

      Future<Map<String, Object?>> runState(
        String label,
        TimeOfDayMode timeOfDay,
        CultivatorGender gender,
        bool lowPower,
        bool reducedMotion,
      ) async {
        await tester.pumpWidget(buildScene(
          timeOfDay: timeOfDay,
          gender: gender,
          lowPower: lowPower,
          reducedMotion: reducedMotion,
        ));
        await tester.pump();

        // Real texture load so paint touches actual bitmaps, not placeholders.
        final bool night = timeOfDay == TimeOfDayMode.night;
        await tester.runAsync(() async {
          final BuildContext ctx = tester.element(find.byType(SceneComposer));
          for (final String p in <String>[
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
            if (!lowPower) 'assets/mortal/foliage_dapple.png',
          ]) {
            await precacheImage(AssetImage(p), ctx);
          }
        });
        await tester.pump();

        for (int i = 0; i < _kWarmPumps; i++) {
          await tester.pump(_pumpInterval);
        }

        // A pump can advance only the test clock when no frame is scheduled.
        final List<double> pumpMs = <double>[];
        for (int i = 0; i < _kMeasuredPumps; i++) {
          final Stopwatch sw = Stopwatch()..start();
          await tester.pump(_pumpInterval);
          sw.stop();
          pumpMs.add(sw.elapsedMicroseconds / 1000.0);
        }

        // 2) Software raster: force Skia to render the real layer tree.
        final List<double> rasterMs = <double>[];
        for (int i = 0; i < _kRasterSamples; i++) {
          await tester.runAsync(() async {
            final RenderRepaintBoundary boundary = sceneBoundaryKey
                .currentContext!
                .findRenderObject()! as RenderRepaintBoundary;
            final Stopwatch sw = Stopwatch()..start();
            final ui.Image image = await boundary.toImage();
            sw.stop();
            rasterMs.add(sw.elapsedMicroseconds / 1000.0);
            image.dispose();
          });
        }

        return <String, Object?>{
          'state': label,
          'time_of_day': timeOfDay.name,
          'gender': gender.name,
          'low_power_mode': lowPower,
          'reduced_motion': reducedMotion,
          'pump': _stats('pump', pumpMs),
          'raster_to_image': _stats('raster_to_image', rasterMs),
        };
      }

      final List<Map<String, Object?>> states = <Map<String, Object?>>[
        await runState('dawn_male_normal', TimeOfDayMode.dawn,
            CultivatorGender.male, false, false),
        await runState('night_female_normal', TimeOfDayMode.night,
            CultivatorGender.female, false, false),
        await runState('night_female_lowpower', TimeOfDayMode.night,
            CultivatorGender.female, true, false),
        await runState('night_female_reduced_motion', TimeOfDayMode.night,
            CultivatorGender.female, false, true),
      ];

      // Count driver notifications with an exact 60 Hz input.
      await tester.pumpWidget(const SizedBox.shrink());
      const window = Duration(seconds: 2);
      final ticks = 60 * window.inSeconds;
      final cadence = <String, Object?>{};
      for (final lowPower in [false, true]) {
        final emitted = await countCadenceFrames(
          tester,
          ticks: ticks,
          window: window,
          lowPower: lowPower,
        );
        expect(emitted, lowPower ? 60 : 120);
        cadence[lowPower ? 'low_power' : 'normal'] = <String, Object?>{
          'vsync_ticks': ticks,
          'window_us': window.inMicroseconds,
          'notifications': emitted,
          'notifications_per_second': emitted / window.inSeconds,
          'throttle_gate':
              lowPower ? 'lowPowerFrameInterval=33333us' : 'unthrottled',
        };
      }

      final Map<String, Object?> payload = <String, Object?>{
        'probe': 'DEVICE-001 host pump cost + throttle cadence',
        'generated_at_local': DateTime.now().toIso8601String(),
        'host': Platform.operatingSystem,
        'dart_version': Platform.version,
        'pump_interval_us': _pumpInterval.inMicroseconds,
        'scope_warning':
            'Pump timings include idle ticks. Raster samples measure toImage. '
                'Cadence counts listeners on a separate simulated 60 Hz clock. '
                'Physical-device frame rate and GPU timing remain unmeasured.',
        'viewport_logical': <String, double>{
          'width': _kViewport.width,
          'height': _kViewport.height,
        },
        'device_pixel_ratio': 1.0,
        'warm_pumps_discarded': _kWarmPumps,
        'measured_pumps': _kMeasuredPumps,
        'raster_samples': _kRasterSamples,
        'states': states,
        'throttle_cadence': cadence,
      };

      final Directory dir = Directory(_kEvidenceDir);
      dir.createSync(recursive: true);
      File('$_kEvidenceDir/host_frame_cost.json')
          .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(payload));

      // ignore: avoid_print
      print('DEVICE-001 host frame probe written to $_kEvidenceDir');
      for (final Map<String, Object?> s in states) {
        final Map<String, Object?> f = s['pump']! as Map<String, Object?>;
        final Map<String, Object?> r =
            s['raster_to_image']! as Map<String, Object?>;
        // ignore: avoid_print
        print('  ${s['state']}: pump p50=${f['p50_ms']}ms p95=${f['p95_ms']}ms '
            'p99=${f['p99_ms']}ms | raster p50=${r['p50_ms']}ms '
            'p95=${r['p95_ms']}ms max=${r['max_ms']}ms');
      }
      // ignore: avoid_print
      print('  throttle cadence: $cadence');

      expect(states.length, 4);
      for (final state in states) {
        final pump = state['pump']! as Map<String, Object?>;
        final raster = state['raster_to_image']! as Map<String, Object?>;
        expect(pump['samples'], _kMeasuredPumps);
        expect(raster['samples'], _kRasterSamples);
      }
    },
    skip: !_kProbeEnabled,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
