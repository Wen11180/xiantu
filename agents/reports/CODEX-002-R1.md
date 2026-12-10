# CODEX-002-R1 执行报告：凡人道场 `DOJO-001-R1` 增量集成

- **任务编号**：`CODEX-002-R1`（`CODEX-002` 后续 R1 增量集成）
- **执行角色**：移动端主程（Codex）
- **开发分支**：`phase/m1-art-slice`
- **工程基线提交**：`9f1fc76a178a7a27cefc12e1b9810de2586ba6ac`
- **固定美术交付提交**：`c863d31a07482fd79f5c9ae0ccb22eec7669c752`（分支 `art/dojo-001`）
- **工程实现提交**：`5e3b79c9f60a318c41f7b5a70b163f6b03751dce`
- **GitHub Actions CI 证据**：[Run #48492993697 (completed · success)](https://github.com/Wen11180/xiantu/actions/runs/48492993697)
- **分支治理状态**：仅推送至 `phase/m1-art-slice`，未合并 `main`，未修改 `agents/STATE.json`，未自行批准任何资产，未进入 M2。

---

## 一、独立复核 R1 `verify_assets.py` 与 7 项 `draft` 资产清单

### 1. 独立执行 `c863d31:art/drafts/dojo-001/verify_assets.py`

在沙盒临时目录中直接从固定交付提交 `c863d31a07482fd79f5c9ae0ccb22eec7669c752` 检出完整 `art/drafts/dojo-001/` 并独立运行 `verify_assets.verify(root)`，**校验全部通过，输出与 `validation.json` 逐字节一致**：
- 12 项溯源文件 SHA-256 全部通过；
- 月夜底图校验：`old_sun_luma_contrast_day: 19.77 → night: 0.33`（旧晨阳已移除）、`moon_luma_contrast_night: 131.19`（右上角冷月清晰）；
- 茅屋窗灯校验：`left_pane_warmth_p95: 42.0`、`right_pane_warmth_p95: 76.0`、`roof_warmth_p95: 6.0`（暖光严格局限于窗格，未外溢至屋顶）；
- 无缝云雾校验：`mist_horizontal_edge_max_rgba_difference: 0`；
- 禁区与配对前景校验：前景核心禁区 `core_nonzero_alpha: 0`，清晨/月夜配对前景非透明区 RGB 误差 `max_paired_rgb_error_at_nonzero_alpha: 0`。

### 2. 合入工程的 7 项 `draft` 资产清单与独立复算 SHA-256

严格遵循 `docs/ART_INTEGRATION_CONTRACT.md` 与 `agents/reviews/DOJO-001-R1-review-01.md`：
- 核心 M1 必需资产 ID 保持 **12 项不变**；新增 2 项可选月夜配对资源（`mortal_scene_night`、`mortal_foreground_night`）均写入 `assets/manifest.json`（总计 14 项：`7 draft + 7 pending + 0 approved`），完整记录路径、真实 SHA-256 与 `status: "draft"` / `license: null`，并纳入开发预览完整性校验与 `--release` 阻断门禁。
- 其余 7 项非凡人道场 M1 资产（`qi_scene`、`male_qi`、`female_qi`、`meridian_base`、`qi_foreground`、`breakthrough_qi`、`ambient_audio`）保持 `status: "pending"`。

| Asset ID | 层级 / 属性 | 源路径 (`c863d31`) | 工程落盘路径 | 尺寸 / 色彩 | 磁盘体积 | 解码 RGBA8 估算 | 独立复算 SHA-256 | R1 变更 | 状态 / 授权 |
| --- | --- | --- | --- | --- | ---: | ---: | --- | --- | --- |
| `mortal_scene` | `scene`（必需） | `art/drafts/dojo-001/assets/mortal/background.webp` | `assets/mortal/background.webp` | `1440×2560` RGB | 765,552 B | 14,745,600 B | `e7f46f2cd12a972d0a9257b2b6f9e6e86fc82f2245c06ea3dbdfc75bd669fefd` | 沿用 R0 | `draft` / `null` |
| `mortal_scene_night` | `scene`（可选月夜） | `art/drafts/dojo-001/optional/background-night.webp` | `assets/mortal/background_night.webp` | `1440×2560` RGB | 471,384 B | 14,745,600 B | `f12f64d7a4aaa160096c05043d94407aa5abbd20f981abacf57eb69ebfd9c097` | **R1 新增** | `draft` / `null` |
| `male_mortal` | `character`（必需） | `art/drafts/dojo-001/assets/characters/male_mortal.png` | `assets/characters/male_mortal.png` | `1080×1920` RGBA | 1,124,176 B | 8,294,400 B | `b66ca79e8486c3c53ce97392a9d268a4148c741d8fc510d4e3eabb9d5ec10eb7` | **R1 替换** | `draft` / `null` |
| `female_mortal` | `character`（必需） | `art/drafts/dojo-001/assets/characters/female_mortal.png` | `assets/characters/female_mortal.png` | `1080×1920` RGBA | 989,302 B | 8,294,400 B | `88d84d8e691db8c86db7b2e7b7659e35c6991293ba599489e1e0cc64109c7f3a` | **R1 替换** | `draft` / `null` |
| `mortal_foreground` | `overlay`（必需低分） | `art/drafts/dojo-001/optional/foreground-720x1280.png` | `assets/mortal/foreground.png` | `720×1280` RGBA | 271,767 B | 3,686,400 B | `468398c7993ee8450d45e53c3bec514168b1149b7ae0b23c657a4fb8db09cdff` | **R1 替换** | `draft` / `null` |
| `mortal_foreground_night` | `overlay`（可选月夜） | `art/drafts/dojo-001/optional/foreground-night-720x1280.png` | `assets/mortal/foreground_night.png` | `720×1280` RGBA | 222,164 B | 3,686,400 B | `b7f473924d88e5f9e6c8fbd90fdaa86dd975816938e68f7ae373c14ae2731d10` | **R1 新增** | `draft` / `null` |
| `mist` | `overlay`（必需） | `art/drafts/dojo-001/assets/shared/mist.png` | `assets/shared/mist.png` | `1024×1024` RGBA | 220,728 B | 4,194,304 B | `41e0e69f2bf7c387c7f45bb8badc30717f323a92988d71df31f1632b01b4efda` | 沿用 R0 | `draft` / `null` |

---

## 二、核心增量工程改动说明

1. **R1 锚点与男女独立下丹田坐标（`lib/rendering/dojo_scene_anchors.dart`）**
   - 精确对齐 R1 `anchors.json`：`ground_world = (0.50, 0.72)`、`actor_texture_height_of_viewport = 0.42`、`characterGroundLocalYNormalized = 1766 / 1920 ≈ 0.9197916667`、`characterTextureTopNormalized = 0.3336875`，男女修保持完全相同的石台落座位置。
   - 移除 `DOJO-001` 临时肩部锚点，接入男女独立下丹田锚点（腰带下方投影）：
     - `male_mortal`：`Offset(0.5062222222222222, 0.6513125)`
     - `female_mortal`：`Offset(0.5050555555555556, 0.6399375)`
   - 实现 `computeDantianCenter(coveredRect, gender:, breathScale:)`，将下丹田光晕中心按呼吸支点 `(0.50, 0.72)` 与 `breathScale` 逐帧联动，确保呼吸缩放时丹田光效与人物腰腹始终同步不漂移。
2. **月夜独立资源配对与禁止重复夜色调光（`lib/rendering/scene_composer.dart`、`lib/rendering/layers/mist_layer.dart`）**
   - 新增 `SceneComposer.usesDedicatedNightPair`：在凡人道场 `DayPhase.night` 且开启开发预览且 `mortal_scene_night` + `mortal_foreground_night` 均通过草稿门禁时，切换为月夜专属底图 + 月夜配对低分前景。
   - **严格禁止对月夜底图/前景重复叠加全局夜色调光**：当 `usesDedicatedNightPair == true` 时，跳过 `LightingLayer`，仅对人物层（`_kNightCharacterColorFilter`）与云雾层（`_kNightMistColorFilter`）施加独立冷月微调滤镜，使人物与云雾自然融入月夜山景而保留窗灯暖光与冷月层次。
   - 渲染栈严格遵循 R1 层序：`background` → `mist`（月夜独立滤镜）→ `contact_shadow` → 呼吸联动 `DantianAuraLayer` → `character`（月夜独立滤镜）→ 零视差配对 `foreground` → `QiParticleLayer` → `[仅非专属月夜时渲染 LightingLayer]` → `WeatherLayer` → 单枚非遮挡 `开发预览 · 未审批 (draft)` 水印。
3. **昼夜与男女双维度缓存释放（`lib/rendering/scene_composer.dart`）**
   - `didUpdateWidget` 在**性别切换**或**昼夜资源配对切换**时，立即调用 `AssetImage(oldPath).evict()` 从 Flutter `ImageCache` 驱逐失活角色、失活背景与失活前景，防止双角色或双昼夜大图长期驻留缓存（已由 `dojo_draft_preview_test.dart` 回归验证）。
4. **开发预览 SHA-256 强校验与页面边界保持（`lib/core/assets/art_asset_registry.dart`）**
   - `ArtAssetRegistry.resolveBundlePath` 进一步收紧开发预览门禁：即便是 `draft` 资产，也必须同时满足路径存在且 SHA-256 合法才可预览。
   - 保持 `PracticePage`（修炼页）正面经脉/丹田契约完全不变；保持 `SelfProfilePage`（吾身页）阻断复用道场背影草稿作为正面立绘。

---

## 三、纹理内存预算与诚实边界声明

- **稳态单角色 + 单昼夜配对解码预算（RGBA8 理论上限）**：
  - `background`（晨或夜，1440×2560，`14,745,600 B`）+ 单性别 `character`（1080×1920，`8,294,400 B`）+ 配对低分 `foreground`（720×1280，`3,686,400 B`）+ `mist`（1024×1024，`4,194,304 B`）= **`30,920,704 B`（约 `29.49 MiB` / `30.92 MB`）**，低于 `36 MB` 稳态预算。
- **切换瞬时峰值（旧帧渲染与新帧解码重叠窗口，驱逐前）**：
  - 仅切换男女角色瞬时峰值：`39,215,104 B`（约 `37.40 MiB`），切换完成即从 `ImageCache` 驱逐旧角色。
  - 切换清晨/月夜配对瞬时峰值：`49,352,704 B`（约 `47.07 MiB`），切换完成即从 `ImageCache` 驱逐旧底图与旧前景。
- **无物理真机声明**：当前 Linux 沙盒及 GitHub Actions Runner 均无物理 Android / iOS 真机与 GPU Profiler。上述数据为基于真实图片像素尺寸的 RGBA8 解码理论核算及 Flutter `ImageCache.evict()` 单元测试验证，**不等同于真机 GPU 显存驻留曲线、帧时间或发热实测**，未伪造任何真机性能数据。

---

## 四、测试、门禁、构建与 CI 验证结果

| 验证项 | 命令 | 结果 |
| --- | --- | --- |
| 独立运行 R1 校验脚本 | `python3` 调用 `c863d31:verify_assets.py` | **PASS**（与 `validation.json` 100% 一致） |
| 开发态资产门禁 | `dart run tool/verify_assets.dart` | **PASS**（`Total entries: 14, Required M1 IDs: 12, approved: 0, draft: 7, pending: 7, rejected: 0, release_ready: false`，7 项 `draft` SHA-256 全部通过） |
| 正式发布门禁 | `dart run tool/verify_assets.dart --release` | **按预期 FAIL（退出码 1）**，严格阻断全部 14 项（7 `draft` + 7 `pending`） |
| 静态分析 | `flutter analyze --no-fatal-infos` | **PASS**（0 error，0 warning） |
| 全部单元测试、组件测试与截图回归 | `flutter test --reporter expanded` | **43 / 43 PASS**（含原有 33 项 + 9 项 `dojo_draft_preview_test.dart` + 1 项 `draft_preview_screenshots_test.dart`） |
| Web 发布构建 | `flutter build web --release` | **PASS**（`build/web` 构建成功） |
| GitHub Actions CI | `phase/m1-art-slice` (`5e3b79c`) | **PASS**（[Run #48492993697](https://github.com/Wen11180/xiantu/actions/runs/48492993697)） |

### 原有 M1.2 基准截图变动说明

- `docs/screenshots/01_onboarding.png` 至 `docs/screenshots/08_self_profile.png` 共 **8 张保持 0.00% 像素差异，完全未改动**。
- `docs/screenshots/09_developer_tools.png` 仅因 `assets/manifest.json` 合法新增 2 项月夜 `draft` 资源导致统计文本更新为 `approved: 0 · draft: 7 · pending: 7 · rejected: 0`，已按真实渲染同步更新并通过 CI。

---

## 五、真实 Flutter Skia R1 开发预览截图清单（已逐张视觉复核）

存放于 `docs/screenshots/draft_preview/`（不覆盖 `docs/screenshots/` 基线）：

1. `docs/screenshots/draft_preview/01_mortal_male_dawn_9x16.png` — 男修 · 清晨晴朗 · `9:16`（`390×693 @2x`）：R1 高发髻与褐带男修稳落石台 `ny=0.72`，清晨配对前景与顶部 HUD 清晰无遮挡。
2. `docs/screenshots/draft_preview/02_mortal_female_dawn_9x16.png` — 女修 · 清晨晴朗 · `9:16`（`390×693 @2x`）：R1 低髻垂发与灰蓝带女修与男修保持共同落座位置，男女辨识度显著提升。
3. `docs/screenshots/draft_preview/03_mortal_male_night_9x16.png` — 男修 · 月夜晴朗（65% 修为）· `9:16`（`390×693 @2x`）：独立月夜底图（旧日已除、右上角冷月与茅屋暖窗光清晰）+ 月夜配对前景，无重复夜色调光，男修与云雾经独立冷月滤镜自然融入夜色，下丹田光晕位于腰带下方。
4. `docs/screenshots/draft_preview/04_mortal_female_night_9x16.png` — 女修 · 月夜晴朗（65% 修为）· `9:16`（`390×693 @2x`）：女修月夜合成、独立下丹田光晕位置与冷月氛围协调一致。
5. `docs/screenshots/draft_preview/05_mortal_male_dawn_9x19_5.png` — 男修 · 清晨晴朗 · `9:19.5`（`390×844 @2x`）：长屏左右对称裁切，背景/人物/前景严格同步。
6. `docs/screenshots/draft_preview/06_mortal_female_night_9x19_5.png` — 女修 · 月夜晴朗 · `9:19.5`（`390×844 @2x`）：长屏月夜构图、冷月与暖窗光在安全区内完整呈现。
7. `docs/screenshots/draft_preview/07_mortal_male_dawn_9x20.png` — 男修 · 清晨晴朗 · `9:20`（`360×800 @2x`）：超长屏清晨适配与石台落座准确。
8. `docs/screenshots/draft_preview/08_mortal_female_night_9x20.png` — 女修 · 月夜晴朗 · `9:20`（`360×800 @2x`）：超长屏月夜适配、底部导航与水印布局无挤压重叠。
9. `docs/screenshots/draft_preview/09_self_profile_draft_guard.png` — 吾身页面 · `9:19.5`（`390×844 @2x`）：确认仍严格拦截道场背影草稿，不误用作正面立绘。

---

## 六、待总控联合验收与后续真机阶段事项

1. 等待总控依据本报告、提交 `5e3b79c9f60a318c41f7b5a70b163f6b03751dce`、9 张真实 Flutter 截图及 CI [Run #48492993697](https://github.com/Wen11180/xiantu/actions/runs/48492993697) 进行独立联合验收。
2. 全部 7 项凡人道场资产仍为未审批 `draft`（`license: null`），其余 7 项 M1 资产仍为 `pending`，`--release` 门禁持续阻断。
3. 真机 FPS、GPU 纹理驻留与切换峰值实测需在后续 Android / iOS 真机阶段补齐。
