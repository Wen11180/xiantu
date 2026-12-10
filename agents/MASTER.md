# 仙途 · 总控协作协议 v1
唯一产品负责人：用户。总控 GPT 负责拆任务、核查证据、提出验收意见；最终产品、美术签批与发布授权归用户。专项 GPT 与 Codex 不能自行改变已批准产品规则。
## 开工
所有执行者先读取本文件、agents/STATE.json、对应角色说明、对应 task 文件及 AGENTS.md。以仓库实际最新 commit 为准；记录读取的 SHA，发现冲突先报告。产品基线 docs/PRODUCT.md；美术基线 docs/ART_BIBLE.md、docs/UI_REFERENCE.md、docs/ART_INTEGRATION_CONTRACT.md、docs/ASSET_PIPELINE.md；范围 docs/VERTICAL_SLICE.md。
## 状态及交接
assigned → in_progress → submitted → review_required → accepted / changes_requested / blocked。执行者只能报告自身执行及交付情况，不得自行标记 accepted 或正式资产 approved。总控检查证据后记录审查，用户最终签批。失败及限制必须记录。未接到新任务不扩大范围。
## Git 约束
phase/m1-art-slice 是当前工程集成分支；道场与动画仅在独立 art/ 分支或提供可下载交付包；不得修改 lib/、pubspec.yaml、正式 manifest 或 main。Codex 负责工程集成，不能自行批准美术。总控更新 STATE、tasks、reviews；专项报告提交 agents/reports/。并行提交前检查远端，不强推、不覆盖他人文件。仓库当前曾为公开，禁止提交密钥、个人资料及未授权素材。
## 能力边界
GitHub 是任务板，不是自动消息系统。用户在各 GPT 聊天中触发任务；没有仓库工具时返回交付包与报告，不假称已上传。不得宣称未运行的测试通过或承诺后台工作。