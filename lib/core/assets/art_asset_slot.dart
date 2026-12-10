import 'package:flutter/material.dart';

import '../theme/xiantu_colors.dart';
import '../theme/xiantu_typography.dart';
import 'art_asset_manifest.dart';
import 'art_asset_registry.dart';

enum ArtSlotKind {
  sceneBackground,
  characterFigure,
  portraitShowcase,
  foregroundOverlay,
  meridianFigure,
  breakthroughMedia,
}

/// Standardized AI art asset slot bound to [ArtAssetRegistry].
///
/// Rendering rules (M1.1 / CODEX-002):
/// 1. `approvedProduction` (status == approved + file bundled + license + SHA256 match):
///    Renders the official asset file.
/// 2. `devDraftPreview` (non-release only, explicit dev flag enabled, status == draft):
///    Renders the draft file with a mandatory unapproved watermark (either inline
///    or unified at scene-composer level when [showDraftWatermark] is false).
/// 3. `placeholder` (pending / rejected / failed validation):
///    Renders a calm, museum-grade Song-paper canvas reserve without exposing
///    raw file paths or `pending` engineering clutter unless [showDevAssetLabels]
///    is explicitly enabled from Developer Tools.
class ArtAssetSlot extends StatelessWidget {
  const ArtAssetSlot({
    super.key,
    required this.assetId,
    required this.registry,
    required this.kind,
    this.fit = BoxFit.cover,
    this.allowDevDraftPreview = false,
    this.showDevAssetLabels = false,
    this.showDraftWatermark = true,
    this.overridePlaceholderSubtitle,
    this.accentTint,
  });

  final String assetId;
  final ArtAssetRegistry registry;
  final ArtSlotKind kind;
  final BoxFit fit;
  final bool allowDevDraftPreview;
  final bool showDevAssetLabels;
  final bool showDraftWatermark;
  final String? overridePlaceholderSubtitle;
  final Color? accentTint;

  @override
  Widget build(BuildContext context) {
    final ResolvedArtAsset resolved = registry.resolve(
      assetId,
      allowDevDraftPreview: allowDevDraftPreview,
    );

    final bool isImageAsset = resolved.entry != null &&
        (resolved.entry!.type == ArtAssetType.scene ||
            resolved.entry!.type == ArtAssetType.character ||
            resolved.entry!.type == ArtAssetType.overlay);

    // Strictly prohibit passing video/audio assets to Image.asset.
    if (resolved.shouldRenderAssetFile && isImageAsset) {
      final Widget image = Image.asset(
        resolved.entry!.bundlePath,
        fit: fit,
        filterQuality: FilterQuality.medium,
        errorBuilder:
            (BuildContext context, Object error, StackTrace? stackTrace) {
          return _buildCleanPlaceholder(resolved, overrideStatus: 'load_error');
        },
      );

      if (resolved.isDraftPreview && showDraftWatermark) {
        return Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            image,
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: XiantuColors.cinnabarRed.withValues(alpha: 0.90),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '开发预览 · 未审批 (draft)',
                  style: XiantuTypography.caption(color: XiantuColors.warmSilk)
                      .copyWith(fontSize: 10, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        );
      }
      return image;
    }

    return _buildCleanPlaceholder(resolved);
  }

  Widget _buildCleanPlaceholder(
    ResolvedArtAsset resolved, {
    String? overrideStatus,
  }) {
    final String title = ArtAssetRegistry.displayTitleFor(assetId);
    final String statusText =
        overrideStatus ?? (resolved.entry?.status.name ?? 'unregistered');
    final String plannedPath = resolved.entry?.path ?? 'unmapped';

    switch (kind) {
      case ArtSlotKind.sceneBackground:
        return _ScenePaperCanvas(
          assetId: assetId,
          title: title,
          plannedPath: plannedPath,
          statusText: statusText,
          showDevLabels: showDevAssetLabels,
          accentTint: accentTint ?? XiantuColors.mountainGreen,
        );
      case ArtSlotKind.characterFigure:
      case ArtSlotKind.meridianFigure:
        return _CharacterReserveFrame(
          assetId: assetId,
          title: title,
          plannedPath: plannedPath,
          statusText: statusText,
          showDevLabels: showDevAssetLabels,
          isMeridian: kind == ArtSlotKind.meridianFigure,
        );
      case ArtSlotKind.portraitShowcase:
        return _PortraitShowcaseReserve(
          assetId: assetId,
          title: title,
          plannedPath: plannedPath,
          statusText: statusText,
          showDevLabels: showDevAssetLabels,
          subtitle: overridePlaceholderSubtitle ??
              '大幅工笔化身立绘预留画框 · 随境界同步更换服饰与灵气',
        );
      case ArtSlotKind.foregroundOverlay:
        if (!showDevAssetLabels) {
          return const SizedBox.shrink();
        }
        return Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 186),
            child: _DevTagChip(text: '前景层: $assetId ($statusText)'),
          ),
        );
      case ArtSlotKind.breakthroughMedia:
        if (!showDevAssetLabels) {
          return const SizedBox.shrink();
        }
        return _DevTagChip(
          text: '突破视频槽位: $plannedPath ($statusText) · 静态/水墨降级',
        );
    }
  }
}

class _ScenePaperCanvas extends StatelessWidget {
  const _ScenePaperCanvas({
    required this.assetId,
    required this.title,
    required this.plannedPath,
    required this.statusText,
    required this.showDevLabels,
    required this.accentTint,
  });

  final String assetId;
  final String title;
  final String plannedPath;
  final String statusText;
  final bool showDevLabels;
  final Color accentTint;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            XiantuColors.warmSilk,
            XiantuColors.xuanPaper,
            Color.lerp(XiantuColors.xuanPaper, accentTint, 0.18)!,
            Color.lerp(XiantuColors.agedPaper, accentTint, 0.34)!,
            Color.lerp(XiantuColors.pineInk, accentTint, 0.56)!,
          ],
          stops: const <double>[0.0, 0.22, 0.48, 0.76, 1.0],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CustomPaint(painter: _ScrollMarginPainter()),
          // Restrained vertical inscription indicating formal shanshui painting slot
          Align(
            alignment: const Alignment(0.86, -0.34),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                  decoration: BoxDecoration(
                    color: XiantuColors.warmSilk.withValues(alpha: 0.46),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: XiantuColors.qiGold.withValues(alpha: 0.36),
                      width: 0.7,
                    ),
                  ),
                  child: Text(
                    '山\n水\n画\n卷\n待\n入',
                    textAlign: TextAlign.center,
                    style: XiantuTypography.caption(
                      color: XiantuColors.mutedInk.withValues(alpha: 0.85),
                    ).copyWith(
                      fontSize: 11,
                      height: 1.35,
                      fontFamilyFallback: XiantuTypography.displayFontFallback,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (showDevLabels)
            Align(
              alignment: const Alignment(0, -0.44),
              child: _DevTagChip(
                text: 'DEV · $title ($assetId · $plannedPath · $statusText)',
              ),
            ),
        ],
      ),
    );
  }
}

class _CharacterReserveFrame extends StatelessWidget {
  const _CharacterReserveFrame({
    required this.assetId,
    required this.title,
    required this.plannedPath,
    required this.statusText,
    required this.showDevLabels,
    required this.isMeridian,
  });

  final String assetId;
  final String title;
  final String plannedPath;
  final String statusText;
  final bool showDevLabels;
  final bool isMeridian;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: isMeridian ? 210 : 168,
      height: isMeridian ? 240 : 186,
      decoration: BoxDecoration(
        color:
            XiantuColors.warmSilk.withValues(alpha: isMeridian ? 0.34 : 0.24),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: XiantuColors.qiGold.withValues(alpha: 0.42),
          width: 0.85,
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                isMeridian
                    ? Icons.self_improvement
                    : Icons.person_outline_rounded,
                size: 32,
                color: XiantuColors.pineInk.withValues(alpha: 0.56),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: XiantuTypography.caption(
                  color: XiantuColors.pineInk.withValues(alpha: 0.82),
                ).copyWith(
                  fontWeight: FontWeight.w600,
                  fontFamilyFallback: XiantuTypography.displayFontFallback,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '工笔人物立绘待入',
                textAlign: TextAlign.center,
                style: XiantuTypography.caption(
                  color: XiantuColors.mutedInk.withValues(alpha: 0.78),
                ).copyWith(fontSize: 10),
              ),
              if (showDevLabels) ...<Widget>[
                const SizedBox(height: 6),
                _DevTagChip(text: '$assetId · $plannedPath ($statusText)'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PortraitShowcaseReserve extends StatelessWidget {
  const _PortraitShowcaseReserve({
    required this.assetId,
    required this.title,
    required this.plannedPath,
    required this.statusText,
    required this.showDevLabels,
    required this.subtitle,
  });

  final String assetId;
  final String title;
  final String plannedPath;
  final String statusText;
  final bool showDevLabels;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 248,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            XiantuColors.warmSilk,
            XiantuColors.xuanPaper,
            XiantuColors.agedPaper.withValues(alpha: 0.85),
          ],
        ),
        border: Border.all(
          color: XiantuColors.qiGold.withValues(alpha: 0.52),
          width: 0.9,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CustomPaint(painter: _ScrollMarginPainter()),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: XiantuColors.pineInk.withValues(alpha: 0.06),
                      border: Border.all(
                        color: XiantuColors.qiGold.withValues(alpha: 0.48),
                        width: 0.9,
                      ),
                    ),
                    child: Icon(
                      Icons.self_improvement_outlined,
                      size: 34,
                      color: XiantuColors.pineInk.withValues(alpha: 0.68),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    style: XiantuTypography.sectionTitle(),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: XiantuTypography.caption(),
                  ),
                  if (showDevLabels) ...<Widget>[
                    const SizedBox(height: 8),
                    _DevTagChip(text: '$assetId · $plannedPath ($statusText)'),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DevTagChip extends StatelessWidget {
  const _DevTagChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: XiantuColors.deepInk.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: XiantuTypography.caption(color: XiantuColors.warmSilk)
            .copyWith(fontSize: 10),
      ),
    );
  }
}

class _ScrollMarginPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint linePaint = Paint()
      ..color = XiantuColors.qiGold.withValues(alpha: 0.22)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    final Rect frame = Rect.fromLTWH(10, 10, size.width - 20, size.height - 20);
    canvas.drawRect(frame, linePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
