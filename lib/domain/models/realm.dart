import 'package:flutter/foundation.dart';

/// All 11 cultivation realms in canonical order per docs/PRODUCT.md.
/// In M1 / V0.2, only [mortal] and [qiRefining] are active; the remaining 9
/// realms are retained in data and displayed as locked on the Immortal Path.
enum RealmId {
  mortal,
  qiRefining,
  foundation,
  goldenCore,
  nascentSoul,
  spiritTransformation,
  voidRefining,
  bodyIntegration,
  mahayana,
  tribulation,
  ascension,
}

@immutable
class RealmDefinition {
  const RealmDefinition({
    required this.id,
    required this.order,
    required this.name,
    required this.pinyin,
    required this.techniqueName,
    required this.sceneTitle,
    required this.sceneSummary,
    required this.poetryLine,
    required this.efficiencyPercent,
    required this.breakthroughThreshold,
    required this.m1Unlocked,
    required this.sceneAssetId,
    required this.foregroundAssetId,
  });

  final RealmId id;
  final int order;
  final String name;
  final String pinyin;
  final String techniqueName;
  final String sceneTitle;
  final String sceneSummary;
  final String poetryLine;

  /// Integer percentage for fixed-point arithmetic (e.g. 100 = 1.00x, 115 = 1.15x).
  final int efficiencyPercent;

  /// Cultivation required to break through to the next realm, or null if locked/terminal in M1.
  final int? breakthroughThreshold;

  /// Whether playable in M1 vertical slice.
  final bool m1Unlocked;

  /// Corresponding scene background asset ID in assets/manifest.json (null for M4+ locked realms).
  final String? sceneAssetId;

  /// Corresponding foreground overlay asset ID in assets/manifest.json.
  final String? foregroundAssetId;

  double get efficiencyMultiplier => efficiencyPercent / 100.0;
}

class RealmCatalog {
  const RealmCatalog._();

  static const List<RealmDefinition> all = <RealmDefinition>[
    RealmDefinition(
      id: RealmId.mortal,
      order: 1,
      name: '凡人',
      pinyin: 'Fanren',
      techniqueName: '基础吐纳术',
      sceneTitle: '山野草庐',
      sceneSummary: '远山云烟、朴素草庐、清溪石阶与老松，静坐吐纳，静待第一缕灵气。',
      poetryLine: '尘身初静，步履生微风。',
      efficiencyPercent: 100,
      breakthroughThreshold: 100,
      m1Unlocked: true,
      sceneAssetId: 'mortal_scene',
      foregroundAssetId: 'mortal_foreground',
    ),
    RealmDefinition(
      id: RealmId.qiRefining,
      order: 2,
      name: '炼气',
      pinyin: 'Lianqi',
      techniqueName: '引气诀',
      sceneTitle: '幽静竹林',
      sceneSummary: '苍翠竹林、青石蒲团、薄雾溪流，淡金灵气自山岚间缓缓收束。',
      poetryLine: '竹影清风起，引气入丹田。',
      efficiencyPercent: 115,
      breakthroughThreshold: null, // M1 vertical slice stops at Qi Refining.
      m1Unlocked: true,
      sceneAssetId: 'qi_scene',
      foregroundAssetId: 'qi_foreground',
    ),
    RealmDefinition(
      id: RealmId.foundation,
      order: 3,
      name: '筑基',
      pinyin: 'Zhuji',
      techniqueName: '筑基心法',
      sceneTitle: '云崖古亭',
      sceneSummary: '后续版本解锁 · 稳固道基，灵气化液。',
      poetryLine: '百脉既通，道基初成。',
      efficiencyPercent: 130,
      breakthroughThreshold: null,
      m1Unlocked: false,
      sceneAssetId: null,
      foregroundAssetId: null,
    ),
    RealmDefinition(
      id: RealmId.goldenCore,
      order: 4,
      name: '金丹',
      pinyin: 'Jindan',
      techniqueName: '凝丹真诀',
      sceneTitle: '松涛云海',
      sceneSummary: '后续版本解锁 · 聚气成丹，照见本心。',
      poetryLine: '一粒金丹吞入腹，始知我命不由天。',
      efficiencyPercent: 150,
      breakthroughThreshold: null,
      m1Unlocked: false,
      sceneAssetId: null,
      foregroundAssetId: null,
    ),
    RealmDefinition(
      id: RealmId.nascentSoul,
      order: 5,
      name: '元婴',
      pinyin: 'Yuanying',
      techniqueName: '养婴秘典',
      sceneTitle: '灵峰仙瀑',
      sceneSummary: '后续版本解锁 · 碎丹成婴，神游太虚。',
      poetryLine: '丹破婴生，紫府长明。',
      efficiencyPercent: 175,
      breakthroughThreshold: null,
      m1Unlocked: false,
      sceneAssetId: null,
      foregroundAssetId: null,
    ),
    RealmDefinition(
      id: RealmId.spiritTransformation,
      order: 6,
      name: '化神',
      pinyin: 'Huashen',
      techniqueName: '化神游天诀',
      sceneTitle: '云巅问道台',
      sceneSummary: '后续版本解锁 · 炼精化气，炼气化神。',
      poetryLine: '神合天地，意动山河。',
      efficiencyPercent: 200,
      breakthroughThreshold: null,
      m1Unlocked: false,
      sceneAssetId: null,
      foregroundAssetId: null,
    ),
    RealmDefinition(
      id: RealmId.voidRefining,
      order: 7,
      name: '炼虚',
      pinyin: 'Lianxu',
      techniqueName: '太虚观想经',
      sceneTitle: '虚空星涧',
      sceneSummary: '后续版本解锁 · 返虚入道，观照微茫。',
      poetryLine: '虚室生白，万象归寂。',
      efficiencyPercent: 230,
      breakthroughThreshold: null,
      m1Unlocked: false,
      sceneAssetId: null,
      foregroundAssetId: null,
    ),
    RealmDefinition(
      id: RealmId.bodyIntegration,
      order: 8,
      name: '合体',
      pinyin: 'Heti',
      techniqueName: '天人合一诀',
      sceneTitle: '昆仑雪顶',
      sceneSummary: '后续版本解锁 · 形神俱妙，与道合真。',
      poetryLine: '山川即我，我即山川。',
      efficiencyPercent: 260,
      breakthroughThreshold: null,
      m1Unlocked: false,
      sceneAssetId: null,
      foregroundAssetId: null,
    ),
    RealmDefinition(
      id: RealmId.mahayana,
      order: 9,
      name: '大乘',
      pinyin: 'Dacheng',
      techniqueName: '大乘无极经',
      sceneTitle: '九重云阙',
      sceneSummary: '后续版本解锁 · 道果圆融，待时飞举。',
      poetryLine: '万法归一，静候天门。',
      efficiencyPercent: 300,
      breakthroughThreshold: null,
      m1Unlocked: false,
      sceneAssetId: null,
      foregroundAssetId: null,
    ),
    RealmDefinition(
      id: RealmId.tribulation,
      order: 10,
      name: '渡劫',
      pinyin: 'Dujie',
      techniqueName: '问心渡劫录',
      sceneTitle: '雷云绝壁',
      sceneSummary: '后续版本解锁 · 历劫明心，蜕凡成圣。',
      poetryLine: '风云雷动，道心不移。',
      efficiencyPercent: 350,
      breakthroughThreshold: null,
      m1Unlocked: false,
      sceneAssetId: null,
      foregroundAssetId: null,
    ),
    RealmDefinition(
      id: RealmId.ascension,
      order: 11,
      name: '飞升成仙',
      pinyin: 'Feisheng',
      techniqueName: '太清飞升录',
      sceneTitle: '沧溟仙境',
      sceneSummary: '后续版本解锁 · 功德圆满，踏云飞升。',
      poetryLine: '长风破云去，仙途自此明。',
      efficiencyPercent: 400,
      breakthroughThreshold: null,
      m1Unlocked: false,
      sceneAssetId: null,
      foregroundAssetId: null,
    ),
  ];

  static RealmDefinition byId(RealmId id) {
    return all.firstWhere((RealmDefinition r) => r.id == id);
  }

  static RealmDefinition? nextM1Realm(RealmId current) {
    if (current == RealmId.mortal) {
      return byId(RealmId.qiRefining);
    }
    return null;
  }
}
