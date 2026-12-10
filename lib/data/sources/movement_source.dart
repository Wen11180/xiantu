import '../../domain/models/movement_event.dart';

/// Abstraction for movement event sources.
/// M1 uses [SimulatedMovementSource]; M3 will introduce platform HealthKit /
/// Health Connect implementations behind this same contract.
abstract class MovementSource {
  bool get isSimulated;

  MovementEvent createPassiveWalkingEvent({
    required int steps,
    DateTime? timestamp,
    String? customEventId,
  });

  MovementEvent createActivePracticeEvent({
    required int steps,
    required int durationSeconds,
    DateTime? timestamp,
    String? customEventId,
  });
}
