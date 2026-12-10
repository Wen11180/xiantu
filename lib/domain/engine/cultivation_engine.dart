import 'package:flutter/foundation.dart';

import '../models/cultivator.dart';
import '../models/movement_event.dart';
import '../models/realm.dart';

@immutable
class CultivationApplyResult {
  const CultivationApplyResult({
    required this.previousState,
    required this.newState,
    required this.eventId,
    required this.applied,
    required this.wasDuplicate,
    required this.stepsApplied,
    required this.normalStepsApplied,
    required this.diminishedStepsApplied,
    required this.cultivationGainedScaled,
    required this.triggeredBreakthrough,
  });

  final CultivatorState previousState;
  final CultivatorState newState;
  final String eventId;
  final bool applied;
  final bool wasDuplicate;
  final int stepsApplied;
  final int normalStepsApplied;
  final int diminishedStepsApplied;
  final int cultivationGainedScaled;
  final BreakthroughRecord? triggeredBreakthrough;

  double get cultivationGained =>
      cultivationGainedScaled / kCultivationPrecisionScale;
}

/// Pure-function cultivation calculation engine for M1 / V0.2.
///
/// Rules per docs/VERTICAL_SLICE.md:
/// - Mortal breakthrough threshold: 100 cultivation (100 * 10^6 scaled units).
/// - Base rate: 50 cultivation per 1,000 steps (0.05 per step = 50,000 scaled).
/// - Active practice session multiplier: 2x.
/// - Daily diminishing returns: incremental steps beyond 8,000/day * 0.45.
/// - Qi Refining efficiency: 1.15x (Mortal = 1.00x).
/// - Cross-threshold splitting for both the 8,000-step daily cap and the
///   100-cultivation Mortal -> Qi Refining breakthrough with exact overflow carryover.
/// - Event ID idempotency, non-negative enforcement, timer-only adds 0 cultivation.
/// - M1 demo stops at Qi Refining (no breakthrough into Foundation Establishment).
class CultivationEngine {
  const CultivationEngine._();

  /// Base cultivation per step in scaled units: 0.05 * 1,000,000 = 50,000.
  static const int baseScaledPerStep = 50000;

  /// Mortal -> Qi Refining threshold: 100 * 1,000,000 = 100,000,000.
  static const int mortalBreakthroughThresholdScaled =
      100 * kCultivationPrecisionScale;

  /// Daily step threshold before diminishing returns apply.
  static const int dailyDiminishingStepThreshold = 8000;

  /// Diminishing returns multiplier in percent (45 = 0.45x).
  static const int diminishedRatePercent = 45;

  /// Active practice session multiplier.
  static const int activePracticeMultiplier = 2;

  /// Qi Refining efficiency in percent (115 = 1.15x).
  static const int qiRefiningEfficiencyPercent = 115;

  /// Pure function: applies [event] to [state] and returns a new [CultivationApplyResult].
  /// Never mutates [state].
  static CultivationApplyResult applyEvent(
    CultivatorState state,
    MovementEvent event,
  ) {
    final String id = event.eventId.trim();
    if (id.isEmpty) {
      return _noOp(state, event.eventId, wasDuplicate: false);
    }

    // 1. Event ID idempotency: replaying the same event yields zero change.
    if (state.processedEventIds.contains(id)) {
      return _noOp(state, id, wasDuplicate: true);
    }

    // 2. Non-negative enforcement & timer-only guard:
    //    If steps <= 0 (e.g., timer ticked with 0 steps or invalid negative input),
    //    cultivation never increases or decreases.
    if (event.steps <= 0) {
      final Set<String> updatedIds = Set<String>.from(state.processedEventIds)
        ..add(id);
      return CultivationApplyResult(
        previousState: state,
        newState: state.copyWith(processedEventIds: updatedIds),
        eventId: id,
        applied: false,
        wasDuplicate: false,
        stepsApplied: 0,
        normalStepsApplied: 0,
        diminishedStepsApplied: 0,
        cultivationGainedScaled: 0,
        triggeredBreakthrough: null,
      );
    }

    final int modeMultiplier =
        event.sourceType == MovementSourceType.activePractice
            ? activePracticeMultiplier
            : 1;

    final String dateKey = event.dateKey;
    final int previousDailySteps = state.stepsForDate(dateKey);

    // 3. Split steps across the 8,000-step daily diminishing threshold.
    final int remainingBeforeCap =
        (dailyDiminishingStepThreshold - previousDailySteps)
            .clamp(0, dailyDiminishingStepThreshold);
    final int normalSteps =
        event.steps < remainingBeforeCap ? event.steps : remainingBeforeCap;
    final int diminishedSteps = event.steps - normalSteps;

    RealmId currentRealm = state.realmId;
    int currentCultivationScaled = state.cultivationScaled;
    BreakthroughRecord? newBreakthrough;

    void processSegment(int segmentSteps, int dailyRatePercent) {
      if (segmentSteps <= 0) {
        return;
      }

      if (currentRealm == RealmId.mortal) {
        final int mortalPerStepScaled =
            (baseScaledPerStep * modeMultiplier * dailyRatePercent) ~/ 100;
        final int segmentMortalGainScaled = segmentSteps * mortalPerStepScaled;
        final int remainingToThreshold =
            (mortalBreakthroughThresholdScaled - currentCultivationScaled)
                .clamp(0, mortalBreakthroughThresholdScaled);

        if (segmentMortalGainScaled >= remainingToThreshold) {
          // Cross-threshold split: consume exact portion to reach 100 in Mortal,
          // then carry over remaining equivalent value at Qi Refining 1.15x efficiency.
          final int leftoverMortalEquivalentScaled =
              segmentMortalGainScaled - remainingToThreshold;
          final int qiOverflowScaled =
              (leftoverMortalEquivalentScaled * qiRefiningEfficiencyPercent) ~/
                  100;

          currentCultivationScaled =
              mortalBreakthroughThresholdScaled + qiOverflowScaled;
          currentRealm = RealmId.qiRefining;
          newBreakthrough = BreakthroughRecord(
            fromRealm: RealmId.mortal,
            toRealm: RealmId.qiRefining,
            triggeredAt: event.timestamp,
            triggerEventId: id,
            cultivationAtTriggerScaled: mortalBreakthroughThresholdScaled,
          );
        } else {
          currentCultivationScaled += segmentMortalGainScaled;
        }
      } else {
        // Already Qi Refining (M1 stops here; no breakthrough into Foundation).
        final int qiPerStepScaled = (baseScaledPerStep *
                modeMultiplier *
                dailyRatePercent *
                qiRefiningEfficiencyPercent) ~/
            10000;
        currentCultivationScaled += segmentSteps * qiPerStepScaled;
      }
    }

    // Apply normal segment first, then diminished segment.
    processSegment(normalSteps, 100);
    processSegment(diminishedSteps, diminishedRatePercent);

    final int gainedScaled = currentCultivationScaled - state.cultivationScaled;

    final Map<String, int> updatedDaily =
        Map<String, int>.from(state.dailyStepsByDate);
    updatedDaily[dateKey] = previousDailySteps + event.steps;

    final Set<String> updatedEventIds =
        Set<String>.from(state.processedEventIds)..add(id);

    final List<BreakthroughRecord> updatedBreakthroughs =
        List<BreakthroughRecord>.from(state.breakthroughs);
    if (newBreakthrough != null &&
        !state.hasBrokenThroughTo(newBreakthrough!.toRealm)) {
      updatedBreakthroughs.add(newBreakthrough!);
    }

    final int updatedSessions =
        event.sourceType == MovementSourceType.activePractice
            ? state.activeSessionsCompleted + 1
            : state.activeSessionsCompleted;

    final CultivatorState nextState = state.copyWith(
      realmId: currentRealm,
      cultivationScaled: currentCultivationScaled,
      totalSteps: state.totalSteps + event.steps,
      dailyStepsByDate: updatedDaily,
      processedEventIds: updatedEventIds,
      breakthroughs: updatedBreakthroughs,
      activeSessionsCompleted: updatedSessions,
    );

    return CultivationApplyResult(
      previousState: state,
      newState: nextState,
      eventId: id,
      applied: true,
      wasDuplicate: false,
      stepsApplied: event.steps,
      normalStepsApplied: normalSteps,
      diminishedStepsApplied: diminishedSteps,
      cultivationGainedScaled: gainedScaled,
      triggeredBreakthrough: newBreakthrough,
    );
  }

  /// Marks a breakthrough ceremony as viewed/confirmed without altering any stats.
  static CultivatorState confirmBreakthroughCeremony(
    CultivatorState state,
    RealmId realmId,
  ) {
    if (state.confirmedBreakthroughRealms.contains(realmId)) {
      return state;
    }
    final Set<RealmId> confirmed =
        Set<RealmId>.from(state.confirmedBreakthroughRealms)..add(realmId);
    return state.copyWith(confirmedBreakthroughRealms: confirmed);
  }

  static CultivationApplyResult _noOp(
    CultivatorState state,
    String eventId, {
    required bool wasDuplicate,
  }) {
    return CultivationApplyResult(
      previousState: state,
      newState: state,
      eventId: eventId,
      applied: false,
      wasDuplicate: wasDuplicate,
      stepsApplied: 0,
      normalStepsApplied: 0,
      diminishedStepsApplied: 0,
      cultivationGainedScaled: 0,
      triggeredBreakthrough: null,
    );
  }
}
