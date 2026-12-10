import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/assets/art_asset_registry.dart';
import '../core/settings/app_settings.dart';
import '../data/repositories/cultivation_repository.dart';
import '../data/sources/movement_source.dart';
import '../domain/engine/cultivation_engine.dart';
import '../domain/models/cultivator.dart';
import '../domain/models/movement_event.dart';
import '../domain/models/realm.dart';

enum PracticeSessionStatus {
  idle,
  running,
  paused,
}

@immutable
class ActivePracticeSession {
  const ActivePracticeSession({
    required this.status,
    required this.elapsedSeconds,
    required this.accumulatedSteps,
    required this.sessionEventId,
  });

  const ActivePracticeSession.idle()
      : status = PracticeSessionStatus.idle,
        elapsedSeconds = 0,
        accumulatedSteps = 0,
        sessionEventId = null;

  final PracticeSessionStatus status;
  final int elapsedSeconds;
  final int accumulatedSteps;
  final String? sessionEventId;

  bool get isActive => status != PracticeSessionStatus.idle;
  bool get isRunning => status == PracticeSessionStatus.running;
  bool get isPaused => status == PracticeSessionStatus.paused;

  ActivePracticeSession copyWith({
    PracticeSessionStatus? status,
    int? elapsedSeconds,
    int? accumulatedSteps,
    String? sessionEventId,
  }) {
    return ActivePracticeSession(
      status: status ?? this.status,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      accumulatedSteps: accumulatedSteps ?? this.accumulatedSteps,
      sessionEventId: sessionEventId ?? this.sessionEventId,
    );
  }
}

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

  String get todayDateKey {
    final DateTime now = _clock();
    final String y = now.year.toString().padLeft(4, '0');
    final String m = now.month.toString().padLeft(2, '0');
    final String d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  int get todaySteps => _state.stepsForDate(todayDateKey);

  /// Loads persisted state and settings on startup (supports restart recovery).
  Future<void> initialize() async {
    _state = await _repository.loadCultivatorState();
    _settings = await _repository.loadSettings();

    // If user broke through before closing the app without confirming the ceremony,
    // resume showing it once. Confirmed breakthroughs never re-trigger.
    if (_state.needsBreakthroughCeremony(RealmId.qiRefining)) {
      _activeBreakthroughOverlayRealm = RealmId.qiRefining;
      _isReplayingBreakthrough = false;
    }

    _initialized = true;
    notifyListeners();
  }

  /// Completes initial onboarding & avatar creation (zero cultivation granted).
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
    await _repository.saveCultivatorState(_state);
    notifyListeners();
  }

  Future<void> setGender(CultivatorGender gender) async {
    if (_state.gender == gender) return;
    _state = _state.copyWith(gender: gender);
    await _repository.saveCultivatorState(_state);
    notifyListeners();
  }

  Future<void> setDaoName(String daoName) async {
    final String normalized = daoName.trim();
    if (normalized.isEmpty || normalized == _state.daoName) return;
    _state = _state.copyWith(daoName: normalized);
    await _repository.saveCultivatorState(_state);
    notifyListeners();
  }

  /// Applies a simulated passive walking event.
  /// Blocked while an active practice session is open to prevent double counting.
  Future<CultivationApplyResult?> recordSimulatedWalking({
    required int steps,
    String? customEventId,
  }) async {
    if (_practiceSession.isActive) {
      _lastFeedbackMessage = '主动修炼进行中，日常步数暂不重复计入。';
      notifyListeners();
      return null;
    }

    final MovementEvent event = _movementSource.createPassiveWalkingEvent(
      steps: steps,
      timestamp: _clock(),
      customEventId: customEventId,
    );
    return applyMovementEvent(event);
  }

  /// Replays the most recent movement event with the exact same eventId
  /// to demonstrate idempotency in M1 verification.
  Future<CultivationApplyResult?> replayLastEvent() async {
    final MovementEvent? last = _lastSimulatedEvent;
    if (last == null) {
      _lastFeedbackMessage = '暂无可重放的模拟事件。';
      notifyListeners();
      return null;
    }
    return applyMovementEvent(last);
  }

  /// Core pipeline applying any [MovementEvent] via pure [CultivationEngine].
  Future<CultivationApplyResult> applyMovementEvent(MovementEvent event) async {
    final CultivationApplyResult result =
        CultivationEngine.applyEvent(_state, event);

    _lastSimulatedEvent = event;
    _state = result.newState;
    await _repository.saveCultivatorState(_state);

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
    return result;
  }

  // --- Active Practice Session (修炼) ---

  void startPracticeSession() {
    if (_practiceSession.isActive) return;
    final DateTime now = _clock();
    _practiceSession = ActivePracticeSession(
      status: PracticeSessionStatus.running,
      elapsedSeconds: 0,
      accumulatedSteps: 0,
      sessionEventId: 'sim_practice_${now.microsecondsSinceEpoch}',
    );
    _startTimer();
    _lastFeedbackMessage = '周天运转已启，计时本身不凭空增加修为，步履方引灵气。';
    notifyListeners();
  }

  void pausePracticeSession() {
    if (!_practiceSession.isRunning) return;
    _practiceTimer?.cancel();
    _practiceSession = _practiceSession.copyWith(
      status: PracticeSessionStatus.paused,
    );
    _lastFeedbackMessage = '已暂停修炼，已积步数与修为不会扣除。';
    notifyListeners();
  }

  void resumePracticeSession() {
    if (!_practiceSession.isPaused) return;
    _practiceSession = _practiceSession.copyWith(
      status: PracticeSessionStatus.running,
    );
    _startTimer();
    _lastFeedbackMessage = '继续周天运转。';
    notifyListeners();
  }

  /// Injects simulated steps into the active practice session.
  /// Steps are committed once on session completion (no double-counting).
  void addSimulatedPracticeSteps(int steps) {
    if (!_practiceSession.isRunning || steps <= 0) return;
    _practiceSession = _practiceSession.copyWith(
      accumulatedSteps: _practiceSession.accumulatedSteps + steps,
    );
    notifyListeners();
  }

  /// Finishes the active practice session and commits its accumulated steps
  /// as a single idempotent [MovementEvent] (return qi to Dantian).
  Future<CultivationApplyResult?> finishPracticeSession() async {
    if (!_practiceSession.isActive) return null;
    _practiceTimer?.cancel();
    final ActivePracticeSession completed = _practiceSession;
    _practiceSession = const ActivePracticeSession.idle();

    if (completed.accumulatedSteps <= 0) {
      _lastFeedbackMessage = '本次修炼未产生有效步数，修为保持不变。';
      notifyListeners();
      return null;
    }

    final MovementEvent event = _movementSource.createActivePracticeEvent(
      steps: completed.accumulatedSteps,
      durationSeconds: completed.elapsedSeconds,
      timestamp: _clock(),
      customEventId: completed.sessionEventId,
    );
    return applyMovementEvent(event);
  }

  void _startTimer() {
    _practiceTimer?.cancel();
    _practiceTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_practiceSession.isRunning) return;
      _practiceSession = _practiceSession.copyWith(
        elapsedSeconds: _practiceSession.elapsedSeconds + 1,
      );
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
      await _repository.saveCultivatorState(_state);
    }
    notifyListeners();
  }

  // --- Environment & Accessibility Settings ---

  Future<void> setTimeOfDay(TimeOfDayMode mode) async {
    _settings = _settings.copyWith(timeOfDay: mode);
    await _repository.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> setWeather(WeatherMode mode) async {
    _settings = _settings.copyWith(weather: mode);
    await _repository.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> setReducedMotion(bool value) async {
    _settings = _settings.copyWith(reducedMotion: value);
    await _repository.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> setLowPowerMode(bool value) async {
    _settings = _settings.copyWith(lowPowerMode: value);
    await _repository.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> setAudioMuted(bool value) async {
    _settings = _settings.copyWith(audioMuted: value);
    await _repository.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> setShowPlaceholderBadges(bool value) async {
    _settings = _settings.copyWith(showPlaceholderBadges: value);
    await _repository.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> resetDemoProgress({bool keepOnboarding = true}) async {
    _practiceTimer?.cancel();
    _practiceSession = const ActivePracticeSession.idle();
    _activeBreakthroughOverlayRealm = null;
    _isReplayingBreakthrough = false;
    _lastSimulatedEvent = null;
    _state = CultivatorState.initial(
      daoName: _state.daoName,
      gender: _state.gender,
      hasCompletedOnboarding: keepOnboarding,
    );
    await _repository.saveCultivatorState(_state);
    _lastFeedbackMessage = '已重置演示修为至凡人初阶（0 修为）。';
    notifyListeners();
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
