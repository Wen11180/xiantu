import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/assets/art_asset_manifest.dart';
import '../../core/assets/art_asset_registry.dart';
import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';

/// Factory signature for creating a [VideoPlayerController] from a bundled MP4
/// asset path (injectable for tests).
typedef BreakthroughVideoControllerFactory = VideoPlayerController Function(
  String assetBundlePath,
);

/// Real MP4 video playback surface for the breakthrough ceremony powered by
/// `video_player`.
///
/// Guarantees:
/// - NEVER hands video assets to `Image.asset`.
/// - Only initializes native/web video playback when `breakthrough_qi` is
///   `approved` (or `draft` in non-release dev preview), `type == video`,
///   and `reducedMotion == false`.
/// - Respects `audioMuted`, app lifecycle (`WidgetsBindingObserver`),
///   `isVisible`, and cleanly disposes controller resources.
/// - Gracefully falls back to [fallbackBuilder] when `reducedMotion` is enabled,
///   the asset is `pending`, or playback fails to initialize.
class BreakthroughVideoSurface extends StatefulWidget {
  const BreakthroughVideoSurface({
    super.key,
    required this.assetRegistry,
    required this.reducedMotion,
    required this.audioMuted,
    required this.allowDevDraftPreview,
    required this.fallbackBuilder,
    this.assetId = 'breakthrough_qi',
    this.isVisible = true,
    this.looping = false,
    this.onVideoCompleted,
    this.controllerFactory,
  });

  final ArtAssetRegistry assetRegistry;
  final bool reducedMotion;
  final bool audioMuted;
  final bool allowDevDraftPreview;
  final WidgetBuilder fallbackBuilder;
  final String assetId;
  final bool isVisible;
  final bool looping;
  final VoidCallback? onVideoCompleted;
  final BreakthroughVideoControllerFactory? controllerFactory;

  @override
  State<BreakthroughVideoSurface> createState() =>
      _BreakthroughVideoSurfaceState();
}

class _BreakthroughVideoSurfaceState extends State<BreakthroughVideoSurface>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _isReady = false;
  bool _isDraftPreview = false;
  bool _hasCompletedNotified = false;
  bool _isAppForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initVideoIfPlayable());
  }

  @override
  void didUpdateWidget(covariant BreakthroughVideoSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reducedMotion != widget.reducedMotion ||
        oldWidget.allowDevDraftPreview != widget.allowDevDraftPreview ||
        oldWidget.assetId != widget.assetId) {
      unawaited(_reinitialize());
      return;
    }
    if (oldWidget.audioMuted != widget.audioMuted) {
      unawaited(_controller?.setVolume(widget.audioMuted ? 0.0 : 1.0));
    }
    if (oldWidget.isVisible != widget.isVisible) {
      unawaited(_syncPlayPause());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppForeground = state == AppLifecycleState.resumed;
    unawaited(_syncPlayPause());
  }

  Future<void> _reinitialize() async {
    await _disposeController();
    await _initVideoIfPlayable();
  }

  Future<void> _initVideoIfPlayable() async {
    if (widget.reducedMotion) return;

    final ResolvedArtAsset resolved = widget.assetRegistry.resolve(
      widget.assetId,
      allowDevDraftPreview: widget.allowDevDraftPreview,
    );
    final ArtAssetEntry? entry = resolved.entry;
    if (!resolved.shouldRenderAssetFile ||
        entry == null ||
        entry.type != ArtAssetType.video) {
      return;
    }

    _isDraftPreview = resolved.isDraftPreview;
    final VideoPlayerController controller = widget.controllerFactory != null
        ? widget.controllerFactory!(entry.bundlePath)
        : VideoPlayerController.asset(entry.bundlePath);

    _controller = controller;
    controller.addListener(_onVideoTick);

    try {
      await controller.initialize();
      await controller.setLooping(widget.looping);
      await controller.setVolume(widget.audioMuted ? 0.0 : 1.0);
      if (!mounted) {
        await _disposeController();
        return;
      }
      setState(() => _isReady = true);
      await _syncPlayPause();
    } catch (_) {
      // Fall back cleanly to static/ink-wash ceremony if codec or asset fails.
      await _disposeController();
      if (mounted) {
        setState(() => _isReady = false);
      }
    }
  }

  void _onVideoTick() {
    final VideoPlayerController? ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || widget.looping) return;
    final Duration duration = ctrl.value.duration;
    if (duration > Duration.zero &&
        ctrl.value.position >= duration &&
        !_hasCompletedNotified) {
      _hasCompletedNotified = true;
      widget.onVideoCompleted?.call();
    }
  }

  Future<void> _syncPlayPause() async {
    final VideoPlayerController? ctrl = _controller;
    if (ctrl == null || !_isReady) return;
    if (widget.isVisible && _isAppForeground && !widget.reducedMotion) {
      await ctrl.play();
    } else {
      await ctrl.pause();
    }
  }

  Future<void> _disposeController() async {
    final VideoPlayerController? ctrl = _controller;
    _controller = null;
    _isReady = false;
    if (ctrl != null) {
      ctrl.removeListener(_onVideoTick);
      try {
        await ctrl.pause();
        await ctrl.dispose();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_disposeController());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? ctrl = _controller;
    if (widget.reducedMotion || !_isReady || ctrl == null) {
      return widget.fallbackBuilder(context);
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: ctrl.value.size.width > 0 ? ctrl.value.size.width : 1080,
            height: ctrl.value.size.height > 0 ? ctrl.value.size.height : 1920,
            child: VideoPlayer(ctrl),
          ),
        ),
        if (_isDraftPreview)
          Positioned(
            top: 56,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: XiantuColors.cinnabarRed.withValues(alpha: 0.90),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '开发预览 · 未审批视频 (draft)',
                style: XiantuTypography.caption(color: XiantuColors.warmSilk)
                    .copyWith(fontSize: 10, fontWeight: FontWeight.w600),
              ),
            ),
          ),
      ],
    );
  }
}
