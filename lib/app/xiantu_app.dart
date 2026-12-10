import 'package:flutter/material.dart';

import '../core/theme/xiantu_colors.dart';
import '../core/theme/xiantu_theme.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/shell/main_shell.dart';
import '../state/xiantu_controller.dart';

class XiantuApp extends StatelessWidget {
  const XiantuApp({
    super.key,
    required this.controller,
  });

  final XiantuController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '仙途 Xiantu',
      debugShowCheckedModeBanner: false,
      theme: XiantuTheme.build(),
      home: AnimatedBuilder(
        animation: controller,
        builder: (BuildContext context, _) {
          if (!controller.isInitialized) {
            return const Scaffold(
              backgroundColor: XiantuColors.xuanPaper,
              body: Center(
                child: CircularProgressIndicator(color: XiantuColors.pineInk),
              ),
            );
          }

          if (!controller.state.hasCompletedOnboarding) {
            return OnboardingScreen(controller: controller);
          }

          return MainShell(controller: controller);
        },
      ),
    );
  }
}
