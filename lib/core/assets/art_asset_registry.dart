import 'package:flutter/services.dart';

import 'art_asset_manifest.dart';

/// Central runtime registry that binds every visual/audio slot to assets/manifest.json.
/// Guarantees that pending or unapproved assets are explicitly flagged as placeholders
/// and never misrepresented as approved commercial art.
class ArtAssetRegistry {
  ArtAssetRegistry(this.manifest)
      : _byId = <String, ArtAssetEntry>{
          for (final ArtAssetEntry entry in manifest.assets) entry.id: entry,
        };

  static const String manifestBundlePath = 'assets/manifest.json';

  final ArtAssetManifest manifest;
  final Map<String, ArtAssetEntry> _byId;

  static Future<ArtAssetRegistry> loadFromBundle([AssetBundle? bundle]) async {
    final AssetBundle activeBundle = bundle ?? rootBundle;
    try {
      final String raw = await activeBundle.loadString(manifestBundlePath);
      return ArtAssetRegistry(ArtAssetManifest.fromJsonString(raw));
    } catch (_) {
      return ArtAssetRegistry(ArtAssetManifest.empty());
    }
  }

  ArtAssetEntry? entryFor(String id) => _byId[id];

  bool isApproved(String id) => _byId[id]?.isApproved ?? false;

  List<ArtAssetEntry> get allAssets => manifest.assets;

  List<ArtAssetEntry> get pendingAssets => manifest.assets
      .where((ArtAssetEntry e) => !e.isApproved)
      .toList(growable: false);

  List<ArtAssetEntry> get approvedAssets => manifest.assets
      .where((ArtAssetEntry e) => e.isApproved)
      .toList(growable: false);

  /// Human-readable Chinese slot description for manifest inspection and placeholder tags.
  static String displayTitleFor(String id) {
    switch (id) {
      case 'mortal_scene':
        return '凡人道场母图 · 山野草庐';
      case 'qi_scene':
        return '炼气道场母图 · 幽静竹林';
      case 'male_mortal':
        return '男修打坐立绘 · 凡人布衣';
      case 'female_mortal':
        return '女修打坐立绘 · 凡人布衣';
      case 'male_qi':
        return '男修打坐立绘 · 炼气青绿衣纹';
      case 'female_qi':
        return '女修打坐立绘 · 炼气青绿衣纹';
      case 'meridian_base':
        return '周天修炼化身 · 素纸盘坐';
      case 'mist':
        return '云雾漂移透明贴图';
      case 'mortal_foreground':
        return '凡人前景遮罩 · 老松石阶';
      case 'qi_foreground':
        return '炼气前景遮罩 · 翠竹青石';
      case 'breakthrough_qi':
        return '凡人→炼气 8秒水墨突破视频';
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
      case 'ambient_audio':
        return 'MP3/OGG · 循环无缝 · 支持静音';
      default:
        return '待补充规格';
    }
  }
}
