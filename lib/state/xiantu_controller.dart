import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/assets/art_asset_registry.dart';
import '../core/settings/app_settings.dart';
import '../data/repositories/cultivation_repository.dart';
import '../data/sources/movement_source.dart';
import '../domain/engine/cultivation_engine.dart';
import '../domain/models/cultivator.dart';
import '../domain/models/movement_event.dart';
import '../domain/models/practice_session.dart';
import '../domain/models/realm.dart';

class XiantuController extends ChangeNotifier {
  XiantuController({
    required CultivationRepository repository,
    required MovementSource movementSource,
    required ArtAssetRegistry assetRegistry,
    DateTime Function()? clock,
  })  : _repository = repository,
        _movementSource = movementSource,
        _assetRegistry = assetRegistry,
        _clock = clock ?? DateTime.now;

  final CultivationRepository _repository;
  final MovementSource _movementSource;
  final ArtAssetRegistry _assetRegistry;
  final DateTime Function() _clock;

  CultivatorState _state = CultivatorState.initial();
  AppSettings _settings = const AppSettings();
  ActivePracticeSession _practiceSession = const ActivePracticeSession.idle();
  Timer? _practiceTimer;

  bool _initialized = false;
  RealmId? _activeBreakthroughOverlayRealm;
  bool _isReplayingBreakthrough = false;
  String? _lastFeedbackMessage;
  MovementEvent? _lastSimulatedEvent;

  // Data reliability, recovery & transactional settlement state
  StateLoadStatus _loadStatus = StateLoadStatus.fresh;
  String? _storageWarning;
  String? _persistenceError;
  String? _rawCorruptPayload;
  bool _hasUnsavedState = false;
  String? _pendingSettlementSessionEventId;
  MovementEvent? _pendingSettlementEvent;

  // Serialized async write queue preventing concurrent save races
  Future<void> _saveQueue = Future<void>.value();

  CultivatorState get state => _state;
  AppSettings get settings => _settings;
  ActivePracticeSession get practiceSession => _practiceSession;
  ArtAssetRegistry get assetRegistry => _assetRegistry;
  bool get isInitialized => _initialized;
  bool get isSimulatedSource => _movementSource.isSimulated;
  RealmId? get activeBreakthroughOverlayRealm => _activeBreakthroughOverlayRealm;
  bool get isReplayingBreakthrough => _isReplayingBreakthrough;
  String? get lastFeedbackMessage => _lastFeedbackMessage;
  MovementEvent? get lastSimulatedEvent => _lastSimulatedEvent;

  StateLoadStatus get loadStatus => _loadStatus;
  String? get storageWarning => _storageWarning;
  String? get persistenceError => _persistenceError;
  String? get rawCorruptPayload => _rawCorruptPayload;
  bool get hasUnsavedState => _hasUnsavedState;
  String? get pendingSettlementSessionEventId =>
      _pendingSettlementSessionEventId;
  MovementEvent? get pendingSettlementEvent => _pendingSettlementEvent;
  bool get isCorruptedStorageBlocked =>
      _loadStatus == StateLoadStatus.corruptedRequiresAttention;

  String get todayDateKey {
    final DateTime now = _clock();
    final String y = now.year.toString().padLeft(4, '0');
    final String m = now.month.toString().padLeft(2, '0');
    final String d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  int get todaySteps => _state.stepsForDate(todayDateKey);

  /// Real normalized cultivation resonance [0.0, 1.0] passed into SceneComposer.
  double get cultivationProgress {
    if (_state.realmId == RealmId.mortal) {
      return (_state.cultivation / 100.0).clamp(0.0, 1.0);
    }
    final double extra = ((_state.cultivation - 100.0) / 200.0).clamp(0.0, 0.45);
    return (0.55 + extra).clamp(0.55, 1.0);
  }

  /// Loads persisted state, active practice session, and settings on startup.
  /// Recovers interrupted or unsettled practice sessions in paused mode without
  /// phantom time gains, and cleans up already-settled stale sessions safely.
  Future<void> initialize() async {
    final StateLoadResult loadResult = await _repository.loadCultivatorState();
    _loadStatus = loadResult.status;
    _state = loadResult.state;
    _storageWarning = loadResult.message;
    _rawCorruptPayload = loadResult.rawCorruptPayload;
    _settings = await _repository.loadSettings();

    if (!isCorruptedStorageBlocked) {
      final ActivePracticeSession savedSession =
          await _repository.loadPracticeSession();
      if (savedSession.isActive) {
        final String? eventId = savedSession.sessionEventId;
        if (eventId != null && _state.processedEventIds.contains(eventId)) {
          // Cultivation was already persisted before crash; clean stale session
          // conditionally so we never delete a newer session.
          await _repository.clearPracticeSessionIfMatches(eventId);
          _practiceSession = const ActivePracticeSession.idle();
        } else {
          _practiceSession = savedSession.copyWith(
            status: PracticeSessionStatus.paused,
            recoveredFromCrash: true,
          );
          _lastFeedbackMessage =
              '已恢复上次未结算的主动修炼（已积 ${_practiceSession.accumulatedSteps} 步），可继续或直接收功。';
        }
      }

      if (_state.needsBreakthroughCeremony(RealmId.qiRefining)) {
        _activeBreakthroughOverlayRealm = RealmId.qiRefining;
        _isReplayingBreakthrough = false;
      }
    }

    _initialized = true;
    notifyListeners();
  }

  void dismissStorageWarning() {
    _storageWarning = null;
    notifyListeners();
  }

  /// Explicitly resets corrupted storage ONLY after user confirmation.
  Future<void> acknowledgeCorruptStorageAndReset() async {
    await _repository.clearCultivatorState();
    await _repository.clearPracticeSession();
    _loadStatus = StateLoadStatus.fresh;
    _storageWarning = null;
    _persistenceError = null;
    _rawCorruptPayload = null;
    _hasUnsavedState = false;
    _pendingSettlementSessionEventId = null;
    _pendingSettlementEvent = null;
    _state = CultivatorState.initial();
    _practiceSession = const ActivePracticeSession.idle();
    await _persistCultivatorState(_state);
    notifyListeners();
  }

  /// Retries persisting the latest in-memory state after a transient save failure.
  /// Only after cultivation persistence succeeds will any pending settlement
  /// practice session be conditionally cleared by its exact [sessionEventId].
  Future<bool> retrySave() async {
    final bool saved = await _persistCultivatorState(_state);
    if (saved && _pendingSettlementSessionEventId != null) {
      final String settledId = _pendingSettlementSessionEventId!;
      await _clearPracticeSessionIfMatchesQueued(settledId);
      _pendingSettlementSessionEventId = null;
      _pendingSettlementEvent = null;
      if (_practiceSession.sessionEventId == settledId) {
        _practiceSession = const ActivePracticeSession.idle();
      }
      _lastFeedbackMessage = '修为存档已重试保存成功，待结算修炼会话已安全归档。';
      notifyListeners();
    }
    return saved;
  }

  /// Waits for all queued async saves to finish (useful in tests & shutdown).
  Future<void> flushPendingSaves() => _saveQueue;

  Future<bool> _persistCultivatorState(CultivatorState snapshot) {
    final Completer<bool> completer = Completer<bool>();
    _saveQueue = _saveQueue.then((_) async {
      if (isCorruptedStorageBlocked) {
        completer.complete(false);
        return;
      }
      try {
        await _repository.saveCultivatorState(snapshot);
        _persistenceError = null;
        _hasUnsavedState = false;
        completer.complete(true);
        notifyListeners();
      } catch (e) {
        _persistenceError = '存档保存失败，已保留待结算记录，请点击重试（$e）';
        _hasUnsavedState = true;
        completer.complete(false);
        notifyListeners();
      }
    });
    return completer.future;
  }

  Future<bool> _persistPracticeSession(ActivePracticeSession session) {
    final Completer<bool> completer = Completer<bool>();
    _saveQueue = _saveQueue.then((_) async {
      try {
        if (session.isActive) {
          await _repository.savePracticeSession(session);
        } else {
          await _repository.clearPracticeSession();
        }
        completer.complete(true);
      } catch (e) {
        _persistenceError = '修炼会话暂存失败：$e';
        completer.complete(false);
        notifyListeners();
      }
    });
    return completer.future;
  }

  Future<bool> _clearPracticeSessionIfMatchesQueued(
    String expectedSessionEventId,
  ) {
    final Completer<bool> completer = Completer<bool>();
    _saveQueue = _saveQueue.then((_) async {
      try {
        final bool cleared = await _repository
            .clearPracticeSessionIfMatches(expectedSessionEventId);
        completer.complete(cleared);
      } catch (e) {
        _persistenceError = '修炼会话清理失败：$e';
        completer.complete(false);
        notifyListeners();
      }
    });
    return completer.future;
  }

  Future<void> completeOnboarding({
    required String daoName,
    required CultivatorGender gender,
  }) async {
    final String normalized = daoName.trim().isEmpty ? '青崖行者' : daoName.trim();
    _state = _state.copyWith(
      daoName: normalized,
      gender: gender,
      hasCompletedOnboarding: true,
    );
    notifyListeners();
    await _persistCultivatorState(_state);
  }

  Future<void> setGender(CultivatorGender gender) async {
    if (_state.gender == gender) return;
    _state = _state.copyWith(gender: gender);
    notifyListeners();
    await _persistCultivatorState(_state);
  }

  Future<void> setDaoName(String daoName) async {
    final String normalized = daoName.trim();
    if (normalized.isEmpty || normalized == _state.daoName) return;
    _state = _state.copyWith(daoName: normalized);
    notifyListeners();
    await _persistCultivatorState(_state);
  }

  /// Applies a simulated passive walking event.
  /// Blocked while an active or pending-settlement practice session is open.
  Future<CultivationApplyResult?> recordSimulatedWalking({
    required int steps,
    String? customEventId,
    DateTime? timestampOverride,
  }) async {
    if (isCorruptedStorageBlocked) return null;
    if (_practiceSession.isActive || _pendingSettlementSessionEventId != null) {
      _lastFeedbackMessage = '主动修炼进行中或待结算，日常步数暂不重复计入。';
      notifyListeners();
      return null;
    }

    final MovementEvent event = _movementSource.createPassiveWalkingEvent(
      steps: steps,
      timestamp: timestampOverride ?? _clock(),
      customEventId: customEventId,
    );
    return applyMovementEvent(event);
  }

  Future<CultivationApplyResult?> replayLastEvent() async {
    final MovementEvent? last = _lastSimulatedEvent;
    if (last == null) {
      _lastFeedbackMessage = '暂无可重放的模拟事件。';
      notifyListeners();
      return null;
    }
    return applyMovementEvent(last);
  }

  Future<({CultivationApplyResult result, bool persisted})>
      _applyAndPersistMovementEvent(MovementEvent event) async {
    final CultivationApplyResult result =
        CultivationEngine.applyEvent(_state, event);

    _lastSimulatedEvent = event;
    _state = result.newState;

    if (result.wasDuplicate) {
      _lastFeedbackMessage = '已拦截重复事件（${event.eventId}），修为不重复累计。';
    } else if (!result.applied) {
      _lastFeedbackMessage = '未检测到有效步数，修为无变化。';
    } else {
      final String gained = _formatGain(result.cultivationGained);
      final String modeText =
          event.sourceType == MovementSourceType.activePractice
              ? '主动修炼（×2）'
              : '日常步行';
      _lastFeedbackMessage = '$modeText +${result.stepsApplied} 步，修为 +$gained';

      if (result.triggeredBreakthrough != null) {
        _activeBreakthroughOverlayRealm = result.triggeredBreakthrough!.toRealm;
        _isReplayingBreakthrough = false;
      }
    }

    notifyListeners();
    final bool persisted = await _persistCultivatorState(_state);
    return (result: result, persisted: persisted);
  }

  Future<CultivationApplyResult> applyMovementEvent(MovementEvent event) async {
    final ({CultivationApplyResult result, bool persisted}) outcome =
        await _applyAndPersistMovementEvent(event);
    return outcome.result;
  }

  // --- Active Practice Session (修炼) ---

  Future<void> startPracticeSession() async {
    if (isCorruptedStorageBlocked ||
        _practiceSession.isActive ||
        _pendingSettlementSessionEventId != null) {
      return;
    }
    final DateTime now = _clock();
    _practiceSession = ActivePracticeSession(
      status: PracticeSessionStatus.running,
      elapsedSeconds: 0,
      accumulatedSteps: 0,
      sessionEventId: 'sim_practice_${now.microsecondsSinceEpoch}',
      startedAt: now,
      lastUpdatedAt: now,
    );
    _startTimer();
    _lastFeedbackMessage = '周天运转已启，计时本身不凭空增加修为，步履方引灵气。';
    notifyListeners();
    await _persistPracticeSession(_practiceSession);
  }

  Future<void> pausePracticeSession() async {
    if (!_practiceSession.isRunning) return;
    _practiceTimer?.cancel();
    _practiceSession = _practiceSession.copyWith(
      status: PracticeSessionStatus.paused,
      lastUpdatedAt: _clock(),
    );
    _lastFeedbackMessage = '已暂停修炼，已积步数与修为不会扣除。';
    notifyListeners();
    await _persistPracticeSession(_practiceSession);
  }

  Future<void> resumePracticeSession() async {
    if (!_practiceSession.isPaused) return;
    _practiceSession = _practiceSession.copyWith(
      status: PracticeSessionStatus.running,
      lastUpdatedAt: _clock(),
      recoveredFromCrash: false,
    );
    _startTimer();
    _lastFeedbackMessage = '继续周天运转。';
    notifyListeners();
    await _persistPracticeSession(_practiceSession);
  }

  Future<void> addSimulatedPracticeSteps(int steps) async {
    if (!_practiceSession.isRunning || steps <= 0) return;
    _practiceSession = _practiceSession.copyWith(
      accumulatedSteps: _practiceSession.accumulatedSteps + steps,
      lastUpdatedAt: _clock(),
    );
    notifyListeners();
    await _persistPracticeSession(_practiceSession);
  }

  /// Transactional active-practice settlement (M1.2):
  /// 1. Transitions the session to `settling` while KEEPING it persisted with
  ///    its exact `sessionEventId` and `accumulatedSteps`.
  /// 2. Applies and persists cultivation state.
  /// 3. ONLY IF cultivation persistence succeeds does it conditionally clear the
  ///    persisted practice session by matching `sessionEventId` (so stale
  ///    cleanups can never delete a newer session).
  /// 4. If cultivation persistence fails, keeps the pending session & event
  ///    intact for `retrySave()` or crash-restart idempotent recovery.
  Future<CultivationApplyResult?> finishPracticeSession() async {
    if (!_practiceSession.isActive) return null;
    if (_practiceSession.isSettling) {
      // Already awaiting save retry; route through idempotent retrySave.
      await retrySave();
      return null;
    }

    _practiceTimer?.cancel();
    final ActivePracticeSession completed = _practiceSession;
    final String? sessionId = completed.sessionEventId;

    if (completed.accumulatedSteps <= 0) {
      _practiceSession = const ActivePracticeSession.idle();
      _lastFeedbackMessage = '本次修炼未产生有效步数，修为保持不变。';
      notifyListeners();
      if (sessionId != null) {
        await _clearPracticeSessionIfMatchesQueued(sessionId);
      } else {
        await _persistPracticeSession(const ActivePracticeSession.idle());
      }
      return null;
    }

    // Mark session as settling in memory (do NOT delete persisted session yet).
    final ActivePracticeSession settlingSession = completed.copyWith(
      status: PracticeSessionStatus.settling,
      lastUpdatedAt: _clock(),
    );
    _practiceSession = settlingSession;
    _pendingSettlementSessionEventId = sessionId;

    final MovementEvent event = _movementSource.createActivePracticeEvent(
      steps: completed.accumulatedSteps,
      durationSeconds: completed.elapsedSeconds,
      timestamp: _clock(),
      customEventId: sessionId,
    );
    _pendingSettlementEvent = event;
    notifyListeners();

    final ({CultivationApplyResult result, bool persisted}) outcome =
        await _applyAndPersistMovementEvent(event);

    if (outcome.persisted) {
      if (sessionId != null) {
        await _clearPracticeSessionIfMatchesQueued(sessionId);
      }
      if (_pendingSettlementSessionEventId == sessionId) {
        _pendingSettlementSessionEventId = null;
        _pendingSettlementEvent = null;
      }
      if (_practiceSession.sessionEventId == sessionId) {
        _practiceSession = const ActivePracticeSession.idle();
      }
      notifyListeners();
    } else {
      // Save failed: DO NOT clear persisted session! Keep `settling` session &
      // pending event intact for `retrySave()` or cold-start idempotent recovery.
      _lastFeedbackMessage =
          '修为保存失败，已完整保留本次修炼会话（${completed.accumulatedSteps} 步）与事件编号，请点击重试保存。';
      notifyListeners();
    }

    return outcome.result;
  }

  void _startTimer() {
    _practiceTimer?.cancel();
    _practiceTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_practiceSession.isRunning) return;
      _practiceSession = _practiceSession.copyWith(
        elapsedSeconds: _practiceSession.elapsedSeconds + 1,
        lastUpdatedAt: _clock(),
      );
      if (_practiceSession.elapsedSeconds % 5 == 0) {
        _persistPracticeSession(_practiceSession);
      }
      notifyListeners();
    });
  }

  // --- Breakthrough Ceremony ---

  void replayBreakthroughCeremony(RealmId realmId) {
    if (!_state.hasBrokenThroughTo(realmId)) return;
    _activeBreakthroughOverlayRealm = realmId;
    _isReplayingBreakthrough = true;
    notifyListeners();
  }

  Future<void> completeBreakthroughCeremony() async {
    final RealmId? realm = _activeBreakthroughOverlayRealm;
    _activeBreakthroughOverlayRealm = null;
    final bool wasReplay = _isReplayingBreakthrough;
    _isReplayingBreakthrough = false;

    if (realm != null && !wasReplay) {
      _state = CultivationEngine.confirmBreakthroughCeremony(_state, realm);
      notifyListeners();
      await _persistCultivatorState(_state);
      return;
    }
    notifyListeners();
  }

  // --- Environment, Accessibility & Dev Settings ---

  Future<void> setTimeOfDay(TimeOfDayMode mode) async {
    _settings = _settings.copyWith(timeOfDay: mode);
    notifyListeners();
    await _repository.saveSettings(_settings);
  }

  Future<void> setWeather(WeatherMode mode) async {
    _settings = _settings.copyWith(weather: mode);
    notifyListeners();
    await _repository.saveSettings(_settings);
  }

  Future<void> setReducedMotion(bool value) async {
    _settings = _settings.copyWith(reducedMotion: value);
    notifyListeners();
    await _repository.saveSettings(_settings);
  }

  Future<void> setLowPowerMode(bool value) async {
    _settings = _settings.copyWith(lowPowerMode: value);
    notifyListeners();
    await _repository.saveSettings(_settings);
  }

  Future<void> setAudioMuted(bool value) async {
    _settings = _settings.copyWith(audioMuted: value);
    notifyListeners();
    await _repository.saveSettings(_settings);
  }

  Future<void> setDevDraftPreviewEnabled(bool value) async {
    if (kReleaseMode) return;
    _settings = _settings.copyWith(devDraftPreviewEnabled: value);
    notifyListeners();
    await _repository.saveSettings(_settings);
  }

  Future<void> setShowDevAssetLabels(bool value) async {
    if (kReleaseMode) return;
    _settings = _settings.copyWith(showDevAssetLabels: value);
    notifyListeners();
    await _repository.saveSettings(_settings);
  }

  Future<void> resetDemoProgress({bool keepOnboarding = true}) async {
    _practiceTimer?.cancel();
    _practiceSession = const ActivePracticeSession.idle();
    _pendingSettlementSessionEventId = null;
    _pendingSettlementEvent = null;
    _activeBreakthroughOverlayRealm = null;
    _isReplayingBreakthrough = false;
    _lastSimulatedEvent = null;
    _state = CultivatorState.initial(
      daoName: _state.daoName,
      gender: _state.gender,
      hasCompletedOnboarding: keepOnboarding,
    );
    _lastFeedbackMessage = '已重置演示修为至凡人初阶（0 修为）。';
    notifyListeners();
    await _persistPracticeSession(const ActivePracticeSession.idle());
    await _persistCultivatorState(_state);
  }

  String _formatGain(double value) {
    if ((value - value.roundToDouble()).abs() < 0.0001) {
      return value.round().toString();
    }
    final String fixed = value.toStringAsFixed(2);
    return fixed.endsWith('0') ? value.toStringAsFixed(1) : fixed;
  }

  @override
  void dispose() {
    _practiceTimer?.cancel();
    super.dispose();
  }
}
