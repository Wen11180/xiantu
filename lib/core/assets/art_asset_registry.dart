import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'art_asset_manifest.dart';

enum ResolvedAssetMode {
  approvedProduction,
  devDraftPreview,
  placeholder,
}

@immutable
class ResolvedArtAsset {
  const ResolvedArtAsset({
    required this.assetId,
    required this.mode,
    required this.entry,
    required this.report,
  });

  final String assetId;
  final ResolvedAssetMode mode;
  final ArtAssetEntry? entry;
  final AssetValidationReport? report;

  bool get shouldRenderAssetFile =>
      mode == ResolvedAssetMode.approvedProduction ||
      mode == ResolvedAssetMode.devDraftPreview;

  bool get isDraftPreview => mode == ResolvedAssetMode.devDraftPreview;
}

/// Central runtime registry enforcing the M1.1 asset approval gate:
///
/// 1. Validates path safety, status (`pending`/`draft`/`approved`/`rejected`),
///    license presence, SHA-256 format, actual bundle file presence, and
///    actual SHA-256 digest match.
/// 2. Production rendering ONLY permits assets that pass ALL checks.
/// 3. Development draft preview mode is strictly disabled in `kReleaseMode`
///    and only applies to `draft` assets whose file exists in the bundle,
///    carries a valid SHA-256 format, and matches the actual file digest.
class ArtAssetRegistry {
  ArtAssetRegistry(
    this.manifest, {
    Map<String, AssetValidationReport>? reports,
    bool isReleaseBuild = kReleaseMode,
  })  : _isReleaseBuild = isReleaseBuild,
        _byId = <String, ArtAssetEntry>{
          for (final ArtAssetEntry entry in manifest.assets) entry.id: entry,
        },
        _reports = reports ??
            <String, AssetValidationReport>{
              for (final ArtAssetEntry entry in manifest.assets)
                entry.id: validateMetadataOnly(entry),
            };

  static const String manifestBundlePath = 'assets/manifest.json';

  final ArtAssetManifest manifest;
  final bool _isReleaseBuild;
  final Map<String, ArtAssetEntry> _byId;
  final Map<String, AssetValidationReport> _reports;

  /// Loads `assets/manifest.json` and verifies every entry's actual bundle file
  /// presence and SHA-256 digest against the manifest.
  static Future<ArtAssetRegistry> loadFromBundle({
    AssetBundle? bundle,
    bool isReleaseBuild = kReleaseMode,
  }) async {
    final AssetBundle activeBundle = bundle ?? rootBundle;
    try {
      final String raw = await activeBundle.loadString(manifestBundlePath);
      final ArtAssetManifest manifest = ArtAssetManifest.fromJsonString(raw);
      final Map<String, AssetValidationReport> reports =
          <String, AssetValidationReport>{};

      for (final ArtAssetEntry entry in manifest.assets) {
        reports[entry.id] = await _validateWithBundle(entry, activeBundle);
      }

      return ArtAssetRegistry(
        manifest,
        reports: reports,
        isReleaseBuild: isReleaseBuild,
      );
    } catch (_) {
      return ArtAssetRegistry(
        ArtAssetManifest.empty(),
        isReleaseBuild: isReleaseBuild,
      );
    }
  }

  static Future<AssetValidationReport> _validateWithBundle(
    ArtAssetEntry entry,
    AssetBundle bundle,
  ) async {
    final List<AssetValidationIssue> issues = <AssetValidationIssue>[];
    if (entry.id.trim().isEmpty) {
      issues.add(AssetValidationIssue.emptyId);
    }
    if (!entry.hasSafeRelativePath) {
      issues.add(AssetValidationIssue.invalidPath);
    }
    if (entry.status == ArtAssetStatus.rejected) {
      issues.add(AssetValidationIssue.rejectedAsset);
    } else if (entry.status != ArtAssetStatus.approved) {
      issues.add(AssetValidationIssue.notApprovedStatus);
    }
    if (!entry.hasValidLicense) {
      issues.add(AssetValidationIssue.missingLicense);
    }
    if (!entry.hasValidSha256Format) {
      issues.add(AssetValidationIssue.missingOrInvalidSha256);
    }

    bool fileExists = false;
    bool sha256Matches = false;

    if (entry.hasSafeRelativePath) {
      try {
        final ByteData data = await bundle.load(entry.bundlePath);
        fileExists = true;
        if (entry.hasValidSha256Format) {
          final Uint8List bytes = data.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
          final String actualDigest = sha256.convert(bytes).toString();
          sha256Matches =
              actualDigest.toLowerCase() == entry.sha256!.trim().toLowerCase();
          if (!sha256Matches) {
            issues.add(AssetValidationIssue.sha256Mismatch);
          }
        }
      } catch (_) {
        fileExists = false;
        issues.add(AssetValidationIssue.fileNotBundled);
      }
    }

    return AssetValidationReport(
      entry: entry,
      fileExistsInBundle: fileExists,
      sha256Matches: sha256Matches,
      issues: List<AssetValidationIssue>.unmodifiable(issues),
    );
  }

  /// Synchronous metadata-only validation fallback for lightweight unit tests.
  static AssetValidationReport validateMetadataOnly(
    ArtAssetEntry entry, {
    bool fileExistsInBundle = false,
    bool sha256Matches = false,
  }) {
    final List<AssetValidationIssue> issues = <AssetValidationIssue>[];
    if (entry.id.trim().isEmpty) {
      issues.add(AssetValidationIssue.emptyId);
    }
    if (!entry.hasSafeRelativePath) {
      issues.add(AssetValidationIssue.invalidPath);
    }
    if (entry.status == ArtAssetStatus.rejected) {
      issues.add(AssetValidationIssue.rejectedAsset);
    } else if (entry.status != ArtAssetStatus.approved) {
      issues.add(AssetValidationIssue.notApprovedStatus);
    }
    if (!entry.hasValidLicense) {
      issues.add(AssetValidationIssue.missingLicense);
    }
    if (!entry.hasValidSha256Format) {
      issues.add(AssetValidationIssue.missingOrInvalidSha256);
    }
    if (!fileExistsInBundle) {
      issues.add(AssetValidationIssue.fileNotBundled);
    } else if (entry.hasValidSha256Format && !sha256Matches) {
      issues.add(AssetValidationIssue.sha256Mismatch);
    }
    return AssetValidationReport(
      entry: entry,
      fileExistsInBundle: fileExistsInBundle,
      sha256Matches: sha256Matches,
      issues: List<AssetValidationIssue>.unmodifiable(issues),
    );
  }

  ArtAssetEntry? entryFor(String id) => _byId[id];

  AssetValidationReport? reportFor(String id) => _reports[id];

  bool isProductionReady(String id) =>
      _reports[id]?.isProductionReady ?? false;

  /// Resolves how an asset slot should render given [allowDevDraftPreview].
  /// In release builds, [allowDevDraftPreview] is strictly ignored.
  ResolvedArtAsset resolve(
    String id, {
    bool allowDevDraftPreview = false,
  }) {
    final ArtAssetEntry? entry = _byId[id];
    final AssetValidationReport? report = _reports[id];
    if (entry == null || report == null) {
      return ResolvedArtAsset(
        assetId: id,
        mode: ResolvedAssetMode.placeholder,
        entry: entry,
        report: report,
      );
    }

    if (report.isProductionReady) {
      return ResolvedArtAsset(
        assetId: id,
        mode: ResolvedAssetMode.approvedProduction,
        entry: entry,
        report: report,
      );
    }

    if (!_isReleaseBuild &&
        allowDevDraftPreview &&
        entry.status == ArtAssetStatus.draft &&
        entry.hasSafeRelativePath &&
        report.fileExistsInBundle &&
        entry.hasValidSha256Format &&
        report.sha256Matches) {
      return ResolvedArtAsset(
        assetId: id,
        mode: ResolvedAssetMode.devDraftPreview,
        entry: entry,
        report: report,
      );
    }

    return ResolvedArtAsset(
      assetId: id,
      mode: ResolvedAssetMode.placeholder,
      entry: entry,
      report: report,
    );
  }

  List<ArtAssetEntry> get allAssets => manifest.assets;

  List<ArtAssetEntry> get approvedReadyAssets => manifest.assets
      .where((ArtAssetEntry e) => isProductionReady(e.id))
      .toList(growable: false);

  List<ArtAssetEntry> assetsByStatus(ArtAssetStatus status) => manifest.assets
      .where((ArtAssetEntry e) => e.status == status)
      .toList(growable: false);

  /// Human-readable Chinese slot title.
  static String displayTitleFor(String id) {
    switch (id) {
      case 'mortal_scene':
        return '凡人道场 · 山野草庐';
      case 'mortal_scene_night':
        return '凡人道场 · 月夜草庐（可选配对）';
      case 'mortal_foreground_night':
        return '凡人月夜前景（可选配对）';
      case 'qi_scene':
        return '炼气道场 · 幽静竹林';
      case 'male_mortal':
        return '男修立绘 · 凡人布衣';
      case 'female_mortal':
        return '女修立绘 · 凡人布衣';
      case 'male_qi':
        return '男修立绘 · 炼气青绿';
      case 'female_qi':
        return '女修立绘 · 炼气青绿';
      case 'meridian_base':
        return '周天化身 · 素纸盘坐';
      case 'mist':
        return '云雾漂移透明贴图';
      case 'mortal_foreground':
        return '凡人前景 · 老松石阶';
      case 'qi_foreground':
        return '炼气前景 · 翠竹青石';
      case 'breakthrough_qi':
        return '凡人→炼气 突破过场视频';
      case 'mortal_water_shimmer':
        return '凡人道场 · 流水微光覆盖层（可选草稿）';
      case 'mortal_foliage_dapple':
        return '凡人道场 · 草木微光覆盖层（可选草稿）';
      case 'ambient_audio_mortal_dawn':
        return '凡人道场 · 清晨环境音循环（可选草稿）';
      case 'ambient_audio_mortal_night':
        return '凡人道场 · 月夜环境音循环（可选草稿）';
      case 'ambient_audio':
        return '道场环境白噪音与古琴余韵';
      default:
        return id;
    }
  }

  static String specSummaryFor(String id) {
    switch (id) {
      case 'mortal_scene':
      case 'qi_scene':
        return '9:16 竖屏 ≥1440×2560 WebP · 宋代青绿山水 · 无人物无文字';
      case 'male_mortal':
      case 'female_mortal':
      case 'male_qi':
      case 'female_qi':
        return '透明通道 PNG · 工笔淡彩打坐 · 保持脸型/身形/发型身份一致';
      case 'meridian_base':
        return '透明通道 PNG · 素纸盘坐化身 · 与程序金线经脉分离';
      case 'mist':
      case 'mortal_foreground':
      case 'qi_foreground':
        return '透明通道 PNG · 9:16 分层遮罩 · 与母图同纸质光源';
      case 'breakthrough_qi':
        return 'H.264 MP4 · 8秒固定镜头 · 无文字无爆炸 · 可跳过';
      case 'mortal_water_shimmer':
        return '384×640 透明 PNG · 共享单纹理双实例错相流水微光';
      case 'mortal_foliage_dapple':
        return '512×472 透明 PNG · 松冠与竹林微风斑驳微光';
      case 'ambient_audio_mortal_dawn':
      case 'ambient_audio_mortal_night':
      case 'ambient_audio':
        return 'MP3 CBR 160kbps · 44.1kHz stereo · -18 LUFS · 循环无缝 · 支持静音';
      default:
        return '待补充规格';
    }
  }

  static String issueLabel(AssetValidationIssue issue) {
    switch (issue) {
      case AssetValidationIssue.emptyId:
        return '缺少资产 ID';
      case AssetValidationIssue.invalidPath:
        return '非法文件路径';
      case AssetValidationIssue.notApprovedStatus:
        return '尚未人工审批 (非 approved)';
      case AssetValidationIssue.rejectedAsset:
        return '已被审核驳回 (rejected)';
      case AssetValidationIssue.missingLicense:
        return '缺少授权信息 (license)';
      case AssetValidationIssue.missingOrInvalidSha256:
        return '缺少或格式错误的 SHA256';
      case AssetValidationIssue.fileNotBundled:
        return '应用包内缺少实体文件';
      case AssetValidationIssue.sha256Mismatch:
        return '文件 SHA256 校验和不匹配';
    }
  }
}
