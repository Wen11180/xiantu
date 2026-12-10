import 'package:flutter/foundation.dart';

import '../../core/settings/app_settings.dart';
import '../../domain/models/cultivator.dart';
import '../../domain/models/practice_session.dart';

enum StateLoadStatus {
  fresh,
  loaded,
  migratedFromV1,
  recoveredFromBackup,
  corruptedRequiresAttention,
}

@immutable
class StateLoadResult {
  const StateLoadResult({
    required this.state,
    required this.status,
    this.message,
    this.rawCorruptPayload,
  });

  final CultivatorState state;
  final StateLoadStatus status;
  final String? message;
  final String? rawCorruptPayload;

  bool get isCorrupted => status == StateLoadStatus.corruptedRequiresAttention;
}

class StorageSaveException implements Exception {
  const StorageSaveException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => 'StorageSaveException: $message';
}

/// Persistence contract for cultivator state, active practice session, and settings.
/// Designed for reliable crash recovery, schema migration, backup restoration,
/// and clean swap to SQLite/Drift in M3+.
abstract class CultivationRepository {
  Future<StateLoadResult> loadCultivatorState();
  Future<void> saveCultivatorState(CultivatorState state);
  Future<void> clearCultivatorState();

  Future<ActivePracticeSession> loadPracticeSession();
  Future<void> savePracticeSession(ActivePracticeSession session);
  Future<void> clearPracticeSession();

  /// Conditionally clears the persisted practice session ONLY if its stored
  /// `sessionEventId` matches [expectedSessionEventId]. Prevents stale async
  /// settlement cleanup from accidentally deleting a newly started session.
  Future<bool> clearPracticeSessionIfMatches(String expectedSessionEventId);

  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);
}

/// Deterministic in-memory repository for unit and widget tests,
/// including fault-injection hooks for save failures and corrupt storage.
class InMemoryCultivationRepository implements CultivationRepository {
  InMemoryCultivationRepository({
    CultivatorState? initialState,
    ActivePracticeSession? initialSession,
    AppSettings? initialSettings,
    this.failOnSave = false,
    this.failOnCultivatorSave = false,
    this.simulatedLoadStatus = StateLoadStatus.loaded,
    this.saveDelay = Duration.zero,
  })  : _state = initialState ?? CultivatorState.initial(),
        _session = initialSession ?? const ActivePracticeSession.idle(),
        _settings = initialSettings ?? const AppSettings();

  CultivatorState _state;
  ActivePracticeSession _session;
  AppSettings _settings;

  bool failOnSave;
  bool failOnCultivatorSave;
  StateLoadStatus simulatedLoadStatus;
  Duration saveDelay;
  int saveCount = 0;

  @override
  Future<StateLoadResult> loadCultivatorState() async {
    return StateLoadResult(
      state: _state,
      status: simulatedLoadStatus,
      message: simulatedLoadStatus == StateLoadStatus.corruptedRequiresAttention
          ? '检测到存档损坏，已保留原始数据，请确认恢复操作。'
          : null,
    );
  }

  @override
  Future<void> saveCultivatorState(CultivatorState state) async {
    if (saveDelay > Duration.zero) {
      await Future<void>.delayed(saveDelay);
    }
    if (failOnSave || failOnCultivatorSave) {
      throw const StorageSaveException('模拟本地存储写入失败');
    }
    saveCount += 1;
    _state = state;
  }

  @override
  Future<void> clearCultivatorState() async {
    _state = CultivatorState.initial();
    simulatedLoadStatus = StateLoadStatus.fresh;
  }

  @override
  Future<ActivePracticeSession> loadPracticeSession() async => _session;

  @override
  Future<void> savePracticeSession(ActivePracticeSession session) async {
    if (failOnSave) {
      throw const StorageSaveException('模拟修炼会话持久化失败');
    }
    _session = session;
  }

  @override
  Future<void> clearPracticeSession() async {
    _session = const ActivePracticeSession.idle();
  }

  @override
  Future<bool> clearPracticeSessionIfMatches(
    String expectedSessionEventId,
  ) async {
    if (_session.sessionEventId != expectedSessionEventId) {
      return false;
    }
    _session = const ActivePracticeSession.idle();
    return true;
  }

  @override
  Future<AppSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
  }
}
