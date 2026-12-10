import '../../domain/models/movement_event.dart';
import 'movement_source.dart';

/// M1 simulated movement event generator.
/// Produces uniquely identified events marked [isSimulated: true].
class SimulatedMovementSource implements MovementSource {
  SimulatedMovementSource({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  int _sequence = 0;

  @override
  bool get isSimulated => true;

  @override
  MovementEvent createPassiveWalkingEvent({
    required int steps,
    DateTime? timestamp,
    String? customEventId,
  }) {
    final DateTime now = timestamp ?? _clock();
    _sequence += 1;
    final String id = customEventId ??
        'sim_walk_${now.microsecondsSinceEpoch}_$_sequence';
    return MovementEvent(
      eventId: id,
      sourceType: MovementSourceType.passiveWalking,
      steps: steps,
      durationSeconds: 0,
      timestamp: now,
      isSimulated: true,
    );
  }

  @override
  MovementEvent createActivePracticeEvent({
    required int steps,
    required int durationSeconds,
    DateTime? timestamp,
    String? customEventId,
  }) {
    final DateTime now = timestamp ?? _clock();
    _sequence += 1;
    final String id = customEventId ??
        'sim_practice_${now.microsecondsSinceEpoch}_$_sequence';
    return MovementEvent(
      eventId: id,
      sourceType: MovementSourceType.activePractice,
      steps: steps,
      durationSeconds: durationSeconds,
      timestamp: now,
      isSimulated: true,
    );
  }
}
