import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_manifest.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/data/repositories/cultivation_repository.dart';
import 'package:xiantu/data/sources/simulated_movement_source.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/features/dojo/dojo_page.dart';
import 'package:xiantu/features/profile/self_profile_page.dart';
import 'package:xiantu/rendering/dojo_scene_anchors.dart';
import 'package:xiantu/rendering/scene_composer.dart';
import 'package:xiantu/state/xiantu_controller.dart';

Future<XiantuController> _createTestController({
  required ArtAssetRegistry registry,
}) async {
  final XiantuController controller = XiantuController(
    repository: InMemoryCultivationRepository(
      initialState: CultivatorState.initial(),
    ),
    movementSource: SimulatedMovementSource(),
    assetRegistry: registry,
    clock: () => DateTime(2026, 6, 1, 8, 0),
  );
  await controller.initialize();
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DojoSceneAnchors DOJO-001-R1 unified BoxFit.cover & per-gender anchors', () {
    const DojoSceneAnchors anchors = DojoSceneAnchors.mortalDojoDraft;

    test('matches R1 exact 9:16 canvas, local ground 1766/1920, and shared seat ny=0.72', () {
      const Size viewport9x16 = Size(360, 640);
      final Rect covered = anchors.computeCoveredSceneRect(viewport9x16);

      expect(covered.left, closeTo(0.0, 1e-6));
      expect(covered.top, closeTo(0.0, 1e-6));
      expect(covered.width, closeTo(360.0, 1e-6));
      expect(covered.height, closeTo(640.0, 1e-6));

      final Rect charRect = anchors.computeCharacterRect(covered);
      expect(charRect.top / covered.height, closeTo(0.3336875, 1e-6));
      expect(charRect.height / covered.height, closeTo(0.42, 1e-6));
      expect(charRect.center.dx, closeTo(viewport9x16.width / 2.0, 1e-6));

      final double groundY = anchors.computeCharacterGroundY(covered);
      expect(groundY / covered.height, closeTo(0.72, 1e-6));

      // Per-gender lower-Dantian anchors below belt (DOJO-001-R1)
      final Offset maleDantian = anchors.computeDantianCenter(
        covered,
        gender: CultivatorGender.male,
      );
      final Offset femaleDantian = anchors.computeDantianCenter(
        covered,
        gender: CultivatorGender.female,
      );
      expect(maleDantian.dx / covered.width, closeTo(0.5062222222222222, 1e-6));
      expect(maleDantian.dy / covered.height, closeTo(0.6513125, 1e-6));
      expect(femaleDantian.dx / covered.width, closeTo(0.5050555555555556, 1e-6));
      expect(femaleDantian.dy / covered.height, closeTo(0.6399375, 1e-6));
      // Female lower-Dantian sits slightly higher than male's per R1 measurements
      expect(femaleDantian.dy, lessThan(maleDantian.dy));
    });

    test('couples Dantian center with breathScale around shared ground pivot (0.50, 0.72)', () {
      const Size viewport = Size(390, 844);
      final Rect covered = anchors.computeCoveredSceneRect(viewport);
      final Offset pivot = anchors.computeCharacterGroundPivot(covered);
      final Offset rest = anchors.computeDantianCenter(
        covered,
        gender: CultivatorGender.male,
        breathScale: 1.0,
      );
      final Offset inhaled = anchors.computeDantianCenter(
        covered,
        gender: CultivatorGender.male,
        breathScale: 1.012,
      );
      final Offset expected = pivot + (rest - pivot) * 1.012;
      expect(inhaled.dx, closeTo(expected.dx, 1e-6));
      expect(inhaled.dy, closeTo(expected.dy, 1e-6));
      expect(inhaled.dy, lessThan(rest.dy)); // rises slightly on inhale
    });

    test('scales cleanly for 9:19.5 and 9:20 with symmetric horizontal crop', () {
      for (final Size viewport in const <Size>[Size(390, 844), Size(360, 800)]) {
        final Rect covered = anchors.computeCoveredSceneRect(viewport);
        expect(covered.top, closeTo(0.0, 1e-6));
        expect(covered.height, closeTo(viewport.height, 1e-6));
        expect(covered.width, greaterThan(viewport.width));
        expect(covered.left, closeTo((viewport.width - covered.width) / 2.0, 1e-6));

        final double groundY = anchors.computeCharacterGroundY(covered);
        expect(groundY, closeTo(viewport.height * 0.72, 1e-6));
      }
    });
  });

  group('CODEX-002-R1 Mortal Dojo draft preview & dedicated night pair integration', () {
    late ArtAssetRegistry devRegistry;
    late ArtAssetRegistry releaseRegistry;

    setUp(() async {
      devRegistry = await ArtAssetRegistry.loadFromBundle(isReleaseBuild: false);
      releaseRegistry = await ArtAssetRegistry.loadFromBundle(isReleaseBuild: true);
    });

    testWidgets(
      'dawn mode aligns background, mist, shadow, character, and fixed foreground with global lighting',
      (WidgetTester tester) async {
        const Size viewport = Size(390, 844);
        await tester.binding.setSurfaceSize(viewport);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const AppSettings dawnSettings = AppSettings(
          devDraftPreviewEnabled: true,
          reducedMotion: true,
          timeOfDay: TimeOfDayMode.dawn,
        );

        expect(
          SceneComposer.usesDedicatedNightPair(
            realmId: RealmId.mortal,
            settings: dawnSettings,
            registry: devRegistry,
          ),
          isFalse,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.male,
                cultivationProgress: 0.45,
                settings: dawnSettings,
                assetRegistry: devRegistry,
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump();

        final Positioned bgPos = tester.widget<Positioned>(
          find.byKey(const ValueKey<String>('scene_background_aligned')),
        );
        final Positioned fgPos = tester.widget<Positioned>(
          find.byKey(const ValueKey<String>('scene_foreground_aligned')),
        );
        final Positioned charPos = tester.widget<Positioned>(
          find.byKey(const ValueKey<String>('scene_character_aligned')),
        );

        // Background and foreground MUST share identical BoxFit.cover rect (zero parallax).
        expect(bgPos.left, fgPos.left);
        expect(bgPos.top, fgPos.top);
        expect(bgPos.width, fgPos.width);
        expect(bgPos.height, fgPos.height);

        // Character seated base lands at ny = 0.72 of covered scene height.
        final double charGroundY = charPos.top! + charPos.height! * (1766 / 1920);
        expect(charGroundY, closeTo(viewport.height * 0.72, 1e-4));

        expect(find.byKey(const ValueKey<String>('scene_global_lighting_layer')), findsOneWidget);
        expect(find.byKey(const ValueKey<String>('character_night_color_filter')), findsNothing);
        expect(find.byKey(const ValueKey<String>('mist_night_color_filter')), findsNothing);
      },
    );

    testWidgets(
      'night mode uses paired night background/foreground, skips global night tint, and tints character + mist independently',
      (WidgetTester tester) async {
        const AppSettings nightSettings = AppSettings(
          devDraftPreviewEnabled: true,
          reducedMotion: true,
          timeOfDay: TimeOfDayMode.night,
        );

        expect(
          SceneComposer.usesDedicatedNightPair(
            realmId: RealmId.mortal,
            settings: nightSettings,
            registry: devRegistry,
          ),
          isTrue,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.female,
                cultivationProgress: 0.65,
                settings: nightSettings,
                assetRegistry: devRegistry,
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump();

        // Prohibit duplicate global night tinting over baked night background/foreground.
        expect(find.byKey(const ValueKey<String>('scene_global_lighting_layer')), findsNothing);
        // Character and mist receive independent moonlit color matching.
        expect(find.byKey(const ValueKey<String>('character_night_color_filter')), findsOneWidget);
        expect(find.byKey(const ValueKey<String>('mist_night_color_filter')), findsOneWidget);
        expect(find.byKey(const ValueKey<String>('scene_draft_watermark')), findsOneWidget);
      },
    );

    testWidgets(
      'evicts previous gender texture AND previous day/night pair from ImageCache on switch',
      (WidgetTester tester) async {
        const AppSettings dawnSettings = AppSettings(
          devDraftPreviewEnabled: true,
          reducedMotion: true,
          timeOfDay: TimeOfDayMode.dawn,
        );
        const AppSettings nightSettings = AppSettings(
          devDraftPreviewEnabled: true,
          reducedMotion: true,
          timeOfDay: TimeOfDayMode.night,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.male,
                cultivationProgress: 0.25,
                settings: dawnSettings,
                assetRegistry: devRegistry,
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump();

        // Switch male+dawn -> female+night
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.female,
                cultivationProgress: 0.25,
                settings: nightSettings,
                assetRegistry: devRegistry,
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump();

        final ImageCache cache = PaintingBinding.instance.imageCache;
        for (final String evictedPath in const <String>[
          'assets/characters/male_mortal.png',
          'assets/mortal/background.webp',
          'assets/mortal/foreground.png',
        ]) {
          final Object key = await AssetImage(evictedPath)
              .obtainKey(ImageConfiguration.empty);
          expect(cache.containsKey(key), isFalse, reason: '$evictedPath should be evicted');
        }

        // Switch back night -> dawn and verify night pair is evicted
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.female,
                cultivationProgress: 0.25,
                settings: dawnSettings,
                assetRegistry: devRegistry,
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump();

        for (final String evictedPath in const <String>[
          'assets/mortal/background_night.webp',
          'assets/mortal/foreground_night.png',
        ]) {
          final Object key = await AssetImage(evictedPath)
              .obtainKey(ImageConfiguration.empty);
          expect(cache.containsKey(key), isFalse, reason: '$evictedPath should be evicted');
        }
      },
    );

    testWidgets(
      'blocks both core and optional night draft assets completely in release build mode',
      (WidgetTester tester) async {
        const AppSettings nightSettings = AppSettings(
          devDraftPreviewEnabled: true,
          reducedMotion: true,
          timeOfDay: TimeOfDayMode.night,
        );

        expect(
          SceneComposer.usesDedicatedNightPair(
            realmId: RealmId.mortal,
            settings: nightSettings,
            registry: releaseRegistry,
          ),
          isFalse,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.male,
                cultivationProgress: 0.30,
                settings: nightSettings,
                assetRegistry: releaseRegistry,
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const ValueKey<String>('scene_background_aligned')), findsNothing);
        expect(find.byKey(const ValueKey<String>('scene_foreground_aligned')), findsNothing);
        expect(find.byKey(const ValueKey<String>('mist_texture_tile_0')), findsNothing);
        expect(find.byKey(const ValueKey<String>('scene_draft_watermark')), findsNothing);
      },
    );

    testWidgets(
      'SelfProfilePage guards against reusing back-facing Dojo draft as front portrait',
      (WidgetTester tester) async {
        final XiantuController controller =
            await _createTestController(registry: devRegistry);
        addTearDown(controller.dispose);
        await controller.setDevDraftPreviewEnabled(true);

        await tester.pumpWidget(
          MaterialApp(
            home: SelfProfilePage(controller: controller),
          ),
        );
        await tester.pump();

        expect(find.byType(Image), findsNothing);
        expect(find.textContaining('正面立绘待独立交付'), findsOneWidget);
      },
    );

    testWidgets(
      'DojoPage preserves simulated badge, reducedMotion, and audioMuted in R1 draft preview',
      (WidgetTester tester) async {
        final String manifestRaw = File('assets/manifest.json').readAsStringSync();
        expect(ArtAssetManifest.fromJsonString(manifestRaw).assets.length, 14);

        final XiantuController controller =
            await _createTestController(registry: devRegistry);
        addTearDown(controller.dispose);
        await controller.setDevDraftPreviewEnabled(true);
        await controller.setReducedMotion(true);
        await controller.setAudioMuted(true);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DojoPage(
                controller: controller,
                onStartPracticeTab: () {},
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('模拟步履演示'), findsOneWidget);
        expect(find.text('静心省动'), findsOneWidget);
        expect(find.text('开发预览 · 未审批 (draft)'), findsOneWidget);
        expect(controller.settings.audioMuted, isTrue);
      },
    );
  });
}
