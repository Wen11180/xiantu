import 'package:flutter/foundation.dart';

import 'realm.dart';

/// Fixed-point scaling factor: 1.000000 cultivation = 1,000,000 scaled units.
/// Guarantees exact integer arithmetic for all M1 multipliers (0.05, 2.0, 0.45, 1.15).
const int kCultivationPrecisionScale = 1000000;

enum CultivatorGender {
  male,
  female,
}

extension CultivatorGenderX on CultivatorGender {
  String get label => this == CultivatorGender.male ? '男修' : '女修';

  String characterAssetId(RealmId realmId) {
    final bool isQi = realmId != RealmId.mortal;
    if (this == CultivatorGender.male) {
      return isQi ? 'male_qi' : 'male_mortal';
    }
    return isQi ? 'female_qi' : 'female_mortal';
  }
}

@immutable
class BreakthroughRecord {
  const BreakthroughRecord({
    required this.fromRealm,
    required this.toRealm,
    required this.triggeredAt,
    required this.triggerEventId,
    required this.cultivationAtTriggerScaled,
  });

  final RealmId fromRealm;
  final RealmId toRealm;
  final DateTime triggeredAt;
  final String triggerEventId;
  final int cultivationAtTriggerScaled;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'fromRealm': fromRealm.name,
      'toRealm': toRealm.name,
      'triggeredAt': triggeredAt.toIso8601String(),
      'triggerEventId': triggerEventId,
      'cultivationAtTriggerScaled': cultivationAtTriggerScaled,
    };
  }

  factory BreakthroughRecord.fromJson(Map<String, dynamic> json) {
    return BreakthroughRecord(
      fromRealm: RealmId.values.firstWhere(
        (RealmId e) => e.name == json['fromRealm'],
        orElse: () => RealmId.mortal,
      ),
      toRealm: RealmId.values.firstWhere(
        (RealmId e) => e.name == json['toRealm'],
        orElse: () => RealmId.qiRefining,
      ),
      triggeredAt: DateTime.tryParse(json['triggeredAt'] as String? ?? '') ??
          DateTime.now(),
      triggerEventId: json['triggerEventId'] as String? ?? '',
      cultivationAtTriggerScaled:
          (json['cultivationAtTriggerScaled'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class CultivatorState {
  const CultivatorState({
    required this.daoName,
    required this.gender,
    required this.realmId,
    required this.cultivationScaled,
    required this.totalSteps,
    required this.dailyStepsByDate,
    required this.processedEventIds,
    required this.breakthroughs,
    required this.confirmedBreakthroughRealms,
    required this.hasCompletedOnboarding,
    required this.activeSessionsCompleted,
  });

  /// Fresh cultivator starts at zero cultivation, Mortal realm, 0 steps.
  factory CultivatorState.initial({
    String daoName = '青崖行者',
    CultivatorGender gender = CultivatorGender.male,
    bool hasCompletedOnboarding = false,
  }) {
    return CultivatorState(
      daoName: daoName,
      gender: gender,
      realmId: RealmId.mortal,
      cultivationScaled: 0,
      totalSteps: 0,
      dailyStepsByDate: const <String, int>{},
      processedEventIds: const <String>{},
      breakthroughs: const <BreakthroughRecord>[],
      confirmedBreakthroughRealms: const <RealmId>{},
      hasCompletedOnboarding: hasCompletedOnboarding,
      activeSessionsCompleted: 0,
    );
  }

  final String daoName;
  final CultivatorGender gender;
  final RealmId realmId;

  /// Fixed-point cultivation value (divided by [kCultivationPrecisionScale]).
  final int cultivationScaled;

  final int totalSteps;
  final Map<String, int> dailyStepsByDate;
  final Set<String> processedEventIds;
  final List<BreakthroughRecord> breakthroughs;

  /// Realms whose breakthrough ceremony has already been shown/confirmed.
  /// Persisted so restarting the app does not re-trigger the ceremony.
  final Set<RealmId> confirmedBreakthroughRealms;

  final bool hasCompletedOnboarding;
  final int activeSessionsCompleted;

  double get cultivation => cultivationScaled / kCultivationPrecisionScale;

  RealmDefinition get realm => RealmCatalog.byId(realmId);

  int stepsForDate(String dateKey) => dailyStepsByDate[dateKey] ?? 0;

  bool hasBrokenThroughTo(RealmId target) {
    return breakthroughs.any((BreakthroughRecord b) => b.toRealm == target);
  }

  bool needsBreakthroughCeremony(RealmId target) {
    return hasBrokenThroughTo(target) &&
        !confirmedBreakthroughRealms.contains(target);
  }

  /// Formatted cultivation string with up to 2 decimal places (trimmed cleanly).
  String get formattedCultivation {
    final double value = cultivation;
    if ((value - value.roundToDouble()).abs() < 0.0001) {
      return value.round().toString();
    }
    final String fixed = value.toStringAsFixed(2);
    return fixed.endsWith('0') ? value.toStringAsFixed(1) : fixed;
  }

  CultivatorState copyWith({
    String? daoName,
    CultivatorGender? gender,
    RealmId? realmId,
    int? cultivationScaled,
    int? totalSteps,
    Map<String, int>? dailyStepsByDate,
    Set<String>? processedEventIds,
    List<BreakthroughRecord>? breakthroughs,
    Set<RealmId>? confirmedBreakthroughRealms,
    bool? hasCompletedOnboarding,
    int? activeSessionsCompleted,
  }) {
    return CultivatorState(
      daoName: daoName ?? this.daoName,
      gender: gender ?? this.gender,
      realmId: realmId ?? this.realmId,
      cultivationScaled: cultivationScaled ?? this.cultivationScaled,
      totalSteps: totalSteps ?? this.totalSteps,
      dailyStepsByDate: dailyStepsByDate ?? this.dailyStepsByDate,
      processedEventIds: processedEventIds ?? this.processedEventIds,
      breakthroughs: breakthroughs ?? this.breakthroughs,
      confirmedBreakthroughRealms:
          confirmedBreakthroughRealms ?? this.confirmedBreakthroughRealms,
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
      activeSessionsCompleted:
          activeSessionsCompleted ?? this.activeSessionsCompleted,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'schemaVersion': 1,
      'daoName': daoName,
      'gender': gender.name,
      'realmId': realmId.name,
      'cultivationScaled': cultivationScaled,
      'totalSteps': totalSteps,
      'dailyStepsByDate': dailyStepsByDate,
      'processedEventIds': processedEventIds.toList(),
      'breakthroughs':
          breakthroughs.map((BreakthroughRecord b) => b.toJson()).toList(),
      'confirmedBreakthroughRealms':
          confirmedBreakthroughRealms.map((RealmId r) => r.name).toList(),
      'hasCompletedOnboarding': hasCompletedOnboarding,
      'activeSessionsCompleted': activeSessionsCompleted,
    };
  }

  factory CultivatorState.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> rawDaily =
        (json['dailyStepsByDate'] as Map<String, dynamic>?) ??
            const <String, dynamic>{};
    final Map<String, int> dailySteps = <String, int>{
      for (final MapEntry<String, dynamic> entry in rawDaily.entries)
        entry.key: (entry.value as num?)?.toInt() ?? 0,
    };

    final List<dynamic> rawEventIds =
        (json['processedEventIds'] as List<dynamic>?) ?? const <dynamic>[];
    final Set<String> eventIds =
        rawEventIds.whereType<String>().toSet();

    final List<dynamic> rawBreakthroughs =
        (json['breakthroughs'] as List<dynamic>?) ?? const <dynamic>[];
    final List<BreakthroughRecord> parsedBreakthroughs = rawBreakthroughs
        .whereType<Map<String, dynamic>>()
        .map(BreakthroughRecord.fromJson)
        .toList();

    final List<dynamic> rawConfirmed =
        (json['confirmedBreakthroughRealms'] as List<dynamic>?) ??
            const <dynamic>[];
    final Set<RealmId> confirmed = rawConfirmed
        .whereType<String>()
        .map(
          (String name) => RealmId.values.firstWhere(
            (RealmId r) => r.name == name,
            orElse: () => RealmId.mortal,
          ),
        )
        .toSet();

    return CultivatorState(
      daoName: (json['daoName'] as String?)?.trim().isNotEmpty == true
          ? (json['daoName'] as String).trim()
          : '青崖行者',
      gender: CultivatorGender.values.firstWhere(
        (CultivatorGender g) => g.name == json['gender'],
        orElse: () => CultivatorGender.male,
      ),
      realmId: RealmId.values.firstWhere(
        (RealmId r) => r.name == json['realmId'],
        orElse: () => RealmId.mortal,
      ),
      cultivationScaled:
          ((json['cultivationScaled'] as num?)?.toInt() ?? 0).clamp(0, 1 << 62),
      totalSteps: ((json['totalSteps'] as num?)?.toInt() ?? 0).clamp(0, 1 << 62),
      dailyStepsByDate: dailySteps,
      processedEventIds: eventIds,
      breakthroughs: parsedBreakthroughs,
      confirmedBreakthroughRealms: confirmed,
      hasCompletedOnboarding:
          (json['hasCompletedOnboarding'] as bool?) ?? false,
      activeSessionsCompleted:
          ((json['activeSessionsCompleted'] as num?)?.toInt() ?? 0)
              .clamp(0, 1 << 30),
    );
  }
}
