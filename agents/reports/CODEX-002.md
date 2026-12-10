# CODEX-002 执行报告：凡人道场 `DOJO-001` 开发预览分层集成

- **任务编号**：`CODEX-002`
- **执行角色**：移动端主程（Codex）
- **开发分支**：`phase/m1-art-slice`
- **工程基线提交**：`533440f863c47b7ac961b61a3933ee4c19e941eb`
- **固定美术交付提交**：`68c265a59748bf5fcf04cfb99935ff8f8b496e1c`（分支 `art/dojo-001`）
- **工程实现提交**：`442059111df72c30dad0959c8b497723bfd372eb`
- **GitHub Actions CI 证据**：[Run #48491012507 (completed · success)](https://github.com/Wen11180/xiantu/actions/runs/48491012507)
- **分支治理状态**：仅推送至 `phase/m1-art-slice`，未合并 `main`，未修改 `agents/STATE.json`，未进入 M2。

---

## 一、凡人道场 5 项 `draft` 资产清单与门禁状态

严格遵循 `agents/tasks/CODEX-002.md` 与 `agents/reviews/DOJO-001-review-01.md` 约束：
- 仅合入以下 5 项凡人道场资产，前景层优先采用低分辨率预算版本 `optional/foreground-720x1280.png`。
- 全部 5 项在 `assets/manifest.json` 中保持 `status: "draft"`、`license: null`，绝不自行标记 `approved`，绝不伪造授权信息。
- 其余 7 项 M1 资产（`qi_scene`、`male_qi`、`female_qi`、`meridian_base`、`qi_foreground`、`breakthrough_qi`、`ambient_audio`）保持 `status: "pending"`。
- `lib/core/assets/asset_release_verifier.dart` 进一步增强了 `draft` 文件的 SHA-256 完整性校验；正式发布门禁 `dart run tool/verify_assets.dart --release` 仍严格失败（12 项未审批阻断）。

| Asset ID | 类型 | 源路径 (`68c265a`) | 工程落盘路径 | 尺寸 / 色彩 | 磁盘体积 | 解码 RGBA8 估算 | 独立复算 SHA-256 | 状态 / 授权 |
| --- | --- | --- | --- | --- | ---: | ---: | --- | --- |
| `mortal_scene` | `scene` | `art/drafts/dojo-001/assets/mortal/background.webp` | `assets/mortal/background.webp` | `1440×2560` RGB | 765,552 B | 14,745,600 B | `e7f46f2cd12a972d0a9257b2b6f9e6e86fc82f2245c06ea3dbdfc75bd669fefd` | `draft` / `null` |
| `male_mortal` | `character` | `art/drafts/dojo-001/assets/characters/male_mortal.png` | `assets/characters/male_mortal.png` | `1080×1920` RGBA | 1,131,470 B | 8,294,400 B | `af77c6cee9cf076822d1a091bcfd622fdc75dd56f809bd03181b413935a8f0fc` | `draft` / `null` |
| `female_mortal` | `character` | `art/drafts/dojo-001/assets/characters/female_mortal.png` | `assets/characters/female_mortal.png` | `1080×1920` RGBA | 1,056,507 B | 8,294,400 B | `72ba4ac5e79c114c747355294c2394eaeed3b78f9a1ea76b93ed7e5b7642a43b` | `draft` / `null` |
| `mortal_foreground` | `overlay` | `art/drafts/dojo-001/optional/foreground-720x1280.png` | `assets/mortal/foreground.png` | `720×1280` RGBA | 279,114 B | 3,686,400 B | `49dccd2505f7e1b14e33f18144ae603c862683a560ce7ca64a645dcf6daa9f6d` | `draft` / `null` |
| `mist` | `overlay` | `art/drafts/dojo-001/assets/shared/mist.png` | `assets/shared/mist.png` | `1024×1024` RGBA | 220,728 B | 4,194,304 B | `41e0e69f2bf7c387c7f45bb8badc30717f323a92988d71df31f1632b01b4efda` | `draft` / `null` |

### 纹理内存预算与缓存控制

- **单角色常驻解码预算（RGBA8）**：
  - `background` (`14,745,600 B`) + 单性别角色 (`8,294,400 B`) + 低分前景 (`3,686,400 B`) + 云雾平铺单份纹理 (`4,194,304 B`) = **`30,920,704 B`（约 `29.49 MiB` / `30.92 MB`）**，低于 `36 MB` 单场景预算上限。
- **双性别防常驻**：`SceneComposer.didUpdateWidget` 在性别或境界切换时立即调用 `AssetImage(oldBundlePath).evict()`，从 `PaintingBinding.instance.imageCache` 驱逐旧性别角色纹理（已由单元测试 `evicts previous gender texture from ImageCache on male/female switch` 验证）。

---

## 二、核心工程改动说明

1. **统一 `BoxFit.cover` 坐标变换模块（`lib/rendering/dojo_scene_anchors.dart`）**
   - 依据 `68c265a:art/drafts/dojo-001/anchors.json` 建立 `DojoSceneAnchors`：以 `1440×2560`（9:16）为母图坐标系，通过 `computeCoveredSceneRect(viewport)` 为 `9:16`、`9:19.5`、`9:20` 等不同屏幕比例计算唯一居中 `BoxFit.cover` 矩形。
   - 人物精确定位：`characterTextureTopNormalized = 0.72 - 0.42 * 0.92 = 0.3336`，`height = 0.42 * coveredHeight`，水平居中 `nx = 0.50`，确保打坐底缘严格落在石台 `ny = 0.72`。
   - 接触阴影（`contact_shadow`）：按 `[0.357, 0.712, 0.643, 0.728]`、`max_alpha = 0.1765` 映射在同一 `coveredRect` 内并置于人物正下方。
   - 呼吸缩放支点锁定在局部 `y = 0.92`（`Alignment(0.0, 0.84)`），避免呼吸动画导致人物坐姿相对石台上下漂浮。
2. **真实云雾纹理接入（`lib/rendering/layers/mist_layer.dart`）**
   - 接入 `assets/shared/mist.png`，按 `anchors.json` 的 `y_reference_px = 550`、`height_reference_px = 810`、`alpha_multiplier = 0.42`、`tile_x = true` 在 `coveredRect` 内横向无缝平铺漂移；`reducedMotion` 开启时静止；未启用草稿预览或正式构建无素材时保持程序降级。
3. **分层渲染与统一调光（`lib/rendering/scene_composer.dart`、`lib/rendering/layers/dantian_aura_layer.dart`）**
   - 渲染栈顺序：`background` → `mist` → `DantianAuraLayer` → `contact_shadow` → `character` → 固定零视差 `foreground`（与背景共用完全相同的 `coveredRect`）→ `QiParticleLayer` → `LightingLayer`（对背景、云雾、人物、前景统一执行晨曦/昼/暮色/夜色氛围调光）→ `WeatherLayer` → 单个非遮挡场景级 `开发预览 · 未审批 (draft)` 水印。
   - 非 Release 模式且显式开启开发预览开关时才渲染 `draft` 资产；`isReleaseBuild == true` 时完全阻断。
4. **临时参数标注（待 `DOJO-001-R1` 精修对接）**
   - `DojoSceneAnchors.dantianAnchorNormalized` 当前采用 `anchors.json` 临时值 `Offset(0.50, 0.56)`，已在代码中以 `TODO(DOJO-001-R1)` 明确标注（独立评审指出当前 `0.56` 偏上背/肩部，待 `DOJO-001-R1` 更新至腰腹投影后无需重构即可通过参数替换）。
5. **吾身页面背影立绘隔离（`lib/features/profile/self_profile_page.dart`、`lib/core/assets/art_asset_slot.dart`）**
   - `SelfProfilePage` 的 `ArtSlotKind.portraitShowcase` 显式阻断复用 `DOJO-001` 的背影打坐草稿（`allowDevDraftPreview: false`），在开发预览模式下展示清晰提示「正面立绘待独立交付 · 当前道场背影草稿仅用于道场打坐」，避免将背影图误用作正面立绘。
   - 修炼页（`PracticePage`）保持原状，未扩大开发范围。

---

## 三、测试、构建与门禁验证结果

| 验证项 | 命令 | 结果 |
| --- | --- | --- |
| 开发态资产校验 | `dart run tool/verify_assets.dart` | **PASS**（`approved: 0, draft: 5, pending: 7, rejected: 0, release_ready: false`，5 项草稿 SHA-256 全部通过） |
| 正式发布门禁校验 | `dart run tool/verify_assets.dart --release` | **按预期 FAIL（退出码 1）**，明确列出 12 项未审批错误（5 `draft` + 7 `pending`） |
| 静态分析 | `flutter analyze --no-fatal-infos` | **PASS**（0 error，0 warning） |
| 全部单元/组件/截图测试 | `flutter test --reporter expanded` | **42 / 42 PASS**（含原有 33 项 + 新增 8 项 `dojo_draft_preview_test.dart` + 新增 1 项 `draft_preview_screenshots_test.dart`） |
| Web 发布构建 | `flutter build web --release` | **PASS**（`build/web` 构建成功） |
| GitHub Actions CI | `phase/m1-art-slice` (`4420591`) | **PASS**（[Run #48491012507](https://github.com/Wen11180/xiantu/actions/runs/48491012507)） |

### 原有 9 张 M1.2 基准截图说明

- `docs/screenshots/01_onboarding.png` 至 `docs/screenshots/08_self_profile.png` 共 **8 张保持 0.00% 像素差异，完全未改动**。
- `docs/screenshots/09_developer_tools.png` 因 `assets/manifest.json` 合法将 5 项资产状态由 `pending` 变更为 `draft`，开发者页底部清单真实反映为 `approved: 0 · draft: 5 · pending: 7 · rejected: 0`，已按真实渲染更新并通过 CI 校验。

---

## 四、真实 Flutter Skia 开发预览截图（已逐张视觉复核）

独立存放于 `docs/screenshots/draft_preview/`（不覆盖 `docs/screenshots/` 原有基线）：

1. `docs/screenshots/draft_preview/01_mortal_male_dawn_9x16.png` — 男修 · 晨曦晴朗 · `9:16` (`390×693 @2x`)：坐姿居中稳落石台 `ny=0.72`，柳叶与白梅前景零视差框景，顶部 HUD 与水印对齐不遮挡。
2. `docs/screenshots/draft_preview/02_mortal_female_dawn_9x16.png` — 女修 · 晨曦晴朗 · `9:16` (`390×693 @2x`)：男女修切换后坐姿、发髻、裙摆与石台对齐一致。
3. `docs/screenshots/draft_preview/03_mortal_male_night_9x16.png` — 男修 · 夜色晴朗 · 65% 修为 · `9:16` (`390×693 @2x`)：夜色调光统一覆盖背景、云雾、人物及前景花枝，深色 HUD 对比清晰。
4. `docs/screenshots/draft_preview/04_mortal_male_dawn_9x19_5.png` — 男修 · 晨曦晴朗 · `9:19.5` (`390×844 @2x`)：长屏左右对称裁切，背景/人物/前景完全同步无错位。
5. `docs/screenshots/draft_preview/05_mortal_female_dusk_9x20.png` — 女修 · 暮色晴朗 · `9:20` (`360×800 @2x`)：超长屏安全区、暮色调光与石台坐姿贴合正常。
6. `docs/screenshots/draft_preview/06_self_profile_draft_guard.png` — 吾身页面 · `9:19.5` (`390×844 @2x`)：确认不展示背影草稿，清晰显示正面立绘待独立交付提示。

---

## 五、已知阻塞与待 `DOJO-001-R1` / 真机阶段闭环项

1. **无物理 Android / iOS 真机环境**：当前 Linux 沙盒及 GitHub Actions Runner 无真机 GPU，因此**不伪造真机帧率、GPU 显存曲线或发热数据**；上述 `30.92 MB` 为基于实际图片像素尺寸的 RGBA8 解码理论上限估算，真机渲染性能仍需后续在 Android/iOS 真机实测补齐。
2. **丹田锚点临时配置**：`dantianAnchorNormalized = Offset(0.50, 0.56)` 仍为 `DOJO-001` 临时值，待 `DOJO-001-R1` 精修并更新 `anchors.json` 后同步调整。
3. **正式审批门禁尚未放行**：5 项凡人道场资产仍为未审批 `draft`（`license: null`），其余 7 项仍为 `pending`，正式发布仍由 `--release` 门禁严格阻断。
