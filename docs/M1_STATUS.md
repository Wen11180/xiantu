# 仙途 Xiantu — M1 / V0.2 美术垂直切片状态报告

- **开发分支**：`phase/m1-art-slice`
- **基线提交**：`959aceac8e6eba5993ad76abe806af3ea4c60044`
- **Flutter / Dart 版本**：Flutter `3.50.2` (channel stable) / Dart `3.14.2`
- **当前状态**：已完成 M1 工程架构、核心四页、纯函数修为引擎、本地持久化、多图层场景渲染系统、国风设计系统、标准化 AI 美术接入机制及自动化测试；**等待独立审查与真机设备验收，未合并主分支，未进入 M2**。

---

## 1. 工程结构与模块化架构

项目采用严格分层的模块化架构，美术与逻辑完全解耦，为 M2（AI 美术流水线）、M3（真实运动传感器与后台同步）、M4（11 境界完整内容）预留清晰扩展接口：

```text
lib/
├── main.dart                                      # 应用入口，装配 SharedPreferences 与 ArtAssetRegistry
├── app/
│   └── xiantu_app.dart                            # 根组件、主题挂载与引导/主框架路由
├── core/
│   ├── assets/
│   │   ├── art_asset_manifest.dart                # 强类型解析 assets/manifest.json
│   │   ├── art_asset_registry.dart                # 资产状态注册表（强制人工 approved 门禁）
│   │   └── art_asset_slot.dart                    # 标准化 AI 资产插槽与诚实占位组件
│   ├── settings/
│   │   └── app_settings.dart                      # 昼夜/雨雪/减少动态/低功耗/静音设置模型
│   └── theme/
│       ├── xiantu_colors.dart                     # 美术圣经色板（宣纸白/松烟墨/苍山绿/石青/灵气金/朱砂红）
│       ├── xiantu_typography.dart                 # 宋体短标题 + 清晰中文正文 + 等宽数字排版
│       ├── xiantu_theme.dart                      # 统一国风 ThemeData
│       └── xiantu_widgets.dart                    # 朱砂印章、宣纸卡片、淡金细边按钮、模拟标识、四页底部导航
├── domain/
│   ├── models/
│   │   ├── realm.dart                             # 全部 11 境界数据模型（M1 开放凡人/炼气，锁定其余 9 境）
│   │   ├── movement_event.dart                    # 含唯一 eventId 与本地日期键的运动事件模型
│   │   └── cultivator.dart                        # 定点数（10^6 精度）修士状态、男女化身与突破记录
│   └── engine/
│       └── cultivation_engine.dart                # 纯函数修为引擎（跨阈值拆分、溢出结转、幂等去重、非负约束）
├── data/
│   ├── repositories/
│   │   ├── cultivation_repository.dart            # 持久化抽象契约（便于 M3 切换 SQLite/Drift）
│   │   └── shared_prefs_cultivation_repository.dart # SharedPreferences JSON 持久化实现
│   └── sources/
│       ├── movement_source.dart                   # 运动源抽象契约（预留 HealthKit / Health Connect）
│       └── simulated_movement_source.dart         # M1 模拟步行与主动修炼事件源
├── state/
│   └── xiantu_controller.dart                     # 全局状态编排（引擎调用、持久化、主动修炼会话、突破过场）
├── rendering/
│   ├── scene_composer.dart                        # 9:16 六层场景合成器（背景/云雾/人物呼吸/前景/灵气/昼夜雨雪）
│   └── layers/
│       ├── mist_layer.dart                        # 慢速云雾飘移层
│       ├── qi_particle_layer.dart                 # 淡金灵气漂浮/收束粒子层
│       ├── lighting_layer.dart                    # 同母图派生昼夜光影层（晨曦/白昼/暮色/夜色）
│       ├── weather_layer.dart                     # 独立雨雪粒子层（支持减少动态与低功耗）
│       └── meridian_flow_layer.dart               # 与人物分离的虚构周天金线与丹田微光层
└── features/
    ├── onboarding/onboarding_screen.dart          # 可跳过水墨序章与男女化身/道号创建
    ├── shell/main_shell.dart                      # 四页底部导航框架与突破过场宿主
    ├── dojo/dojo_page.dart                        # 道场页（全屏场景、修为进度、模拟步行、天时演示抽屉）
    ├── practice/practice_page.dart                # 修炼页（周天经脉、主动修炼计时/暂停/模拟步履/收功）
    ├── path/immortal_path_page.dart               # 仙途页（11 境界长卷、锁定展示、突破过场重温）
    ├── profile/self_profile_page.dart             # 吾身页（男女切换、道号编辑、统计、资产清单检视、无障碍设置）
    └── breakthrough/breakthrough_overlay.dart     # 8 秒水墨破境过场（可跳过、静态降级、重播不改数值）
```

---

## 2. 已完成功能清单

- **独立纯函数修为引擎（`CultivationEngine`）**
  - 采用 `1,000,000` 倍定点数整数运算，保证 `0.05` 基础步率、`×2` 主动加成、`×0.45` 超过 8000 步递减及 `1.15×` 炼气效率组合计算零浮点误差。
  - 实现**双边界跨阈值拆分**：单次事件同时跨越每日 8000 步递减阈值与凡人→炼气 100 修为阈值时，精确分段计算并按 `1.15×` 溢出结转。
  - 严格执行事件唯一 `eventId` 幂等去重、负数/零步数拦截、纯计时不凭空增修为、M1 演示停在炼气不越界进入筑基。
- **凡人至炼气完整闭环与持久化**
  - 新用户零修为凡人起步，2 次 1000 步模拟步行（或 1 次 1000 步主动修炼）自动晋入炼气，解锁「引气诀」与「幽静竹林」道场。
  - 主动修炼期间锁定日常模拟步数防止重复计步，暂停不扣除修为与步数，收功时以单条唯一事件归气丹田。
  - 突破仅触发一次，过场支持跳过、减少动态静态替代与无副作用重播；重启后完整恢复角色性别、道号、修为、步数、已处理事件集合与已确认突破记录。
- **多图层场景渲染与国风设计系统**
  - 全屏 9:16 分层合成：背景母图 → 慢速云雾 → 人物打坐呼吸（65%–75% 画高带）→ 前景遮罩 → 淡金灵气 → 昼夜派生光影 → 雨雪粒子。
  - 支持「减少动态模式」与「低功耗模式（降帧/减粒子）」，同步响应系统 `MediaQuery.disableAnimations`。
  - 严格遵循 `docs/ART_BIBLE.md` 与 `docs/UI_REFERENCE.md`，未引入任何未经批准的概念图玩法（无**法宝、行囊、气血、真气、体魄、神识、户外/连续奖励、固定步数目标、排行榜、宗门、广告、服务器及真实传感器**）。
- **标准化 AI 美术资源接入机制**
  - 运行时读取 `assets/manifest.json`；仅当资产 `status == "approved"` 时加载正式文件，未审批或缺失文件均渲染带明确 ID、路径与状态的诚实宣纸占位框，**杜绝以简陋矢量绘图冒充最终商业美术**。

---

## 3. 启动方式

```bash
# 1. 获取依赖
flutter pub get

# 2. 运行静态分析与全部自动化测试
flutter analyze
flutter test

# 3. 在可用设备启动（推荐 Android 模拟器/真机，或 Chrome Web 调试）
flutter run -d android
# 或 Web 调试预览：
flutter run -d chrome
```

---

## 4. 真实测试与静态分析结果

以下均为当前仓库真实执行结果，无任何伪造或跳过项：

| 检查项 | 命令 | 实际结果 | 备注 |
| --- | --- | --- | --- |
| 单元测试（修为引擎） | `flutter test test/domain/cultivation_engine_test.dart` | **9 / 9 通过** | 覆盖零起点、2×1000步破境、幂等去重、零/负步与纯计时拦截、×2 主动加成、跨境界/跨 8000 步/双边界拆分、炼气封顶 |
| 单元测试（持久化与控制器） | `flutter test test/data/persistence_and_controller_test.dart` | **2 / 2 通过** | 覆盖冷重启恢复、已确认突破不重复触发、主动修炼防重复计步、暂停不扣修为、重播不影响数值 |
| 组件端到端测试 | `flutter test test/widget_test.dart` | **2 / 2 通过** | 覆盖序章→化身→道场→破境→修炼→仙途→吾身四页闭环、昼夜雨雪切换、资产清单展示与未批准玩法缺失校验 |
| Skia 界面渲染截图回归 | `flutter test test/screenshots_capture_test.dart` | **1 / 1 通过** | 780×1688 (390×844 @ 2× DPR) 移动端视口生成 8 张真实渲染截图 |
| 静态分析 | `flutter analyze` | **0 error，0 warning** | 存在 21 条 Flutter 3.50 `info` 提示（`package:flutter/material.dart` 迁移至 `material_ui` 建议）；为保持 Flutter 3.x 主流版本兼容性暂保留标准导入 |
| Web 发布包构建 | `flutter build web --release` | **构建成功（40.7s）** | 生成完整 `build/web` 发布产物 |

---

## 5. 运行截图索引

> 说明：由于当前 Linux 沙盒无 Android 模拟器/真机且系统 Chrome 策略禁止访问 `127.0.0.1`，以下 8 张截图均通过 **Flutter 原生 Skia 渲染引擎**（`test/screenshots_capture_test.dart`，加载真实 `Roboto`、`MaterialIcons`、`Noto Serif CJK SC` 与 `Noto Sans CJK SC` 字体，在 `390×844 @ 2× DPR` 移动视口下）真实渲染生成，可用于布局、排版、安全区、对比度与占位标识审查：

- `docs/screenshots/01_onboarding.png` — 水墨序章页
- `docs/screenshots/02_dojo_mortal.png` — 道场（凡人 · 山野草庐 · 晨曦晴朗 · 明确美术占位与模拟标识）
- `docs/screenshots/03_dojo_night_snow.png` — 道场（夜色光影派生 + 飞雪粒子层）
- `docs/screenshots/04_breakthrough_qi.png` — 凡人→炼气 8 秒突破过场（水墨转场 + 丹田微光 + 功法解锁）
- `docs/screenshots/05_dojo_qi.png` — 道场（炼气 · 幽静竹林 · 效率 1.15×）
- `docs/screenshots/06_practice.png` — 修炼（周天运转 · 人物与金线分离 · 主动步履与暂停控制）
- `docs/screenshots/07_immortal_path.png` — 仙途（11 境界长卷 · 凡人/炼气开放 · 其余 9 境锁定 · 重温破境入口）
- `docs/screenshots/08_self_profile.png` — 吾身（男女切换、道号、累计统计、无障碍设置与 AI 美术清单入口）

---

## 6. 美术资源缺口与标准化资产需求清单

当前 `assets/manifest.json` 中 **12 / 12 项正式美术与音频资产全部为 `pending` 状态**（仓库基线仅含文档，尚无正式图片/视频/音频文件，且 `docs/references/ui-concept-v1.png` 尚未入库）。接入流程：生成资产 → 放入对应 `assets/` 路径 → 补齐 `source / license / model / reference / prompt / sha256` → 人工视觉验收通过后将 `status` 改为 `approved` 即可由 `ArtAssetSlot` 自动生效。

| 资产 ID | 类型 | 计划路径 | 当前状态 | 规格与美术圣经要求 |
| --- | --- | --- | --- | --- |
| `mortal_scene` | `scene` | `assets/mortal/background.webp` | `pending` | 9:16 竖屏 ≥1440×2560 WebP；宋代高远深远青绿山水，远山云烟、朴素草庐、溪流石阶老松、右下打坐台，上下留白，无人物/文字/UI |
| `qi_scene` | `scene` | `assets/qi/background.webp` | `pending` | 9:16 竖屏 ≥1440×2560 WebP；与 `mortal_scene` 同纸质/笔触/光源，幽静竹林、青石蒲团、远山薄雾与溪流，无人物/文字/法阵 |
| `male_mortal` | `character` | `assets/characters/male_mortal.png` | `pending` | 透明通道 PNG；工笔淡彩成年男修，素色交领布衣、束发、打坐全身，需先立正/侧/背身份参考 |
| `female_mortal` | `character` | `assets/characters/female_mortal.png` | `pending` | 透明通道 PNG；工笔淡彩成年女修，素色交领布衣、挽髻、打坐全身，需先立身份参考 |
| `male_qi` | `character` | `assets/characters/male_qi.png` | `pending` | 透明通道 PNG；严格保持 `male_mortal` 脸型、身形、发型与坐姿，仅增加少量青绿衣纹 |
| `female_qi` | `character` | `assets/characters/female_qi.png` | `pending` | 透明通道 PNG；严格保持 `female_mortal` 脸型、身形、发型与坐姿，仅增加少量青绿衣纹 |
| `meridian_base` | `character` | `assets/practice/meridian.png` | `pending` | 透明通道 PNG；素纸盘坐化身，留白克制，**不含经脉金线**（由 `MeridianFlowLayer` 独立叠加） |
| `mist` | `overlay` | `assets/shared/mist.png` | `pending` | 透明通道 PNG；柔和宣纸水墨云雾纹理，用于替换/增强程序云雾层 |
| `mortal_foreground` | `overlay` | `assets/mortal/foreground.png` | `pending` | 透明通道 PNG；9:16 前景老松枝叶/石阶边缘遮罩，与母图光源一致 |
| `qi_foreground` | `overlay` | `assets/qi/foreground.png` | `pending` | 透明通道 PNG；9:16 前景翠竹枝叶/青石边缘遮罩，与母图光源一致 |
| `breakthrough_qi` | `video` | `assets/breakthrough/qi.mp4` | `pending` | H.264 MP4，8 秒固定镜头（0-2s 薄雾、2-4s 淡金墨点汇聚、4-6s 丹田微亮、6-8s 水墨转场至竹林），无文字/无镜头狂摇/无爆炸 |
| `ambient_audio` | `audio` | `assets/shared/ambient.mp3` | `pending` | 无缝循环环境白噪音与克制古琴余韵，支持静音切换 |

---

## 7. 待解决问题与未验证项（诚实记录）

1. **Android 模拟器 / 真机设备验收尚未完成**：当前执行环境为无 Android SDK 的 Linux 容器，无法运行 `flutter run -d android` 或采集真实设备型号、60fps/30fps 帧耗时、冷启动耗时与内存占用数据。待在配备 Android SDK / 真机的环境实测后补录真实性能数据。
2. **正式 AI 美术素材与 UI 概念原图尚未入库**：`docs/references/ui-concept-v1.png` 与 `assets/manifest.json` 的 12 项正式资产均待接入与人工评审；在正式美术验收通过前，当前切片仅作为工程与视觉框架验证，不得称为商业成品。
3. **音频与视频播放插件预留**：待 `breakthrough_qi`（MP4）与 `ambient_audio`（MP3）正式资产入库后，在对应插槽接入 `video_player` / `just_audio`（当前已提供完整的程序水墨转场与静音配置接口）。

---

## 8. 下一阶段建议（等待独立审查后推进）

1. **先完成本轮 M1 独立审查**：检查代码架构、修为引擎单测、四页交互闭环与截图布局；并在 Android 真机/模拟器补跑设备验收与性能采样。
2. **进入 M2（AI 美术资产流水线）**：
   - 先将 `ui-concept-v1.png` 放入 `docs/references/`；
   - 按 `docs/ART_BIBLE.md` 建立男/女修身份参考图，锁定宋代青绿山水母图工作流，批量产出 12 项资产并完成人工视觉门禁审批；
   - 将审核通过的资产写入 `assets/` 并更新 `assets/manifest.json`（含 `sha256`、`license`、`prompt`、`status: "approved"`），验证 `ArtAssetSlot` 无缝切换至最终美术效果。
