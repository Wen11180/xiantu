import 'package:flutter/foundation.dart';

enum MovementSourceType {
  passiveWalking,
  activePractice,
}

/// A single atomic movement event consumed by the pure-function CultivationEngine.
/// Every event must have a unique [eventId] to guarantee idempotent processing.
@immutable
class MovementEvent {
  const MovementEvent({
    required this.eventId,
    required this.sourceType,
    required this.steps,
    required this.timestamp,
    this.durationSeconds = 0,
    this.isSimulated = true,
  });

  final String eventId;
  final MovementSourceType sourceType;
  final int steps;
  final int durationSeconds;
  final DateTime timestamp;
  final bool isSimulated;

  /// Calendar date key in local time (YYYY-MM-DD) for daily diminishing returns.
  String get dateKey {
    final String y = timestamp.year.toString().padLeft(4, '0');
    final String m = timestamp.month.toString().padLeft(2, '0');
    final String d = timestamp.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'eventId': eventId,
      'sourceType': sourceType.name,
      'steps': steps,
      'durationSeconds': durationSeconds,
      'timestamp': timestamp.toIso8601String(),
      'isSimulated': isSimulated,
    };
  }

  factory MovementEvent.fromJson(Map<String, dynamic> json) {
    return MovementEvent(
      eventId: json['eventId'] as String,
      sourceType: MovementSourceType.values.firstWhere(
        (MovementSourceType e) => e.name == json['sourceType'],
        orElse: () => MovementSourceType.passiveWalking,
      ),
      steps: (json['steps'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      isSimulated: (json['isSimulated'] as bool?) ?? true,
    );
  }
}
