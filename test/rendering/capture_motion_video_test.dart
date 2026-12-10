import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/core/theme/xiantu_theme.dart';
import 'package:xiantu/data/repositories/cultivation_repository.dart';
import 'package:xiantu/data/sources/simulated_movement_source.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/features/dojo/dojo_page.dart';
import 'package:xiantu/state/xiantu_controller.dart';

const String _kSerifCjkFont =
    '/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc';
const String _kSansCjkFont =
    '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc';

Future<void> _loadFonts() async {
  final String flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['HOME']}/flutter';
  final String fontDir = '$flutterRoot/bin/cache/artifacts/material_fonts';

  Future<void> loadFamily(String family, List<String> paths) async {
    final FontLoader loader = FontLoader(family);
    for (final String p in paths) {
      final File f = File(p);
      if (f.existsSync()) {
        loader.addFont(
          Future<ByteData>.value(ByteData.sublistView(f.readAsBytesSync())),
        );
      }
    }
    await loader.load();
  }

  await loadFamily('Roboto', <String>[
    '$fontDir/Roboto-Regular.ttf',
    '$fontDir/Roboto-Medium.ttf',
    '$fontDir/Roboto-Bold.ttf',
  ]);
  await loadFamily('MaterialIcons', <String>[
    '$fontDir/MaterialIcons-Regular.otf',
  ]);
  await loadFamily('Songti SC', <String>[_kSerifCjkFont, _kSansCjkFont]);
  await loadFamily('Noto Serif CJK SC', <String>[_kSerifCjkFont, _kSansCjkFont]);
  await loadFamily('PingFang SC', <String>[_kSansCjkFont]);
  await loadFamily('Noto Sans CJK SC', <String>[_kSansCjkFont]);
}

/// Opt-in real Flutter Skia continuous frame capture for CODEX-003 motion review.
///
/// Skipped during normal CI (`flutter test`). Invoke explicitly with:
/// `flutter test --dart-define=CAPTURE_MOTION_VIDEO=true test/rendering/capture_motion_video_test.dart`
void main() {
  const bool shouldCapture = bool.fromEnvironment('CAPTURE_MOTION_VIDEO');

  testWidgets(
    'Capture real Flutter Skia live motion sequence (dawn + cultivation gain pulse + night switch)',
    (WidgetTester tester) async {
      await _loadFonts();
      final ArtAssetRegistry devRegistry =
          await ArtAssetRegistry.loadFromBundle(isReleaseBuild: false);

      final Directory outDir = Directory('/tmp/xiantu_motion_frames');
      if (outDir.existsSync()) {
        outDir.deleteSync(recursive: true);
      }
      outDir.createSync(recursive: true);

      const Size logicalSize = Size(390, 693);
      tester.view.physicalSize = const Size(540, 960);
      tester.view.devicePixelRatio = 540 / 390;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final XiantuController controller = XiantuController(
        repository: InMemoryCultivationRepository(
          initialState: CultivatorState.initial(),
        ),
        movementSource: SimulatedMovementSource(),
        assetRegistry: devRegistry,
        clock: () => DateTime(2026, 6, 1, 8, 0),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      await controller.setDevDraftPreviewEnabled(true);
      await controller.setReducedMotion(false);
      await controller.setLowPowerMode(false);
      await controller.setTimeOfDay(TimeOfDayMode.dawn);
      await controller.setWeather(WeatherMode.clear);
      await controller.setGender(CultivatorGender.male);
      await controller.recordSimulatedWalking(steps: 1000); // 50/100 in Mortal

      final GlobalKey boundaryKey = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: XiantuTheme.build(),
          home: RepaintBoundary(
            key: boundaryKey,
            child: MediaQuery(
              data: const MediaQueryData(
                size: logicalSize,
                devicePixelRatio: 540 / 390,
                padding: EdgeInsets.only(top: 24, bottom: 16),
              ),
              child: AnimatedBuilder(
                animation: controller,
                builder: (BuildContext context, Widget? child) {
                  return Scaffold(
                    body: DojoPage(
                      controller: controller,
                      onStartPracticeTab: () {},
                      isVisible: true,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.runAsync(() async {
        final BuildContext ctx = tester.element(find.byKey(boundaryKey));
        await Future.wait(<Future<void>>[
          precacheImage(const AssetImage('assets/mortal/background.webp'), ctx),
          precacheImage(const AssetImage('assets/mortal/foreground.png'), ctx),
          precacheImage(
            const AssetImage('assets/mortal/background_night.webp'),
            ctx,
          ),
          precacheImage(
            const AssetImage('assets/mortal/foreground_night.png'),
            ctx,
          ),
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
          precacheImage(const AssetImage('assets/shared/mist.png'), ctx),
        ]);
      });
      await tester.pump();

      // 160 frames @ 20fps (50ms step) = 8.0 seconds of continuous real Skia motion:
      // - 0.0s..2.0s: Dawn idle breathing + mist + water shimmer + foliage + Qi motes
      // - 2.0s: Real cultivation gain (+300 steps -> 65/100) triggers 1.8s Dantian pulse
      // - 4.5s..8.0s: Switch to dedicated moonlit night pair (zero double night tint)
      const int totalFrames = 160;
      for (int i = 0; i < totalFrames; i++) {
        if (i == 40) {
          await controller.recordSimulatedWalking(steps: 300); // 65/100
        } else if (i == 90) {
          await controller.setTimeOfDay(TimeOfDayMode.night);
          // Re-precache night pair + overlays after runtime eviction for clean capture
          await tester.runAsync(() async {
            final BuildContext ctx = tester.element(find.byKey(boundaryKey));
            await Future.wait(<Future<void>>[
              precacheImage(
                const AssetImage('assets/mortal/background_night.webp'),
                ctx,
              ),
              precacheImage(
                const AssetImage('assets/mortal/foreground_night.png'),
                ctx,
              ),
              precacheImage(
                const AssetImage('assets/mortal/water_shimmer.png'),
                ctx,
              ),
              precacheImage(
                const AssetImage('assets/mortal/foliage_dapple.png'),
                ctx,
              ),
            ]);
          });
        }

        await tester.pump(const Duration(milliseconds: 50));

        await tester.runAsync(() async {
          final RenderRepaintBoundary boundary = boundaryKey.currentContext!
              .findRenderObject()! as RenderRepaintBoundary;
          final ui.Image image = await boundary.toImage(pixelRatio: 1.0);
          final ByteData? byteData =
              await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final String frameName =
              'frame_${i.toString().padLeft(4, '0')}.png';
          await File('${outDir.path}/$frameName')
              .writeAsBytes(byteData!.buffer.asUint8List());
        });
      }
    },
    skip: !shouldCapture,
  );
}
