import 'dart:math' as math;
import 'dart:ui';

/// Coordinate transform and anchor configuration for Mortal Dojo scene composition.
///
/// Sourced from pinned art delivery `art/dojo-001@68c265a59748bf5fcf04cfb99935ff8f8b496e1c`
/// (`art/drafts/dojo-001/anchors.json`) and `docs/ART_INTEGRATION_CONTRACT.md`.
///
/// All layered art elements (background, mist, contact shadow, character, Dantian
/// aura, and fixed foreground) MUST be positioned inside the exact same centered
/// [computeCoveredSceneRect] so aspect ratios (9:16, 9:19.5, 9:20) never introduce
/// inter-layer drift or misalign the cultivator from the stone meditation platform.
class DojoSceneAnchors {
  const DojoSceneAnchors({
    this.referenceCanvasSize = const Size(1440, 2560),
    this.characterAspectRatio = 1080 / 1920,
    this.characterCenterXNormalized = 0.50,
    this.characterGroundYNormalized = 0.72,
    this.characterGroundLocalYNormalized = 0.92,
    this.characterTextureHeightFraction = 0.42,
    this.contactShadowRectNormalized = const Rect.fromLTRB(
      0.357,
      0.712,
      0.643,
      0.728,
    ),
    this.contactShadowMaxAlpha = 0.1765,
    this.mistTopReferencePx = 550.0,
    this.mistHeightReferencePx = 810.0,
    this.mistAlphaMultiplier = 0.42,
    // TODO(DOJO-001-R1): Temporary Dantian world anchor from anchors.json (`[0.50, 0.56]`).
    // Independent review (agents/reviews/DOJO-001-review-01.md) flagged that `0.56` sits
    // near upper back / shoulder for the current seated silhouette and will be refined
    // to waist/lower-abdomen projection in DOJO-001-R1. Keep configurable until R1 lands.
    this.dantianAnchorNormalized = const Offset(0.50, 0.56),
  });

  /// Default pinned DOJO-001 (68c265a59748bf5fcf04cfb99935ff8f8b496e1c) anchors.
  static const DojoSceneAnchors mortalDojoDraft = DojoSceneAnchors();

  /// Master 9:16 scene canvas dimensions in pixels (`1440 x 2560`).
  final Size referenceCanvasSize;

  /// Character sprite intrinsic aspect ratio (`1080 / 1920 = 0.5625`).
  final double characterAspectRatio;

  /// Horizontal anchor of cultivator center on master canvas (`0.50`).
  final double characterCenterXNormalized;

  /// World Y coordinate where the cultivator's seated base touches the stone (`0.72`).
  final double characterGroundYNormalized;

  /// Local normalized Y inside the character sprite corresponding to seated base (`0.92`).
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

  /// Configurable temporary Dantian aura anchor in normalized master-canvas coordinates.
  /// Marked temporary pending `DOJO-001-R1` waist/abdomen projection refinement.
  final Offset dantianAnchorNormalized;

  /// Normalized top Y of the character texture so local ground lands exactly on
  /// [characterGroundYNormalized]: `0.72 - 0.42 * 0.92 = 0.3336`.
  double get characterTextureTopNormalized =>
      characterGroundYNormalized -
      characterTextureHeightFraction * characterGroundLocalYNormalized;

  double get mistTopNormalized =>
      mistTopReferencePx / referenceCanvasSize.height;

  double get mistHeightNormalized =>
      mistHeightReferencePx / referenceCanvasSize.height;

  /// Computes the exact centered `BoxFit.cover` rectangle of the 9:16 master
  /// canvas inside [viewport].
  ///
  /// For 9:16 viewports, `rect == Offset.zero & viewport`.
  /// For taller viewports (9:19.5, 9:20), the scene scales to match `viewport.height`
  /// and crops symmetrically on left/right (`rect.left < 0`, `rect.top == 0`).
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

  /// Maps [dantianAnchorNormalized] into viewport coordinates inside [coveredSceneRect].
  Offset computeDantianCenter(Rect coveredSceneRect) {
    return Offset(
      coveredSceneRect.left +
          coveredSceneRect.width * dantianAnchorNormalized.dx,
      coveredSceneRect.top +
          coveredSceneRect.height * dantianAnchorNormalized.dy,
    );
  }
}
