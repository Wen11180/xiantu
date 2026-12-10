# M1.2 最终工程整改回复报告（docs/M1_2_REVIEW_RESPONSE.md）

> **审查基线提交**：`dfcf42db74d787001dddca00813a81ee097945a7`  
> **整改分支**：`phase/m1-art-slice`（未合并 `main`，未进入 M2）  
> **当前阶段结论**：全部 5 项工程整改已完成并通过 GitHub Actions 全量绿色验证，现停止扩大开发范围，正式进入**美术资产集成准备状态**。

---

## 任务一：修复 GitHub CI 与确定性截图回归

### 1. Golden Failure 根因与实际差异图分析
- **原失败运行**：`https://github.com/Wen11180/xiantu/actions/runs/48484433585`（9 张截图存在 `3.67%` 至 `28.94%` 差异）。
- **两级根因定位**：
  1. **主因（3.67%–28.94% 差异）**：`ubuntu-latest` CI Runner 默认未安装 `fonts-noto-cjk`，且原 `test/screenshots_capture_test.dart` 在字体文件缺失时静默跳过加载，导致 CI 端所有中文字体退化为 Flutter 测试默认 `Ahem` 方块。
  2. **次因（0.00%–0.01% / 43–129px 微差异）**：通过中间验证运行 [`48486069868`](https://github.com/Wen11180/xiantu/actions/runs/48486069868) 上传并下载解析差异 artifact（`golden-test-failures`，ID `16372962819`），确认 `ubuntu-24.04` 自带 `fonts-noto-cjk 1:20230817+repack1-3`，而基准环境为 `1:20220127+repack1-1`，产生 43–129 像素字形微调差异。

### 2. 整改措施（零跳过、零放宽阈值、零未经审核覆盖基准图）
- 在 `.github/workflows/ci.yml` 中：
  - 锁定运行环境为 `ubuntu-22.04`（与 `fonts-noto-cjk 1:20220127+repack1-1` 逐字节一致）；
  - 显式安装并校验 `/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc` 与 `NotoSansCJK-Regular.ttc`；
  - 锁定 Flutter SDK 版本为 `3.50.2`（`channel: stable`）；
  - 配置失败时自动通过 `actions/upload-artifact@v4` 上传 `test/failures/**` 作为 `golden-test-failures` artifact（保留 14 天）。
- 在 `test/screenshots_capture_test.dart` 中：
  - 锁定常量：`kGoldenPhysicalSize = Size(780, 1688)`、`kGoldenDevicePixelRatio = 2.0`、`kGoldenDeterministicClock = DateTime(2026, 6, 1, 8, 0)`；
  - 字体加载改为严格模式 `_loadPinnedFontsStrict()`，缺失任何必需字体立即抛出 `StateError`，禁止静默退化。
  - **未修改任何基准 PNG，未放宽任何 Golden 阈值**，实现 CI 与本地 **0 像素差异（0.00%）** 通过。

### 3. 可复现截图验证命令
```bash
# 环境要求：Ubuntu 22.04 / Debian 12 + fonts-noto-cjk (1:20220127+repack1-1) + Flutter 3.50.2
flutter test --reporter expanded test/screenshots_capture_test.dart
```

### 4. GitHub Actions 真实全绿记录
- **全部通过运行**：[`https://github.com/Wen11180/xiantu/actions/runs/48486549478`](https://github.com/Wen11180/xiantu/actions/runs/48486549478)（提交 `ba5ace80ac0500a59e8637407a1f9288077f8df2`）
  - 资产门禁校验（Dev CI）：**success**
  - 静态分析（`flutter analyze --no-fatal-infos`）：**success**
  - 全量 33 项测试（含 9 张严格像素比对 Golden 截图）：**success**
  - Web 发布构建（`flutter build web --release`）：**success**

---

## 任务二：修复主动修炼事务一致性

### 代码修改
- `lib/domain/models/practice_session.dart`：新增 `PracticeSessionStatus.settling` 待结算态，明确区分运行、暂停与待落盘结算。
- `lib/data/repositories/cultivation_repository.dart` 与 `lib/data/repositories/shared_prefs_cultivation_repository.dart`：新增条件清理方法 `clearPracticeSessionIfMatches(String expectedSessionEventId)`，仅当磁盘会话 `sessionEventId` 与目标完全一致时才允许清理，杜绝异步清理误删新会话；在 `InMemoryCultivationRepository` 增加 `failOnCultivatorSave` 细粒度故障注入开关。
- `lib/state/xiantu_controller.dart`：
  - 重构 `applyMovementEvent`（内部 `_applyAndPersistMovementEvent` 返回落盘布尔结果）、`finishPracticeSession` 与 `retrySave`；
  - `finishPracticeSession()` 结算时先将内存会话置为 `settling` 并保留持久化会话与唯一 `sessionEventId` / `pendingSettlementEvent`；**仅当修为成功持久化（`persisted == true`）后**，才按 `sessionEventId` 条件清理持久化会话；
  - 若修为保存失败，保留持久化会话与待结算事件，`retrySave()` 成功后方才按 `sessionEventId` 安全清理；若保存失败后发生强制退出，冷启动时 `initialize()` 自动恢复至 `paused` 态并支持幂等结算，重复事件 ID 严格去重。

### 故障注入回归测试证据（`test/data/persistence_and_controller_test.dart`）
- `M1.2 transaction fault injection: cultivation save failure keeps practice session persisted until retrySave succeeds` — **PASSED**
- `M1.2 transaction fault injection: save failure -> forced kill -> cold start recovers & settles idempotently` — **PASSED**
- `M1.2 stale session cleanup cannot delete a newly started session with a different eventId` — **PASSED**

---

## 任务三：完成真实媒体播放能力

### 代码修改
- `pubspec.yaml`：接入跨平台真实媒体播放依赖 `video_player: ^2.9.2`（解析 `2.14.1`）与 `audioplayers: ^6.1.0`（解析 `6.8.1`）。
- `lib/rendering/media/ambient_audio_service.dart`：
  - 基于 `audioplayers` 实现真实 MP3 循环播放（`AudioplayersBackend`，支持 `ReleaseMode.loop`、音量控制、静音暂停、前后台生命周期暂停/恢复、页面可见性暂停/恢复与 `dispose()` 资源释放），并提供可注入测试接口 `AmbientAudioBackend`。
- `lib/rendering/media/breakthrough_video_player.dart`：
  - 基于 `video_player`（`VideoPlayerController.asset`）实现真实 MP4 破境视频播放组件 `BreakthroughVideoSurface`，支持静音、前后台生命周期暂停/恢复、页面可见性控制、跳过回调、资源释放，以及在 `reducedMotion == true`、资产 `pending` 或解码失败时平滑降级为静态水墨过场。
- `lib/core/assets/art_asset_slot.dart`：新增严格媒体类型守卫，**明文禁止将 `ArtAssetType.video` / `ArtAssetType.audio` 交给 `Image.asset`**。
- `lib/features/breakthrough/breakthrough_overlay.dart` 与 `lib/features/shell/main_shell.dart`：接入 `BreakthroughVideoSurface` 并联动主壳层 Tab 可见性与环境音播放状态。

### 回归测试证据（`test/rendering/scene_rendering_test.dart`）
- `AmbientAudioCoordinator plays looping MP3 when approved and respects mute, lifecycle, visibility & dispose` — **PASSED**
- `ArtAssetSlot NEVER hands video assets to Image.asset and BreakthroughVideoSurface falls back cleanly` — **PASSED**

---

## 任务四：完善资产发布门禁

### 代码修改
- `pubspec.yaml`：显式引入 `yaml: ^3.1.2`（解析 `3.1.4`）。
- `lib/core/assets/asset_release_verifier.dart`：建立纯 Dart 资产门禁校验库：
  - 硬编码 12 项 M1 必需资产 ID 与精确类型映射 `kRequiredM1AssetTypes`；
  - 使用 `package:yaml/yaml.dart` 对 `pubspec.yaml` 的 `flutter.assets` 进行结构化 YAML 解析（支持精确文件路径与目录前缀覆盖校验）；
  - 严格拦截空 manifest、缺失必需资产 ID、资产类型错误、重复 ID、重复路径、非法相对路径、扩展名不匹配、0 字节空文件、SHA-256 不一致、`rejected` 资产误打包；
  - 明确区分开发验证模式（`DEV_CI`：`dart run tool/verify_assets.dart`）与正式发布门禁（`RELEASE_GATE`：`dart run tool/verify_assets.dart --release`）。
- `tool/verify_assets.dart`：复用 `AssetReleaseVerifier`，在 `DEV_CI` 模式下明确提示 `release_ready: false` 与「尚未通过正式发布门禁」。

### 回归测试证据（`test/core/art_asset_registry_test.dart`）
- `empty manifest cannot bypass dev or release gate` — **PASSED**
- `detects missing required ID, wrong type, and duplicate path` — **PASSED**
- `detects 0-byte invalid file, SHA256 mismatch, and structured YAML bundling` — **PASSED**
- `current project manifest passes DEV_CI but strictly FAILS --release gate while pending` — **PASSED**

---

## 任务五：准备美术集成契约

- 新建 `docs/ART_INTEGRATION_CONTRACT.md`，面向美术与动效音频团队提供可直接落地的 10 项接入契约：场景母图尺寸（1440×2560）、画布坐标系、人物锚点与缩放比例、前景遮挡禁区、UI 安全区、多屏裁切规则、粒子及丹田特效锚点、图片格式与单场景 ≤36MB 内存预算、MP4/MP3 编码约束、以及标准替换审批流程。

---

## 全量实测结果与未完成事项（诚实披露）

| 检查项 | 实测结果 | 说明 |
| :--- | :--- | :--- |
| `dart run tool/verify_assets.dart`（开发模式） | **PASSED** | `12/12 pending`，`release_ready: false` |
| `dart run tool/verify_assets.dart --release`（发布门禁） | **预期拦截（EXIT 1）** | 12 项正式美术仍为 `pending`，**明确尚未通过正式发布门禁** |
| `flutter analyze --no-fatal-infos` | **0 errors, 0 warnings** | 仅含 Flutter 3.50 `material.dart` 弃用提示 `info` |
| `flutter test --reporter expanded` | **33 / 33 PASSED** | 含 9 张严格 0% 差异 Golden 截图与全部 M1.2 故障注入/门禁/媒体测试 |
| `flutter build web --release` | **PASSED** | 本地与 GitHub Actions 均验证通过 |
| GitHub Actions CI | **ALL GREEN** | [`run 48486549478`](https://github.com/Wen11180/xiantu/actions/runs/48486549478) |

### 明确未完成 / 阻塞事项
1. **12 项正式美术与音视频资产尚未交付**：`assets/manifest.json` 仍为 `12/12 pending`，严禁宣称通过正式发布门禁；需由独立美术生产管线按 `docs/ART_INTEGRATION_CONTRACT.md` 交付并通过人工审批及 `--release` 门禁。
2. **Android / iOS 真机实测尚未执行**：当前 Linux 容器与 GitHub Actions `ubuntu-22.04` 未接入 Android/iOS 真机，真机 MP4/MP3 硬件解码与低功耗帧率采样待正式美术入库后在真机环境补齐。
