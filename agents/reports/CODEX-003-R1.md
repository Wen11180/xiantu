# CODEX-003-R1 定向整改交付报告 · M1.4 实时动效与环境音频原型

## 1. 任务基线与 CI 实测链接

- **整改任务**：`CODEX-003-R1`（依据 `agents/tasks/CODEX-003-R1.md` 与 `agents/reviews/CODEX-003-review-01.md`）
- **开发分支**：`phase/m1-art-slice`
- **开工审查基线**：`c98e7bbef7b7216bb4f824738e96657906b81177`（原 `CODEX-003` 交付 `adeba9b7af3c4d7780a2d942a49a2d0dce575a3f`）
- **固定美术/动效来源（未变更）**：
  - R1 美术基线：`c863d31a07482fd79f5c9ae0ccb22eec7669c752`
  - MOTION-001 候选：`art/motion-001@04fec097551cc5f46aa818e73197ca0cadf99c81`（依据 `agents/reviews/MOTION-001-owner-approval.md` 获项目负责人开发预览条件授权）
- **R1 核心整改实现提交**：`b9254c02e7226298c0ac2b4e688d113751deb11d`
- **GitHub Actions CI 实测**：**PASSED**
  - Workflow Run：`https://github.com/Wen11180/xiantu/actions/runs/48510719835`（Run ID `48510719835`）
  - Job：`Asset Gate, Analyze, Test & Web Build`（Job ID `149027974150`）
  - 关键步骤全绿：Dev CI 资产门禁（Step 7）、**正式 Release 门禁预期失败显式负向断言（Step 8）**、静态分析（Step 9）、全量测试与像素级 Golden 回归（Step 10）、Web 编译打包验证（Step 12，明确标注非正式发布许可）。
- **治理红线核查**：
  - 18 项资产维持 `draft: 11 / pending: 7 / approved: 0`（`license: null`，`release_ready: false`），canonical `ambient_audio` 仍为 `pending`。
  - 未扩大开发范围，未修改 `CultivationEngine` 或产品规则，未生产已批准延期的三类资产，未修改 `agents/STATE.json`，未合并 `main`，未进入 M2，未自行标记 `accepted`/`approved`。

---

## 2. P1 整改：音频状态机串行化与并发竞态消除

### 2.1 架构重构（`lib/rendering/media/ambient_audio_service.dart`、`lib/features/shell/main_shell.dart`）
- **单串行副作用循环 + 最新意图收敛（Latest-Intent Reconciliation）**：
  - 所有意图字段（`_isMuted`、`_isAppForeground`、`_isPageVisible`、`_allowDevDraftPreview`、`_timeOfDay`、`_isDisposed`）同步写入并递增 `_intentVersion`、置 `_dirty = true`，唤醒唯一 `_reconcileLoop`；任意时刻最多仅 1 个协程访问 `AmbientAudioBackend`，彻底消除并发 `playAsset`/`stop`/`pause`/`setVolume`/`dispose` 竞态。
  - 新增原子提交方法 `applyIntent(...)`，`MainShell._syncAudioCoordinator()` 与 `didChangeAppLifecycleState` 均改为单次原子提交，不再并发发射 4 个未 `await` setter。
- **物理播放器状态一致与半音量消除**：
  - 新增显式 `BackendPlayerPhase { idle, playing, paused, disposed }`；每次 `await` 后端调用后立即同步记录物理状态并在所有异步间隙（含每一个 fade 步进前后）重核 `_isSuperseded(versionAtStart)`。
  - 移除了“同路径 + `playing` 直接提前返回”的漏洞：若此前淡入/淡出被抢占导致处于半音量，状态机在不重启音轨的前提下平滑补足至 `defaultVolume`（`0.65`）。
  - 严格固化优先级：`disposed > unavailable/release-blocked > muted > !appForeground > !pageVisible > active playback`。
- **错误与销毁有序清理**：
  - 任意后端异常触发串行 best-effort `setVolume(0.0)` → `stop()`，清空 `_loadedBundlePath = null`、`_backendPhase = idle`、`_currentVolume = 0.0` 后进入 `errorFallback`，后续重试可干净恢复。
  - `dispose()` / `disposeAsync()` 在串行循环内有序执行 `setVolume(0.0)` → `stop()` → `dispose()`，绝不与进行中的 `playAsset`/fade 并发。

### 2.2 可控延迟 Fake + 非零 fade 并发测试（`test/rendering/motion_and_audio_integration_test.dart`）
构建 `_ControllableDelayAudioBackend`（支持 `Completer` 挂起与人工放行、固定断言 `maxConcurrentCalls == 1`、追踪物理播放器真实 `physicallyPlaying/physicallyPaused/loadedPath/volume/disposed`），覆盖全部 9 项高风险竞态测试并全部通过：
1. 首次 `playAsset` 加载挂起期间触发 `mute` → `playAsset` 返回后立刻暂停并静音，`volume == 0.0`，无陈旧播放泄漏；
2. 首次 `playAsset` 加载挂起期间触发 `appForeground = false` → 后台最高优先级生效（`pausedByLifecycle`, `volume == 0.0`）；
3. 非零 `fadeStepInterval`（`15ms`）下快速 `dawn -> night -> dawn` → 跳过失效夜轨，最终物理播放器稳定停留在 `dawn`、`volume == 0.65`、日志中无 `night` 播放；
4. 非零 fade 淡出中途触发 `mute` 再快速 `unmute` → 绝不卡半音量或暂停态，最终 `physicallyPlaying == true`、`volume == 0.65`；
5. 并发重复 `syncPlayback` 与原子 `applyIntent` → 严格幂等不重启播放；
6. 页面隐藏暂停（非零 fade 至 `0.0`）→ 可见恢复满音量 `0.65`；
7. 后端抛错后安全 `stop` + 静音 + 清空 `loadedPath`，清除故障后 `syncPlayback` 干净恢复；
8. `playAsset` 挂起期间调用 `disposeAsync()` → 等待有序清理、`stop` 先于 `dispose`、`maxConcurrentCalls == 1`、无未处理异常；
9. Release 构建阻断全部 draft MP3 候选。

---

## 3. P2 整改：丹田可见性与真实修为反馈视觉升级

### 3.1 渲染整改（`lib/rendering/layers/dantian_aura_layer.dart`、`lib/rendering/scene_composer.dart`、`lib/rendering/layers/qi_particle_layer.dart`）
- **解决背影人物遮挡**：保留人物背后外缘柔晕（`DantianAuraLayer`），并在 Layer 6（人物）与 Layer 7（灵气粒子）之间新增克制的局部前向暖玉泥金柔光层 `DantianForegroundVeilLayer`（**严格位于人物之上、灵气粒子之下、固定松梅前景之下**，不破坏前景遮挡与原画构图，绝不触碰顶部 HUD，无硬边/页游特效）：
  - `0%` 档位完全素净（`0.0`），与 `25% / 65% / 100%` 形成清晰递进；
  - `25% / 65% / 100%`（`100%` 仅视觉测试，未改动 `CultivationEngine`）在性别独立下丹田锚点处逐级增强温润泥金透光与局部暖玉心光；
  - 真实修为增长触发 `1.8s` 脉冲时叠加柔和羽化金韵涟漪（`blur 6.0`）；
  - 微调月夜低功耗灵气柔化系数（`0.72 -> 0.84`）与颗粒微晕尺寸，保证 `65% 月夜低功耗` 清晰可辨且无萤火虫刺眼感。
- **非草稿模式零回归**：完整保留原版 `_DantianAuraPainter`，原有 M1.2 全部 9 张截图基准（`docs/screenshots/01..09.png`）**100% 未修改且 0.00% 像素差异通过**。

### 3.2 真实 Flutter Skia 视觉证据（禁止静态合成）
以下全部由真实 Flutter Skia 测试引擎渲染输出（`RepaintBoundary.toImage` / `matchesGoldenFile`），非静态美术拼接：
- **同相位、同构图四档对比 + 2.2x 固定丹田局部放大联系表**：
  - `docs/screenshots/motion_preview/cultivation_tiers_contact_sheet.webp`（`128.8 KB`，上行全图、下行固定 `nx 0.24..0.76, ny 0.44..0.82` 2.2x 放大，覆盖 `0% / 25% / 65% / 100% 仅视觉测试` 与 `65% 月夜低功耗`）
- **真实修为增长脉冲前后对照图**：
  - `docs/screenshots/motion_preview/cultivation_pulse_before_after.webp`（`94.7 KB`，取自连续 Skia 实录 `frame_0035` 增长前 `50/100` → `frame_0058` `+300 步` 脉冲峰值 `65/100` → `frame_0082` 回落稳态，含全图与丹田局部放大）
- **男女昼夜与三比例全图联系表**：
  - `docs/screenshots/draft_preview/contact_sheet_r1.webp`（`141.2 KB`，含男女晨曦/月夜、`9:16 / 9:19.5 / 9:20` 与吾身正面立绘保护）
- **连续 Flutter Skia 录屏**：
  - `docs/screenshots/motion_preview/dojo_live_motion_m1_4.mp4`（`154 KB`, H.264 `yuv420p`, `390×694`, `20 fps`, `160 帧 = 8.0s`；采集方式：`test/rendering/capture_motion_video_test.dart` 经 `RepaintBoundary.toImage` 逐帧导出 + `ffmpeg libx264` 编码；实测帧间平均绝对像素差：`f35 vs f58 = 0.6939`，`f58 vs f82 = 0.4316`，`f35 vs f120 = 69.5658`）

---

## 4. P2 复核：内存预算、切换峰值与 ImageCache 实测口径

> **口径声明**：以下像素字节数为 `RGBA8`（4 B/px）理论算术估算；`ImageCache` 断言为 Flutter 测试引擎内存缓存层行为验证，**不等同于真机 GPU 纹理显存立即释放**；真机显存与帧耗时待真机 Profiler 实测。

- **稳态常驻预算（满足 `<= 36 MB`）**：
  - 正常模式：`32,870,400 B`（`~31.35 MiB` / `32.87 MB`），含当前昼/夜配对（背景 + 低分前景）+ 单性别角色 + 雾 + 单纹理双实例水波 + 树影。
  - 低功耗模式：`31,903,744 B`（`~30.43 MiB`），禁用并淘汰 `foliage_dapple`。
- **切换瞬时峰值与 `ImageCache` 审计**：
  - `test/rendering/motion_and_audio_integration_test.dart` 已通过自动化审计验证：在昼夜 + 性别切换后，旧背景、旧前景、旧性别角色、以及 `water_shimmer` / `foliage_dapple` 均从 `ImageCache` 的 `keepAlive` 中被立即淘汰（`statusForKey(...).keepAlive == false`）。
  - 需如实上报总控：在 Flutter 渲染管线中，切换瞬间旧 `Image` Widget 卸载前仍可能持有 `live` 引用，新旧帧在首帧提交前短暂共存，因此理论瞬时解码峰值可达 `41.16 MB`（性别切换）或 `49.35–51.30 MB`（昼夜切换，同步淘汰动效叠加层降低约 `1.95 MB`）。若契约严格要求**切换瞬时峰值也必须 `<= 36 MB`**，建议后续经总控评审决定是否引入“两阶段先卸载释放再加载新图”的过渡策略（可能引入短瞬过渡空白），本轮不擅自放宽预算契约。

---

## 5. CI 门禁加固与完整验证日志

- **`.github/workflows/ci.yml` 新增显式 `--release` 负向断言（Step 8）**：
  - 显式执行 `dart run tool/verify_assets.dart --release`，校验退出码非 0 **且**输出同时包含 `mode            : RELEASE_GATE`、`release_ready   : false`、`Asset verification FAILED (18 issue(s)):`，防止路径错误或编译异常被误判为门禁阻断。
  - Step 12 明确标注 `Build web release bundle (compilation verification only; NOT formal release approval)`。
- **本地与 CI 完整验证结果**：
  1. `dart run tool/verify_assets.dart` → **PASS**（`Total: 18, Required M1: 12, approved: 0, draft: 11, pending: 7, release_ready: false`）
  2. `dart run tool/verify_assets.dart --release` → **预期 FAIL（Exit 1，18 issue(s) 显式匹配通过）**
  3. `flutter analyze --no-fatal-infos` → **PASS**（0 errors, 0 warnings）
  4. `flutter test --reporter expanded` → **PASS**（**62 passed, 1 opt-in skipped, 0 failed**，含全部 23 项 Skia Golden 零差异通过）
  5. `flutter build web --release` → **PASS**（仅编译验证，非正式发布许可）
  6. GitHub Actions Run `48510719835` / Job `149027974150` → **PASS**

---

## 6. 已知限制、延期项与回滚方案

- **已批准延期项（按 `agents/reviews/MOTION-001-owner-approval.md` 未生产）**：衣袍发丝独立层、月窗独立光效遮罩、交互音效。
- **未测项（待真机验收）**：真机 iOS / Android 60fps / 30fps 帧耗时、GPU 纹理显存峰值、发热量及真机人工音频听觉审听（Human Audition）。
- **可逆回滚步骤**：
  - 回退本次 `CODEX-003-R1` 整改：
    ```bash
    git revert --no-edit b9254c02e7226298c0ac2b4e688d113751deb11d
    ```
  - 回退全部 `CODEX-003` 至 `CODEX-002-R2`（M1.3 接受基线）：
    ```bash
    git revert --no-edit b9254c02e7226298c0ac2b4e688d113751deb11d 0013dcdd138c5bca258c77e780ce020e7de8fbd7
    ```
