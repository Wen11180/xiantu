# CODEX-002-R2 执行报告：运行时草稿 SHA-256 门禁与 R1 真实像素 Golden 回归整改

- **任务编号**：`CODEX-002-R2`
- **执行角色**：移动端主程（Codex）
- **开发分支**：`phase/m1-art-slice`
- **开工基线提交**：`495e8cd5923255ebcc3b909c0dc16b706969a282`（基于 R1 工程实现 `5e3b79c9f60a318c41f7b5a70b163f6b03751dce`）
- **固定美术交付提交**：`c863d31a07482fd79f5c9ae0ccb22eec7669c752`（分支 `art/dojo-001`，本轮零美术改动）
- **R2 整改实现提交**：`76cf8e88df3b0a4cada64afd88d9d5740a2549aa`
- **GitHub Actions CI 证据**：[Run #48495230809 (Job #148975753716 · completed · success)](https://github.com/Wen11180/xiantu/actions/runs/48495230809)
- **分支治理状态**：仅推送至 `phase/m1-art-slice`，未合并 `main`，未修改 `agents/STATE.json`，未修改 R1 美术构图与资产，全部草稿保持 `draft`，未进入 M2。

---

## 一、整改一：运行时草稿资产完整性门禁修复

### 1. 代码修复（`lib/core/assets/art_asset_registry.dart`）

将 `ArtAssetRegistry.resolve()` 中允许开发预览 `draft` 资产的错误条件：
```dart
(!entry.hasValidSha256Format || report.sha256Matches)
```
修复为严格与条件：
```dart
entry.hasValidSha256Format && report.sha256Matches
```
修复后，非 Release 构建中仅当 `allowDevDraftPreview == true`、`status == draft`、相对路径安全、包内实体文件存在、**SHA-256 格式合法（64 位十六进制）且与包内文件实际摘要严格匹配**时，才允许进入 `ResolvedAssetMode.devDraftPreview`；在 Release 构建（`isReleaseBuild == true`）下始终阻断为 `ResolvedAssetMode.placeholder`。

### 2. 四类 SHA-256 正负例测试（`test/core/art_asset_registry_test.dart`）

新增回归测试 `draft preview strictly requires valid SHA-256 format AND matching file digest (CODEX-002-R2)`，覆盖全部四类情形：

| 测试用例 ID | SHA-256 输入 | Dev + 预览关 | Dev + 预览开 | Release + 预览开 | 校验报告问题 |
| --- | --- | --- | --- | --- | --- |
| `draft_missing_sha` | 缺失（`null`） | `placeholder` | **`placeholder`（阻断）** | `placeholder`（阻断） | `missingOrInvalidSha256` |
| `draft_invalid_sha` | 非法格式（`'not-a-valid-64-hex-sha256'`） | `placeholder` | **`placeholder`（阻断）** | `placeholder`（阻断） | `missingOrInvalidSha256` |
| `draft_wrong_sha` | 合法 64 位十六进制但不匹配（`'0' * 64`） | `placeholder` | **`placeholder`（阻断）** | `placeholder`（阻断） | `sha256Mismatch` |
| `draft_valid_sha` | 合法格式且与实际文件字节摘要一致 | `placeholder` | **`devDraftPreview`（放行）** | **`placeholder`（严格阻断）** | `isProductionReady == false` |

---

## 二、整改二：R1 真实 Flutter Skia 像素 Golden 回归与轻量视觉验收联系表

### 1. 真实像素 Golden 回归（`test/draft_preview_screenshots_test.dart`）

- 移除原先仅在 `UPDATE_DRAFT_PREVIEW_SCREENSHOTS=1` 时写盘、普通测试仅断言 `RepaintBoundary` 存在的逻辑。
- 全面切换为 Flutter 原生严格像素比较：
  ```dart
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../docs/screenshots/draft_preview/$filename'),
  );
  ```
- 使用 `_loadPinnedFontsStrict()` 强约束字体（缺失 `fonts-noto-cjk` 或 Material 字体立即抛出 `StateError`），锁定 `devicePixelRatio = 2.0` 与确定性时钟，在普通 `flutter test` 及 GitHub Actions CI 中对全部 **9 张 R1 开发预览场景**执行逐像素回归校验（与既有 9 张原图 **0.00% 像素差异**直接通过，未改写任何基线像素）。
- 普通 CI 严格执行 `flutter test --reporter expanded`（不传 `--update-goldens`），**不允许自动覆盖基准截图**；若任一像素回归失败，CI 自动将 `test/failures/**` 差异图上传为 `golden-test-failures` Artifact。显式更新基准需人工执行 `flutter test --update-goldens test/draft_preview_screenshots_test.dart`。
- 原有 M1.2 的 9 张基准截图（`docs/screenshots/01_onboarding.png` 至 `09_developer_tools.png`）与 `test/screenshots_capture_test.dart` 完整保留且全部通过。

### 2. 轻量视觉验收联系表（单张 WebP < 400 KB）与 9 张原图链接

直接由上述 9 张真实 Flutter Skia 渲染通过 Golden 校验的原 PNG 拼合生成（严禁使用静态美术合成替代）：

- **轻量视觉验收联系表（3×3，单张 WebP）**：
  - 文件路径：[`docs/screenshots/draft_preview/contact_sheet_r1.webp`](https://github.com/Wen11180/xiantu/blob/76cf8e88df3b0a4cada64afd88d9d5740a2549aa/docs/screenshots/draft_preview/contact_sheet_r1.webp)
  - 尺寸与体积：`1144×2386` WebP，**`337,996 B`（`330.1 KiB < 400 KB`）**
  - SHA-256：`686b2eaf204051c97fee4e46fbd9c1188deb2b15354e615495cf0e9f1ccbd04d`
- **9 张完整原始 Flutter Skia PNG（全部保留并由 `matchesGoldenFile` 锁定）**：
  1. [`01_mortal_male_dawn_9x16.png`](https://github.com/Wen11180/xiantu/blob/76cf8e88df3b0a4cada64afd88d9d5740a2549aa/docs/screenshots/draft_preview/01_mortal_male_dawn_9x16.png)（男修 · 清晨 · `9:16` · `780×1386`）
  2. [`02_mortal_female_dawn_9x16.png`](https://github.com/Wen11180/xiantu/blob/76cf8e88df3b0a4cada64afd88d9d5740a2549aa/docs/screenshots/draft_preview/02_mortal_female_dawn_9x16.png)（女修 · 清晨 · `9:16` · `780×1386`）
  3. [`03_mortal_male_night_9x16.png`](https://github.com/Wen11180/xiantu/blob/76cf8e88df3b0a4cada64afd88d9d5740a2549aa/docs/screenshots/draft_preview/03_mortal_male_night_9x16.png)（男修 · 月夜 65% 修为 · `9:16` · `780×1386`）
  4. [`04_mortal_female_night_9x16.png`](https://github.com/Wen11180/xiantu/blob/76cf8e88df3b0a4cada64afd88d9d5740a2549aa/docs/screenshots/draft_preview/04_mortal_female_night_9x16.png)（女修 · 月夜 65% 修为 · `9:16` · `780×1386`）
  5. [`05_mortal_male_dawn_9x19_5.png`](https://github.com/Wen11180/xiantu/blob/76cf8e88df3b0a4cada64afd88d9d5740a2549aa/docs/screenshots/draft_preview/05_mortal_male_dawn_9x19_5.png)（男修 · 清晨 · `9:19.5` · `780×1688`）
  6. [`06_mortal_female_night_9x19_5.png`](https://github.com/Wen11180/xiantu/blob/76cf8e88df3b0a4cada64afd88d9d5740a2549aa/docs/screenshots/draft_preview/06_mortal_female_night_9x19_5.png)（女修 · 月夜 · `9:19.5` · `780×1688`）
  7. [`07_mortal_male_dawn_9x20.png`](https://github.com/Wen11180/xiantu/blob/76cf8e88df3b0a4cada64afd88d9d5740a2549aa/docs/screenshots/draft_preview/07_mortal_male_dawn_9x20.png)（男修 · 清晨 · `9:20` · `720×1600`）
  8. [`08_mortal_female_night_9x20.png`](https://github.com/Wen11180/xiantu/blob/76cf8e88df3b0a4cada64afd88d9d5740a2549aa/docs/screenshots/draft_preview/08_mortal_female_night_9x20.png)（女修 · 月夜 · `9:20` · `720×1600`）
  9. [`09_self_profile_draft_guard.png`](https://github.com/Wen11180/xiantu/blob/76cf8e88df3b0a4cada64afd88d9d5740a2549aa/docs/screenshots/draft_preview/09_self_profile_draft_guard.png)（吾身正面立绘防误用守卫 · `9:19.5` · `780×1688`）

---

## 三、测试预缓存与运行缓存区分及理论峰值说明

- **严格区分测试夹具与运行时行为**：
  - `test/draft_preview_screenshots_test.dart` 为消除 Skia Golden 截图异步解码竞态，在测试夹具中显式 `precacheImage` 全部 7 张草稿图，**仅用于确定性视觉回归测试，不代表运行时常驻内存**。
  - 正常运行时的按需加载与切换驱逐逻辑由 `SceneComposer.didUpdateWidget` 负责，并在 `test/rendering/dojo_draft_preview_test.dart` 中单独验证（切换性别及切换清晨/月夜时立即从 `ImageCache` 驱逐旧纹理）。
- **RGBA8 理论纹理核算（不含引擎额外管线开销）**：
  - 单角色 + 单昼夜稳态：`30,920,704 B`（约 `29.49 MiB` / `30.92 MB`）。
  - 仅切换男女角色驱逐前瞬时峰值：`39,215,104 B`（约 `37.40 MiB` / `39.22 MB`）。
  - 仅切换清晨/月夜配对驱逐前瞬时峰值：`49,352,704 B`（约 `47.07 MiB` / `49.35 MB`）。
  - **同时切换男女角色与昼夜配对驱逐前理论峰值**：`57,647,104 B`（约 `54.98 MiB` / `57.65 MB`）。
- **真机限制声明**：当前 Linux 沙盒与 GitHub Actions Runner 均无物理 Android / iOS 真机与 GPU Profiler，`ImageCache.evict()` 不等同于底层 GPU 纹理即时释放；本报告不伪造任何真机帧率、GPU 显存曲线或发热实测数据，留待后续真机阶段采样补齐。

---

## 四、完整验证与 CI 证据

| 验证项 | 执行命令 | 实测结果 |
| --- | --- | --- |
| 开发态资产门禁 | `dart run tool/verify_assets.dart` | **PASS**（`Total entries: 14, Required M1 IDs: 12, approved: 0, draft: 7, pending: 7, rejected: 0, mode: DEV_CI, release_ready: false`） |
| 正式发布门禁负例 | `dart run tool/verify_assets.dart --release` | **按预期 FAIL（退出码 1）**，明确阻断全部 14 项（7 `draft` + 7 `pending`） |
| 静态分析 | `flutter analyze --no-fatal-infos` | **PASS**（0 error，0 warning；28 条 Flutter 3.47+ 上游 `material.dart` 弃用 info） |
| 全部单元/组件/Golden 回归测试 | `flutter test --reporter expanded` | **44 / 44 PASS**（含新增 4 类草稿 SHA-256 门禁测试 + M1.2 9 张基准 Golden + R1/R2 9 张真实 Skia Golden） |
| Web 发布构建 | `flutter build web --release` | **PASS**（`build/web` 构建成功） |
| GitHub Actions CI | `phase/m1-art-slice` (`76cf8e8`) | **PASS**（[Run #48495230809](https://github.com/Wen11180/xiantu/actions/runs/48495230809) · Job `148975753716`） |

等待总控独立验收。
