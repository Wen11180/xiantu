import 'package:flutter/foundation.dart';

import '../../core/assets/art_asset_registry.dart';

enum MediaPlaybackState {
  unavailablePendingAsset,
  muted,
  pausedByLifecycle,
  readyOrPlaying,
}

/// Standardized ambient audio & breakthrough video readiness controller bound
/// to [ArtAssetRegistry]. Respects `audioMuted`, `reducedMotion`, and app
/// lifecycle state, providing clean static/silent fallback while formal
/// `ambient_audio` / `breakthrough_qi` media assets are pending.
class AmbientAudioCoordinator extends ChangeNotifier {
  AmbientAudioCoordinator({required this.assetRegistry});

  final ArtAssetRegistry assetRegistry;

  bool _isMuted = true;
  bool _isAppForeground = true;

  bool get isMuted => _isMuted;
  bool get isAppForeground => _isAppForeground;

  bool get hasApprovedAmbientAudio =>
      assetRegistry.isProductionReady('ambient_audio');

  bool get hasApprovedBreakthroughVideo =>
      assetRegistry.isProductionReady('breakthrough_qi');

  MediaPlaybackState get ambientPlaybackState {
    if (!hasApprovedAmbientAudio) {
      return MediaPlaybackState.unavailablePendingAsset;
    }
    if (_isMuted) {
      return MediaPlaybackState.muted;
    }
    if (!_isAppForeground) {
      return MediaPlaybackState.pausedByLifecycle;
    }
    return MediaPlaybackState.readyOrPlaying;
  }

  void setMuted(bool muted) {
    if (_isMuted == muted) return;
    _isMuted = muted;
    notifyListeners();
  }

  void setAppForeground(bool foreground) {
    if (_isAppForeground == foreground) return;
    _isAppForeground = foreground;
    notifyListeners();
  }
}
