import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiantu/core/assets/art_asset_manifest.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/data/repositories/shared_prefs_cultivation_repository.dart';
import 'package:xiantu/data/sources/simulated_movement_source.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/state/xiantu_controller.dart';

void main() {
  group('Persistence, restart recovery, and active session lifecycle', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('restart recovers gender, daoName, progress, and confirmed breakthrough',
        () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final SharedPrefsCultivationRepository repo =
          SharedPrefsCultivationRepository(prefs);

      final XiantuController firstRun = XiantuController(
        repository: repo,
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await firstRun.initialize();
      await firstRun.completeOnboarding(
        daoName: '云溪道人',
        gender: CultivatorGender.female,
      );

      // 2x 1000 passive steps -> Qi Refining breakthrough.
      await firstRun.recordSimulatedWalking(steps: 1000, customEventId: 'w1');
      await firstRun.recordSimulatedWalking(steps: 1000, customEventId: 'w2');
      expect(firstRun.state.realmId, RealmId.qiRefining);
      expect(firstRun.activeBreakthroughOverlayRealm, RealmId.qiRefining);

      // Confirm breakthrough ceremony.
      await firstRun.completeBreakthroughCeremony();
      expect(firstRun.activeBreakthroughOverlayRealm, isNull);
      firstRun.dispose();

      // Simulate cold restart with a fresh controller reading the same SharedPreferences.
      final XiantuController secondRun = XiantuController(
        repository: SharedPrefsCultivationRepository(prefs),
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await secondRun.initialize();

      expect(secondRun.state.hasCompletedOnboarding, isTrue);
      expect(secondRun.state.daoName, '云溪道人');
      expect(secondRun.state.gender, CultivatorGender.female);
      expect(secondRun.state.realmId, RealmId.qiRefining);
      expect(secondRun.state.cultivation, 100.0);
      expect(secondRun.state.processedEventIds, containsAll(<String>['w1', 'w2']));
      // Already confirmed breakthrough must NOT re-trigger on restart.
      expect(secondRun.activeBreakthroughOverlayRealm, isNull);

      // Replaying an earlier event after restart is still idempotent.
      final res = await secondRun.recordSimulatedWalking(
        steps: 1000,
        customEventId: 'w1',
      );
      expect(res?.wasDuplicate, isTrue);
      expect(secondRun.state.cultivation, 100.0);
      secondRun.dispose();
    });

    test(
        'active practice prevents passive double-counting, pause does not deduct, and replay does not change stats',
        () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final XiantuController ctrl = XiantuController(
        repository: SharedPrefsCultivationRepository(prefs),
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await ctrl.initialize();

      ctrl.startPracticeSession();
      expect(ctrl.practiceSession.isRunning, isTrue);

      // Passive walking during active session must be blocked to prevent double counting.
      final blockedPassive = await ctrl.recordSimulatedWalking(steps: 1000);
      expect(blockedPassive, isNull);
      expect(ctrl.state.cultivationScaled, 0);

      // Add active steps, pause, verify no deduction.
      ctrl.addSimulatedPracticeSteps(1000);
      ctrl.pausePracticeSession();
      expect(ctrl.practiceSession.isPaused, isTrue);
      expect(ctrl.practiceSession.accumulatedSteps, 1000);
      expect(ctrl.state.cultivationScaled, 0);

      // Resume and finish -> commits 1000 active steps (x2 = 100 cultivation -> Qi Refining).
      ctrl.resumePracticeSession();
      final finishRes = await ctrl.finishPracticeSession();
      expect(finishRes, isNotNull);
      expect(finishRes!.applied, isTrue);
      expect(ctrl.state.realmId, RealmId.qiRefining);
      expect(ctrl.state.cultivation, 100.0);
      expect(ctrl.activeBreakthroughOverlayRealm, RealmId.qiRefining);

      await ctrl.completeBreakthroughCeremony();
      expect(ctrl.state.cultivation, 100.0);

      // Replay breakthrough ceremony -> must NOT alter stats.
      ctrl.replayBreakthroughCeremony(RealmId.qiRefining);
      expect(ctrl.isReplayingBreakthrough, isTrue);
      await ctrl.completeBreakthroughCeremony();
      expect(ctrl.state.cultivation, 100.0);
      expect(ctrl.state.breakthroughs.length, 1);

      ctrl.dispose();
    });
  });
}
