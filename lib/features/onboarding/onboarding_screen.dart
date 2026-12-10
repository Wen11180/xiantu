import 'package:flutter/material.dart';

import '../../core/theme/xiantu_colors.dart';
import '../../core/theme/xiantu_typography.dart';
import '../../core/theme/xiantu_widgets.dart';
import '../../domain/models/cultivator.dart';
import '../../state/xiantu_controller.dart';

/// Skippable ink-wash prologue & avatar creation screen (男修/女修与道号).
/// Strictly starts every cultivator at 0 cultivation in the Mortal realm.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.controller,
  });

  final XiantuController controller;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final TextEditingController _nameController;
  CultivatorGender _selectedGender = CultivatorGender.male;
  bool _showAvatarStep = false;

  @override
  void initState() {
    super.initState();
    _selectedGender = widget.controller.state.gender;
    _nameController = TextEditingController(
      text: widget.controller.state.daoName,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _enterDojo() async {
    await widget.controller.completeOnboarding(
      daoName: _nameController.text,
      gender: _selectedGender,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: XiantuColors.xuanPaper,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              XiantuColors.warmSilk,
              XiantuColors.xuanPaper,
              XiantuColors.agedPaper,
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const SimulatedModeBadge(label: 'M1 / V0.2 垂直切片'),
                    TextButton(
                      onPressed: _enterDojo,
                      child: Text(
                        '跳过序章',
                        style: XiantuTypography.caption(
                          color: XiantuColors.mutedInk,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                if (!_showAvatarStep) _buildPrologue() else _buildAvatarSetup(),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrologue() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const CinnabarSeal(text: '仙途'),
        const SizedBox(height: 20),
        Text(
          '步履生灵气，山河即道场',
          textAlign: TextAlign.center,
          style: XiantuTypography.displayTitle().copyWith(fontSize: 24),
        ),
        const SizedBox(height: 16),
        Text(
          '宋代山水为骨，青绿山水为色。\n所有修士皆自凡人零修为起步，\n第一缕灵气，唯从现实步履中来。',
          textAlign: TextAlign.center,
          style: XiantuTypography.body(color: XiantuColors.mutedInk),
        ),
        const SizedBox(height: 36),
        GuofengButton(
          label: '择定化身',
          icon: Icons.arrow_forward,
          onPressed: () {
            setState(() {
              _showAvatarStep = true;
            });
          },
        ),
      ],
    );
  }

  Widget _buildAvatarSetup() {
    return XuanPaperCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const CinnabarSeal(text: '立身', compact: true),
              const SizedBox(width: 10),
              Text(
                '创建修士化身',
                style: XiantuTypography.sectionTitle(),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '选择道身（M1 支持后续在「吾身」随时切换）',
            style: XiantuTypography.caption(),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: _GenderChoiceTile(
                  gender: CultivatorGender.male,
                  subtitle: '素色交领布衣 · 束发',
                  selected: _selectedGender == CultivatorGender.male,
                  onTap: () =>
                      setState(() => _selectedGender = CultivatorGender.male),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _GenderChoiceTile(
                  gender: CultivatorGender.female,
                  subtitle: '素色交领布衣 · 挽髻',
                  selected: _selectedGender == CultivatorGender.female,
                  onTap: () =>
                      setState(() => _selectedGender = CultivatorGender.female),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text('道号', style: XiantuTypography.caption()),
          const SizedBox(height: 6),
          TextField(
            controller: _nameController,
            maxLength: 12,
            decoration: InputDecoration(
              hintText: '请输入道号（如：青崖行者）',
              counterText: '',
              filled: true,
              fillColor: XiantuColors.xuanPaper.withValues(alpha: 0.7),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: XiantuColors.goldBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: XiantuColors.goldBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: XiantuColors.pineInk),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '初始境界：凡人 · 修为 0 · 功法：基础吐纳术',
            style: XiantuTypography.caption(color: XiantuColors.mutedInk),
          ),
          const SizedBox(height: 20),
          GuofengButton(
            label: '踏入道场',
            expanded: true,
            onPressed: _enterDojo,
          ),
        ],
      ),
    );
  }
}

class _GenderChoiceTile extends StatelessWidget {
  const _GenderChoiceTile({
    required this.gender,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final CultivatorGender gender;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: selected
              ? XiantuColors.pineInk.withValues(alpha: 0.08)
              : XiantuColors.xuanPaper.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? XiantuColors.pineInk
                : XiantuColors.qiGold.withValues(alpha: 0.45),
            width: selected ? 1.4 : 0.8,
          ),
        ),
        child: Column(
          children: <Widget>[
            Icon(
              gender == CultivatorGender.male
                  ? Icons.man_outlined
                  : Icons.woman_outlined,
              size: 28,
              color: selected ? XiantuColors.pineInk : XiantuColors.mutedInk,
            ),
            const SizedBox(height: 6),
            Text(
              gender.label,
              style: XiantuTypography.sectionTitle(
                color: selected ? XiantuColors.pineInk : XiantuColors.mutedInk,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: XiantuTypography.caption().copyWith(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
