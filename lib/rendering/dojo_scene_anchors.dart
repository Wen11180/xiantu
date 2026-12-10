import 'dart:math' as math;
import 'dart:ui';

import '../domain/models/cultivator.dart';

/// Coordinate transform and anchor configuration for Mortal Dojo scene composition.
///
/// Sourced from pinned art delivery `art/dojo-001@c863d31a07482fd79f5c9ae0ccb22eec7669c752`
/// (`art/drafts/dojo-001/anchors.json`, revision `DOJO-001-R1`) and
/// `docs/ART_INTEGRATION_CONTRACT.md`.
///
/// All layered art elements (background variant, mist, contact shadow, grounded
/// Dantian aura, character, and paired fixed foreground) MUST be positioned inside
/// the exact same centered [computeCoveredSceneRect] so aspect ratios (9:16,
/// 9:19.5, 9:20) never introduce inter-layer drift or misalign the cultivator
/// from the stone meditation platform.
class DojoSceneAnchors {
  const DojoSceneAnchors({
    this.referenceCanvasSize = const Size(1440, 2560),
    this.characterAspectRatio = 1080 / 1920,
    this.characterCenterXNormalized = 0.50,
    this.characterGroundYNormalized = 0.72,
    this.characterGroundLocalYNormalized = 1766 / 1920,
    this.characterTextureHeightFraction = 0.42,
    this.contactShadowRectNormalized = const Rect.fromLTRB(
      0.357,
      0.712,
      0.643,
      0.728,
    ),
    this.contactShadowMaxAlpha = 0.17647058823529413,
    this.mistTopReferencePx = 550.0,
    this.mistHeightReferencePx = 810.0,
    this.mistAlphaMultiplier = 0.42,
    this.maleDantianAnchorNormalized = const Offset(0.5062222222222222, 0.6513125),
    this.femaleDantianAnchorNormalized = const Offset(0.5050555555555556, 0.6399375),
    this.waterShimmerRectNormalized = const Rect.fromLTRB(0.0, 0.55, 0.36, 0.88),
    this.foliageDappleRectNormalized = const Rect.fromLTRB(0.42, 0.28, 1.0, 0.58),
    this.qiMoteBoundsNormalized = const Rect.fromLTRB(0.16, 0.32, 0.84, 0.80),
  });

  /// Default pinned DOJO-001-R1 (`c863d31a07482fd79f5c9ae0ccb22eec7669c752`) anchors.
  static const DojoSceneAnchors mortalDojoDraft = DojoSceneAnchors();

  /// Master 9:16 scene canvas dimensions in pixels (`1440 x 2560`).
  final Size referenceCanvasSize;

  /// Character sprite intrinsic aspect ratio (`1080 / 1920 = 0.5625`).
  final double characterAspectRatio;

  /// Horizontal anchor of cultivator center on master canvas (`0.50`).
  final double characterCenterXNormalized;

  /// Shared world Y coordinate where both genders' seated base touches the stone (`0.72`).
  final double characterGroundYNormalized;

  /// Local normalized Y inside the 1080x1920 character sprite corresponding to seated base (`1766 / 1920`).
  final double characterGroundLocalYNormalized;

  /// Character sprite height relative to master scene height (`0.42`).
  final double characterTextureHeightFraction;

  /// Normalized `[left, top, right, bottom]` contact shadow ellipse on master canvas.
  final Rect contactShadowRectNormalized;

  /// Maximum alpha of the soft ground contact shadow (`0.1765`).
  final double contactShadowMaxAlpha;

  /// Mist band top Y in reference canvas pixels (`550 / 2560`).
  final double mistTopReferencePx;

  /// Mist band height in reference canvas pixels (`810 / 2560`).
  final double mistHeightReferencePx;

  /// Base alpha multiplier for the mist texture (`0.42`).
  final double mistAlphaMultiplier;

  /// Male Mortal Dojo back-view lower-Dantian anchor below belt (`[0.5062222, 0.6513125]`).
  /// Applies to Dojo back-view only; Practice page retains its separate front-view contract.
  final Offset maleDantianAnchorNormalized;

  /// Female Mortal Dojo back-view lower-Dantian anchor below belt (`[0.5050556, 0.6399375]`).
  /// Applies to Dojo back-view only; Practice page retains its separate front-view contract.
  final Offset femaleDantianAnchorNormalized;

  /// Normalized `[left, top, right, bottom]` stream corridor for `water_shimmer.png`.
  final Rect waterShimmerRectNormalized;

  /// Normalized `[left, top, right, bottom]` pine/bamboo canopy region for `foliage_dapple.png`.
  final Rect foliageDappleRectNormalized;

  /// Normalized `[left, top, right, bottom]` qi mote safe bounds (never enters top HUD `ny < 0.18`).
  final Rect qiMoteBoundsNormalized;

  /// Normalized top Y of the character texture so local ground (`1766/1920`) lands
  /// exactly on [characterGroundYNormalized]: `0.72 - 0.42 * (1766 / 1920) = 0.3336875`.
  double get characterTextureTopNormalized =>
      characterGroundYNormalized -
      characterTextureHeightFraction * characterGroundLocalYNormalized;

  double get mistTopNormalized =>
      mistTopReferencePx / referenceCanvasSize.height;

  double get mistHeightNormalized =>
      mistHeightReferencePx / referenceCanvasSize.height;

  /// Returns the gender-specific lower-Dantian normalized anchor for Dojo back-view.
  Offset dantianAnchorFor(CultivatorGender gender) {
    switch (gender) {
      case CultivatorGender.male:
        return maleDantianAnchorNormalized;
      case CultivatorGender.female:
        return femaleDantianAnchorNormalized;
    }
  }

  /// Computes the exact centered `BoxFit.cover` rectangle of the 9:16 master
  /// canvas inside [viewport].
  Rect computeCoveredSceneRect(Size viewport) {
    if (viewport.isEmpty) {
      return Rect.zero;
    }
    final double scale = math.max(
      viewport.width / referenceCanvasSize.width,
      viewport.height / referenceCanvasSize.height,
    );
    final double coveredWidth = referenceCanvasSize.width * scale;
    final double coveredHeight = referenceCanvasSize.height * scale;
    final double dx = (viewport.width - coveredWidth) / 2.0;
    final double dy = (viewport.height - coveredHeight) / 2.0;
    return Rect.fromLTWH(dx, dy, coveredWidth, coveredHeight);
  }

  /// Computes the exact viewport-space rectangle for the character sprite
  /// derived from [coveredSceneRect].
  Rect computeCharacterRect(Rect coveredSceneRect) {
    final double height =
        coveredSceneRect.height * characterTextureHeightFraction;
    final double width = height * characterAspectRatio;
    final double left = coveredSceneRect.left +
        coveredSceneRect.width * characterCenterXNormalized -
        width / 2.0;
    final double top = coveredSceneRect.top +
        coveredSceneRect.height * characterTextureTopNormalized;
    return Rect.fromLTWH(left, top, width, height);
  }

  /// Computes the exact viewport-space pivot point where the cultivator sits (`0.50, 0.72`).
  Offset computeCharacterGroundPivot(Rect coveredSceneRect) {
    return Offset(
      coveredSceneRect.left +
          coveredSceneRect.width * characterCenterXNormalized,
      coveredSceneRect.top +
          coveredSceneRect.height * characterGroundYNormalized,
    );
  }

  /// Computes the exact viewport-space Y coordinate of the seated base (`ny = 0.72`).
  double computeCharacterGroundY(Rect coveredSceneRect) {
    final Rect charRect = computeCharacterRect(coveredSceneRect);
    return charRect.top + charRect.height * characterGroundLocalYNormalized;
  }

  /// Computes the viewport-space rectangle for the ground contact shadow ellipse.
  Rect computeContactShadowRect(Rect coveredSceneRect) {
    return Rect.fromLTRB(
      coveredSceneRect.left +
          coveredSceneRect.width * contactShadowRectNormalized.left,
      coveredSceneRect.top +
          coveredSceneRect.height * contactShadowRectNormalized.top,
      coveredSceneRect.left +
          coveredSceneRect.width * contactShadowRectNormalized.right,
      coveredSceneRect.top +
          coveredSceneRect.height * contactShadowRectNormalized.bottom,
    );
  }

  /// Computes the viewport-space rectangle for the horizontally tiled mist band.
  Rect computeMistBandRect(Rect coveredSceneRect) {
    return Rect.fromLTWH(
      coveredSceneRect.left,
      coveredSceneRect.top + coveredSceneRect.height * mistTopNormalized,
      coveredSceneRect.width,
      coveredSceneRect.height * mistHeightNormalized,
    );
  }

  /// Maps the gender-specific lower-Dantian anchor into viewport coordinates
  /// inside [coveredSceneRect], coupled to [breathScale] around the seated
  /// ground pivot `(0.50, 0.72)` so breathing motion, character silhouette,
  /// and aura stay locked together frame-by-frame.
  Rect _mapNormalizedRect(Rect coveredSceneRect, Rect normalized) {
    return Rect.fromLTRB(
      coveredSceneRect.left + coveredSceneRect.width * normalized.left,
      coveredSceneRect.top + coveredSceneRect.height * normalized.top,
      coveredSceneRect.left + coveredSceneRect.width * normalized.right,
      coveredSceneRect.top + coveredSceneRect.height * normalized.bottom,
    );
  }

  /// Computes viewport-space rect for `water_shimmer.png` inside [coveredSceneRect].
  Rect computeWaterShimmerRect(Rect coveredSceneRect) =>
      _mapNormalizedRect(coveredSceneRect, waterShimmerRectNormalized);

  /// Computes viewport-space rect for `foliage_dapple.png` inside [coveredSceneRect].
  Rect computeFoliageDappleRect(Rect coveredSceneRect) =>
      _mapNormalizedRect(coveredSceneRect, foliageDappleRectNormalized);

  /// Computes viewport-space safe bounds for spiritual qi motes inside [coveredSceneRect].
  Rect computeQiMoteBoundsRect(Rect coveredSceneRect) =>
      _mapNormalizedRect(coveredSceneRect, qiMoteBoundsNormalized);

  /// Maps the gender-specific lower-Dantian anchor into viewport coordinates
  /// inside [coveredSceneRect], coupled to breathing scale (`breathScaleX` /
  /// `breathScale`) around the seated ground pivot `(0.50, 0.72)`.
  Offset computeDantianCenter(
    Rect coveredSceneRect, {
    CultivatorGender gender = CultivatorGender.male,
    double breathScale = 1.0,
    double? breathScaleX,
  }) {
    final Offset norm = dantianAnchorFor(gender);
    final Offset restPoint = Offset(
      coveredSceneRect.left + coveredSceneRect.width * norm.dx,
      coveredSceneRect.top + coveredSceneRect.height * norm.dy,
    );
    final double sx = breathScaleX ?? breathScale;
    final double sy = breathScale;
    if (sx == 1.0 && sy == 1.0) {
      return restPoint;
    }
    final Offset pivot = computeCharacterGroundPivot(coveredSceneRect);
    final Offset delta = restPoint - pivot;
    return Offset(
      pivot.dx + delta.dx * sx,
      pivot.dy + delta.dy * sy,
    );
  }
}
