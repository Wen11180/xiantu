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

/// Abstract audio playback backend allowing real [AudioplayersBackend] in
/// production and deterministic fake backends in headless unit/widget tests.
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

/// Real ambient MP3 coordinator bound to [ArtAssetRegistry] (M1.2 / CODEX-003).
///
/// Handles:
/// - Explicit dawn/night candidate mapping (`ambient_audio_mortal_dawn` for
///   dawn/day/dusk, `ambient_audio_mortal_night` for night) in non-release dev
///   preview, while preserving canonical `ambient_audio` for approved production.
/// - Smooth fade-in/fade-out transitions per `MOTION-001/audio_spec.md`:
///   - First play: 1200ms fade-in to [defaultVolume] (0.65); rebuild never restarts.
///   - Mute: 250ms fade-out then pause; Unmute: 600ms fade-in.
///   - Hidden / background: 300ms fade-out then pause; Resume: 600ms fade-in.
///   - Dawn/Night switch: 800ms fade-out -> stop -> play next -> 800ms fade-in
///     with generation-token cancellation so rapid switches never overlap tracks.
/// - Safe silent fallback while pending/release-blocked or on playback error.
/// - Completely independent from `reducedMotion` (reduced motion never forces mute).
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
  bool _isMuted = true;
  bool _isAppForeground = true;
  bool _isPageVisible = true;
  bool _allowDevDraftPreview = false;
  TimeOfDayMode _timeOfDay = TimeOfDayMode.dawn;
  String? _loadedBundlePath;
  double _currentVolume = 0.0;
  int _transitionGeneration = 0;
  bool _isDisposed = false;
  String? _lastError;
  MediaPlaybackState _playbackState =
      MediaPlaybackState.unavailablePendingAsset;

  bool get isMuted => _isMuted;
  bool get isAppForeground => _isAppForeground;
  bool get isPageVisible => _isPageVisible;
  TimeOfDayMode get timeOfDay => _timeOfDay;
  String? get activeBundlePath => _loadedBundlePath;
  double get currentVolume => _currentVolume;
  String? get lastError => _lastError;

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

  Future<void> setMuted(bool muted) async {
    if (_isMuted == muted &&
        _playbackState != MediaPlaybackState.unavailablePendingAsset) {
      return;
    }
    _isMuted = muted;
    await syncPlayback();
  }

  Future<void> setAppForeground(bool foreground) async {
    if (_isAppForeground == foreground) return;
    _isAppForeground = foreground;
    await syncPlayback();
  }

  Future<void> setPageVisible(bool visible) async {
    if (_isPageVisible == visible) return;
    _isPageVisible = visible;
    await syncPlayback();
  }

  Future<void> setAllowDevDraftPreview(bool allow) async {
    if (_allowDevDraftPreview == allow) return;
    _allowDevDraftPreview = allow;
    await syncPlayback();
  }

  Future<void> setTimeOfDay(TimeOfDayMode mode) async {
    final bool oldIsNight = _timeOfDay == TimeOfDayMode.night;
    final bool newIsNight = mode == TimeOfDayMode.night;
    _timeOfDay = mode;
    if (oldIsNight != newIsNight ||
        _playbackState == MediaPlaybackState.unavailablePendingAsset) {
      await syncPlayback();
    }
  }

  Future<bool> _fadeVolume({
    required AmbientAudioBackend player,
    required double from,
    required double to,
    required Duration duration,
    required int generation,
  }) async {
    if (_isDisposed || generation != _transitionGeneration) {
      return false;
    }
    final int stepMs = fadeStepInterval.inMilliseconds;
    final int steps = (stepMs <= 0 || duration.inMilliseconds <= 0)
        ? 1
        : (duration.inMilliseconds / stepMs).ceil().clamp(1, 24);
    for (int i = 1; i <= steps; i++) {
      if (_isDisposed || generation != _transitionGeneration) {
        return false;
      }
      final double t = i / steps;
      final double v = (from + (to - from) * t).clamp(0.0, 1.0);
      await player.setVolume(v);
      _currentVolume = v;
      if (stepMs > 0 && i < steps) {
        await Future<void>.delayed(fadeStepInterval);
      }
    }
    return !_isDisposed && generation == _transitionGeneration;
  }

  /// Synchronizes the real audio backend with approval gate, dawn/night mapping,
  /// mute, fade transitions, lifecycle, and visibility state.
  Future<void> syncPlayback() async {
    if (_isDisposed) return;

    final int gen = ++_transitionGeneration;
    final ResolvedArtAsset resolved = resolvedAmbientAudio;
    final ArtAssetEntry? entry = resolved.entry;
    final bool playable = resolved.shouldRenderAssetFile &&
        entry != null &&
        entry.type == ArtAssetType.audio;

    if (!playable) {
      if (_loadedBundlePath != null && _backend != null) {
        try {
          await _backend!.stop();
        } catch (_) {}
        _loadedBundlePath = null;
        _currentVolume = 0.0;
      }
      if (gen == _transitionGeneration) {
        _setState(MediaPlaybackState.unavailablePendingAsset);
      }
      return;
    }

    if (_isMuted) {
      if (_backend != null) {
        try {
          if (_loadedBundlePath != null && _currentVolume > 0.0) {
            final bool ok = await _fadeVolume(
              player: _backend!,
              from: _currentVolume,
              to: 0.0,
              duration: muteFadeOut,
              generation: gen,
            );
            if (!ok) return;
          } else {
            await _backend!.setVolume(0.0);
            _currentVolume = 0.0;
          }
          await _backend!.pause();
        } catch (_) {}
      }
      if (gen == _transitionGeneration) {
        _setState(MediaPlaybackState.muted);
      }
      return;
    }

    if (!_isAppForeground) {
      if (_backend != null && _loadedBundlePath != null) {
        try {
          if (_currentVolume > 0.0) {
            final bool ok = await _fadeVolume(
              player: _backend!,
              from: _currentVolume,
              to: 0.0,
              duration: hideFadeOut,
              generation: gen,
            );
            if (!ok) return;
          }
          await _backend!.pause();
        } catch (_) {}
      }
      if (gen == _transitionGeneration) {
        _setState(MediaPlaybackState.pausedByLifecycle);
      }
      return;
    }

    if (!_isPageVisible) {
      if (_backend != null && _loadedBundlePath != null) {
        try {
          if (_currentVolume > 0.0) {
            final bool ok = await _fadeVolume(
              player: _backend!,
              from: _currentVolume,
              to: 0.0,
              duration: hideFadeOut,
              generation: gen,
            );
            if (!ok) return;
          }
          await _backend!.pause();
        } catch (_) {}
      }
      if (gen == _transitionGeneration) {
        _setState(MediaPlaybackState.pausedByVisibility);
      }
      return;
    }

    // Play or smoothly switch real looping MP3 asset via backend.
    try {
      final AmbientAudioBackend player = _backend ??= AudioplayersBackend();
      final String targetPath = entry.bundlePath;

      if (_loadedBundlePath == targetPath &&
          _playbackState == MediaPlaybackState.playing) {
        // Already playing the exact target track; rebuilds must NEVER restart it.
        return;
      }

      if (_loadedBundlePath == null) {
        // First play: 1200ms fade-in from 0.0 -> defaultVolume.
        await player.setLooping(true);
        await player.setVolume(0.0);
        _currentVolume = 0.0;
        await player.playAsset(targetPath);
        _loadedBundlePath = targetPath;
        final bool ok = await _fadeVolume(
          player: player,
          from: 0.0,
          to: defaultVolume,
          duration: firstPlayFadeIn,
          generation: gen,
        );
        if (!ok) return;
      } else if (_loadedBundlePath != targetPath) {
        // Dawn <-> Night switch: 800ms fade-out -> stop -> play next -> 800ms fade-in.
        if (_currentVolume > 0.0) {
          final bool okOut = await _fadeVolume(
            player: player,
            from: _currentVolume,
            to: 0.0,
            duration: switchHalfFade,
            generation: gen,
          );
          if (!okOut) return;
        }
        await player.stop();
        await player.setLooping(true);
        await player.setVolume(0.0);
        _currentVolume = 0.0;
        await player.playAsset(targetPath);
        _loadedBundlePath = targetPath;
        final bool okIn = await _fadeVolume(
          player: player,
          from: 0.0,
          to: defaultVolume,
          duration: switchHalfFade,
          generation: gen,
        );
        if (!okIn) return;
      } else {
        // Resuming same track after mute/hide/background: 600ms fade-in.
        await player.setLooping(true);
        await player.setVolume(0.0);
        _currentVolume = 0.0;
        await player.resume();
        final bool ok = await _fadeVolume(
          player: player,
          from: 0.0,
          to: defaultVolume,
          duration: resumeFadeIn,
          generation: gen,
        );
        if (!ok) return;
      }

      _lastError = null;
      if (gen == _transitionGeneration) {
        _setState(MediaPlaybackState.playing);
      }
    } catch (e) {
      _lastError = e.toString();
      if (gen == _transitionGeneration) {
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

  @override
  void dispose() {
    _isDisposed = true;
    _transitionGeneration++;
    final AmbientAudioBackend? backend = _backend;
    _backend = null;
    if (backend != null) {
      unawaited(backend.stop().catchError((_) {}));
      unawaited(backend.dispose().catchError((_) {}));
    }
    super.dispose();
  }
}
