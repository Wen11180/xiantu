# CODEX-003 · M1.4 凡人道场实时动效与音频原型集成
状态：assigned。负责人：Codex。授权：项目负责人 2026-12-10 批准 MOTION-001 有条件通过草稿技术验收并授权本任务。全部资产保持 draft；禁止正式发布、合并 main、进入 M2。
## 基线与开工
在 phase/m1-art-slice 最新 HEAD 开工，记录实际 SHA。固定候选 art/motion-001@04fec097551cc5f46aa818e73197ca0cadf99c81；工程基线 76cf8e88df3b0a4cada64afd88d9d5740a2549aa；美术基线 c863d31a07482fd79f5c9ae0ccb22eec7669c752。先读 AGENTS.md、agents/MASTER.md、agents/STATE.json、agents/MOTION.md、agents/tasks/MOTION-001.md、agents/reviews/MOTION-001-review-01.md、agents/reviews/CODEX-002-R2-review-01.md、docs/PRODUCT.md、docs/ART_BIBLE.md、docs/UI_REFERENCE.md、docs/ART_INTEGRATION_CONTRACT.md、docs/ASSET_PIPELINE.md、docs/VERTICAL_SLICE.md、assets/manifest.json 及固定候选报告、layer_spec、motion_spec、audio_spec、draft_manifest、实际 SceneComposer/anchors。冲突上报；不得整分支盲合并。
## 实施范围
1. 独立执行候选 verify_motion_001.py --audio-deep，复算哈希、格式、响度、峰值、解码接缝、来源记录；校验失败或许可不明确的资产不得进入正式发布，技术预览如无合法使用依据亦不得集成，记录阻塞。仅选择必要的真实候选文件，记录来源 SHA；保持正式清单必要 ID 不变，新增候选 draft，保留既有 SHA 和 release 门禁。
2. 实时分层：云雾、流水、草木按候选可用性实现低幅循环；不做固定前景视差、不二次全局染色、不改变昼夜构图。固定前景正确遮挡粒子。男女独立 covered-scene 丹田锚点、落座点和呼吸支点联动；无独立衣袍发丝层则仅整体低幅呼吸。禁止整页视频。
3. 灵气由实际修为与主动修炼事件驱动，强化丹田局部，避免满屏粒子、夜间萤火感；0/25/65/100% 为视觉测试，不改变境界引擎。定义多周期累计活动时间、冻结恢复、停止及隐藏页面行为，禁止重复 ticker 或资源泄漏。
4. 双环境音明确清晨/夜间映射；实现循环、音量淡入淡出、静音持久化、后台暂停及恢复、切换不中叠播、释放资源；尊重已有设置与减少动态模式（减少动态不等于强制静音）。音频故障不阻塞核心交互。记录实际监听与自动验证区别。
5. 用户允许暂缓衣袍发丝、月轮/窗灯独立光效及交互音效；不生成替代伪资产、不扩大生产范围。不得改变已有产品规则、人物、原画、HUD 或进入炼气/突破演出。
## 验收
- 单场景纹理解码预算 ≤36MB（沿用现有契约计量口径）；报告逐层 RGBA8 成本、共享复用、稳态及切换峰值，候选稳态估算 32,870,400 B 并非实测。目标60fps/降级30fps；无真机不得宣称达标。减少动态模式应有静态或低动效降级；正常运行不可因截图预缓存而虚报。
- 9:16、9:19.5、9:20，男女昼夜、HUD安全区、修为四档、起停与前后台、静音/音频循环/切换、资源释放；真实 Flutter 连续录屏和截图，既有 golden 与普通 CI 基准不可静默覆盖；明确测试覆盖与未测项。
- 执行完整工程测试、分析、既有开发门禁、正式发布门禁预期阻断和 CI；提交实际命令、日志、结果，不编造真机或听感证据。
- 提交 agents/reports/CODEX-003.md：精确实现 SHA、固定资产 SHA、增量文件、独立验证、测试矩阵、录屏/截图链接、性能预算、音频测试、已知缺陷、延期项及回滚方案。推送 phase/m1-art-slice，等待总控独立验收和用户最终批准。不得自行标记 accepted/approved，不得自动进入下一任务。
