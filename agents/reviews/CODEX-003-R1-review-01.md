# CODEX-003-R1 · 总控独立复验 01
日期：2026-12-10；固定交付 e6ffd7ce2b0b3af5538732b5353c68b55a463bc5；核心实现 b9254c02e7226298c0ac2b4e688d113751deb11d。
## 结论
建议 CODEX-003-R1 工程整改通过，CODEX-003 与 M1.4 联合开发预览有条件通过，等待项目负责人签批；状态 review_required，非 accepted。仅限凡人道场草稿原型，不能视为正式资产或发布审批。禁止 main、正式发布、M2；不授权新任务。
## 独立证据
比对 c98e7bb..e6ffd7c：2 commits、25 个变更文件；未变更 manifest、源资产、产品引擎或状态板。实读 manifest：18 项，11 draft/7 pending/0 approved，canonical ambient_audio pending。实际核对 ambient_audio_service.dart、main_shell.dart、scene_composer.dart、motion_and_audio_integration_test.dart、CI YAML 与契约。GitHub Actions 48510719835/job 149027974150 结果 success；实际日志确认 62 pass、1 skip、release negative check exit=1 且18项阻断、web build成功。目视三张 WebP 联系表：丹田前向柔光、同构图四档、65%夜低功耗、50→65增长脉冲及男女昼夜比例均改善，前景遮挡代码次序正确。MP4 二进制存在且 ftyp 文件头有效；未独立播放/解码或执行 Flutter。未独立复算源媒体 SHA/深度音频指标，未真机或人工试听。
## 整改判定
P1 通过原型工程审查：单串行 reconcile loop、原子 applyIntent、版本复查、物理播放状态与有序释放；新增可控延迟 fake、非零 fade、九项竞态与 release 场景，CI通过。真实平台播放器的挂起/异常、生命周期及长时播放仍需真机验证；连续同意图重建可能重复抢占淡入，建议后续压力验证（非本次已复现缺陷）。
P2 视觉通过开发预览审查：前向局部柔光在人物上且在固定前景下，保持低境界克制；不追求最终艺术质量。P2 内存证据有条件通过：契约规定单场景同时驻留≤36MB，稳态估算32,870,400B、低功耗31,903,744B；性别切换41.16MB、昼夜49.35–51.30MB是报告理论瞬时值，非GPU实测。测试实际断言keepAlive淘汰，不断言live引用释放，不能宣称切换达标；用户签批需明确仅允许开发预览暂留此风险，不修改或豁免正式预算。真机验证前不得做发布性能背书。CI门禁通过；18 issue(s) 硬编码与当前清单一致，未来清单变化需同步更新。
## 后续建议（未授权）
冻结已验收原型作为候选基线。建议负责人签批后另行授权 M1 真机验证/性能收敛（可命名 DEVICE-001）：Android/iOS profile 帧时间、GPU/内存与切换峰值、真实音频循环/静音/前后台/快速切换、人工听审及许可来源；按实际设备可用性报告缺口。若峰值超预算，采用可测的降峰方案，不擅自放宽契约。衣袍发丝、月窗独立光效、交互音效保持延期。未授权 M2 或新美术。
