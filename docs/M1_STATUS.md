# M1 / V0.2 & M1.1 独立审查整改工程状态报告（docs/M1_STATUS.md）

> **开发分支**：`phase/m1-art-slice`  
> **上一审查基线**：`3ca539ccfdb9918a9bbf529b5a52c12885b43c94`  
> **当前阶段**：M1.1 独立审查整改完成（等待下一轮独立审查；未合并 `main`，未进入 M2）  
> **工程版本**：`0.2.1+2`（Flutter `3.50.2` / Dart `3.14.2`）

---

## 一、工程架构与模块目录

```text
xiantu/
├── .github/workflows/ci.yml              # GitHub Actions 自动化门禁（资产校验/分析/测试/Web构建）
├── assets/manifest.json                  # 标准化 12 项 AI 美术资产审批清单（当前全部 pending）
├── tool/verify_assets.dart               # CLI 资产打包与审批门禁校验工具（支持 --release 严格模式）
├── docs/
│   ├── ASSET_PIPELINE.md                 # AI 生成美术接入、SHA256 与人工审批操作手册
│   ├── M1_STATUS.md                      # 本状态报告
│   ├── M1_1_REVIEW_RESPONSE.md           # M1.1 独立审查逐项整改回复与证据清单
│   └── screenshots/                      # 9 张 Skia 真实渲染截图（780×1688, 2× DPR）
├── lib/
│   ├── main.dart                         # 入口：加载资产门禁注册表、持久化仓库与状态控制器
│   ├── app/xiantu_app.dart               # 国风主题与路由（序章 / 主四页）
│   ├── core/
│   │   ├── assets/
│   │   │   ├── art_asset_manifest.dart   # 清单模型 + 路径/授权/SHA256格式校验报告
│   │   │   ├── art_asset_registry.dart   # 运行时包内文件存在性与真实 SHA256 核验 + Release 锁定
│   │   │   └── art_asset_slot.dart       # 美术槽位组件（approved 渲染 / draft 水印 / 清洁宣纸留白）
│   │   ├── settings/app_settings.dart    # 天时、天气、减少动态、低功耗、静音、开发预览开关
│   │   └── theme/                        # 宣纸/松烟墨/苍山绿/石青/灵气金/朱砂红国风设计系统
│   ├── domain/
│   │   ├── models/                       # RealmDefinition(11境)、CultivatorState、MovementEvent、ActivePracticeSession
│   │   └── engine/cultivation_engine.dart# 纯函数定点修为引擎（10^6 精度、跨日/跨境拆分、幂等去重）
│   ├── data/
│   │   ├── repositories/
│   │   │   ├── cultivation_repository.dart
│   │   │   └── shared_prefs_cultivation_repository.dart  # v2 SHA256 封套、滚动备份、v1迁移、异常保护
│   │   └── sources/                      # MovementSource 抽象 + SimulatedMovementSource
│   ├── state/xiantu_controller.dart      # 串行保存队列、异常退出恢复、损坏保护、真实修为共鸣进度
│   ├── rendering/
│   │   ├── throttled_frame_driver.dart   # 真实 Ticker 30fps 限帧器（33.33ms 跳帧 + 不可见/后台暂停）
│   │   ├── scene_composer.dart           # 多图层合成（山水、丹田共鸣、人物、云雾、昼夜、雨雪、前景）
│   │   ├── media/ambient_audio_service.dart  # 环境音与破境视频就绪协调器（静音与生命周期联动）
│   │   └── layers/                       # DantianAuraLayer、MistLayer、QiParticleLayer、LightingLayer、WeatherLayer、MeridianFlowLayer
│   └── features/
│       ├── onboarding/onboarding_screen.dart
│       ├── shell/main_shell.dart         # 页面可见性透传、音频生命周期同步、损坏存档非破坏保护层
│       ├── dojo/dojo_page.dart           # 道场：山水画意核心 HUD、天时与景致调节
│       ├── practice/practice_page.dart   # 修炼：独立人物 + 经脉/丹田合成、异常恢复横幅
│       ├── path/immortal_path_page.dart  # 仙途：连续宋画长卷构图（卷首/卷尾画轴 + 十一重境界）
│       ├── profile/self_profile_page.dart# 吾身：大幅人物立绘展示框 + 独立开发者调试入口
│       ├── breakthrough/breakthrough_overlay.dart  # 8 秒水墨破境过场（生命周期暂停 + 静态/静音降级）
│       └── dev/developer_tools_screen.dart         # 独立开发者与资产审批门禁调试页
└── test/
    ├── core/art_asset_registry_test.dart # 资产四态、SHA256、授权与 Release 门禁测试
    ├── domain/cultivation_engine_test.dart # 修为引擎 9 项核心规则测试
    ├── data/persistence_and_controller_test.dart # 异常退出、备份自愈、双损坏保护、迁移、并发、跨日测试
    ├── rendering/scene_rendering_test.dart # 真实 30fps 降帧、隐藏暂停、修为共鸣与音频状态测试
    ├── widget_test.dart                  # 端到端四页闭环、清洁 UI、开发者入口与损坏存档测试
    └── screenshots_capture_test.dart     # 9 张固定时钟确定性 Skia 截图回归测试
```

---

## 二、已完成核心功能（含 M1.1 整改项）

1. **严格资产审批门禁与自动化校验（Task 1）**
   - 区分 `pending` / `draft` / `approved` / `rejected` 四态；`approved` 资产必须同时通过安全相对路径、非空 `license`、64 位十六进制 `sha256`、实际应用包文件存在性、以及字节级 SHA-256 摘要比对。
   - 新增 `tool/verify_assets.dart` 自动化校验工具，检查 `assets/manifest.json`、磁盘文件、SHA-256 及 `pubspec.yaml` 打包配置；`--release` 模式严格禁止任何未审批资产进入发布构建。
   - 非 Release 构建下可在独立开发者页面启用「开发预览模式」，仅预览已打包的 `draft` 素材并强制叠加朱砂「开发预览 · 未审批 (draft)」水印；Release 构建下通过 `kReleaseMode` 强锁定禁用。
   - 编写完整 AI 美术资产接入与审批手册 `docs/ASSET_PIPELINE.md`。

2. **高可靠本地持久化与异常恢复（Task 2）**
   - 持久化主动修炼会话 `ActivePracticeSession`（状态、累计步数、时长、唯一 `sessionEventId`）；异常退出重启后自动恢复至暂停态（不凭空补算时间），收功时沿用原 `sessionEventId` 幂等结算。
   - 存档升级为带 `SHA-256` 完整性校验的 `v2` 封套，写入前自动轮转滚动备份槽，支持 `v1 -> v2` 无缝迁移。
   - 主存档损坏时自动从滚动备份自愈并提示；主备双损时**严格禁止无提示清零修为**，保留原始损坏载荷并弹出非破坏性保护层等待用户显式确认。
   - 控制器内置串行异步保存队列（防止高频并发写入竞态），并暴露 `hasUnsavedState`、`persistenceError` 与 `retrySave()` 处理保存失败。

3. **沉浸式渲染与真实性能控制（Task 3）**
   - 将控制器计算的真实归一化修为进度 `cultivationProgress`（`0.0..1.0`）传入 `SceneComposer`，驱动 `DantianAuraLayer`、灵气粒子数量与道场云雾浓度随修为产生有机共鸣。
   - `ThrottledFrameDriver` 基于 `Ticker` 在低功耗模式下实现真实 33.33ms（~30fps）跳帧节流，而非仅量化动画进度；并通过 `isVisible` 与 `WidgetsBindingObserver` 在页面切换或应用退后台时完全停止 `Ticker`。
   - 新增 `AmbientAudioCoordinator` 绑定 `ambient_audio` 与 `breakthrough_qi` 审批状态，完整尊重「减少动态模式」与「环境音效静音」，在正式音视频待入阶段提供静谧水墨降级。

4. **国风艺术优先 UI 结构与严格范围边界（Task 4）**
   - **道场**：全屏 9:16 宋画山水核心构图，默认隐藏原始素材路径与 `pending` 工程标签。
   - **修炼**：独立盘坐人物槽位（`meridian_base`）与淡金周天经脉/丹田特效分离合成。
   - **仙途**：连续宣纸长卷构图（卷首/卷尾松烟墨画轴 + 连贯水墨金脊线 + 十一重境界）。
   - **吾身**：顶部设立 290pt 大幅宋画立绘展示框（`portraitShowcase` + `DantianAuraLayer`），仅保留获批统计与无障碍设置，所有工程调试项（清单、路径叠加、draft 预览、事件重放、重置）统一迁入独立 `DeveloperToolsScreen`。
   - 严格未引入法宝、行囊、气血/真气/体魄/神识、装备、战斗、排行榜、宗门、广告、服务器及真实传感器。

---

## 三、自动化验证与测试结果（真实执行记录）

| 验证项 | 执行命令 | 实测结果 |
| :--- | :--- | :--- |
| 资产门禁与打包校验 | `dart run tool/verify_assets.dart` | **PASS**（12/12 `pending`，`DEV_CI` 模式通过；`--release` 模式按预期拦截未审批资产） |
| 静态代码分析 | `flutter analyze --no-fatal-infos` | **0 errors, 0 warnings**（仅含 Flutter 3.50 `material.dart` → `material_ui` 弃用提示 `info` 25 条，为兼容稳定版 Flutter 3.x 保留） |
| 全量单元/持久化/渲染/组件/截图测试 | `flutter test --reporter expanded` | **25 / 25 PASSED（100%）** |
| Web 发布构建验证 | `flutter build web --release` | **PASS**（生成 `build/web`，`MaterialIcons` tree-shake 成功） |
| GitHub Actions CI | `.github/workflows/ci.yml` | 已配置（待推送至 GitHub 后由 Actions 自动执行） |

---

## 四、真实运行截图（Flutter Skia 渲染，780×1688, 2× DPR）

全部 9 张截图已于 M1.1 整改后重新渲染并完成人工视觉核验（无裁切、无乱码、无工程标签污染）：

- `docs/screenshots/01_onboarding.png` — 序章开篇
- `docs/screenshots/02_dojo_mortal.png` — 凡人道场（山野草庐 · 晨曦晴朗 · 清洁画意 HUD）
- `docs/screenshots/03_dojo_night_snow.png` — 凡人道场（夜色 + 飞雪动态渲染）
- `docs/screenshots/04_breakthrough_qi.png` — 凡人至炼气水墨破境过场
- `docs/screenshots/05_dojo_qi.png` — 炼气道场（幽静竹林）
- `docs/screenshots/06_practice.png` — 主动修炼（独立人物与周天经脉/丹田合成）
- `docs/screenshots/07_immortal_path.png` — 仙途（连续宣纸长卷与画轴构图）
- `docs/screenshots/08_self_profile.png` — 吾身（大幅立绘展示框与简洁修行录）
- `docs/screenshots/09_developer_tools.png` — 独立开发者与资产审批门禁调试入口

---

## 五、美术资源缺口（共 12 项，全部维持 `pending`）

依据审查要求，**严禁自行生成低质量替代原画**。以下 12 项正式美术均在 `assets/manifest.json` 中保持 `status: "pending"`，待独立美术生产流程按 `docs/ASSET_PIPELINE.md` 交付并经人工审查批准：

1. `mortal_scene` (`mortal/background.webp`) — 9:16 凡人山野草庐宋代青绿山水底图
2. `qi_scene` (`qi/background.webp`) — 9:16 炼气幽静竹林宋代青绿山水底图
3. `male_mortal` (`characters/male_mortal.png`) — 凡人男修布衣透明立绘
4. `female_mortal` (`characters/female_mortal.png`) — 凡人女修布衣透明立绘
5. `male_qi` (`characters/male_qi.png`) — 炼气男修青绿道袍透明立绘
6. `female_qi` (`characters/female_qi.png`) — 炼气女修青绿道袍透明立绘
7. `meridian_base` (`practice/meridian.png`) — 修炼页独立盘坐人物透明底图
8. `mist` (`shared/mist.png`) — 无缝平铺淡墨云雾贴图
9. `mortal_foreground` (`mortal/foreground.png`) — 凡人前景松枝/茅檐遮罩
10. `qi_foreground` (`qi/foreground.png`) — 炼气前景竹叶遮罩
11. `breakthrough_qi` (`breakthrough/qi.mp4`) — 8 秒凡人至炼气水墨破境正式视频
12. `ambient_audio` (`shared/ambient.mp3`) — 无缝循环古琴/山风/竹雨环境音

---

## 六、明确阻塞项与诚实声明

1. **Android 真机与模拟器构建/性能测试【当前环境阻塞】**：
   - 当前 Linux 开发容器未安装 Android SDK / NDK / ADB 及真机或模拟器环境，**无法执行 `flutter build apk` 或 Android 真机帧率/功耗实测**。
   - 本报告不提供任何推测或伪造的真机帧率、内存与功耗数据；真实 30fps 限帧逻辑已在 `test/rendering/scene_rendering_test.dart` 中通过 `ThrottledFrameDriver` 帧发射计数完成工程级验证，待接入 Android SDK 与真机后补充实机 Profile 数据。
2. **正式美术切片准入阻塞**：
   - 工程门禁与 UI 画框均已就绪，但 12 项正式 AI 美术与音视频仍处于 `pending`，美术垂直切片最终视觉验收需在独立美术资产交付并通过 `dart run tool/verify_assets.dart --release` 后完成。

---

## 七、下一阶段建议（等待独立审查后执行）

1. 完成本轮 M1.1 独立工程复审，确认资产门禁、数据可靠性、渲染限帧与 UI 结构均达到准入标准。
2. 启动独立美术资产生产管线，按 `docs/ASSET_PIPELINE.md` 批次交付 12 项正式资产，使用「开发预览模式」审校构图后逐项签署 `license`、`sha256` 与 `approved`。
3. 在具备 Android SDK / iOS Xcode 的环境上补齐真机 `flutter build apk` / `flutter build ios` 与低功耗模式实机 Profile 采样，再决定是否准入下一阶段开发。
