import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiantu/core/assets/art_asset_manifest.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/data/repositories/cultivation_repository.dart';
import 'package:xiantu/data/repositories/shared_prefs_cultivation_repository.dart';
import 'package:xiantu/data/sources/simulated_movement_source.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/practice_session.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/state/xiantu_controller.dart';

void main() {
  group('Persistence, crash recovery, backup, migration & transactions (M1.2)',
      () {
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

      await firstRun.recordSimulatedWalking(steps: 1000, customEventId: 'w1');
      await firstRun.recordSimulatedWalking(steps: 1000, customEventId: 'w2');
      expect(firstRun.state.realmId, RealmId.qiRefining);
      expect(firstRun.activeBreakthroughOverlayRealm, RealmId.qiRefining);

      await firstRun.completeBreakthroughCeremony();
      await firstRun.flushPendingSaves();
      firstRun.dispose();

      final XiantuController secondRun = XiantuController(
        repository: SharedPrefsCultivationRepository(prefs),
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await secondRun.initialize();

      expect(secondRun.loadStatus, StateLoadStatus.loaded);
      expect(secondRun.state.hasCompletedOnboarding, isTrue);
      expect(secondRun.state.daoName, '云溪道人');
      expect(secondRun.state.gender, CultivatorGender.female);
      expect(secondRun.state.realmId, RealmId.qiRefining);
      expect(secondRun.state.cultivation, 100.0);
      expect(secondRun.state.processedEventIds, containsAll(<String>['w1', 'w2']));
      expect(secondRun.activeBreakthroughOverlayRealm, isNull);

      final res = await secondRun.recordSimulatedWalking(
        steps: 1000,
        customEventId: 'w1',
      );
      expect(res?.wasDuplicate, isTrue);
      expect(secondRun.state.cultivation, 100.0);
      secondRun.dispose();
    });

    test(
        'abnormal exit during active practice recovers session in paused state and settles idempotently',
        () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final XiantuController firstRun = XiantuController(
        repository: SharedPrefsCultivationRepository(prefs),
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await firstRun.initialize();

      await firstRun.startPracticeSession();
      final String? originalSessionEventId =
          firstRun.practiceSession.sessionEventId;
      expect(originalSessionEventId, isNotNull);

      await firstRun.addSimulatedPracticeSteps(600);
      await firstRun.flushPendingSaves();
      firstRun.dispose();

      final XiantuController recovered = XiantuController(
        repository: SharedPrefsCultivationRepository(prefs),
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await recovered.initialize();

      expect(recovered.practiceSession.isPaused, isTrue);
      expect(recovered.practiceSession.recoveredFromCrash, isTrue);
      expect(recovered.practiceSession.accumulatedSteps, 600);
      expect(recovered.practiceSession.sessionEventId, originalSessionEventId);

      final settlement = await recovered.finishPracticeSession();
      expect(settlement, isNotNull);
      expect(settlement!.applied, isTrue);
      expect(recovered.state.cultivation, 60.0);
      expect(
        recovered.state.processedEventIds,
        contains(originalSessionEventId),
      );
      expect(recovered.practiceSession.isActive, isFalse);

      final dup = await recovered.recordSimulatedWalking(
        steps: 600,
        customEventId: originalSessionEventId,
      );
      expect(dup?.wasDuplicate, isTrue);
      expect(recovered.state.cultivation, 60.0);
      recovered.dispose();
    });

    test(
        'M1.2 transaction fault injection: cultivation save failure keeps practice session persisted until retrySave succeeds',
        () async {
      final InMemoryCultivationRepository repo =
          InMemoryCultivationRepository();
      final XiantuController ctrl = XiantuController(
        repository: repo,
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await ctrl.initialize();

      await ctrl.startPracticeSession();
      final String sessionId = ctrl.practiceSession.sessionEventId!;
      await ctrl.addSimulatedPracticeSteps(500);

      // Inject failure ONLY on cultivator state persistence during finishPracticeSession.
      repo.failOnCultivatorSave = true;
      await ctrl.finishPracticeSession();
      await ctrl.flushPendingSaves();

      // CRITICAL: persisted session MUST STILL EXIST in storage with exact eventId & steps!
      final ActivePracticeSession stillPersisted =
          await repo.loadPracticeSession();
      expect(stillPersisted.isActive, isTrue);
      expect(stillPersisted.sessionEventId, sessionId);
      expect(stillPersisted.accumulatedSteps, 500);
      expect(ctrl.practiceSession.isSettling, isTrue);
      expect(ctrl.pendingSettlementSessionEventId, sessionId);
      expect(ctrl.hasUnsavedState, isTrue);

      // Clearing fault and calling retrySave persists cultivation AND then clears session.
      repo.failOnCultivatorSave = false;
      final bool retried = await ctrl.retrySave();
      expect(retried, isTrue);
      expect(ctrl.hasUnsavedState, isFalse);
      expect(ctrl.pendingSettlementSessionEventId, isNull);
      expect(ctrl.practiceSession.isActive, isFalse);

      final ActivePracticeSession afterRetry = await repo.loadPracticeSession();
      expect(afterRetry.isActive, isFalse);
      final StateLoadResult savedState = await repo.loadCultivatorState();
      expect(savedState.state.cultivation, 50.0);
      expect(savedState.state.processedEventIds, contains(sessionId));
      ctrl.dispose();
    });

    test(
        'M1.2 transaction fault injection: save failure -> forced kill -> cold start recovers & settles idempotently',
        () async {
      final InMemoryCultivationRepository repo =
          InMemoryCultivationRepository();
      final XiantuController crashedCtrl = XiantuController(
        repository: repo,
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await crashedCtrl.initialize();

      await crashedCtrl.startPracticeSession();
      final String sessionId = crashedCtrl.practiceSession.sessionEventId!;
      await crashedCtrl.addSimulatedPracticeSteps(800);

      // Fail cultivation save, then immediately force-kill (dispose) without retrySave.
      repo.failOnCultivatorSave = true;
      await crashedCtrl.finishPracticeSession();
      await crashedCtrl.flushPendingSaves();
      crashedCtrl.dispose();

      // Storage recovers; cold-start a brand-new controller against the same repository.
      repo.failOnCultivatorSave = false;
      final XiantuController coldStart = XiantuController(
        repository: repo,
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await coldStart.initialize();

      // Cultivation was not saved before crash, so session MUST recover with 800 steps & same eventId.
      expect(coldStart.state.cultivation, 0.0);
      expect(coldStart.practiceSession.isPaused, isTrue);
      expect(coldStart.practiceSession.recoveredFromCrash, isTrue);
      expect(coldStart.practiceSession.accumulatedSteps, 800);
      expect(coldStart.practiceSession.sessionEventId, sessionId);

      // Settle recovered session -> 800 active steps * 0.05 * 2 = 80 cultivation.
      final res = await coldStart.finishPracticeSession();
      expect(res?.applied, isTrue);
      expect(coldStart.state.cultivation, 80.0);
      expect((await repo.loadPracticeSession()).isActive, isFalse);

      // Attempting duplicate settlement with the same sessionId must be rejected.
      final dup = await coldStart.recordSimulatedWalking(
        steps: 800,
        customEventId: sessionId,
      );
      expect(dup?.wasDuplicate, isTrue);
      expect(coldStart.state.cultivation, 80.0);
      coldStart.dispose();
    });

    test(
        'M1.2 stale session cleanup cannot delete a newly started session with a different eventId',
        () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final SharedPrefsCultivationRepository repo =
          SharedPrefsCultivationRepository(prefs);

      final ActivePracticeSession newSession = ActivePracticeSession(
        status: PracticeSessionStatus.running,
        elapsedSeconds: 12,
        accumulatedSteps: 250,
        sessionEventId: 'sim_practice_NEW_SESSION',
        startedAt: DateTime(2026, 6, 1, 9, 0),
        lastUpdatedAt: DateTime(2026, 6, 1, 9, 0, 12),
      );
      await repo.savePracticeSession(newSession);

      // Stale cleanup for an older session ID must return false and leave newSession intact.
      final bool deletedOld =
          await repo.clearPracticeSessionIfMatches('sim_practice_OLD_SESSION');
      expect(deletedOld, isFalse);

      final ActivePracticeSession loaded = await repo.loadPracticeSession();
      expect(loaded.isActive, isTrue);
      expect(loaded.sessionEventId, 'sim_practice_NEW_SESSION');
      expect(loaded.accumulatedSteps, 250);

      // Matching session ID cleans up properly.
      final bool deletedNew =
          await repo.clearPracticeSessionIfMatches('sim_practice_NEW_SESSION');
      expect(deletedNew, isTrue);
      expect((await repo.loadPracticeSession()).isActive, isFalse);
    });

    test('corrupted primary archive automatically recovers from rolling backup',
        () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final SharedPrefsCultivationRepository repo =
          SharedPrefsCultivationRepository(prefs);

      final XiantuController ctrl = XiantuController(
        repository: repo,
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await ctrl.initialize();
      await ctrl.recordSimulatedWalking(steps: 1000, customEventId: 'e1');
      await ctrl.recordSimulatedWalking(steps: 500, customEventId: 'e2');
      await ctrl.flushPendingSaves();
      ctrl.dispose();

      await prefs.setString(
        SharedPrefsCultivationRepository.primaryStateKeyV2,
        '{"version":2,"sha256":"deadbeef","payload":"corrupted"}',
      );

      final XiantuController restarted = XiantuController(
        repository: SharedPrefsCultivationRepository(prefs),
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await restarted.initialize();

      expect(restarted.loadStatus, StateLoadStatus.recoveredFromBackup);
      expect(restarted.isCorruptedStorageBlocked, isFalse);
      expect(restarted.storageWarning, isNotNull);
      expect(restarted.state.cultivation, 50.0);
      restarted.dispose();
    });

    test(
        'double-corrupt archive NEVER silently zeroes user cultivation and preserves raw payload until explicit reset',
        () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      const String badPrimary = '{corrupt_primary_json';
      await prefs.setString(
        SharedPrefsCultivationRepository.primaryStateKeyV2,
        badPrimary,
      );
      await prefs.setString(
        SharedPrefsCultivationRepository.backupStateKeyV2,
        '{corrupt_backup_json',
      );

      final XiantuController ctrl = XiantuController(
        repository: SharedPrefsCultivationRepository(prefs),
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await ctrl.initialize();

      expect(ctrl.loadStatus, StateLoadStatus.corruptedRequiresAttention);
      expect(ctrl.isCorruptedStorageBlocked, isTrue);
      expect(ctrl.rawCorruptPayload, badPrimary);
      expect(
        prefs.getString(SharedPrefsCultivationRepository.primaryStateKeyV2),
        badPrimary,
      );

      await ctrl.acknowledgeCorruptStorageAndReset();
      await ctrl.flushPendingSaves();
      expect(ctrl.isCorruptedStorageBlocked, isFalse);
      expect(ctrl.loadStatus, StateLoadStatus.fresh);
      ctrl.dispose();
    });

    test('migrates legacy v1 archive seamlessly into checksum-protected v2',
        () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final CultivatorState legacyState = CultivatorState.initial(
        daoName: '古风旧友',
        gender: CultivatorGender.female,
        hasCompletedOnboarding: true,
      ).copyWith(
        cultivationScaled: 75 * kCultivationPrecisionScale,
        totalSteps: 1500,
      );

      await prefs.setString(
        SharedPrefsCultivationRepository.legacyStateKeyV1,
        jsonEncode(legacyState.toJson()),
      );

      final XiantuController ctrl = XiantuController(
        repository: SharedPrefsCultivationRepository(prefs),
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await ctrl.initialize();

      expect(ctrl.loadStatus, StateLoadStatus.migratedFromV1);
      expect(ctrl.state.daoName, '古风旧友');
      expect(ctrl.state.cultivation, 75.0);
      expect(
        prefs.getString(SharedPrefsCultivationRepository.legacyStateKeyV1),
        isNull,
      );
      expect(
        prefs.getString(SharedPrefsCultivationRepository.primaryStateKeyV2),
        isNotNull,
      );
      ctrl.dispose();
    });

    test('concurrent rapid saves serialize cleanly and save failure supports retry',
        () async {
      final InMemoryCultivationRepository repo =
          InMemoryCultivationRepository();
      final XiantuController ctrl = XiantuController(
        repository: repo,
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
      );
      await ctrl.initialize();

      await Future.wait(<Future<dynamic>>[
        ctrl.recordSimulatedWalking(steps: 200, customEventId: 'c1'),
        ctrl.recordSimulatedWalking(steps: 200, customEventId: 'c2'),
        ctrl.recordSimulatedWalking(steps: 200, customEventId: 'c3'),
        ctrl.recordSimulatedWalking(steps: 200, customEventId: 'c4'),
        ctrl.recordSimulatedWalking(steps: 200, customEventId: 'c5'),
      ]);
      await ctrl.flushPendingSaves();

      expect(ctrl.state.totalSteps, 1000);
      expect(ctrl.state.cultivation, 50.0);
      final StateLoadResult persisted = await repo.loadCultivatorState();
      expect(persisted.state.totalSteps, 1000);
      expect(persisted.state.cultivation, 50.0);

      repo.failOnSave = true;
      await ctrl.recordSimulatedWalking(steps: 400, customEventId: 'c6');
      await ctrl.flushPendingSaves();
      expect(ctrl.hasUnsavedState, isTrue);
      expect(ctrl.persistenceError, isNotNull);

      repo.failOnSave = false;
      final bool retried = await ctrl.retrySave();
      expect(retried, isTrue);
      expect(ctrl.hasUnsavedState, isFalse);
      expect(ctrl.persistenceError, isNull);
      final StateLoadResult afterRetry = await repo.loadCultivatorState();
      expect(afterRetry.state.totalSteps, 1400);
      ctrl.dispose();
    });

    test('cross-day transition resets daily 8000-step attenuation threshold',
        () async {
      DateTime fakeNow = DateTime(2026, 6, 1, 22, 0);
      final XiantuController ctrl = XiantuController(
        repository: InMemoryCultivationRepository(),
        movementSource: SimulatedMovementSource(),
        assetRegistry: ArtAssetRegistry(ArtAssetManifest.empty()),
        clock: () => fakeNow,
      );
      await ctrl.initialize();

      await ctrl.recordSimulatedWalking(steps: 9000, customEventId: 'day1_e1');
      expect(ctrl.todaySteps, 9000);
      final double endOfDay1Cultivation = ctrl.state.cultivation;

      fakeNow = DateTime(2026, 6, 2, 8, 30);
      expect(ctrl.todaySteps, 0);

      await ctrl.recordSimulatedWalking(steps: 1000, customEventId: 'day2_e1');
      expect(ctrl.todaySteps, 1000);
      expect(ctrl.state.cultivation - endOfDay1Cultivation, closeTo(57.5, 1e-6));
      ctrl.dispose();
    });
  });
}
