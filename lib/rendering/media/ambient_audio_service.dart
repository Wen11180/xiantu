import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../../core/assets/art_asset_manifest.dart';
import '../../core/assets/art_asset_registry.dart';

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

/// Real ambient MP3 coordinator bound to [ArtAssetRegistry].
///
/// Handles:
/// - Actual MP3 looping playback via [AmbientAudioBackend] once `ambient_audio`
///   passes the approval gate (or `draft` in non-release dev preview).
/// - Mute toggle, app foreground/background lifecycle, page visibility pause,
///   and clean resource disposal.
/// - Safe silent fallback while `ambient_audio` is `pending` or on playback error.
class AmbientAudioCoordinator extends ChangeNotifier {
  AmbientAudioCoordinator({
    required this.assetRegistry,
    AmbientAudioBackend? backend,
    this.defaultVolume = 0.65,
  }) : _backend = backend;

  final ArtAssetRegistry assetRegistry;
  final double defaultVolume;

  AmbientAudioBackend? _backend;
  bool _isMuted = true;
  bool _isAppForeground = true;
  bool _isPageVisible = true;
  bool _allowDevDraftPreview = false;
  bool _hasLoadedSource = false;
  bool _isDisposed = false;
  String? _lastError;
  MediaPlaybackState _playbackState = MediaPlaybackState.unavailablePendingAsset;

  bool get isMuted => _isMuted;
  bool get isAppForeground => _isAppForeground;
  bool get isPageVisible => _isPageVisible;
  String? get lastError => _lastError;

  ResolvedArtAsset get resolvedAmbientAudio => assetRegistry.resolve(
        'ambient_audio',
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
      assetRegistry.isProductionReady('ambient_audio');

  bool get hasApprovedBreakthroughVideo =>
      assetRegistry.isProductionReady('breakthrough_qi');

  MediaPlaybackState get ambientPlaybackState => _playbackState;

  Future<void> setMuted(bool muted) async {
    if (_isMuted == muted && _playbackState != MediaPlaybackState.unavailablePendingAsset) {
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

  /// Synchronizes the real audio backend with approval gate, mute, lifecycle,
  /// and visibility state.
  Future<void> syncPlayback() async {
    if (_isDisposed) return;

    final ResolvedArtAsset resolved = resolvedAmbientAudio;
    final ArtAssetEntry? entry = resolved.entry;
    final bool playable = resolved.shouldRenderAssetFile &&
        entry != null &&
        entry.type == ArtAssetType.audio;

    if (!playable) {
      if (_hasLoadedSource && _backend != null) {
        try {
          await _backend!.stop();
        } catch (_) {}
        _hasLoadedSource = false;
      }
      _setState(MediaPlaybackState.unavailablePendingAsset);
      return;
    }

    if (_isMuted) {
      if (_backend != null) {
        try {
          await _backend!.setVolume(0.0);
          await _backend!.pause();
        } catch (_) {}
      }
      _setState(MediaPlaybackState.muted);
      return;
    }

    if (!_isAppForeground) {
      if (_backend != null && _hasLoadedSource) {
        try {
          await _backend!.pause();
        } catch (_) {}
      }
      _setState(MediaPlaybackState.pausedByLifecycle);
      return;
    }

    if (!_isPageVisible) {
      if (_backend != null && _hasLoadedSource) {
        try {
          await _backend!.pause();
        } catch (_) {}
      }
      _setState(MediaPlaybackState.pausedByVisibility);
      return;
    }

    // Play real looping MP3 asset via backend.
    try {
      final AmbientAudioBackend player = _backend ??= AudioplayersBackend();
      await player.setLooping(true);
      await player.setVolume(defaultVolume);
      if (!_hasLoadedSource) {
        await player.playAsset(entry.bundlePath);
        _hasLoadedSource = true;
      } else {
        await player.resume();
      }
      _lastError = null;
      _setState(MediaPlaybackState.playing);
    } catch (e) {
      _lastError = e.toString();
      _setState(MediaPlaybackState.errorFallback);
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
    final AmbientAudioBackend? backend = _backend;
    _backend = null;
    if (backend != null) {
      unawaited(backend.stop().catchError((_) {}));
      unawaited(backend.dispose().catchError((_) {}));
    }
    super.dispose();
  }
}
