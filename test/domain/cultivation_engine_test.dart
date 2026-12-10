import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/domain/engine/cultivation_engine.dart';
import 'package:xiantu/domain/models/cultivator.dart';
import 'package:xiantu/domain/models/movement_event.dart';
import 'package:xiantu/domain/models/realm.dart';

void main() {
  final DateTime baseDay = DateTime(2026, 12, 10, 9, 0);

  group('CultivationEngine M1 pure-function rules', () {
    test('new cultivator starts at zero cultivation in Mortal realm', () {
      final CultivatorState state = CultivatorState.initial();
      expect(state.realmId, RealmId.mortal);
      expect(state.realm.name, '凡人');
      expect(state.realm.techniqueName, '基础吐纳术');
      expect(state.cultivationScaled, 0);
      expect(state.cultivation, 0.0);
      expect(state.totalSteps, 0);
      expect(state.breakthroughs, isEmpty);
    });

    test('two 1000-step passive walking events reach 100 and enter Qi Refining',
        () {
      CultivatorState state = CultivatorState.initial();

      final CultivationApplyResult r1 = CultivationEngine.applyEvent(
        state,
        MovementEvent(
          eventId: 'evt_1',
          sourceType: MovementSourceType.passiveWalking,
          steps: 1000,
          timestamp: baseDay,
        ),
      );
      expect(r1.applied, isTrue);
      expect(r1.cultivationGained, 50.0);
      expect(r1.newState.realmId, RealmId.mortal);
      expect(r1.triggeredBreakthrough, isNull);

      state = r1.newState;

      final CultivationApplyResult r2 = CultivationEngine.applyEvent(
        state,
        MovementEvent(
          eventId: 'evt_2',
          sourceType: MovementSourceType.passiveWalking,
          steps: 1000,
          timestamp: baseDay.add(const Duration(minutes: 10)),
        ),
      );
      expect(r2.applied, isTrue);
      expect(r2.cultivationGained, 50.0);
      expect(r2.newState.cultivation, 100.0);
      expect(r2.newState.realmId, RealmId.qiRefining);
      expect(r2.newState.realm.techniqueName, '引气诀');
      expect(r2.triggeredBreakthrough, isNotNull);
      expect(r2.triggeredBreakthrough!.toRealm, RealmId.qiRefining);
      expect(r2.newState.breakthroughs.length, 1);
    });

    test('replaying the same eventId is strictly idempotent', () {
      final MovementEvent evt = MovementEvent(
        eventId: 'dup_evt_001',
        sourceType: MovementSourceType.passiveWalking,
        steps: 1000,
        timestamp: baseDay,
      );

      final CultivationApplyResult first =
          CultivationEngine.applyEvent(CultivatorState.initial(), evt);
      final CultivationApplyResult second =
          CultivationEngine.applyEvent(first.newState, evt);

      expect(first.applied, isTrue);
      expect(first.newState.cultivation, 50.0);
      expect(second.applied, isFalse);
      expect(second.wasDuplicate, isTrue);
      expect(second.cultivationGainedScaled, 0);
      expect(second.newState.cultivation, 50.0);
      expect(second.newState.totalSteps, 1000);
    });

    test('zero or negative steps (and timer-only duration) add 0 cultivation',
        () {
      final CultivatorState initial = CultivatorState.initial();

      final CultivationApplyResult timerOnly = CultivationEngine.applyEvent(
        initial,
        MovementEvent(
          eventId: 'timer_only',
          sourceType: MovementSourceType.activePractice,
          steps: 0,
          durationSeconds: 600,
          timestamp: baseDay,
        ),
      );
      expect(timerOnly.applied, isFalse);
      expect(timerOnly.newState.cultivationScaled, 0);

      final CultivationApplyResult negative = CultivationEngine.applyEvent(
        initial,
        MovementEvent(
          eventId: 'neg_steps',
          sourceType: MovementSourceType.passiveWalking,
          steps: -500,
          timestamp: baseDay,
        ),
      );
      expect(negative.applied, isFalse);
      expect(negative.newState.cultivationScaled, 0);
      expect(negative.newState.totalSteps, 0);
    });

    test('active practice applies 2x multiplier', () {
      final CultivationApplyResult res = CultivationEngine.applyEvent(
        CultivatorState.initial(),
        MovementEvent(
          eventId: 'active_1000',
          sourceType: MovementSourceType.activePractice,
          steps: 1000,
          durationSeconds: 420,
          timestamp: baseDay,
        ),
      );
      expect(res.applied, isTrue);
      expect(res.cultivationGained, 100.0);
      expect(res.newState.realmId, RealmId.qiRefining);
      expect(res.triggeredBreakthrough, isNotNull);
    });

    test('cross-realm threshold splitting carries overflow at 1.15x Qi efficiency',
        () {
      // Reach 80 cultivation in Mortal first (1600 passive steps).
      final CultivationApplyResult prep = CultivationEngine.applyEvent(
        CultivatorState.initial(),
        MovementEvent(
          eventId: 'prep_1600',
          sourceType: MovementSourceType.passiveWalking,
          steps: 1600,
          timestamp: baseDay,
        ),
      );
      expect(prep.newState.cultivation, 80.0);
      expect(prep.newState.realmId, RealmId.mortal);

      // Next 1000 passive steps: 400 steps reach 100 (+20), remaining 600 steps
      // apply Qi Refining 1.15x => 600 * 0.05 * 1.15 = 34.5 => total 134.5.
      final CultivationApplyResult cross = CultivationEngine.applyEvent(
        prep.newState,
        MovementEvent(
          eventId: 'cross_1000',
          sourceType: MovementSourceType.passiveWalking,
          steps: 1000,
          timestamp: baseDay.add(const Duration(minutes: 5)),
        ),
      );
      expect(cross.newState.realmId, RealmId.qiRefining);
      expect(cross.triggeredBreakthrough, isNotNull);
      expect(cross.newState.cultivation, closeTo(134.5, 1e-6));
    });

    test('daily 8000-step diminishing returns splits across threshold accurately',
        () {
      // First 7500 steps in Qi Refining (already broken through so rate is 1.15x).
      CultivatorState state = CultivatorState.initial().copyWith(
        realmId: RealmId.qiRefining,
        cultivationScaled: 100 * kCultivationPrecisionScale,
        dailyStepsByDate: <String, int>{'2026-12-10': 7500},
      );

      // Add 1000 passive steps: 500 normal (500 * 0.05 * 1.15 = 28.75) +
      // 500 diminished (500 * 0.05 * 0.45 * 1.15 = 12.9375) = 41.6875.
      final CultivationApplyResult res = CultivationEngine.applyEvent(
        state,
        MovementEvent(
          eventId: 'daily_split',
          sourceType: MovementSourceType.passiveWalking,
          steps: 1000,
          timestamp: baseDay,
        ),
      );

      expect(res.normalStepsApplied, 500);
      expect(res.diminishedStepsApplied, 500);
      expect(res.cultivationGained, closeTo(41.6875, 1e-6));
      expect(res.newState.cultivation, closeTo(141.6875, 1e-6));
    });

    test('combined daily 8000-step and Mortal->Qi cross-threshold split', () {
      // Mortal with 80 cultivation and 7800 steps already logged today.
      final CultivatorState state = CultivatorState.initial().copyWith(
        cultivationScaled: 80 * kCultivationPrecisionScale,
        dailyStepsByDate: <String, int>{'2026-12-10': 7800},
      );

      // 1000 passive steps:
      // - 200 normal steps => 200 * 0.05 = 10.0 (total 90.0, still Mortal)
      // - 800 diminished steps => mortal value = 800 * 0.0225 = 18.0
      //   needs 10.0 to reach 100.0 (breakthrough), leftover 8.0 * 1.15 = 9.2
      // - Final cultivation = 109.2, realm = Qi Refining.
      final CultivationApplyResult res = CultivationEngine.applyEvent(
        state,
        MovementEvent(
          eventId: 'double_split',
          sourceType: MovementSourceType.passiveWalking,
          steps: 1000,
          timestamp: baseDay,
        ),
      );
      expect(res.normalStepsApplied, 200);
      expect(res.diminishedStepsApplied, 800);
      expect(res.newState.realmId, RealmId.qiRefining);
      expect(res.triggeredBreakthrough, isNotNull);
      expect(res.newState.cultivation, closeTo(109.2, 1e-6));
    });

    test('M1 demo stops at Qi Refining and never breaks into Foundation', () {
      CultivatorState state = CultivatorState.initial();
      final CultivationApplyResult huge = CultivationEngine.applyEvent(
        state,
        MovementEvent(
          eventId: 'huge_walk',
          sourceType: MovementSourceType.activePractice,
          steps: 50000,
          timestamp: baseDay,
        ),
      );
      expect(huge.newState.realmId, RealmId.qiRefining);
      expect(huge.newState.breakthroughs.length, 1);
      expect(huge.newState.breakthroughs.first.toRealm, RealmId.qiRefining);
    });
  });
}
