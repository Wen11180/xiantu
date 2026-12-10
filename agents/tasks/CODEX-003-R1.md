# CODEX-003-R1 · M1.4 原型定向整改
范围：现有 CODEX-003 草稿预览授权内修复，待用户手动触发；不是新功能或新阶段授权。基线 adeba9b7af3c4d7780a2d942a49a2d0dce575a3f；开工同步最新 phase/m1-art-slice。先读 AGENTS.md、agents/MASTER.md、agents/STATE.json、agents/tasks/CODEX-003.md、agents/reviews/CODEX-003-review-01.md。
1. P1 音频：重构为单串行副作用队列或等效 latest-intent 状态机；所有异步间隙重核状态，禁止陈旧请求覆盖最终意图。明确正在播放/已加载/暂停/过渡状态，消除同路径 playing 提前返回造成的半音量问题。错误后停止或安全静音并清理，dispose 有序释放；后台/静音优先级最高。新增可控延迟 fake 与非零 fade 测试：首次加载中 mute/background、快速 dawn-night-dawn、fade 中 mute/unmute、重复 sync、页面隐藏恢复、错误重试、dispose 中等待；断言实际 backend 最终状态/路径/音量、无后续旧 play、无未处理异常。同步 shell 的多 setter 或合并为原子意图。
2. P2 视觉：丹田局部可见性与真实修为增长反馈，保持落座与独立锚点、前景遮挡、低境界克制；提供同相位同构图四档局部放大与男女昼夜全图、真实修为脉冲前后帧、连续 Flutter 录屏，注明采集方式，禁止静态合成冒充。减少动态与原 M1.2 回归保留。
3. P2 性能：区分 36MB 稳态与实际切换峰值口径；核查 ImageCache live/keepAlive 引用及切换过程，不把 evict 等同 GPU 释放。能降低峰值则最小化实现，不能证明则如实记录与真机待测；任何超契约预算需要上报而非擅自放宽。
4. CI 加入 release 资产门禁预期失败的显式验证，防止任意命令失败被误认阻断；保留 dev gate、golden、analyze、test、web build。补独立校验实际命令/日志、候选授权依据及真机未测声明；无需生产已延期三项。
5. 提交 agents/reports/CODEX-003-R1.md、固定 SHA、测试与 CI 链接、证据、限制及回滚；推送开发分支待总控复验。所有资产 draft/pending，禁止正式发布、main、M2、自行 accepted。
