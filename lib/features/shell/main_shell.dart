import 'package:flutter/material.dart';

import '../../core/theme/xiantu_widgets.dart';
import '../../domain/models/realm.dart';
import '../../state/xiantu_controller.dart';
import '../breakthrough/breakthrough_overlay.dart';
import '../dojo/dojo_page.dart';
import '../path/immortal_path_page.dart';
import '../practice/practice_page.dart';
import '../profile/self_profile_page.dart';

/// Main 4-tab application shell: 道场、修炼、仙途、吾身,
/// hosting the modal BreakthroughOverlay when triggered or replayed.
class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.controller,
  });

  final XiantuController controller;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentTab = 0;

  @override
  Widget build(BuildContext context) {
    final XiantuController ctrl = widget.controller;
    final RealmId? overlayRealm = ctrl.activeBreakthroughOverlayRealm;

    return Stack(
      children: <Widget>[
        Scaffold(
          body: IndexedStack(
            index: _currentTab,
            children: <Widget>[
              DojoPage(
                controller: ctrl,
                onStartPracticeTab: () {
                  setState(() => _currentTab = 1);
                },
              ),
              PracticePage(controller: ctrl),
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
              isReplay: ctrl.isReplayingBreakthrough,
              assetRegistry: ctrl.assetRegistry,
              showPlaceholderBadges: ctrl.settings.showPlaceholderBadges,
              onComplete: () => ctrl.completeBreakthroughCeremony(),
            ),
          ),
      ],
    );
  }
}
