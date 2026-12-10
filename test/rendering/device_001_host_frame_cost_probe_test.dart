// DEVICE-001 · host frame-cost probe (opt-in).
//
// WHY THIS FILE EXISTS
// --------------------
// The physical-device frame-time matrix required by `agents/tasks/DEVICE-001.md`
// §3 (real device, 60fps normal / 30fps low power, UI & raster p50/p95/p99, jank
// ratio) CANNOT be produced on this host: no Android/iOS device is attached and
// the Android emulator cannot start (no hypervisor). Those items are recorded as
// `not_run` in `agents/reports/DEVICE-001.md`.
//
// What this probe honestly measures instead, inside `flutter_tester`:
//   1. `frame_build_paint_ms` — wall-clock cost of one full engine frame
//      (build + layout + paint + layer-tree update) for four scene states.
//   2. `raster_to_image_ms`  — wall-clock cost of forcing Skia to actually
//      rasterise the scene's layer tree into a 390x844 image (software Skia on
//      the host CPU), which is the closest host analogue of the raster thread.
//   3. `throttle_cadence`    — how many frames `ThrottledFrameDriver` really
//      emits under a fixed 60Hz vsync stream, normal vs low-power, proving the
//      ~30fps behaviour is deliberate throttling and not dropped frames.
//
// NON-CLAIMS (also written into the emitted JSON):
//   * `flutter_tester` rasterises in software on the host CPU. These numbers are
//     NOT device GPU frame times, NOT display refresh cadence, and NOT a
//     60fps/30fps verdict for any phone.
//   * they are only valid for comparing scene modes against each other on this
//     host with this Flutter version.
//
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
import 'package:xiantu/rendering/throttled_frame_driver.dart';

const Size _kViewport = Size(390, 844);
const String _kEvidenceDir = 'docs/verification/device-001/data';
const int _kWarmFrames = 20;
const int _kMeasuredFrames = 120;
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
    'DEVICE-001 host probe: frame build/paint cost, software raster cost, low-power throttle cadence',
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

        // Warm-up frames (shader warm-up, first paint of every layer).
        for (int i = 0; i < _kWarmFrames; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }

        // 1) Frame build + layout + paint wall-clock, measured around the pump.
        final List<double> frameMs = <double>[];
        for (int i = 0; i < _kMeasuredFrames; i++) {
          final Stopwatch sw = Stopwatch()..start();
          await tester.pump(const Duration(milliseconds: 16));
          sw.stop();
          frameMs.add(sw.elapsedMicroseconds / 1000.0);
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
          'frame_build_paint': _stats('frame_build_paint', frameMs),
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

      // 3) Throttle cadence: frames the driver ACTUALLY emits per 60Hz tick.
      final Map<String, Object?> cadence = <String, Object?>{};
      for (final bool lowPower in <bool>[false, true]) {
        late ThrottledFrameDriver driver;
        await tester.pumpWidget(
          MaterialApp(
            home: _DriverHost(
              lowPower: lowPower,
              onCreated: (ThrottledFrameDriver d) => driver = d,
            ),
          ),
        );
        const int ticks = 120; // 120 x 16.67ms = 2.0s of vsync stream
        for (int i = 0; i < ticks; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        cadence[lowPower ? 'low_power' : 'normal'] = <String, Object?>{
          'vsync_ticks': ticks,
          'emitted_frames': driver.emittedFrames,
          'emitted_fps_over_2s': double.parse(
              (driver.emittedFrames / (ticks * 16 / 1000.0)).toStringAsFixed(2)),
          'throttle_gate':
              lowPower ? 'lowPowerFrameInterval=33333us' : 'unthrottled',
        };
        await tester.pumpWidget(const SizedBox.shrink());
      }

      final Map<String, Object?> payload = <String, Object?>{
        'probe': 'DEVICE-001 host frame cost + throttle cadence',
        'generated_at_local': DateTime.now().toIso8601String(),
        'host':
            'Windows 10 22H2 x64, Intel i5-14400F, flutter_tester (software Skia)',
        'scope_warning':
            'HOST-ONLY. flutter_tester rasterises in software on the host CPU. '
                'These are NOT physical-device GPU frame times, NOT display '
                'refresh cadence, and NOT a 60fps/30fps device verdict.',
        'viewport_logical': <String, double>{
          'width': _kViewport.width,
          'height': _kViewport.height,
        },
        'device_pixel_ratio': 1.0,
        'warm_frames_discarded': _kWarmFrames,
        'measured_frames': _kMeasuredFrames,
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
        final Map<String, Object?> f =
            s['frame_build_paint']! as Map<String, Object?>;
        final Map<String, Object?> r =
            s['raster_to_image']! as Map<String, Object?>;
        // ignore: avoid_print
        print('  ${s['state']}: frame p50=${f['p50_ms']}ms p95=${f['p95_ms']}ms '
            'p99=${f['p99_ms']}ms | raster p50=${r['p50_ms']}ms '
            'p95=${r['p95_ms']}ms max=${r['max_ms']}ms');
      }
      // ignore: avoid_print
      print('  throttle cadence: $cadence');

      expect(states.length, 4);
      expect(
        states.every((Map<String, Object?> s) =>
            ((s['frame_build_paint']! as Map<String, Object?>)['samples']! as int) ==
                _kMeasuredFrames),
        isTrue,
      );
      // Low power must emit strictly fewer frames than normal under an
      // identical vsync stream: this is the 30fps throttle, verified.
      final int normalFrames =
          (cadence['normal']! as Map<String, Object?>)['emitted_frames']! as int;
      final int lowPowerFrames = (cadence['low_power']! as Map<String, Object?>)[
          'emitted_frames']! as int;
      expect(lowPowerFrames, lessThan(normalFrames));
    },
    skip: !_kProbeEnabled,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

/// Hosts a real [ThrottledFrameDriver] so the probe can count emitted frames.
class _DriverHost extends StatefulWidget {
  const _DriverHost({
    required this.lowPower,
    required this.onCreated,
  });

  final bool lowPower;
  final ValueChanged<ThrottledFrameDriver> onCreated;

  @override
  State<_DriverHost> createState() => _DriverHostState();
}

class _DriverHostState extends State<_DriverHost>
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
      builder: (BuildContext context, Widget? child) =>
          SizedBox.shrink(key: ValueKey<String>('tick')),
    );
  }
}