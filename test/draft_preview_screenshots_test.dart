import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/core/theme/xiantu_theme.dart';
import 'package:xiantu/data/repositories/cultivation_repository.dart';
import 'package:xiantu/data/sources/simulated_movement_source.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/features/dojo/dojo_page.dart';
import 'package:xiantu/features/profile/self_profile_page.dart';
import 'package:xiantu/rendering/scene_composer.dart';
import 'package:xiantu/state/xiantu_controller.dart';

const String _kSerifCjkFont =
    '/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc';
const String _kSansCjkFont =
    '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc';

Future<void> _loadPinnedFontsStrict() async {
  final String flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['HOME']}/flutter';
  final String fontDir = '$flutterRoot/bin/cache/artifacts/material_fonts';

  Future<void> loadRequiredFamily(
    String family,
    List<String> requiredPaths,
  ) async {
    final FontLoader loader = FontLoader(family);
    for (final String p in requiredPaths) {
      final File f = File(p);
      if (!f.existsSync()) {
        throw StateError(
          'Missing required golden test font for "$family": $p. '
          'Install `fonts-noto-cjk` and pin Flutter SDK 3.50.2 before running golden tests.',
        );
      }
      loader.addFont(
        Future<ByteData>.value(ByteData.sublistView(f.readAsBytesSync())),
      );
    }
    await loader.load();
  }

  await loadRequiredFamily('Roboto', <String>[
    '$fontDir/Roboto-Regular.ttf',
    '$fontDir/Roboto-Medium.ttf',
    '$fontDir/Roboto-Bold.ttf',
  ]);
  await loadRequiredFamily('MaterialIcons', <String>[
    '$fontDir/MaterialIcons-Regular.otf',
  ]);
  await loadRequiredFamily('Songti SC', <String>[
    _kSerifCjkFont,
    _kSansCjkFont,
  ]);
  await loadRequiredFamily('Noto Serif CJK SC', <String>[
    _kSerifCjkFont,
    _kSansCjkFont,
  ]);
  await loadRequiredFamily('PingFang SC', <String>[_kSansCjkFont]);
  await loadRequiredFamily('Noto Sans CJK SC', <String>[_kSansCjkFont]);
}

/// Real Flutter Skia pixel golden regression suite for CODEX-002-R1/R2 draft
/// preview scenes (`docs/screenshots/draft_preview/*.png`) and CODEX-003
/// cultivation-tier & low-power motion previews (`docs/screenshots/motion_preview/*.png`).
///
/// - Preserves the original M1.2 baseline goldens in `docs/screenshots/`.
/// - Runs real pixel-by-pixel `matchesGoldenFile` comparisons in normal CI
///   (`flutter test`) and NEVER overwrites baselines unless explicitly invoked
///   with `flutter test --update-goldens test/draft_preview_screenshots_test.dart`.
/// - Note on image caching: this test harness explicitly precaches draft image
///   assets solely to eliminate asynchronous decode flakiness during Skia
///   golden capture. It is NOT a runtime memory benchmark; runtime gender,
///   day/night, and motion overlay `ImageCache` eviction behavior is tested
///   separately in `test/rendering/dojo_draft_preview_test.dart` and
///   `test/rendering/motion_and_audio_integration_test.dart`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ArtAssetRegistry devRegistry;

  setUpAll(() async {
    await _loadPinnedFontsStrict();
    devRegistry = await ArtAssetRegistry.loadFromBundle(isReleaseBuild: false);
  });

  Future<void> expectSceneGolden(
    WidgetTester tester, {
    required String relativeGoldenPath,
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

    // Test-harness precaching for deterministic Skia frame capture only
    // (distinct from runtime lazy loading + eviction on switch).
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
        precacheImage(const AssetImage('assets/characters/male_mortal.png'), ctx),
        precacheImage(
          const AssetImage('assets/characters/female_mortal.png'),
          ctx,
        ),
        precacheImage(const AssetImage('assets/shared/mist.png'), ctx),
      ]);
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(relativeGoldenPath),
    );
  }

  testWidgets(
    'CODEX-002-R1/R2 + CODEX-003 draft preview pixel golden regression across male/female, dawn/moonlit night, and 9:16 / 9:19.5 / 9:20',
    (WidgetTester tester) async {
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
      await controller.setReducedMotion(true);
      await controller.setTimeOfDay(TimeOfDayMode.dawn);
      await controller.setWeather(WeatherMode.clear);
      await controller.setGender(CultivatorGender.male);

      // 1. Male + Dawn + 9:16 (390x693)
      await expectSceneGolden(
        tester,
        relativeGoldenPath:
            '../docs/screenshots/draft_preview/01_mortal_male_dawn_9x16.png',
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
      await expectSceneGolden(
        tester,
        relativeGoldenPath:
            '../docs/screenshots/draft_preview/02_mortal_female_dawn_9x16.png',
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
      await expectSceneGolden(
        tester,
        relativeGoldenPath:
            '../docs/screenshots/draft_preview/03_mortal_male_night_9x16.png',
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
      await expectSceneGolden(
        tester,
        relativeGoldenPath:
            '../docs/screenshots/draft_preview/04_mortal_female_night_9x16.png',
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
      await expectSceneGolden(
        tester,
        relativeGoldenPath:
            '../docs/screenshots/draft_preview/05_mortal_male_dawn_9x19_5.png',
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
      await expectSceneGolden(
        tester,
        relativeGoldenPath:
            '../docs/screenshots/draft_preview/06_mortal_female_night_9x19_5.png',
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
      await expectSceneGolden(
        tester,
        relativeGoldenPath:
            '../docs/screenshots/draft_preview/07_mortal_male_dawn_9x20.png',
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
      await expectSceneGolden(
        tester,
        relativeGoldenPath:
            '../docs/screenshots/draft_preview/08_mortal_female_night_9x20.png',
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
      await expectSceneGolden(
        tester,
        relativeGoldenPath:
            '../docs/screenshots/draft_preview/09_self_profile_draft_guard.png',
        logicalSize: const Size(390, 844),
        child: SelfProfilePage(controller: controller),
      );
      expect(find.textContaining('正面立绘待独立交付'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    },
  );

  testWidgets(
    'CODEX-003 cultivation visual tiers (0% / 25% / 65% / 100% visual test) & low-power night golden regression',
    (WidgetTester tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final List<({String file, double progress, TimeOfDayMode tod, bool lowPower})>
          cases =
          <({String file, double progress, TimeOfDayMode tod, bool lowPower})>[
        (
          file: '01_cultivation_0pct_dawn.png',
          progress: 0.0,
          tod: TimeOfDayMode.dawn,
          lowPower: false,
        ),
        (
          file: '02_cultivation_25pct_dawn.png',
          progress: 0.25,
          tod: TimeOfDayMode.dawn,
          lowPower: false,
        ),
        (
          file: '03_cultivation_65pct_dawn.png',
          progress: 0.65,
          tod: TimeOfDayMode.dawn,
          lowPower: false,
        ),
        (
          file: '04_cultivation_100pct_visual_test_dawn.png',
          progress: 1.0,
          tod: TimeOfDayMode.dawn,
          lowPower: false,
        ),
        (
          file: '05_cultivation_65pct_night_low_power.png',
          progress: 0.65,
          tod: TimeOfDayMode.night,
          lowPower: true,
        ),
      ];

      for (final c in cases) {
        await expectSceneGolden(
          tester,
          relativeGoldenPath: '../docs/screenshots/motion_preview/${c.file}',
          logicalSize: const Size(390, 693),
          child: Scaffold(
            body: SceneComposer(
              realmId: RealmId.mortal,
              gender: CultivatorGender.male,
              cultivationProgress: c.progress,
              settings: AppSettings(
                devDraftPreviewEnabled: true,
                timeOfDay: c.tod,
                weather: WeatherMode.clear,
                reducedMotion: true,
                lowPowerMode: c.lowPower,
              ),
              assetRegistry: devRegistry,
              isVisible: true,
              initialActiveTime: const Duration(milliseconds: 2350),
            ),
          ),
        );
      }
    },
  );
}
