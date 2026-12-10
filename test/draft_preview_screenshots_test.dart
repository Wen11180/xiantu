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
import 'package:xiantu/features/profile/self_profile_page.dart';
import 'package:xiantu/state/xiantu_controller.dart';

const String _kSerifCjkFont =
    '/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc';
const String _kSansCjkFont =
    '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc';

Future<void> _loadPinnedFonts() async {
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

/// Separate CODEX-002-R1 draft preview screenshot verification suite.
///
/// Does NOT touch the baseline golden PNGs in `docs/screenshots/`.
/// Run with `UPDATE_DRAFT_PREVIEW_SCREENSHOTS=1 flutter test test/draft_preview_screenshots_test.dart`
/// to regenerate `docs/screenshots/draft_preview/*.png` via real Flutter Skia.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final bool updateScreenshots =
      Platform.environment['UPDATE_DRAFT_PREVIEW_SCREENSHOTS'] == '1';

  setUpAll(() async {
    await _loadPinnedFonts();
  });

  Future<void> captureDraftView(
    WidgetTester tester, {
    required String filename,
    required Size logicalSize,
    required Widget child,
  }) async {
    tester.view.physicalSize =
        Size(logicalSize.width * 2.0, logicalSize.height * 2.0);
    tester.view.devicePixelRatio = 2.0;

    final GlobalKey boundaryKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: XiantuTheme.build(),
        home: RepaintBoundary(
          key: boundaryKey,
          child: MediaQuery(
            data: MediaQueryData(
              size: logicalSize,
              devicePixelRatio: 2.0,
              padding: const EdgeInsets.only(top: 24, bottom: 16),
              disableAnimations: true,
            ),
            child: child,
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
            const AssetImage('assets/mortal/background_night.webp'), ctx),
        precacheImage(
            const AssetImage('assets/mortal/foreground_night.png'), ctx),
        precacheImage(const AssetImage('assets/characters/male_mortal.png'), ctx),
        precacheImage(
            const AssetImage('assets/characters/female_mortal.png'), ctx),
        precacheImage(const AssetImage('assets/shared/mist.png'), ctx),
      ]);
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    if (updateScreenshots) {
      final RenderRepaintBoundary boundary = boundaryKey.currentContext!
          .findRenderObject()! as RenderRepaintBoundary;
      final ui.Image? image = await tester.runAsync<ui.Image>(
        () => boundary.toImage(pixelRatio: 2.0),
      );
      final ByteData? byteData = await tester.runAsync<ByteData?>(
        () => image!.toByteData(format: ui.ImageByteFormat.png),
      );
      image?.dispose();
      final File outFile = File('docs/screenshots/draft_preview/$filename')
        ..createSync(recursive: true);
      outFile.writeAsBytesSync(byteData!.buffer.asUint8List());
    }

    expect(find.byKey(boundaryKey), findsOneWidget);
  }

  testWidgets(
    'CODEX-002-R1 draft preview renders cleanly across male/female, dawn/moonlit night, and 9:16 / 9:19.5 / 9:20',
    (WidgetTester tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final ArtAssetRegistry devRegistry =
          await ArtAssetRegistry.loadFromBundle(isReleaseBuild: false);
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
      await controller.setReducedMotion(true);
      await controller.setTimeOfDay(TimeOfDayMode.dawn);
      await controller.setWeather(WeatherMode.clear);
      await controller.setGender(CultivatorGender.male);

      // 1. Male + Dawn + 9:16 (390x693)
      await captureDraftView(
        tester,
        filename: '01_mortal_male_dawn_9x16.png',
        logicalSize: const Size(390, 693),
        child: Scaffold(
          body: DojoPage(
            controller: controller,
            onStartPracticeTab: () {},
            isVisible: true,
          ),
        ),
      );
      expect(find.text('开发预览 · 未审批 (draft)'), findsOneWidget);

      // 2. Female + Dawn + 9:16 (390x693)
      await controller.setGender(CultivatorGender.female);
      await captureDraftView(
        tester,
        filename: '02_mortal_female_dawn_9x16.png',
        logicalSize: const Size(390, 693),
        child: Scaffold(
          body: DojoPage(
            controller: controller,
            onStartPracticeTab: () {},
            isVisible: true,
          ),
        ),
      );

      // 3. Male + Dedicated Moonlit Night + 65% cultivation + 9:16 (390x693)
      await controller.setGender(CultivatorGender.male);
      await controller.setTimeOfDay(TimeOfDayMode.night);
      await controller.recordSimulatedWalking(steps: 1300); // 65/100 in Mortal
      await captureDraftView(
        tester,
        filename: '03_mortal_male_night_9x16.png',
        logicalSize: const Size(390, 693),
        child: Scaffold(
          body: DojoPage(
            controller: controller,
            onStartPracticeTab: () {},
            isVisible: true,
          ),
        ),
      );

      // 4. Female + Dedicated Moonlit Night + 65% cultivation + 9:16 (390x693)
      await controller.setGender(CultivatorGender.female);
      await captureDraftView(
        tester,
        filename: '04_mortal_female_night_9x16.png',
        logicalSize: const Size(390, 693),
        child: Scaffold(
          body: DojoPage(
            controller: controller,
            onStartPracticeTab: () {},
            isVisible: true,
          ),
        ),
      );

      // 5. Male + Dawn + 9:19.5 (390x844 iPhone)
      await controller.setGender(CultivatorGender.male);
      await controller.setTimeOfDay(TimeOfDayMode.dawn);
      await captureDraftView(
        tester,
        filename: '05_mortal_male_dawn_9x19_5.png',
        logicalSize: const Size(390, 844),
        child: Scaffold(
          body: DojoPage(
            controller: controller,
            onStartPracticeTab: () {},
            isVisible: true,
          ),
        ),
      );

      // 6. Female + Dedicated Moonlit Night + 9:19.5 (390x844 iPhone)
      await controller.setGender(CultivatorGender.female);
      await controller.setTimeOfDay(TimeOfDayMode.night);
      await captureDraftView(
        tester,
        filename: '06_mortal_female_night_9x19_5.png',
        logicalSize: const Size(390, 844),
        child: Scaffold(
          body: DojoPage(
            controller: controller,
            onStartPracticeTab: () {},
            isVisible: true,
          ),
        ),
      );

      // 7. Male + Dawn + 9:20 (360x800 Android)
      await controller.setGender(CultivatorGender.male);
      await controller.setTimeOfDay(TimeOfDayMode.dawn);
      await captureDraftView(
        tester,
        filename: '07_mortal_male_dawn_9x20.png',
        logicalSize: const Size(360, 800),
        child: Scaffold(
          body: DojoPage(
            controller: controller,
            onStartPracticeTab: () {},
            isVisible: true,
          ),
        ),
      );

      // 8. Female + Dedicated Moonlit Night + 9:20 (360x800 Android)
      await controller.setGender(CultivatorGender.female);
      await controller.setTimeOfDay(TimeOfDayMode.night);
      await captureDraftView(
        tester,
        filename: '08_mortal_female_night_9x20.png',
        logicalSize: const Size(360, 800),
        child: Scaffold(
          body: DojoPage(
            controller: controller,
            onStartPracticeTab: () {},
            isVisible: true,
          ),
        ),
      );

      // 9. SelfProfilePage guard (must NOT display back-facing Dojo draft)
      await captureDraftView(
        tester,
        filename: '09_self_profile_draft_guard.png',
        logicalSize: const Size(390, 844),
        child: SelfProfilePage(controller: controller),
      );
      expect(find.textContaining('正面立绘待独立交付'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    },
  );
}
