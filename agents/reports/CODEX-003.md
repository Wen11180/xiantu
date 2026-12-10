# CODEX-003 工程交付报告 · 凡人道场实时动效与环境音频原型集成（M1.4）

## 1. 任务概览与基线锚定

- **任务编号**：`CODEX-003`（M1.4 凡人道场实时动效与环境音频原型集成）
- **开发分支**：`phase/m1-art-slice`
- **开工授权基线**：`4c530de6c1c5fd7d3a7b4525c7e38d75c19ea411`（M1.3 工程基线 `76cf8e88df3b0a4cada64afd88d9d5740a2549aa`，固定 R1 美术交付 `c863d31a07482fd79f5c9ae0ccb22eec7669c752`）
- **固定动效候选来源**：`art/motion-001` @ `04fec097551cc5f46aa818e73197ca0cadf99c81`（**仅选择性提取经独立校验通过的 4 个候选文件，未盲目合并 `art/motion-001` 分支**）
- **核心工程与视觉证据提交**：`0013dcdd138c5bca258c77e780ce020e7de8fbd7`
- **GitHub Actions CI 实测结果**：**PASSED**
  - Workflow Run：`https://github.com/Wen11180/xiantu/actions/runs/48506103191`（Run ID `48506103191`）
  - Job：`Asset Gate, Analyze, Test & Web Build`（Job ID `149012268689`），全部步骤 `success`
- **发布门禁与治理红线**：
  - 全部 18 项资产保持 `draft`（11 项）或 `pending`（7 项），`approved: 0`，`license: null`，`release_ready: false`。
  - 未修改原始 12 项核心 M1 必需资产 ID（canonical `ambient_audio` 保持 `pending`）。
  - 未修改 `agents/STATE.json`，未合并 `main`，未修改 `CultivationEngine` 或产品规则，未进入 M2。

---

## 2. MOTION-001 独立复验与选择性集成清单

对 `art/motion-001@04fec097551cc5f46aa818e73197ca0cadf99c81` 的全部 12 个清单文件执行了独立完整性校验与音频深度检测（`--audio-deep` 同等检查：`ffprobe` + `ffmpeg loudnorm` + 解码 PCM 接缝连续性，`ERRORS: []`），随后仅将以下 4 项运行时所需候选资产选择性集成至 `assets/` 并登记为 `status: "draft"`、`license: null`：

| Manifest ID | 工程路径 | 格式与规格 | 文件字节数 | 独立验证 SHA-256 | 音频深度复验 / RGBA8 预算 |
| --- | --- | --- | ---: | --- | --- |
| `mortal_water_shimmer` | `assets/mortal/water_shimmer.png` | PNG 8-bit RGBA (`color_type=6`), `384×640` | `54,006 B` | `4214ab9e5ffff13ef3113ce5895f07f403fe3a5fe9c5f0237f543752209d2258` | 解码 `983,040 B`（双实例共享同一纹理） |
| `mortal_foliage_dapple` | `assets/mortal/foliage_dapple.png` | PNG 8-bit RGBA (`color_type=6`), `512×472` | `132,571 B` | `e706b3a2e80776be1b4929ff40fc33b3dd3e012b1e8ec560200ad3f33b131753` | 解码 `966,656 B`（低功耗禁用并淘汰） |
| `ambient_audio_mortal_dawn` | `assets/shared/ambient_mortal_dawn_loop.mp3` | MP3 CBR `160 kbps`, `44100 Hz`, 2 ch, `60.029 s` | `1,201,155 B` | `4aa1a26c86433e06d7b84eea861c6149ea7829915de8d2884a5fb0ce38e94ba1` | `-18.45 LUFS`, `-8.05 dBTP`, LRA `1.9 LU`; 接缝 `[0.0316, 0.0208] < p99.9 [0.0769, 0.0771]` |
| `ambient_audio_mortal_night` | `assets/shared/ambient_mortal_night_loop.mp3` | MP3 CBR `160 kbps`, `44100 Hz`, 2 ch, `60.029 s` | `1,201,155 B` | `4332ecd03627b03bfd9a51f4de7ba35f1b0c95a2a82f667fddfe05802f9284e1` | `-18.44 LUFS`, `-7.76 dBTP`, LRA `1.9 LU`; 接缝 `[0.0258, 0.0154] < p99.9 [0.0588, 0.0583]` |

---

## 3. 实时分层动效与修为驱动实现

### 3.1 统一 12 层实时渲染栈（`lib/rendering/scene_composer.dart`）
严格遵循 `MOTION-001` 与总控复审要求，所有空间层共享同一 `BoxFit.cover` 场景坐标系（`lib/rendering/dojo_scene_anchors.dart`）：
0. `scene_background_aligned`：晨曦或独立月夜背景（月夜模式严格跳过 `LightingLayer` 二次夜色调光）。
1. `MistLayer`：连续非公倍数周期漂移（晨曦 `42s` / 月夜 `54s`），修为档位调节雾层透明度系数。
2. `WaterShimmerLayer`（`lib/rendering/layers/ambient_motion_overlays.dart`）：单一共享 `AssetImage('assets/mortal/water_shimmer.png')` 驱动 2 个交错相位交叉淡化实例（`7.3s` / `8.9s`，低功耗降级为 1 个实例）。
3. `FoliageDappleLayer`：轻柔林荫斑驳（`11.7s` / `14.3s`，低功耗模式下完全关闭并从 `ImageCache` 淘汰）。
4. `character_contact_shadow`：固定地面接触阴影，随吸气降低透明度 `<= 0.012`。
5. `DantianAuraLayer`：绑定性别独立下丹田锚点（覆写坐标系中随呼吸同步位移），按 `0/25/65/100%` 档位平滑缩放外圈透明度（`0.04..0.24`）与半径（`0.10..0.18` 场景宽），并叠加呼吸与真实修为增长脉冲。
6. `scene_character_aligned`：男女整图低幅非对称呼吸（待机 `5.6s` / 主动修炼 `5.2s`，`42%` 吸气，`scaleY` `1.000..1.008` / `1.009`，`scaleX` 增量 `<= 55%` `scaleY` 增量），锁定共同落座轴心 `(0.50, 0.72)`。
7. `QiParticleLayer`（**严格位于固定前景之前**）：限定于 `nx 0.16..0.84, ny 0.32..0.80`（绝不侵入顶部 HUD `ny < 0.18`），按修为档位输出 `2 / 7 / 15 / 22` 粒微光灵气（低功耗减半），月夜做柔化衰减避免“萤火虫”刺眼观感。
8. `scene_foreground_aligned`：固定前景松梅层（**零视差，严格遮挡第 7 层灵气粒子**）。
9. 条件 `LightingLayer`（仅晨曦生效）+ `WeatherLayer`。
10. 单一不重叠开发预览水印 `开发预览 · 未审批 (draft)`。

### 3.2 真实修为驱动与单 Ticker 连续时间驱动
- **`lib/rendering/motion_curves.dart`**：实现 `CultivationVisualTier`（`0/25/65/100%` 精确插值；`100%` 仅用于视觉测试，**未修改 `CultivationEngine` 突破阈值 100**）、`BreathSample`、`CultivationFeedbackTracker`（仅真实修为递增触发 `1.8s` 丹田 `+0.06` 脉冲与 3 粒灵气轻聚，带 `4.0s` 冷却）、`ActiveCultivationRamp`（主动修炼开启 `2.4s` 平滑升至 `1.18x`，结束 `3.6s` 回落 `1.00x`）。
- **`lib/rendering/throttled_frame_driver.dart`**：单一 `Ticker` 累积连续活跃时间 `activeSeconds`；页面不可见、应用退后台或开启 `reducedMotion` 时立即冻结且不累计隐藏时长，恢复时无相位跳变；低功耗模式下真实限频 `~30fps`（`33.33ms` 间隔）。修复了首帧 `elapsed == Duration.zero` 漏计增量的边界问题。

---

## 4. 昼夜环境音频与生命周期管理

- **`lib/rendering/media/ambient_audio_service.dart`**：
  - 开发预览模式下，根据 `TimeOfDayMode` 自动映射 `ambient_audio_mortal_dawn`（晨曦）与 `ambient_audio_mortal_night`（月夜）循环 MP3；**正式 Release 构建下严格阻断两份 draft 音频**，返回 `MediaPlaybackState.unavailablePendingAsset`。
  - 默认静音并持久化；取消静音 `1200ms` 淡入、静音 `250ms` 淡出、切页/退后台 `600ms`/`300ms` 淡出暂停并恢复淡入；昼夜切换通过代际令牌串行执行“淡出 → `stop` 旧轨 → 播放新轨 → `800ms` 淡入”，确保**零双轨重叠**。
  - 与 `reducedMotion` 解耦独立；Widget 重建触发的重复 `syncPlayback` 幂等不重播；底层异常安全降级为 `errorFallback` 不崩溃。
- **验证边界声明**：以上音频状态机、路径映射、无重叠切轨、生命周期暂停恢复与 Release 阻断已通过自动化单元/集成测试与 `ffmpeg`/`ffprobe` 客观指标复验；**本环境无扬声器硬件，尚未执行真机人工听觉审听（Human Audition）**，需后续真机验收补充主观听感确认。

---

## 5. 纹理内存预算估算与切换峰值管理

> **声明**：以下为基于图像像素尺寸与 `RGBA8`（4 B/px）的**算术内存估算**，非真机 GPU Profiler 实测值。

| 状态 | 驻留纹理构成 | RGBA8 估算 | 预算判定（目标 `<= 36 MB`） |
| --- | --- | ---: | --- |
| 稳态（晨曦或月夜单配对 + 单性别 + 雾 + 共享水波 + 树影） | R1 稳态 `30,920,704 B` + `water_shimmer` `983,040 B`（双实例共享） + `foliage_dapple` `966,656 B` | **`32,870,400 B`（`~31.35 MiB` / `32.87 MB`）** | **满足 `<= 36 MB`** |
| 低功耗稳态（禁用并淘汰 `foliage_dapple`） | `32,870,400 B - 966,656 B` | **`31,903,744 B`（`~30.43 MiB`）** | **满足 `<= 36 MB`** |
| 切换瞬时峰值（淘汰前） | 性别切换 `41.16 MB` / 昼夜切换 `51.30 MB`（同步淘汰动效层后降为 `49.35 MB`） | 瞬时峰值后立即回落至 `32.87 MB` | 已在 `SceneComposer.didUpdateWidget` 对旧性别、旧昼夜配对及动效叠加层执行 `ImageCache.evict` |

---

## 6. 视觉证据与自动化测试结果

### 6.1 真实 Flutter Skia 视觉交付物（无静态 PS/Python 拼接替代）
- **实时连续动效录屏（160 帧 @ 20fps, 8.0s, H.264 MP4, 153 KB）**：
  - `docs/screenshots/motion_preview/dojo_live_motion_m1_4.mp4`
  - 采集自 `DojoPage` 真实连续 Skia 渲染（`0.0s–2.0s` 晨曦呼吸/云雾/水波/树影/前景遮挡灵气 → `2.0s` 真实修为增长脉冲 → `4.5s–8.0s` 切换至独立月夜；实测帧间平均绝对像素差 `f10 vs f50 = 0.5566`，`f10 vs f120 = 69.7543`）。
- **轻量 WebP 联系表（均 `< 400 KB`）**：
  - `docs/screenshots/motion_preview/cultivation_tiers_contact_sheet.webp`（`92.7 KB`）：展示 `0% / 25% / 65% / 100%（仅视觉测试）` 修为档位梯度与 `65% 月夜低功耗`。
  - `docs/screenshots/draft_preview/contact_sheet_r1.webp`（`141.3 KB`）：展示男女、晨曦/月夜、`9:16 / 9:19.5 / 9:20` 与吾身正面立绘保护全部 9 场景。
- **原始 PNG 像素级回归基准**：
  - `docs/screenshots/01..08.png`（M1.2 基准）：**100% 未修改，0.00% 像素差异**；仅 `09_developer_tools.png` 随清单更新至 `draft: 11 · pending: 7`。
  - `docs/screenshots/draft_preview/01..09.png`（9 场景）与 `docs/screenshots/motion_preview/01..05.png`（5 场景）：在普通 CI 中执行真实 `matchesGoldenFile` 像素比对（绝不自动覆盖）。

### 6.2 本地与 CI 验证命令汇总
1. `dart run tool/verify_assets.dart` → **PASS**（`Total: 18, Required M1: 12, approved: 0, draft: 11, pending: 7, rejected: 0, release_ready: false`）
2. `dart run tool/verify_assets.dart --release` → **预期 FAIL（Exit 1，阻断全部 18 项非 approved 资产）**
3. `flutter analyze --no-fatal-infos` → **PASS**（0 errors, 0 warnings）
4. `flutter test --reporter expanded` → **PASS**（**55 passed, 1 skipped [opt-in MP4 采集], 0 failed**，含全部 23 张 Skia Golden 零差异通过）
5. `flutter build web --release` → **PASS**（`✓ Built build/web`）
6. GitHub Actions Run `48506103191` / Job `149012268689` → **PASS**

---

## 7. 已知限制、暂缓范围与回滚方案

- **负责人批准暂缓项（按 `agents/reviews/MOTION-001-owner-approval.md` 未伪造替代）**：
  1. 衣袍与发丝独立动态图层；
  2. 月亮/草庐窗光独立遮罩层；
  3. 交互音效（点击/打坐/突破反馈音）。
- **未覆盖项（待真机验收）**：
  - 真实 iOS / Android 真机 60fps / 30fps 帧时间分布、GPU 显存实测、发热量及真机外放/耳机人工音频听审。
- **可逆回滚步骤**：
  - 若需回退至 `CODEX-002-R2`（M1.3 接受基线），执行：
    ```bash
    git revert --no-edit 0013dcdd138c5bca258c77e780ce020e7de8fbd7
    ```
  - 回滚后恢复为 `14` 项资产（`7 draft / 7 pending`），原有 M1.2 与 R1/R2 测试及截图回归保持完整可用。
