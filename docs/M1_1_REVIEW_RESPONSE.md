# M1.1 独立审查整改逐项回复报告（docs/M1_1_REVIEW_RESPONSE.md）

> **审查基线提交**：`3ca539ccfdb9918a9bbf529b5a52c12885b43c94`  
> **整改分支**：`phase/m1-art-slice`（未合并 `main`，未进入 M2）  
> **整改目标**：逐项闭环独立审查指出的资产门禁、数据可靠性、沉浸式渲染、UI 结构与工程验收五大问题。

---

## 任务一：资产工程整改

### 整改内容
1. **四态审批门禁与全维度校验**：在 `ArtAssetManifest` 与 `ArtAssetRegistry` 中明确区分 `pending`、`draft`、`approved`、`rejected` 四类状态，逐项校验安全相对路径（禁止 `..` 与绝对路径）、授权信息（`license`）、SHA-256 格式（64 位十六进制）、应用包内实体文件存在性，以及运行期字节级 `sha256` 摘要一致性。任何一项未通过均不可进入生产渲染。
2. **自动化资产校验与打包检查工具**：新增 `tool/verify_assets.dart`，自动解析 `assets/manifest.json`、检查磁盘文件与真实 SHA-256、验证 `pubspec.yaml` 中 `flutter.assets` 打包覆盖，并提供 `--release` 严格发布门禁（任何 `pending`/`draft`/`rejected` 直接返回非零退出码）。
3. **开发预览模式与 Release 强锁定**：新增 `devDraftPreviewEnabled` 与 `showDevAssetLabels`（默认关闭），仅允许在非 Release 构建下预览状态为 `draft` 且已打包的素材，并强制在画面右上角叠加朱砂色「开发预览 · 未审批 (draft)」水印；Release 构建由 `kReleaseMode` 强制锁定禁用。
4. **AI 美术接入操作手册**：新增 `docs/ASSET_PIPELINE.md`，完整规范 12 项资产的规格、目录、SHA-256 计算、draft 预览、`pubspec.yaml` 配置与人工审批流程。

### 涉及文件
- `pubspec.yaml`（引入 `crypto: ^3.0.6`）
- `lib/core/assets/art_asset_manifest.dart`
- `lib/core/assets/art_asset_registry.dart`
- `lib/core/assets/art_asset_slot.dart`
- `lib/core/settings/app_settings.dart`
- `tool/verify_assets.dart`
- `docs/ASSET_PIPELINE.md`

### 测试与命令证据
- `dart run tool/verify_assets.dart`：通过（`DEV_CI` 模式，12 项 `pending` 合规记录，0 错误）。
- `test/core/art_asset_registry_test.dart`（2 项回归测试全部通过）：
  - `approves only fully valid assets (status+file+license+sha256)` — 验证正确批准、SHA-256 篡改拦截、缺 license 拦截、缺文件拦截、`rejected` 拦截及非法路径 `../` 拦截。
  - `draft preview works ONLY in non-release builds and never in release builds` — 验证 `isReleaseBuild: true` 时即使开启预览开关也严格拒绝渲染 `draft` 资产。

---

## 任务二：数据可靠性整改

### 整改内容
1. **主动修炼会话持久化与异常退出恢复**：新增持久化模型 `ActivePracticeSession`（包含 `status`、`accumulatedSteps`、`elapsedSeconds`、`sessionEventId`、`recoveredFromCrash`）。应用异常退出后冷启动时，自动恢复未结算会话至 `paused` 态（不凭空补算离线时间），收功时沿用原 `sessionEventId` 执行幂等结算；若崩溃前已结算则自动清理过期会话。
2. **存档校验和、滚动备份与版本迁移**：升级 `SharedPrefsCultivationRepository` 至带 `SHA-256` 校验和的 `v2` 封套；每次覆盖主存档前先将旧有效主存档轮转至 `backupStateKeyV2`；启动时自动完成 `v1 -> v2` 无缝迁移；主存档损坏时自动从滚动备份恢复并向用户提示。
3. **禁止无提示清零修为**：当主存档与备份均损坏时，返回 `StateLoadStatus.corruptedRequiresAttention`，**原样保留底层损坏载荷不覆盖**，并在 `MainShell` 弹出非破坏性保护层，仅在用户显式确认后才调用 `acknowledgeCorruptStorageAndReset()` 重建存档。
4. **并发写入序列化与保存失败处理**：在 `XiantuController` 中引入串行异步保存队列 `_saveQueue` 消除快速连续写入竞态，捕获 `StorageSaveException` 后保留内存最新状态、标记 `hasUnsavedState` 并在道场提供「重试保存」动作。

### 涉及文件
- `lib/domain/models/practice_session.dart`
- `lib/data/repositories/cultivation_repository.dart`
- `lib/data/repositories/shared_prefs_cultivation_repository.dart`
- `lib/state/xiantu_controller.dart`
- `lib/features/shell/main_shell.dart`
- `lib/features/dojo/dojo_page.dart`
- `lib/features/practice/practice_page.dart`

### 测试证据
- `test/data/persistence_and_controller_test.dart`（7 项全场景回归测试全部通过）：
  1. 冷重启完整恢复（道号/性别/境界/修为/已确认突破/幂等去重）
  2. 主动修炼异常退出恢复至暂停态 + 原 `sessionEventId` 幂等结算 + 重复结算拒绝
  3. 主存档损坏后自动从滚动备份恢复
  4. 主备双损严格不覆盖原数据、不无提示清零，等待显式确认重置
  5. 旧版 `v1` 存档无缝迁移至带校验和的 `v2` 格式
  6. 并发高频保存串行落盘 + 故障注入保存失败与 `retrySave()` 重试自愈
  7. 跨日零点自动重置每日 8000 步衰减阈值

---

## 任务三：沉浸式渲染整改

### 整改内容
1. **真实修为进度驱动场景共鸣**：`XiantuController.cultivationProgress` 将真实修为归一化为 `0.0..1.0` 传入 `SceneComposer`，驱动新增的 `DantianAuraLayer` 丹田光晕、灵气粒子浓度与道场云雾厚度随修为增长产生视觉共鸣。
2. **页面不可见与生命周期真正暂停**：`MainShell` 向 `DojoPage` 与 `PracticePage` 透传精确的 `isVisible` 标志；`SceneComposer`、`PracticePage` 与 `BreakthroughOverlay` 均接入 `WidgetsBindingObserver`，在切换 Tab、弹出遮罩或应用进入后台时立即停止 `Ticker` / `AnimationController`。
3. **真实 30fps 低功耗限帧**：新增 `ThrottledFrameDriver`，在 `lowPowerMode == true` 时基于真实 `Duration` 间隔（`33333μs`）跳过多余帧的 `notifyListeners()` 与重绘，彻底取代原先仅量化进度的伪降帧。
4. **正式破境视频、环境音与降级机制**：新增 `AmbientAudioCoordinator` 统一绑定 `ambient_audio` 与 `breakthrough_qi` 的审批就绪状态，联动 `audioMuted`、`reducedMotion` 与前后台生命周期；正式音视频未入库或用户开启减少动态/静音时，优雅降级为静谧水墨静态呈现。

### 涉及文件
- `lib/rendering/throttled_frame_driver.dart`
- `lib/rendering/layers/dantian_aura_layer.dart`
- `lib/rendering/media/ambient_audio_service.dart`
- `lib/rendering/scene_composer.dart`
- `lib/features/practice/practice_page.dart`
- `lib/features/breakthrough/breakthrough_overlay.dart`
- `lib/features/shell/main_shell.dart`

### 测试证据
- `test/rendering/scene_rendering_test.dart`（3 项回归测试全部通过）：
  - 60 次 16ms 模拟渲染中，正常模式发射 ≥55 帧，低功耗模式严格节流至 ≤35 帧（<65%）；隐藏/暂停后 20 次 tick 额外发射 0 帧且 `isRunning == false`。
  - `SceneComposer` 正确响应 `cultivationProgress`、`isVisible` 与 `reducedMotion`。
  - `AmbientAudioCoordinator` 正确反映待审批资产降级、静音与前后台状态。

---

## 任务四：UI 结构整改

### 整改内容
1. **四大页面艺术结构对齐 `ART_BIBLE.md` 与 `UI_REFERENCE.md`**：
   - **道场**：以全屏 9:16 宋画山水留白为核心，隐藏工程路径标签，仅保留克制国风顶部/底部 HUD 与「天时与景致」调节。
   - **修炼**：采用独立盘坐人物槽位（`meridian_base`）与淡金周天经脉/丹田粒子特效分离合成，叠加异常恢复横幅。
   - **仙途**：重构为带卷首/卷尾松烟墨画轴与连续水墨金脊线的宋画长卷构图，串联十一重境界。
   - **吾身**：新增 290pt 大幅宋画立绘展示框（`ArtSlotKind.portraitShowcase` + `DantianAuraLayer`），仅保留获批统计与无障碍设置。
2. **工程调试信息彻底隔离**：新建 `DeveloperToolsScreen`，将资产审批清单、路径标注开关、`draft` 开发预览开关、事件幂等重放、存档诊断与演示重置统一迁入独立开发者入口，用户主界面默认零工程杂讯。
3. **严格遵守范围与美术底线**：未新增任何未经批准的法宝、行囊、属性面板、装备、战斗、排行榜或宗门功能；未伪造低质量原画替代正式美术。

### 涉及文件
- `lib/features/dojo/dojo_page.dart`
- `lib/features/practice/practice_page.dart`
- `lib/features/path/immortal_path_page.dart`
- `lib/features/profile/self_profile_page.dart`
- `lib/features/dev/developer_tools_screen.dart`

### 测试与视觉证据
- `test/widget_test.dart`（3 项组件测试全部通过）：验证道场默认不暴露 `mortal/background.webp` 等原始路径、吾身默认不暴露 `shared/ambient.mp3` 及法宝/行囊/气血字样、可进入 `DeveloperToolsScreen` 查验 12 项门禁清单、以及损坏存档非破坏保护。
- `docs/screenshots/01_onboarding.png` 至 `09_developer_tools.png` 共 9 张全新 Skia 渲染截图已更新并经视觉核验。

---

## 任务五：工程验收与未完成/阻塞事项

### 已完成验收证据
- GitHub Actions 自动化工作流：`.github/workflows/ci.yml`（覆盖 `flutter pub get`、`dart run tool/verify_assets.dart`、`flutter analyze --no-fatal-infos`、`flutter test --reporter expanded`、`flutter build web --release`）。
- 本地全量命令实测通过：
  - `dart run tool/verify_assets.dart` — **PASS**
  - `flutter analyze --no-fatal-infos` — **0 errors, 0 warnings**
  - `flutter test --reporter expanded` — **25 / 25 PASSED**
  - `flutter build web --release` — **PASS**

### 未完成 / 明确阻塞事项（诚实披露）
1. **Android 真机/模拟器构建与实机性能采样【环境阻塞】**：当前 Linux 容器未配备 Android SDK 与真机，未执行 `flutter build apk` 或真机 FPS/功耗采集，未伪造任何性能数据。
2. **12 项正式 AI 美术与音视频资产【待独立美术管线交付】**：`assets/manifest.json` 全部 12 项仍维持 `pending`，待美术团队按 `docs/ASSET_PIPELINE.md` 交付并人工审批后，方可通过 `dart run tool/verify_assets.dart --release` 完成美术垂直切片最终视觉验收。
