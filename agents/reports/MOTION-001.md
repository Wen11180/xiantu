# MOTION-001 · 凡人道场生命化报告（draft）

状态：`submitted / review_required`（执行者自报）。全部候选为 `draft`，等待总控独立审查与用户签批；未自行标记 `accepted` 或 `approved`，未启动工程集成，未合并 `main`，未进入 M2。

## 基线与分支

- 实际读取集成分支：`phase/m1-art-slice@d41d91258b6e971a2eec5954ce3267f313a23f08`
- 任务固定工程基线：`76cf8e88df3b0a4cada64afd88d9d5740a2549aa`
- 任务固定美术基线：`c863d31a07482fd79f5c9ae0ccb22eec7669c752`
- 本地交付分支：`art/motion-001`
- 实现提交：`8c13175b8bfde4ec6301810c26664148ed57c4b2`
- 推送状态：用户已授权先推送文本文件至独立分支 `art/motion-001`；MP3/FLAC/PNG/WebP 二进制候选尚未进入远端分支，须后补并核对 SHA256。不合并集成分支或 `main`。
- 变更范围：仅新增 `art/drafts/motion-001/` 与本报告；未修改 `lib/`、`pubspec.yaml`、正式 `assets/manifest.json`、现有美术、状态板或 `main`。

冲突说明：初始任务书称等待 DOJO-001 验收，但仓库 `agents/STATE.json`、`agents/MOTION.md` 与 `agents/tasks/MOTION-001.md` 已更新为 DOJO-001-R1/CODEX-002-R2 开发预览验收、MOTION-001 草稿生产 assigned。本报告以仓库较新状态为准；正式资产仍为 draft，发布门禁未通过。

## 已完成

- `motion_spec.md`：云雾、流水、草木、呼吸、丹田、灵气、修为 0/25/65/100% 映射、主动修炼开始/停止、隐藏页面、减少动态、低功耗、三比例与 HUD 安全区验收矩阵。
- `layer_spec.json`：逐层路径、坐标、锚点、遮罩、周期、振幅、混合模式、昼夜/修为映射、降级、生命周期与性能估算。
- `overlays/water_shimmer.png`：384×640 RGBA 流水微光覆盖层。
- `overlays/foliage_dapple.png`：512×472 RGBA 草木微光覆盖层。
- `preview/contact_sheet.webp`：清晨男 0/25/65/100%、月夜女 65%、9:19.5、9:20 离线合成联系表。明确为合成原型，不是 Flutter 实测截图。
- `audio/ambient_mortal_dawn_loop.mp3` 与 FLAC 母版：60 秒清晨流水、山风、鸟鸣与克制古琴式拨弦。
- `audio/ambient_mortal_night_loop.mp3` 与 FLAC 母版：60 秒月夜流水、山风、虫鸣与低音古琴式拨弦。
- `audio_spec.md`：来源、循环构造、响度/峰值/接缝实测、静音/后台/昼夜切换与播放器循环策略。
- `draft_manifest.json`：逐文件来源、模型、提示词、参数、参考、许可证状态、SHA256、字节数与用途；缺失项明确标记 `missing`。
- `tools/generate_candidates.py`、`tools/verify_motion_001.py`：可复现生成与验证脚本。

## 实测与估算

实测（本地工具，非真机）：

- 两条 MP3 均为 60.000 秒、CBR 160 kbps、44.1 kHz stereo、1,201,155 B。
- 清晨 MP3：-18.45 LUFS，-8.05 dBTP；月夜 MP3：-18.44 LUFS，-7.76 dBTP。目标 -18 LUFS，容差 ±0.5 LU。
- MP3 解码接缝差均小于相邻样本差 p99.9，未检出静音断层或爆音级跳变。
- `python3 art/drafts/motion-001/tools/verify_motion_001.py --audio-deep` 结果：`PASS`。

估算（非 GPU/真机实测）：

- 新增覆盖层 RGBA8 解码成本 1,949,696 B；与 R1 稳态 30,920,704 B 合计 32,870,400 B，低于 36 MB 预算。
- 昼夜/性别切换理论峰值仍约 57.65 MB；新增覆盖层应在切换前释放，否则峰值估算再加约 1.95 MB。
- 60fps 目标、30fps 低功耗降级均未做真机帧耗时验证。

## 未完成 / 缺失

- 月轮/窗灯局部光晕遮罩：`missing/deferred`。月轮与窗灯已烘焙，本次无可靠局部遮罩，不以大面积渐变冒充。
- 衣袍/发丝独立可动层：`missing`。男女立绘无独立分层，降级为整体低幅呼吸，不重生人物、不改身份。
- 交互音效：`missing`。未扩大为完整音乐库。
- Flutter 集成、真机性能、播放器 gapless 循环与人工试听：未执行，等待总控审查后另行授权。
- 许可证：音频与覆盖层为本地程序化生成、无第三方采样；状态仍记 `unknown_pending_owner_signoff`，签批前不宣称正式授权完成。

## 工具限制

- 本次未调用 Muse、可灵、Stable Audio 或 ElevenLabs；规格中仅保留后续局部预览提示词，提示词不冒充 MP4/MP3 交付。
- 程序化音频的自然度与程序化覆盖层的艺术融合度必须经人工审查；技术验证通过不等于艺术验收通过。
- 现有 `QiParticleLayer` 目标点仍为视口 `(0.50, 0.66)`，未使用男女丹田锚点和 covered-scene 坐标；本任务只读审计并提出修正建议，未修改工程代码。

## Codex 后续集成接口建议（待授权）

1. 先将灵气粒子目标点改为男女丹田锚点，并与人物呼吸共用 covered-scene 变换。
2. 按 `layer_spec.json` 接入两张覆盖层；流水双实例必须共享同一纹理，昼夜切换前释放覆盖层。
3. 将呼吸峰值、云雾周期与修为映射调整为规格数值，并保留减少动态、低功耗、隐藏/后台冻结相位。
4. 环境音正式 ID 与清晨/月夜双候选的映射由总控决定；播放层实现淡入淡出、静音、后台暂停和 gapless/40ms 交叉淡化补偿。
5. 集成后补男女昼夜、三比例、HUD、循环接缝、落座/丹田联动、静音、减少动态与真机性能证据，再交总控复审。
