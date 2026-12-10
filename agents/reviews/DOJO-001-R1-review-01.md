# DOJO-001-R1 · 总控独立复审 01
日期：2026-12-10。审查美术固定提交 c863d31a07482fd79f5c9ae0ccb22eec7669c752，初版 68c265a59748bf5fcf04cfb99935ff8f8b496e1c；审查时集成分支 d62e6d90dfcaad2f6d981369a1f370cd750fb696。
## 结论
R1 视觉方向和交付文件完整性通过；建议按现有开发预览授权采用 R1 候选进行 CODEX-002 后续集成复验。任务 review_required，待用户签批；不是正式资产批准，不修改正式契约，不合并 main。原 DOJO-001 开发预览条件通过不变，正式资产 draft，发布门禁未通过。
## 独立证据
对比 R0→R1 一次提交、31 个变更文件，范围限 art/drafts/dojo-001 与专项报告，无工程、正式 manifest 或任务状态变更。实际查看 comparison.webp、identity-r1.webp、男女 anchor-guide 和男女 glow-preview：原清晨山水构图保留，月夜移除旧日轮、暖窗灯清晰，发髻/垂发及腰带区分明显，光晕标定落于腰带下方。清晨模拟光晕很弱，月夜亦较淡；动态修为反馈和呼吸效果留待运行复核，不要求再重做整套原画。
实际从固定提交拉取八项文件二进制，独立 SHA256、字节数、头部尺寸全一致；六张 PNG IHDR 均为 RGBA8。核查元数据、anchors、verify_assets.py 源码及报告；未独立解码像素、运行 Python 校验脚本或执行 Flutter/真机测试（容器 GitHub DNS 不可用）。禁区、配对像素、ICC、灯光采样、负例及雾拼接的结果来自交付方记录，需工程侧复跑；不宣称已独立通过。
| 路径 | B | SHA256 |
|---|---:|---|
| assets/mortal/background.webp | 765552 | e7f46f2cd12a972d0a9257b2b6f9e6e86fc82f2245c06ea3dbdfc75bd669fefd |
| assets/characters/male_mortal.png | 1124176 | b66ca79e8486c3c53ce97392a9d268a4148c741d8fc510d4e3eabb9d5ec10eb7 |
| assets/characters/female_mortal.png | 989302 | 88d84d8e691db8c86db7b2e7b7659e35c6991293ba599489e1e0cc64109c7f3a |
| assets/mortal/foreground.png | 548211 | 69d3d7898fd6106f75ab1daa5c16172976d2821a6eaa40aa1ebd504bedf4fbfb |
| assets/shared/mist.png | 220728 | 41e0e69f2bf7c387c7f45bb8badc30717f323a92988d71df31f1632b01b4efda |
| optional/foreground-720x1280.png | 271767 | 468398c7993ee8450d45e53c3bec514168b1149b7ae0b23c657a4fb8db09cdff |
| optional/background-night.webp | 471384 | f12f64d7a4aaa160096c05043d94407aa5abbd20f981abacf57eb69ebfd9c097 |
| optional/foreground-night-720x1280.png | 222164 | b7f473924d88e5f9e6c8fbd90fdaa86dd975816938e68f7ae373c14ae2731d10 |
## CODEX-002 后续集成建议
读取固定 R1 SHA 与 anchors.json，更新男女角色及清晨低分辨率前景；日景背景、雾字节不变。男 (0.5062222,0.6513125)，女 (0.5050556,0.6399375)，共同落座 (0.5,0.72)，纹理高 42%，局部底缘 1766/1920；按母画布统一 cover，呼吸支点与腰腹光晕联动。修炼页正面契约不变。夜景采用独立配对背景/前景，禁止二次全局夜色 tint，角色与雾单独匹配。可选文件无新增正式必需 ID，但必须显式记录路径、哈希、draft 状态并纳入预览/发布防误用校验。清晨/月夜只驻留当前配对，禁止用全尺寸前景，避免旧角色长期驻留；评估切换瞬态，不把 cache evict 当作 GPU 实测。RGBA8 单角色单昼夜配对 30,920,704 B，双角色 39,215,104 B，双昼夜配对单角色 49,352,704 B，均不含额外开销。禁止固定前景视差。
集成分支已有 CODEX-002 R0 报告，仍使用旧光晕和全局调色，不能代表 R1 运行验收；本次未独立审查该报告的 CI 和实际 Flutter 截图。后续复跑验证脚本及 Flutter 回归，真实生成男女、昼夜、9:16/9:19.5/9:20 截图，检查 HUD、减少动态、静音、切换峰值、草稿门禁。不得改正式审批状态。
## 保留事项
顶部透明留白和原始底图 941×1672 放大仍是预览特例；参考 UI 原图缺档、历史正面图提示词缺失、商业授权待用户核验；正面图仅身份参考。夜景月轮与窗灯烘焙、前景不可视差。MOTION 保持技术准备，等待运行合成与后续授权。
