# CODEX-003 · 总控独立审查 01
日期 2026-12-10；固定交付 adeba9b7af3c4d7780a2d942a49a2d0dce575a3f，核心实现 0013dcdd138c5bca258c77e780ce020e7de8fbd7。
## 结论
changes_requested；核心原型已交付，暂不建议 M1.4 联合预览签批。仅在既有授权内进行 CODEX-003-R1 局部整改，待用户触发，不能自行开启新阶段。保持 draft/pending、禁止 main、正式发布、M2；既定三项延期不变。
## 独立证据
比对授权基线 4c530de..adeba9b：2 commits。实际读取 manifest、registry、scene composer、ticker、aura、音频协调器、shell、测试代码，核对 18项（11 draft/7 pending/0 approved）、canonical ambient_audio pending、固定来源、运行时 SHA/release gate、前景遮挡、独立锚点接入。GitHub Actions 48506103191/job 149012268689 实际查询成功并读取日志：55 pass、1 skip，golden 测试、dev gate（release_ready false）、web build 成功。--release CLI 预期失败是报告结果，非本次独立复跑。实际目视两张 WebP 联系表，获取 MP4 base64 且 ftyp 文件头存在，未播放或独立解码。音频深度结果由交付报告提供，未独立复算全部媒体 SHA/响度/接缝，未真机或听审。
## 阻断整改
P1 音频竞态：ambient_audio_service.dart syncPlayback 每次递增 generation 但未真正串行；setLooping/setVolume/playAsset/stop/pause/resume 等 await 后未一律核对代际，旧请求可写 _loadedBundlePath/_currentVolume 或执行陈旧副作用。首次 play 未完成时切静音/后台，后者可能见 path null 而未暂停，旧请求随后 play；淡入/淡出被新请求取消后，playing+同路径快速返回可能留下半音量或暂停状态。main_shell.dart 同步四个 setter 未 await；测试 RecordingBackend 顺序 await、Duration.zero，无真实延迟重入覆盖。dispose stop/dispose 并发，错误分支未保证停止/清空。属于静态推导风险，未在真机复现。要求串行或 latest-intent reconciliation，稳定状态与物理播放器一致；延迟可控 fake 验证抢占、后台、静音、快速昼夜、重复 sync、dispose 和异常恢复。
P2 视觉：实际目视四档晨曦联系表差异很小，丹田核心在人物后方可能被不透明角色遮住；65%夜低功耗不够可辨。局部轻量增强可见吐纳/边缘柔光，保持低境界克制、前景遮挡、无全屏污染；提供同相位固定裁切、男女昼夜和真实修为增长前后对照及连续录屏；不改变引擎。
P2 性能与证据：稳态 32,870,400 B 算术符合 36MB，报告性别/昼夜瞬时 41.16/51.30MB（49.35MB 是宣称淘汰后理论值），ImageCache.evict 不证明活跃引用或 GPU 立即释放。区分常驻预算和切换峰值；补切换时序证据和处理策略，若契约要求峰值也达标则实现之，否则明确例外待负责人批准；不得虚报真机。CI 增加 --release 预期失败的显式断言并保存日志，禁止把 web release build 成功等同发布许可。
## 非阻断延期
衣袍发丝、月窗独立光效、交互音效保持延期；许可证、真实播放器无缝循环/用户试听、真机帧时/内存仍未验收。无合法预览使用依据的素材应阻断使用。无须新增境界或推翻原画。
