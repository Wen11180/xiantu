import 'package:flutter/material.dart';

import '../theme/xiantu_colors.dart';
import '../theme/xiantu_typography.dart';
import 'art_asset_manifest.dart';
import 'art_asset_registry.dart';

enum ArtSlotKind {
  sceneBackground,
  characterFigure,
  foregroundOverlay,
  meridianFigure,
  breakthroughMedia,
}

/// Standardized AI art asset slot bound to [ArtAssetRegistry].
///
/// - When the entry in `assets/manifest.json` has `status == "approved"`, it
///   loads and renders the actual image asset.
/// - When the entry is `pending`, `draft`, `rejected`, or missing, it renders
///   an explicit, tasteful Song-paper architectural placeholder with clear
///   status labeling — NEVER disguising crude vector shapes as final art.
class ArtAssetSlot extends StatelessWidget {
  const ArtAssetSlot({
    super.key,
    required this.assetId,
    required this.registry,
    required this.kind,
    this.fit = BoxFit.cover,
    this.showPlaceholderBadge = true,
    this.accentTint,
  });

  final String assetId;
  final ArtAssetRegistry registry;
  final ArtSlotKind kind;
  final BoxFit fit;
  final bool showPlaceholderBadge;
  final Color? accentTint;

  @override
  Widget build(BuildContext context) {
    final ArtAssetEntry? entry = registry.entryFor(assetId);

    if (entry != null && entry.isApproved) {
      return Image.asset(
        entry.bundlePath,
        fit: fit,
        errorBuilder:
            (BuildContext context, Object error, StackTrace? stackTrace) {
          return _buildHonestPlaceholder(
            entry: entry,
            overrideStatus: 'missing_file',
          );
        },
      );
    }

    return _buildHonestPlaceholder(entry: entry);
  }

  Widget _buildHonestPlaceholder({
    required ArtAssetEntry? entry,
    String? overrideStatus,
  }) {
    final String title = ArtAssetRegistry.displayTitleFor(assetId);
    final String statusText =
        overrideStatus ?? (entry?.status.name ?? 'unregistered');
    final String plannedPath = entry?.path ?? 'unmapped';

    switch (kind) {
      case ArtSlotKind.sceneBackground:
        return _ScenePlaceholderCanvas(
          assetId: assetId,
          title: title,
          plannedPath: plannedPath,
          statusText: statusText,
          showBadge: showPlaceholderBadge,
          accentTint: accentTint ?? XiantuColors.mountainGreen,
        );
      case ArtSlotKind.characterFigure:
      case ArtSlotKind.meridianFigure:
        return _CharacterPlaceholderFrame(
          assetId: assetId,
          title: title,
          plannedPath: plannedPath,
          statusText: statusText,
          showBadge: showPlaceholderBadge,
          isMeridian: kind == ArtSlotKind.meridianFigure,
        );
      case ArtSlotKind.foregroundOverlay:
        return _ForegroundPlaceholderSlot(
          assetId: assetId,
          plannedPath: plannedPath,
          statusText: statusText,
          showBadge: showPlaceholderBadge,
        );
      case ArtSlotKind.breakthroughMedia:
        return _BreakthroughPlaceholderSlot(
          assetId: assetId,
          title: title,
          plannedPath: plannedPath,
          statusText: statusText,
          showBadge: showPlaceholderBadge,
        );
    }
  }
}

class _ScenePlaceholderCanvas extends StatelessWidget {
  const _ScenePlaceholderCanvas({
    required this.assetId,
    required this.title,
    required this.plannedPath,
    required this.statusText,
    required this.showBadge,
    required this.accentTint,
  });

  final String assetId;
  final String title;
  final String plannedPath;
  final String statusText;
  final bool showBadge;
  final Color accentTint;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            XiantuColors.xuanPaper,
            Color.lerp(XiantuColors.xuanPaper, accentTint, 0.16)!,
            Color.lerp(XiantuColors.agedPaper, accentTint, 0.28)!,
            Color.lerp(XiantuColors.pineInk, accentTint, 0.55)!,
          ],
          stops: const <double>[0.0, 0.34, 0.70, 1.0],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CustomPaint(
            painter: _CompositionGuidePainter(),
          ),
          if (showBadge)
            Align(
              alignment: const Alignment(0, -0.44),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: XiantuColors.warmSilk.withValues(alpha: 0.86),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: XiantuColors.qiGold.withValues(alpha: 0.60),
                    width: 0.8,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      '【美术占位 · 待接入正式 AI 母图】',
                      style: XiantuTypography.caption(
                        color: XiantuColors.cinnabarRed,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      style: XiantuTypography.body(color: XiantuColors.pineInk)
                          .copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      '$assetId · $plannedPath ($statusText)',
                      style: XiantuTypography.caption(
                        color: XiantuColors.mutedInk,
                      ).copyWith(fontSize: 11),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CharacterPlaceholderFrame extends StatelessWidget {
  const _CharacterPlaceholderFrame({
    required this.assetId,
    required this.title,
    required this.plannedPath,
    required this.statusText,
    required this.showBadge,
    required this.isMeridian,
  });

  final String assetId;
  final String title;
  final String plannedPath;
  final String statusText;
  final bool showBadge;
  final bool isMeridian;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: isMeridian ? 220 : 186,
      height: isMeridian ? 250 : 196,
      decoration: BoxDecoration(
        color:
            XiantuColors.warmSilk.withValues(alpha: isMeridian ? 0.56 : 0.44),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: XiantuColors.qiGold.withValues(alpha: 0.65),
          width: 1.0,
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
                    : Icons.person_pin_circle_outlined,
                size: 34,
                color: XiantuColors.pineInk.withValues(alpha: 0.72),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: XiantuTypography.body(color: XiantuColors.pineInk)
                    .copyWith(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              if (showBadge) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  '角色透明图占位 ($statusText)',
                  textAlign: TextAlign.center,
                  style: XiantuTypography.caption(
                    color: XiantuColors.cinnabarRed,
                  ).copyWith(fontSize: 11),
                ),
                Text(
                  plannedPath,
                  textAlign: TextAlign.center,
                  style: XiantuTypography.caption(
                    color: XiantuColors.mutedInk,
                  ).copyWith(fontSize: 10),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ForegroundPlaceholderSlot extends StatelessWidget {
  const _ForegroundPlaceholderSlot({
    required this.assetId,
    required this.plannedPath,
    required this.statusText,
    required this.showBadge,
  });

  final String assetId;
  final String plannedPath;
  final String statusText;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    if (!showBadge) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.bottomLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, bottom: 186),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: XiantuColors.deepInk.withValues(alpha: 0.58),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            '前景层占位: $assetId ($statusText)',
            style: XiantuTypography.caption(
              color: XiantuColors.warmSilk.withValues(alpha: 0.90),
            ).copyWith(fontSize: 10),
          ),
        ),
      ),
    );
  }
}

class _BreakthroughPlaceholderSlot extends StatelessWidget {
  const _BreakthroughPlaceholderSlot({
    required this.assetId,
    required this.title,
    required this.plannedPath,
    required this.statusText,
    required this.showBadge,
  });

  final String assetId;
  final String title;
  final String plannedPath;
  final String statusText;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    if (!showBadge) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: XiantuColors.deepInk.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: XiantuColors.qiGold.withValues(alpha: 0.45),
          width: 0.7,
        ),
      ),
      child: Text(
        '突破视频占位 · $plannedPath ($statusText) · 当前以程序水墨转场替代',
        textAlign: TextAlign.center,
        style: XiantuTypography.caption(
          color: XiantuColors.warmSilk.withValues(alpha: 0.90),
        ).copyWith(fontSize: 11),
      ),
    );
  }
}

class _CompositionGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint linePaint = Paint()
      ..color = XiantuColors.pineInk.withValues(alpha: 0.08)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    final Rect frame = Rect.fromLTWH(12, 12, size.width - 24, size.height - 24);
    canvas.drawRect(frame, linePaint);

    final double bandTop = size.height * 0.65;
    final double bandBottom = size.height * 0.75;
    final Paint guidePaint = Paint()
      ..color = XiantuColors.qiGold.withValues(alpha: 0.16)
      ..strokeWidth = 0.8;
    canvas.drawLine(
      Offset(16, bandTop),
      Offset(size.width - 16, bandTop),
      guidePaint,
    );
    canvas.drawLine(
      Offset(16, bandBottom),
      Offset(size.width - 16, bandBottom),
      guidePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
