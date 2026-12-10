import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/app/xiantu_app.dart';
import 'package:xiantu/core/assets/art_asset_manifest.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/data/repositories/cultivation_repository.dart';
import 'package:xiantu/data/sources/simulated_movement_source.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/state/xiantu_controller.dart';

void main() {
  const String sampleManifestJson = '''
  {
    "schema_version": 1,
    "note": "All assets pending",
    "assets": [
      {"id": "mortal_scene", "type": "scene", "path": "mortal/background.webp", "status": "pending"},
      {"id": "qi_scene", "type": "scene", "path": "qi/background.webp", "status": "pending"},
      {"id": "male_mortal", "type": "character", "path": "characters/male_mortal.png", "status": "pending"},
      {"id": "female_mortal", "type": "character", "path": "characters/female_mortal.png", "status": "pending"},
      {"id": "male_qi", "type": "character", "path": "characters/male_qi.png", "status": "pending"},
      {"id": "female_qi", "type": "character", "path": "characters/female_qi.png", "status": "pending"},
      {"id": "meridian_base", "type": "character", "path": "practice/meridian.png", "status": "pending"},
      {"id": "mist", "type": "overlay", "path": "shared/mist.png", "status": "pending"},
      {"id": "mortal_foreground", "type": "overlay", "path": "mortal/foreground.png", "status": "pending"},
      {"id": "qi_foreground", "type": "overlay", "path": "qi/foreground.png", "status": "pending"},
      {"id": "breakthrough_qi", "type": "video", "path": "breakthrough/qi.mp4", "status": "pending"},
      {"id": "ambient_audio", "type": "audio", "path": "shared/ambient.mp3", "status": "pending"}
    ]
  }
  ''';

  Future<XiantuController> buildController({
    bool skipOnboarding = false,
  }) async {
    final XiantuController controller = XiantuController(
      repository: InMemoryCultivationRepository(
        initialState: CultivatorState.initial(
          hasCompletedOnboarding: skipOnboarding,
        ),
      ),
      movementSource: SimulatedMovementSource(),
      assetRegistry: ArtAssetRegistry(
        ArtAssetManifest.fromJsonString(sampleManifestJson),
      ),
    );
    await controller.initialize();
    return controller;
  }

  testWidgets(
      'Full M1 vertical slice flow: onboarding -> dojo -> breakthrough -> 4 tabs',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final XiantuController controller = await buildController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(XiantuApp(controller: controller));
    await tester.pump();

    // 1. Onboarding screen
    expect(find.text('步履生灵气，山河即道场'), findsOneWidget);
    await tester.tap(find.text('择定化身'));
    await tester.pumpAndSettle();

    expect(find.text('创建修士化身'), findsOneWidget);
    await tester.tap(find.text('女修'));
    await tester.pump();
    await tester.tap(find.text('踏入道场'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // 2. Dojo page (凡人 · 山野草庐 · 0 修为)
    expect(find.text('凡人'), findsWidgets);
    expect(find.text('青崖行者 · 山野草庐'), findsOneWidget);
    expect(find.textContaining('基础吐纳术'), findsWidgets);
    expect(find.text('M1 模拟运动源'), findsOneWidget);

    // 3. 2x 1000 simulated steps -> triggers Qi Refining breakthrough overlay
    await tester.tap(find.text('模拟 +1000步'));
    await tester.pump();
    expect(find.text('50'), findsOneWidget);

    await tester.tap(find.text('模拟 +1000步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('晋入炼气境'), findsOneWidget);
    expect(find.textContaining('引气诀'), findsWidgets);

    // Skip breakthrough overlay
    await tester.tap(find.text('跳过过场'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Now in Qi Refining bamboo forest
    expect(find.text('青崖行者 · 幽静竹林'), findsOneWidget);

    // 4. Switch to 修炼 tab
    await tester.tap(find.text('修炼'));
    await tester.pump();
    expect(find.text('开启周天修炼'), findsOneWidget);

    // 5. Switch to 仙途 tab (11 realms, 9 locked, replay available)
    await tester.tap(find.text('仙途'));
    await tester.pump();
    expect(find.text('十一重境界长卷'), findsOneWidget);
    expect(find.text('重温破境'), findsOneWidget);
    expect(find.text('筑基'), findsOneWidget);

    // 6. Switch to 吾身 tab (gender switch, manifest status, no unapproved features)
    await tester.tap(find.text('吾身'));
    await tester.pump();
    expect(find.text('化身与修行录'), findsOneWidget);

    // Scroll down to verify standardized AI art manifest inspector
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('AI 美术资产清单（已批准 0 / 12）'), findsOneWidget);

    // Verify unapproved concept-art features are strictly absent
    expect(find.textContaining('法宝'), findsNothing);
    expect(find.textContaining('行囊'), findsNothing);
    expect(find.textContaining('气血'), findsNothing);
  });

  testWidgets('Active practice session flow and Dojo environment controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final XiantuController controller =
        await buildController(skipOnboarding: true);
    addTearDown(controller.dispose);

    await tester.pumpWidget(XiantuApp(controller: controller));
    await tester.pump();

    // Open environment demo sheet on Dojo
    await tester.tap(find.byTooltip('天时与环境演示'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('天时与渲染演示'), findsOneWidget);

    await tester.tap(find.text('夜色'));
    await tester.pump();
    await tester.tap(find.text('飞雪'));
    await tester.pump();
    expect(controller.settings.timeOfDay.name, 'night');
    expect(controller.settings.weather.name, 'snow');

    // Close bottom sheet
    Navigator.of(tester.element(find.text('天时与渲染演示'))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Jump to Practice tab via Dojo CTA
    await tester.tap(find.text('开始修炼'));
    await tester.pump();
    await tester.tap(find.text('开启周天修炼'));
    await tester.pump();

    await tester.tap(find.text('模拟步履 +1000步'));
    await tester.pump();
    await tester.tap(find.text('暂停（不扣修为）'));
    await tester.pump();
    expect(controller.practiceSession.accumulatedSteps, 1000);

    await tester.tap(find.text('收功归气丹田'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // 1000 active steps * 2 = 100 cultivation => enters Qi Refining
    expect(controller.state.realmId, RealmId.qiRefining);
    expect(find.text('晋入炼气境'), findsOneWidget);
  });
}
