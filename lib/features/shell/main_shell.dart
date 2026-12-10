import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../domain/models/realm.dart';
import '../../rendering/media/ambient_audio_service.dart';
import '../../state/xiantu_controller.dart';
import '../breakthrough/breakthrough_overlay.dart';
import '../dev/developer_tools_screen.dart';
import '../dojo/dojo_page.dart';
import '../path/immortal_path_page.dart';
import '../practice/practice_page.dart';
import '../profile/self_profile_page.dart';

/// Main 4-tab application shell: 道场、修炼、仙途、吾身.
///
/// M1.1 responsibilities:
/// - Passes exact tab visibility (`isVisible`) to [DojoPage] and [PracticePage]
///   so offscreen animations genuinely pause.
/// - Coordinates [AmbientAudioCoordinator] with `audioMuted` and app lifecycle.
/// - Guards corrupted local storage with a non-destructive recovery screen so
///   user cultivation is never silently zeroed.
class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.controller,
  });

  final XiantuController controller;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _currentTab = 0;
  late final AmbientAudioCoordinator _audioCoordinator;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _audioCoordinator = AmbientAudioCoordinator(
      assetRegistry: widget.controller.assetRegistry,
    );
    _syncAudioCoordinator();
  }

  void _syncAudioCoordinator() {
    final XiantuController ctrl = widget.controller;
    final bool hasModalOverlay = ctrl.activeBreakthroughOverlayRealm != null ||
        ctrl.isCorruptedStorageBlocked;
    final bool ambientVisible = (_currentTab == 0 || _currentTab == 1) && !hasModalOverlay;
    unawaited(
      _audioCoordinator.applyIntent(
        allowDevDraftPreview: ctrl.settings.effectiveDevDraftPreview,
        timeOfDay: ctrl.settings.timeOfDay,
        pageVisible: ambientVisible,
        muted: ctrl.settings.audioMuted,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(_audioCoordinator.applyIntent(appForeground: state == AppLifecycleState.resumed));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _audioCoordinator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final XiantuController ctrl = widget.controller;
    _syncAudioCoordinator();
    final RealmId? overlayRealm = ctrl.activeBreakthroughOverlayRealm;
    final bool hasModalOverlay =
        overlayRealm != null || ctrl.isCorruptedStorageBlocked;

    return Stack(
      children: <Widget>[
        Scaffold(
          body: IndexedStack(
            index: _currentTab,
            children: <Widget>[
              DojoPage(
                controller: ctrl,
                isVisible: _currentTab == 0 && !hasModalOverlay,
                onStartPracticeTab: () {
                  setState(() => _currentTab = 1);
                },
              ),
              PracticePage(
                controller: ctrl,
                isVisible: _currentTab == 1 && !hasModalOverlay,
              ),
              ImmortalPathPage(controller: ctrl),
              SelfProfilePage(controller: ctrl),
            ],
          ),
          bottomNavigationBar: GuofengBottomNav(
            currentIndex: _currentTab,
            onSelected: (int index) {
              setState(() => _currentTab = index);
            },
          ),
        ),
        if (overlayRealm != null)
          Positioned.fill(
            child: BreakthroughOverlay(
              targetRealm: overlayRealm,
              reducedMotion: ctrl.settings.reducedMotion ||
                  (MediaQuery.maybeOf(context)?.disableAnimations ?? false),
              audioMuted: ctrl.settings.audioMuted,
              isReplay: ctrl.isReplayingBreakthrough,
              assetRegistry: ctrl.assetRegistry,
              audioCoordinator: _audioCoordinator,
              allowDevDraftPreview: ctrl.settings.effectiveDevDraftPreview,
              showDevAssetLabels: ctrl.settings.showDevAssetLabels,
              onComplete: () => ctrl.completeBreakthroughCeremony(),
            ),
          ),
        if (ctrl.isCorruptedStorageBlocked)
          Positioned.fill(
            child: _CorruptStorageProtectionOverlay(controller: ctrl),
          ),
      ],
    );
  }
}

class _CorruptStorageProtectionOverlay extends StatelessWidget {
  const _CorruptStorageProtectionOverlay({required this.controller});

  final XiantuController controller;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: XiantuColors.deepInk.withValues(alpha: 0.90),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: XuanPaperCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const CinnabarSeal(text: '存档异常', compact: true),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '本地修行存档校验失败',
                          style: XiantuTypography.sectionTitle(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    controller.storageWarning ??
                        '检测到本地存档与备份均受损，系统已暂停自动覆盖，不会无提示清零您的修为记录。',
                    style: XiantuTypography.body(),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '您可以先进入开发者诊断查看原始状态，或在确认后手动重建新存档。',
                    style: XiantuTypography.caption(),
                  ),
                  const SizedBox(height: 18),
                  GuofengButton(
                    label: '查看开发者诊断信息',
                    variant: GuofengButtonVariant.secondaryPaper,
                    expanded: true,
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (BuildContext _) =>
                              DeveloperToolsScreen(controller: controller),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  GuofengButton(
                    label: '我已了解，确认重建新存档',
                    variant: GuofengButtonVariant.primaryInk,
                    expanded: true,
                    onPressed: () =>
                        controller.acknowledgeCorruptStorageAndReset(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
