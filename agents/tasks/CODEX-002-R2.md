# CODEX-002-R2 · 小范围工程整改
负责人 Codex。状态 assigned（既有 CODEX-002 开发预览范围内的整改）。先读 AGENTS.md、agents/MASTER.md、agents/STATE.json、agents/reviews/CODEX-002-R1-review-01.md。基线 R1 工程 5e3b79c9f60a318c41f7b5a70b163f6b03751dce；以最新集成分支为实际开工基线。
1. 修复 runtime draft SHA 条件，合法格式且实际 digest 匹配才允许预览；测试缺失、非法、错误、正确四类，保留 release 禁止草稿。
2. R1 默认 CI 真正进行截图回归（golden 或等价可复现像素比较）；9 张现有场景覆盖、原 M1.2 golden 保留，更新模式显式且不得在普通 CI 覆盖基准。提供实际 Flutter 渲染的轻量联系表/小图（优先单张 WebP <400KB）和原图链接。不要将静态美术或仅存在 RepaintBoundary 视为视觉通过。
3. 不扩大内存修复范围，但区分截图全量预缓存与正常运行切换测试，报告同时切换理论峰值及真机限制。
4. 完整测试、开发门禁、正式门禁预期失败、CI；提交 agents/reports/CODEX-002-R2.md、精确 SHA 和日志。保持全部资产 draft/pending，不改变美术、不进入 M2、不合并 main。等待总控验收。
