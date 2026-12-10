import 'package:flutter/foundation.dart';

enum PracticeSessionStatus {
  idle,
  running,
  paused,
  settling,
}

/// Persistent active practice session state.
/// Persisted across app restarts so an abnormal exit or cultivation save failure
/// never loses accumulated steps and always settles idempotently using the exact
/// [sessionEventId].
@immutable
class ActivePracticeSession {
  const ActivePracticeSession({
    required this.status,
    required this.elapsedSeconds,
    required this.accumulatedSteps,
    required this.sessionEventId,
    this.startedAt,
    this.lastUpdatedAt,
    this.recoveredFromCrash = false,
  });

  const ActivePracticeSession.idle()
      : status = PracticeSessionStatus.idle,
        elapsedSeconds = 0,
        accumulatedSteps = 0,
        sessionEventId = null,
        startedAt = null,
        lastUpdatedAt = null,
        recoveredFromCrash = false;

  final PracticeSessionStatus status;
  final int elapsedSeconds;
  final int accumulatedSteps;
  final String? sessionEventId;
  final DateTime? startedAt;
  final DateTime? lastUpdatedAt;
  final bool recoveredFromCrash;

  bool get isActive => status != PracticeSessionStatus.idle;
  bool get isRunning => status == PracticeSessionStatus.running;
  bool get isPaused => status == PracticeSessionStatus.paused;
  bool get isSettling => status == PracticeSessionStatus.settling;

  ActivePracticeSession copyWith({
    PracticeSessionStatus? status,
    int? elapsedSeconds,
    int? accumulatedSteps,
    String? sessionEventId,
    DateTime? startedAt,
    DateTime? lastUpdatedAt,
    bool? recoveredFromCrash,
  }) {
    return ActivePracticeSession(
      status: status ?? this.status,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      accumulatedSteps: accumulatedSteps ?? this.accumulatedSteps,
      sessionEventId: sessionEventId ?? this.sessionEventId,
      startedAt: startedAt ?? this.startedAt,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      recoveredFromCrash: recoveredFromCrash ?? this.recoveredFromCrash,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'schemaVersion': 1,
      'status': status.name,
      'elapsedSeconds': elapsedSeconds,
      'accumulatedSteps': accumulatedSteps,
      'sessionEventId': sessionEventId,
      'startedAt': startedAt?.toIso8601String(),
      'lastUpdatedAt': lastUpdatedAt?.toIso8601String(),
    };
  }

  factory ActivePracticeSession.fromJson(Map<String, dynamic> json) {
    final PracticeSessionStatus parsedStatus =
        PracticeSessionStatus.values.firstWhere(
      (PracticeSessionStatus s) => s.name == json['status'],
      orElse: () => PracticeSessionStatus.idle,
    );
    final String? eventId = json['sessionEventId'] as String?;
    if (parsedStatus == PracticeSessionStatus.idle ||
        eventId == null ||
        eventId.trim().isEmpty) {
      return const ActivePracticeSession.idle();
    }
    return ActivePracticeSession(
      status: parsedStatus,
      elapsedSeconds:
          ((json['elapsedSeconds'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      accumulatedSteps:
          ((json['accumulatedSteps'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      sessionEventId: eventId.trim(),
      startedAt: DateTime.tryParse(json['startedAt'] as String? ?? ''),
      lastUpdatedAt: DateTime.tryParse(json['lastUpdatedAt'] as String? ?? ''),
    );
  }
}
