import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiantu/core/assets/art_asset_manifest.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/data/repositories/cultivation_repository.dart';
import 'package:xiantu/data/repositories/shared_prefs_cultivation_repository.dart';
import 'package:xiantu/data/sources/simulated_movement_source.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/realm.dart';
import 'package:xiantu/state/xiantu_controller.dart';

void main() {
  group('Persistence, crash recovery, backup, migration & concurrency (M1.1)',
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

      firstRun.startPracticeSession();
      final String? originalSessionEventId =
          firstRun.practiceSession.sessionEventId;
      expect(originalSessionEventId, isNotNull);

      firstRun.addSimulatedPracticeSteps(600);
      await firstRun.flushPendingSaves();
      // Simulate sudden process kill (dispose WITHOUT calling finishPracticeSession).
      firstRun.dispose();

      // Cold restart: session must recover in paused state with exact steps & eventId.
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

      // Finish recovered session -> 600 active steps * 0.05 * 2 = 60 cultivation.
      final settlement = await recovered.finishPracticeSession();
      expect(settlement, isNotNull);
      expect(settlement!.applied, isTrue);
      expect(recovered.state.cultivation, 60.0);
      expect(
        recovered.state.processedEventIds,
        contains(originalSessionEventId),
      );
      expect(recovered.practiceSession.isActive, isFalse);

      // Duplicate settlement attempt with same eventId must be rejected idempotently.
      final dup = await recovered.recordSimulatedWalking(
        steps: 600,
        customEventId: originalSessionEventId,
      );
      expect(dup?.wasDuplicate, isTrue);
      expect(recovered.state.cultivation, 60.0);
      recovered.dispose();
    });

    test('corrupted primary archive automatically recovers from rolling backup',
        () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final SharedPrefsCultivationRepository repo =
          SharedPrefsCultivationRepository(prefs);

      // Save twice so backup slot holds a valid verified snapshot.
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

      // Corrupt primary key while leaving backup intact.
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
      // Backup holds state right before the final write (50 cultivation from e1).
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
      // Raw primary key must NOT have been overwritten silently!
      expect(
        prefs.getString(SharedPrefsCultivationRepository.primaryStateKeyV2),
        badPrimary,
      );

      // Only after explicit user confirmation does reset clear and recreate storage.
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
      ).copyWith(cultivationScaled: 75 * kCultivationPrecisionScale, totalSteps: 1500);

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

      // Fire 5 concurrent walking updates without awaiting between them.
      await Future.wait(<Future<dynamic>>[
        ctrl.recordSimulatedWalking(steps: 200, customEventId: 'c1'),
        ctrl.recordSimulatedWalking(steps: 200, customEventId: 'c2'),
        ctrl.recordSimulatedWalking(steps: 200, customEventId: 'c3'),
        ctrl.recordSimulatedWalking(steps: 200, customEventId: 'c4'),
        ctrl.recordSimulatedWalking(steps: 200, customEventId: 'c5'),
      ]);
      await ctrl.flushPendingSaves();

      // 5 * 200 = 1000 steps = 50 cultivation, persisted in strict order.
      expect(ctrl.state.totalSteps, 1000);
      expect(ctrl.state.cultivation, 50.0);
      final StateLoadResult persisted = await repo.loadCultivatorState();
      expect(persisted.state.totalSteps, 1000);
      expect(persisted.state.cultivation, 50.0);

      // Inject save failure and verify explicit error & retry recovery.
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

      // Day 1: 9000 steps -> enters Qi Refining & hits 8000-step attenuation.
      await ctrl.recordSimulatedWalking(steps: 9000, customEventId: 'day1_e1');
      expect(ctrl.todaySteps, 9000);
      final double endOfDay1Cultivation = ctrl.state.cultivation;

      // Cross midnight to Day 2: todaySteps resets to 0, full 1.15x rate restored.
      fakeNow = DateTime(2026, 6, 2, 8, 30);
      expect(ctrl.todaySteps, 0);

      await ctrl.recordSimulatedWalking(steps: 1000, customEventId: 'day2_e1');
      expect(ctrl.todaySteps, 1000);
      // Qi Refining 1000 full-rate passive steps = 50 * 1.15 = 57.5
      expect(ctrl.state.cultivation - endOfDay1Cultivation, closeTo(57.5, 1e-6));
      ctrl.dispose();
    });
  });
}
