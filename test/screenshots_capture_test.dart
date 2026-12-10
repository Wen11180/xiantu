import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/app/xiantu_app.dart';
import 'package:xiantu/core/assets/art_asset_manifest.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/settings/app_settings.dart';
import 'package:xiantu/data/repositories/cultivation_repository.dart';
import 'package:xiantu/data/sources/simulated_movement_source.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/state/xiantu_controller.dart';

/// Locked deterministic rendering parameters for reproducible Skia goldens.
/// Must match `.github/workflows/ci.yml` (ubuntu-24.04, Flutter 3.50.2,
/// `fonts-noto-cjk` installed).
const Size kGoldenPhysicalSize = Size(780, 1688);
const double kGoldenDevicePixelRatio = 2.0;
final DateTime kGoldenDeterministicClock = DateTime(2026, 6, 1, 8, 0);

const String kPinnedSerifCjkFont =
    '/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc';
const String kPinnedSansCjkFont =
    '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc';

Future<void> _loadPinnedFontsStrict() async {
  final String flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['HOME']}/flutter';
  final String fontDir = '$flutterRoot/bin/cache/artifacts/material_fonts';

  Future<void> loadRequiredFontFamily(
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

  await loadRequiredFontFamily('Roboto', <String>[
    '$fontDir/Roboto-Regular.ttf',
    '$fontDir/Roboto-Medium.ttf',
    '$fontDir/Roboto-Bold.ttf',
  ]);
  await loadRequiredFontFamily('MaterialIcons', <String>[
    '$fontDir/MaterialIcons-Regular.otf',
  ]);
  await loadRequiredFontFamily('Songti SC', <String>[
    kPinnedSerifCjkFont,
    kPinnedSansCjkFont,
  ]);
  await loadRequiredFontFamily('Noto Serif CJK SC', <String>[
    kPinnedSerifCjkFont,
    kPinnedSansCjkFont,
  ]);
  await loadRequiredFontFamily('PingFang SC', <String>[kPinnedSansCjkFont]);
  await loadRequiredFontFamily('Noto Sans CJK SC', <String>[kPinnedSansCjkFont]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Capture M1.2 deterministic runtime screenshots via Flutter Skia',
      (WidgetTester tester) async {
    await _loadPinnedFontsStrict();

    tester.view.physicalSize = kGoldenPhysicalSize;
    tester.view.devicePixelRatio = kGoldenDevicePixelRatio;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final String manifestRaw = File('assets/manifest.json').readAsStringSync();
    final XiantuController controller = XiantuController(
      repository: InMemoryCultivationRepository(
        initialState: CultivatorState.initial(),
      ),
      movementSource: SimulatedMovementSource(),
      assetRegistry: ArtAssetRegistry(
        ArtAssetManifest.fromJsonString(manifestRaw),
      ),
      clock: () => kGoldenDeterministicClock,
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(XiantuApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 200));

    // 1. Onboarding screen
    await expectLater(
      find.byType(XiantuApp),
      matchesGoldenFile('../docs/screenshots/01_onboarding.png'),
    );

    // Enter Dojo
    await tester.tap(find.text('跳过序章'));
    await tester.pump(const Duration(milliseconds: 300));

    // 2. Dojo (凡人 · 山野草庐 · 晨曦晴朗 · 清洁画意HUD)
    await expectLater(
      find.byType(XiantuApp),
      matchesGoldenFile('../docs/screenshots/02_dojo_mortal.png'),
    );

    // 3. Dojo (夜色 + 飞雪演示)
    await controller.setTimeOfDay(TimeOfDayMode.night);
    await controller.setWeather(WeatherMode.snow);
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(
      find.byType(XiantuApp),
      matchesGoldenFile('../docs/screenshots/03_dojo_night_snow.png'),
    );

    // Restore Dawn + Clear before breakthrough
    await controller.setTimeOfDay(TimeOfDayMode.dawn);
    await controller.setWeather(WeatherMode.clear);
    await tester.pump(const Duration(milliseconds: 300));

    // 4. Trigger Mortal -> Qi Refining breakthrough (2x 1000 simulated steps)
    await tester.tap(find.text('模拟 +1000步'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('模拟 +1000步'));
    await tester.pump(const Duration(seconds: 6));
    await expectLater(
      find.byType(XiantuApp),
      matchesGoldenFile('../docs/screenshots/04_breakthrough_qi.png'),
    );

    // 5. Confirm breakthrough -> Qi Refining bamboo forest Dojo
    await tester.tap(find.text('跳过过场'));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(XiantuApp),
      matchesGoldenFile('../docs/screenshots/05_dojo_qi.png'),
    );

    // 6. Practice tab (修炼) with active session running
    await tester.tap(find.text('修炼'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('开启周天修炼'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('模拟步履 +500步'));
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(
      find.byType(XiantuApp),
      matchesGoldenFile('../docs/screenshots/06_practice.png'),
    );

    // 7. Immortal Path tab (仙途 · 连续宣纸长卷构图)
    await tester.tap(find.text('仙途'));
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(
      find.byType(XiantuApp),
      matchesGoldenFile('../docs/screenshots/07_immortal_path.png'),
    );

    // 8. Self Profile tab (吾身 · 大幅立绘展示框)
    await tester.tap(find.text('吾身'));
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(
      find.byType(XiantuApp),
      matchesGoldenFile('../docs/screenshots/08_self_profile.png'),
    );

    // 9. Dedicated Developer & Asset Diagnostics Screen
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('开发者与资产调试入口'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(XiantuApp),
      matchesGoldenFile('../docs/screenshots/09_developer_tools.png'),
    );
  });
}
