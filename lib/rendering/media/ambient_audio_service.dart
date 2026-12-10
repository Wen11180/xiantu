import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../../core/assets/art_asset_manifest.dart';
import '../../core/assets/art_asset_registry.dart';
import '../../core/settings/app_settings.dart';

enum MediaPlaybackState {
  unavailablePendingAsset,
  muted,
  pausedByLifecycle,
  pausedByVisibility,
  playing,
  errorFallback,
}

/// Physical playback phase tracked directly against the underlying backend.
enum BackendPlayerPhase {
  idle,
  playing,
  paused,
  disposed,
}

/// Abstract audio playback backend allowing real [AudioplayersBackend] in
/// production and deterministic controllable-delay fake backends in tests.
abstract class AmbientAudioBackend {
  Future<void> setLooping(bool loop);
  Future<void> setVolume(double volume);
  Future<void> playAsset(String assetRelativePath);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

/// Real cross-platform MP3 playback backend powered by `audioplayers`.
class AudioplayersBackend implements AmbientAudioBackend {
  AudioplayersBackend([AudioPlayer? player]) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;

  @override
  Future<void> setLooping(bool loop) {
    return _player.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.stop);
  }

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> playAsset(String assetRelativePath) {
    // `audioplayers` AssetSource expects path relative to `assets/` root.
    final String normalized = assetRelativePath.startsWith('assets/')
        ? assetRelativePath.substring('assets/'.length)
        : assetRelativePath;
    return _player.play(AssetSource(normalized));
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}

/// Serialized latest-intent ambient MP3 coordinator bound to [ArtAssetRegistry]
/// (M1.2 / CODEX-003 / CODEX-003-R1).
///
/// Architectural guarantees (CODEX-003-R1):
/// - **Single serialized side-effect loop**: at most one coroutine invokes
///   [AmbientAudioBackend] at any instant; concurrent setters/rebuilds coalesce
///   into latest-intent reconciliation without overlapping backend calls.
/// - **Strict priority order**:
///   `disposed > unavailable/release-blocked > muted > !appForeground > !pageVisible > active playback`.
/// - **Physical-state consistency**: tracks [BackendPlayerPhase],
///   [_loadedBundlePath], and [_currentVolume] immediately after every backend
///   call and re-checks intent version at every async boundary (including every
///   fade step). Never leaves half-volume or stale playing tracks.
/// - **Safe error & dispose cleanup**: any backend error triggers best-effort
///   `setVolume(0)` + `stop()` and clears loaded state before entering
///   [MediaPlaybackState.errorFallback]; `dispose()` drains cleanly in order
///   without racing active backend calls.
class AmbientAudioCoordinator extends ChangeNotifier {
  AmbientAudioCoordinator({
    required this.assetRegistry,
    AmbientAudioBackend? backend,
    this.defaultVolume = 0.65,
    this.fadeStepInterval = const Duration(milliseconds: 50),
  }) : _backend = backend;

  static const String canonicalAmbientAssetId = 'ambient_audio';
  static const String dawnDraftAudioAssetId = 'ambient_audio_mortal_dawn';
  static const String nightDraftAudioAssetId = 'ambient_audio_mortal_night';

  static const Duration firstPlayFadeIn = Duration(milliseconds: 1200);
  static const Duration muteFadeOut = Duration(milliseconds: 250);
  static const Duration resumeFadeIn = Duration(milliseconds: 600);
  static const Duration hideFadeOut = Duration(milliseconds: 300);
  static const Duration switchHalfFade = Duration(milliseconds: 800);

  final ArtAssetRegistry assetRegistry;
  final double defaultVolume;
  final Duration fadeStepInterval;

  AmbientAudioBackend? _backend;

  // Desired intent fields (synchronous source of truth).
  bool _isMuted = true;
  bool _isAppForeground = true;
  bool _isPageVisible = true;
  bool _allowDevDraftPreview = false;
  TimeOfDayMode _timeOfDay = TimeOfDayMode.dawn;
  bool _isDisposed = false;

  // Physical backend state tracked exclusively inside the serialized loop.
  BackendPlayerPhase _backendPhase = BackendPlayerPhase.idle;
  String? _loadedBundlePath;
  double _currentVolume = 0.0;
  String? _lastError;
  MediaPlaybackState _playbackState =
      MediaPlaybackState.unavailablePendingAsset;

  // Single serialized reconciliation loop controls.
  int _intentVersion = 0;
  bool _dirty = false;
  Future<void>? _reconcileLoop;

  bool get isMuted => _isMuted;
  bool get isAppForeground => _isAppForeground;
  bool get isPageVisible => _isPageVisible;
  TimeOfDayMode get timeOfDay => _timeOfDay;
  String? get activeBundlePath => _loadedBundlePath;
  double get currentVolume => _currentVolume;
  String? get lastError => _lastError;
  BackendPlayerPhase get backendPhase => _backendPhase;
  bool get isDisposed => _isDisposed;
  bool get isReconciling => _reconcileLoop != null;

  /// Explicit dawn/night candidate mapping:
  /// - Production: canonical `ambient_audio` only when `approved` & verified.
  /// - Non-release dev preview: `ambient_audio_mortal_night` for night,
  ///   `ambient_audio_mortal_dawn` for dawn/day/dusk (with fallback to `ambient_audio`).
  String get targetAmbientAssetId {
    if (assetRegistry.isProductionReady(canonicalAmbientAssetId)) {
      return canonicalAmbientAssetId;
    }
    if (_allowDevDraftPreview) {
      final String candidateId = _timeOfDay == TimeOfDayMode.night
          ? nightDraftAudioAssetId
          : dawnDraftAudioAssetId;
      final ResolvedArtAsset candidate = assetRegistry.resolve(
        candidateId,
        allowDevDraftPreview: true,
      );
      if (candidate.shouldRenderAssetFile) {
        return candidateId;
      }
    }
    return canonicalAmbientAssetId;
  }

  ResolvedArtAsset get resolvedAmbientAudio => assetRegistry.resolve(
        targetAmbientAssetId,
        allowDevDraftPreview: _allowDevDraftPreview,
      );

  ResolvedArtAsset resolvedBreakthroughVideo({
    bool allowDevDraftPreview = false,
  }) {
    return assetRegistry.resolve(
      'breakthrough_qi',
      allowDevDraftPreview: allowDevDraftPreview,
    );
  }

  bool get hasApprovedAmbientAudio =>
      assetRegistry.isProductionReady(canonicalAmbientAssetId);

  bool get hasApprovedBreakthroughVideo =>
      assetRegistry.isProductionReady('breakthrough_qi');

  MediaPlaybackState get ambientPlaybackState => _playbackState;

  /// Atomically updates one or more desired playback intents and schedules a
  /// single serialized reconciliation pass.
  Future<void> applyIntent({
    bool? muted,
    bool? appForeground,
    bool? pageVisible,
    bool? allowDevDraftPreview,
    TimeOfDayMode? timeOfDay,
    bool forceReconcile = false,
  }) {
    if (_isDisposed) {
      return _reconcileLoop ?? Future<void>.value();
    }

    bool changed = forceReconcile;
    if (muted != null && _isMuted != muted) {
      _isMuted = muted;
      changed = true;
    }
    if (appForeground != null && _isAppForeground != appForeground) {
      _isAppForeground = appForeground;
      changed = true;
    }
    if (pageVisible != null && _isPageVisible != pageVisible) {
      _isPageVisible = pageVisible;
      changed = true;
    }
    if (allowDevDraftPreview != null &&
        _allowDevDraftPreview != allowDevDraftPreview) {
      _allowDevDraftPreview = allowDevDraftPreview;
      changed = true;
    }
    if (timeOfDay != null && _timeOfDay != timeOfDay) {
      final bool oldIsNight = _timeOfDay == TimeOfDayMode.night;
      final bool newIsNight = timeOfDay == TimeOfDayMode.night;
      _timeOfDay = timeOfDay;
      if (oldIsNight != newIsNight ||
          _playbackState == MediaPlaybackState.unavailablePendingAsset ||
          _playbackState == MediaPlaybackState.errorFallback) {
        changed = true;
      }
    }

    // Even when individual fields appear unchanged, reconcile if still in
    // initial/error state or if volume hasn't settled to desired target.
    //
    // DEVICE-001 fix: this recovery path must NEVER fire while a reconciliation
    // pass is already running. `MainShell.build()` re-submits an identical
    // intent on every rebuild; scheduling again would bump `_intentVersion` and
    // set `_dirty`, making the in-flight fade see `_isSuperseded` and abort.
    // The next pass would then restart the ramp from the current (partial)
    // volume. Measured on the CODEX-003-R1 baseline, a 400ms rebuild storm
    // during the 1200ms first-play fade produced 51 `setVolume` calls instead of
    // the 26 of a single clean ramp, i.e. the 1.2s fade was chopped into
    // repeated preemptions (audible as a stepped/stuttering ramp).
    // Recovery is only meaningful once the loop has gone idle.
    if (!changed &&
        _reconcileLoop == null &&
        (_playbackState == MediaPlaybackState.unavailablePendingAsset ||
            _playbackState == MediaPlaybackState.errorFallback ||
            (_backendPhase == BackendPlayerPhase.playing &&
                !_isMuted &&
                _isAppForeground &&
                _isPageVisible &&
                (_currentVolume - defaultVolume).abs() > 1e-4))) {
      changed = true;
    }

    if (!changed) {
      // Identical intent during an active pass: join it, do not preempt it.
      return _reconcileLoop ?? Future<void>.value();
    }

    return _scheduleReconcile();
  }

  Future<void> setMuted(bool muted) => applyIntent(muted: muted);

  Future<void> setAppForeground(bool foreground) =>
      applyIntent(appForeground: foreground);

  Future<void> setPageVisible(bool visible) =>
      applyIntent(pageVisible: visible);

  Future<void> setAllowDevDraftPreview(bool allow) =>
      applyIntent(allowDevDraftPreview: allow);

  Future<void> setTimeOfDay(TimeOfDayMode mode) =>
      applyIntent(timeOfDay: mode);

  /// Forces a serialized reconciliation pass against the latest intent.
  Future<void> syncPlayback() {
    if (_isDisposed) {
      return _reconcileLoop ?? Future<void>.value();
    }
    return _scheduleReconcile();
  }

  Future<void> _scheduleReconcile() {
    _intentVersion++;
    _dirty = true;
    _reconcileLoop ??= _runReconcileLoop();
    return _reconcileLoop!;
  }

  bool _isSuperseded(int versionAtStart) {
    return _isDisposed || _dirty || _intentVersion != versionAtStart;
  }

  Future<void> _runReconcileLoop() async {
    try {
      while (_dirty || _isDisposed) {
        final int versionAtStart = _intentVersion;
        _dirty = false;

        if (_isDisposed) {
          await _disposeBackendSequentially();
          return;
        }

        await _reconcileOnce(versionAtStart);

        if (_isDisposed) {
          await _disposeBackendSequentially();
          return;
        }
      }
    } finally {
      _reconcileLoop = null;
      // Defensive re-trigger if a new intent or dispose arrived right as the
      // loop exited.
      if (_dirty ||
          (_isDisposed &&
              _backend != null &&
              _backendPhase != BackendPlayerPhase.disposed)) {
        _reconcileLoop = _runReconcileLoop();
      }
    }
  }

  Future<void> _disposeBackendSequentially() async {
    final AmbientAudioBackend? backend = _backend;
    _backend = null;
    if (backend == null || _backendPhase == BackendPlayerPhase.disposed) {
      _backendPhase = BackendPlayerPhase.disposed;
      _loadedBundlePath = null;
      _currentVolume = 0.0;
      return;
    }
    try {
      await backend.setVolume(0.0);
    } catch (_) {}
    _currentVolume = 0.0;
    try {
      await backend.stop();
    } catch (_) {}
    _loadedBundlePath = null;
    try {
      await backend.dispose();
    } catch (_) {}
    _backendPhase = BackendPlayerPhase.disposed;
  }

  Future<void> _safeStopAndClear(AmbientAudioBackend? backend) async {
    if (backend != null && _backendPhase != BackendPlayerPhase.disposed) {
      try {
        await backend.setVolume(0.0);
      } catch (_) {}
      try {
        await backend.stop();
      } catch (_) {}
    }
    _loadedBundlePath = null;
    _currentVolume = 0.0;
    if (_backendPhase != BackendPlayerPhase.disposed) {
      _backendPhase = BackendPlayerPhase.idle;
    }
  }

  /// Interruptible volume ramp that re-checks [_isSuperseded] before and after
  /// every single backend `setVolume` call and delay step.
  Future<bool> _fadeVolume({
    required AmbientAudioBackend player,
    required double from,
    required double to,
    required Duration duration,
    required int versionAtStart,
  }) async {
    if (_isSuperseded(versionAtStart)) {
      return false;
    }
    final int stepMs = fadeStepInterval.inMilliseconds;
    final int steps = (stepMs <= 0 || duration.inMilliseconds <= 0)
        ? 1
        : (duration.inMilliseconds / stepMs).ceil().clamp(1, 24);
    for (int i = 1; i <= steps; i++) {
      if (_isSuperseded(versionAtStart)) {
        return false;
      }
      final double t = i / steps;
      final double v = (from + (to - from) * t).clamp(0.0, 1.0);
      await player.setVolume(v);
      _currentVolume = v;
      if (_isSuperseded(versionAtStart)) {
        return false;
      }
      if (stepMs > 0 && i < steps) {
        await Future<void>.delayed(fadeStepInterval);
        if (_isSuperseded(versionAtStart)) {
          return false;
        }
      }
    }
    return !_isSuperseded(versionAtStart);
  }

  Future<void> _pauseIfPlaying({
    required Duration fadeOutDuration,
    required MediaPlaybackState targetState,
    required int versionAtStart,
  }) async {
    final AmbientAudioBackend? player = _backend;
    if (player != null && _backendPhase != BackendPlayerPhase.disposed) {
      if (_backendPhase == BackendPlayerPhase.playing) {
        if (_currentVolume > 0.0) {
          final bool completed = await _fadeVolume(
            player: player,
            from: _currentVolume,
            to: 0.0,
            duration: fadeOutDuration,
            versionAtStart: versionAtStart,
          );
          if (!completed) return;
        } else {
          await player.setVolume(0.0);
          _currentVolume = 0.0;
          if (_isSuperseded(versionAtStart)) return;
        }
        await player.pause();
        _backendPhase = BackendPlayerPhase.paused;
        if (_isSuperseded(versionAtStart)) return;
      } else if (_currentVolume > 0.0) {
        await player.setVolume(0.0);
        _currentVolume = 0.0;
        if (_isSuperseded(versionAtStart)) return;
      }
    }
    if (!_isSuperseded(versionAtStart)) {
      _setState(targetState);
    }
  }

  Future<void> _reconcileOnce(int versionAtStart) async {
    final ResolvedArtAsset resolved = resolvedAmbientAudio;
    final ArtAssetEntry? entry = resolved.entry;
    final bool playable = resolved.shouldRenderAssetFile &&
        entry != null &&
        entry.type == ArtAssetType.audio;

    try {
      // Priority 1: Pending / release-blocked asset.
      if (!playable) {
        if (_backend != null &&
            (_loadedBundlePath != null ||
                _backendPhase == BackendPlayerPhase.playing ||
                _backendPhase == BackendPlayerPhase.paused)) {
          await _safeStopAndClear(_backend);
        }
        if (!_isSuperseded(versionAtStart)) {
          _setState(MediaPlaybackState.unavailablePendingAsset);
        }
        return;
      }

      // Priority 2: User mute (highest playback-control priority).
      if (_isMuted) {
        await _pauseIfPlaying(
          fadeOutDuration: muteFadeOut,
          targetState: MediaPlaybackState.muted,
          versionAtStart: versionAtStart,
        );
        return;
      }

      // Priority 3: App backgrounded.
      if (!_isAppForeground) {
        await _pauseIfPlaying(
          fadeOutDuration: hideFadeOut,
          targetState: MediaPlaybackState.pausedByLifecycle,
          versionAtStart: versionAtStart,
        );
        return;
      }

      // Priority 4: Page hidden.
      if (!_isPageVisible) {
        await _pauseIfPlaying(
          fadeOutDuration: hideFadeOut,
          targetState: MediaPlaybackState.pausedByVisibility,
          versionAtStart: versionAtStart,
        );
        return;
      }

      // Priority 5: Active playback of target dawn/night track.
      final AmbientAudioBackend player = _backend ??= AudioplayersBackend();
      final String targetPath = entry.bundlePath;

      if (_loadedBundlePath == targetPath &&
          _backendPhase == BackendPlayerPhase.playing) {
        // Already playing the exact target track: never restart, but DO finish
        // ramping volume if a prior fade was interrupted at half-volume.
        if ((_currentVolume - defaultVolume).abs() > 1e-4) {
          final bool ok = await _fadeVolume(
            player: player,
            from: _currentVolume,
            to: defaultVolume,
            duration: resumeFadeIn,
            versionAtStart: versionAtStart,
          );
          if (!ok) return;
        }
        _lastError = null;
        if (!_isSuperseded(versionAtStart)) {
          _setState(MediaPlaybackState.playing);
        }
        return;
      }

      if (_loadedBundlePath == null ||
          _backendPhase == BackendPlayerPhase.idle) {
        // First play (or clean recovery after stop/error): 1200ms fade-in.
        await player.setLooping(true);
        if (_isSuperseded(versionAtStart)) return;
        await player.setVolume(0.0);
        _currentVolume = 0.0;
        if (_isSuperseded(versionAtStart)) return;
        await player.playAsset(targetPath);
        // Record physical player state immediately, even if superseded during load,
        // so the next loop iteration cleanly pauses/stops/switches it.
        _loadedBundlePath = targetPath;
        _backendPhase = BackendPlayerPhase.playing;
        if (_isSuperseded(versionAtStart)) return;
        final bool ok = await _fadeVolume(
          player: player,
          from: 0.0,
          to: defaultVolume,
          duration: firstPlayFadeIn,
          versionAtStart: versionAtStart,
        );
        if (!ok) return;
      } else if (_loadedBundlePath != targetPath) {
        // Dawn <-> Night switch: 800ms fade-out -> stop -> play next -> 800ms fade-in.
        if (_backendPhase == BackendPlayerPhase.playing &&
            _currentVolume > 0.0) {
          final bool okOut = await _fadeVolume(
            player: player,
            from: _currentVolume,
            to: 0.0,
            duration: switchHalfFade,
            versionAtStart: versionAtStart,
          );
          if (!okOut) return;
        }
        await player.stop();
        _loadedBundlePath = null;
        _backendPhase = BackendPlayerPhase.idle;
        _currentVolume = 0.0;
        if (_isSuperseded(versionAtStart)) return;

        await player.setLooping(true);
        if (_isSuperseded(versionAtStart)) return;
        await player.setVolume(0.0);
        _currentVolume = 0.0;
        if (_isSuperseded(versionAtStart)) return;
        await player.playAsset(targetPath);
        _loadedBundlePath = targetPath;
        _backendPhase = BackendPlayerPhase.playing;
        if (_isSuperseded(versionAtStart)) return;
        final bool okIn = await _fadeVolume(
          player: player,
          from: 0.0,
          to: defaultVolume,
          duration: switchHalfFade,
          versionAtStart: versionAtStart,
        );
        if (!okIn) return;
      } else {
        // Resuming the same paused track after mute/hide/background: 600ms fade-in.
        await player.setLooping(true);
        if (_isSuperseded(versionAtStart)) return;
        await player.setVolume(0.0);
        _currentVolume = 0.0;
        if (_isSuperseded(versionAtStart)) return;
        await player.resume();
        _backendPhase = BackendPlayerPhase.playing;
        if (_isSuperseded(versionAtStart)) return;
        final bool ok = await _fadeVolume(
          player: player,
          from: 0.0,
          to: defaultVolume,
          duration: resumeFadeIn,
          versionAtStart: versionAtStart,
        );
        if (!ok) return;
      }

      _lastError = null;
      if (!_isSuperseded(versionAtStart)) {
        _setState(MediaPlaybackState.playing);
      }
    } catch (e) {
      _lastError = e.toString();
      await _safeStopAndClear(_backend);
      if (!_isSuperseded(versionAtStart)) {
        _setState(MediaPlaybackState.errorFallback);
      }
    }
  }

  void _setState(MediaPlaybackState next) {
    if (_playbackState == next) return;
    _playbackState = next;
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Initiates ordered asynchronous disposal of the serialized loop and backend
  /// and returns a Future that completes once teardown finishes.
  Future<void> disposeAsync() {
    if (!_isDisposed) {
      dispose();
    }
    return _reconcileLoop ?? Future<void>.value();
  }

  @override
  void dispose() {
    if (!_isDisposed) {
      _isDisposed = true;
      _intentVersion++;
      _dirty = true;
      _reconcileLoop ??= _runReconcileLoop();
    }
    super.dispose();
  }
}
