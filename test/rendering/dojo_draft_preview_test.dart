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

  group('DojoSceneAnchors unified BoxFit.cover coordinate math (CODEX-002)', () {
    const DojoSceneAnchors anchors = DojoSceneAnchors.mortalDojoDraft;

    test('matches exact 9:16 master canvas and seats character at ny=0.72', () {
      const Size viewport9x16 = Size(360, 640);
      final Rect covered = anchors.computeCoveredSceneRect(viewport9x16);

      expect(covered.left, closeTo(0.0, 1e-6));
      expect(covered.top, closeTo(0.0, 1e-6));
      expect(covered.width, closeTo(360.0, 1e-6));
      expect(covered.height, closeTo(640.0, 1e-6));

      final Rect charRect = anchors.computeCharacterRect(covered);
      expect(charRect.top / covered.height, closeTo(0.3336, 1e-6));
      expect(charRect.height / covered.height, closeTo(0.42, 1e-6));
      expect(charRect.center.dx, closeTo(viewport9x16.width / 2.0, 1e-6));

      final double groundY = anchors.computeCharacterGroundY(covered);
      expect(groundY / covered.height, closeTo(0.72, 1e-6));

      final Rect mistRect = anchors.computeMistBandRect(covered);
      expect(mistRect.top / covered.height, closeTo(550 / 2560, 1e-6));
      expect(mistRect.height / covered.height, closeTo(810 / 2560, 1e-6));
    });

    test('scales cleanly for 9:19.5 and 9:20 with symmetric horizontal crop', () {
      for (final Size viewport in const <Size>[Size(390, 844), Size(360, 800)]) {
        final Rect covered = anchors.computeCoveredSceneRect(viewport);
        expect(covered.top, closeTo(0.0, 1e-6));
        expect(covered.height, closeTo(viewport.height, 1e-6));
        expect(covered.width, greaterThan(viewport.width));
        expect(covered.left, closeTo((viewport.width - covered.width) / 2.0, 1e-6));

        final Rect charRect = anchors.computeCharacterRect(covered);
        expect(charRect.center.dx, closeTo(viewport.width / 2.0, 1e-6));
        final double groundY = anchors.computeCharacterGroundY(covered);
        expect(groundY, closeTo(viewport.height * 0.72, 1e-6));

        final Offset dantian = anchors.computeDantianCenter(covered);
        expect(dantian.dx, closeTo(viewport.width / 2.0, 1e-6));
        expect(dantian.dy, closeTo(viewport.height * 0.56, 1e-6));
      }
    });

    test('supports overriding temporary Dantian anchor for DOJO-001-R1', () {
      const DojoSceneAnchors r1Anchors = DojoSceneAnchors(
        dantianAnchorNormalized: Offset(0.50, 0.62),
      );
      final Rect covered = r1Anchors.computeCoveredSceneRect(const Size(360, 640));
      final Offset dantian = r1Anchors.computeDantianCenter(covered);
      expect(dantian.dy / covered.height, closeTo(0.62, 1e-6));
    });
  });

  group('CODEX-002 Mortal Dojo draft preview integration', () {
    late ArtAssetRegistry devRegistry;
    late ArtAssetRegistry releaseRegistry;

    setUp(() async {
      devRegistry = await ArtAssetRegistry.loadFromBundle(isReleaseBuild: false);
      releaseRegistry = await ArtAssetRegistry.loadFromBundle(isReleaseBuild: true);
    });

    testWidgets(
      'aligns background, mist, shadow, character, and fixed foreground identically',
      (WidgetTester tester) async {
        const Size viewport = Size(390, 844); // 9:19.5
        await tester.binding.setSurfaceSize(viewport);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const AppSettings previewSettings = AppSettings(
          devDraftPreviewEnabled: true,
          reducedMotion: true,
          timeOfDay: TimeOfDayMode.dawn,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.male,
                cultivationProgress: 0.45,
                settings: previewSettings,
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
        final double charGroundY = charPos.top! + charPos.height! * 0.92;
        expect(charGroundY, closeTo(viewport.height * 0.72, 1e-4));

        // Real mist.png tile, contact shadow, and single unified draft watermark are rendered.
        expect(find.byKey(const ValueKey<String>('mist_texture_tile_0')), findsOneWidget);
        expect(find.byKey(const ValueKey<String>('character_contact_shadow')), findsOneWidget);
        expect(find.byKey(const ValueKey<String>('scene_draft_watermark')), findsOneWidget);
        expect(find.text('开发预览 · 未审批 (draft)'), findsOneWidget);
      },
    );

    testWidgets(
      'evicts previous gender texture from ImageCache on male/female switch',
      (WidgetTester tester) async {
        const AppSettings previewSettings = AppSettings(
          devDraftPreviewEnabled: true,
          reducedMotion: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.male,
                cultivationProgress: 0.25,
                settings: previewSettings,
                assetRegistry: devRegistry,
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump();

        // Switch from male to female
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.female,
                cultivationProgress: 0.25,
                settings: previewSettings,
                assetRegistry: devRegistry,
                isVisible: true,
              ),
            ),
          ),
        );
        await tester.pump();

        // Male sprite must not remain cached after switching to female.
        final ImageCache cache = PaintingBinding.instance.imageCache;
        final Object maleKey = await const AssetImage(
          'assets/characters/male_mortal.png',
        ).obtainKey(ImageConfiguration.empty);
        expect(cache.containsKey(maleKey), isFalse);
      },
    );

    testWidgets(
      'blocks draft assets completely in release build mode',
      (WidgetTester tester) async {
        const AppSettings previewSettings = AppSettings(
          devDraftPreviewEnabled: true,
          reducedMotion: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SceneComposer(
                realmId: RealmId.mortal,
                gender: CultivatorGender.male,
                cultivationProgress: 0.30,
                settings: previewSettings,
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

        // No Image.asset should be rendered inside SelfProfilePage for back-facing Dojo draft.
        expect(find.byType(Image), findsNothing);
        expect(find.textContaining('正面立绘待独立交付'), findsOneWidget);
      },
    );

    testWidgets(
      'DojoPage preserves simulated badge, reducedMotion, and audioMuted in draft preview',
      (WidgetTester tester) async {
        final String manifestRaw = File('assets/manifest.json').readAsStringSync();
        expect(ArtAssetManifest.fromJsonString(manifestRaw).assets.length, 12);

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
