# CODEX-002-R1 · 总控联合复审 01
日期 2026-12-10；审查工程 5e3b79c9f60a318c41f7b5a70b163f6b03751dce，报告分支 407a24bef357526b85a9b943b3d88c7f7eb542c5，美术 c863d31a07482fd79f5c9ae0ccb22eec7669c752。
## 结论
工程核心集成方向通过，正式联合验收 changes_requested：发现运行时 draft SHA 门禁逻辑不符合报告，且截图回归证据不足。要求 CODEX-002-R2 小范围整改，不重做美术、不扩大 M1 范围。R1 美术维持 review_required（推荐开发预览采用，待用户签批）。MOTION 继续 blocked，正式发布门禁不变。
## 独立证据
实际查 GitHub Actions run 48492993697、job 148968240971 日志：43/43 测试通过、开发门禁通过 release_ready false、Web build 成功、静态分析 28 issues 提示且命令通过。实际读取 manifest：14 项，7 draft（全部 license null）、7 pending，12 必需 ID 不变，7 draft SHA 与此前独立复算的 R1 相符；本轮未重新计算集成分支二进制。代码核查 dojo_scene_anchors.dart 男女独立坐标、1766/1920、共同 cover 与呼吸联动；scene_composer.dart 夜景双资源配对、跳过 LightingLayer、单独人物/雾滤镜及切换 cache evict。测试源码含配对、锚点、驱逐、release block 测试。Codex 报告称已复跑 Python 脚本并一致，本轮未独立运行。截图路径存在（男夜 PNG 实际取得 base64），图像渲染工具调用报错，未能独立目视核验 Flutter 截图；此前 R1 静态美术已独立目视。未本地执行 Flutter 或真机测试。
## P1：运行时完整性门禁
lib/core/assets/art_asset_registry.dart resolve() 条件 (!entry.hasValidSha256Format || report.sha256Matches) 会放行缺失/格式非法 SHA 的 draft，只要路径和文件存在。修复为 entry.hasValidSha256Format && report.sha256Matches；测试缺失、格式错误、合法但不匹配、匹配四类，验证开发开关与 release 的正负例。当前清单 SHA 合法，正式 release 阻断仍有效，此问题不是宣称实际资产已篡改。
## P1：截图验收证据
test/draft_preview_screenshots_test.dart captureDraftView 仅 UPDATE_DRAFT_PREVIEW_SCREENSHOTS=1 才执行 toImage 写盘，普通测试仅断言 RepaintBoundary 存在，不是 R1 像素 golden 回归。默认 CI 应对实际渲染执行可复现的截图比较或等价视觉断言，覆盖男女昼夜和三个比例、吾身占位。保留原 M1.2 golden；输出可独立打开的压缩联系表或小图，并附原 PNG、CI 日志。不得用静态美术图代替 Flutter 渲染。
## 保留风险
30.92 MB 仅理论稳态，男女/昼夜分别切换 39.22/49.35 MB，同时切换约 57.65 MB（不含额外开销）；ImageCache evict 不等于 GPU 释放。截图测试为稳定渲染预缓存全部 7 图，不能当作稳态内存证据。后续真机采样。商业授权、参考图缺档、母图分辨率、正式资产签批仍待解决。禁止 main 合并与 M2。
