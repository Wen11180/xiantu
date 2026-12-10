# DOJO-001 · 凡人山野草庐交付报告

**执行状态** `submitted`，全部素材 `draft`，待项目总控 GPT 独立验收。  
**工程基线** `phase/m1-art-slice` @ `8590f0baf3bb6f27d7d65c7dd664168f58cd3cd9`。  
**交付分支** `art/dojo-001`。  
**日期** 2026-12-10。
制作开始时的基线为 `2c60365`。交付前核对新基线 `8590f0b`，更新仅涉及总控状态与工程复审，DOJO-001 任务和美术规范无变更。


> 2026-12-10 补记：当前分支新增精修交付 [DOJO-001-R1.md](DOJO-001-R1.md)，状态为 `submitted`，素材为 `draft`。下文记录初版数据，核查初版请使用 [固定提交 68c265a](https://github.com/Wen11180/xiantu/tree/68c265a59748bf5fcf04cfb99935ff8f8b496e1c/art/drafts/dojo-001)。R1 文件和验证结果见新报告。

## 交付物

- [成品 UI 目标图](../../art/drafts/dojo-001/originals/target-ui.png) 与 [去除人物和 HUD 的原始背景母图](../../art/drafts/dojo-001/originals/background.png)。另外保留 [男修](../../art/drafts/dojo-001/originals/male.png) 和 [女修](../../art/drafts/dojo-001/originals/female.png) 的原始透明图。
- [昼夜合成对照](../../art/drafts/dojo-001/previews/comparison.webp)。男修 [清晨 9:16](../../art/drafts/dojo-001/previews/male-day-9x16.webp)、[夜晚 9:16](../../art/drafts/dojo-001/previews/male-night-9x16.webp)、[清晨 9:20](../../art/drafts/dojo-001/previews/male-day-9x20.webp)。女修 [清晨 9:16](../../art/drafts/dojo-001/previews/female-day-9x16.webp)、[清晨 9:20](../../art/drafts/dojo-001/previews/female-day-9x20.webp)、[夜晚 9:20](../../art/drafts/dojo-001/previews/female-night-9x20.webp)。[男修锚点](../../art/drafts/dojo-001/previews/male-anchor-guide.webp) 和 [女修锚点](../../art/drafts/dojo-001/previews/female-anchor-guide.webp) 标示 18% 安全区边界、56% 光晕和 72% 落座线。
- [资产元数据](../../art/drafts/dojo-001/asset-metadata.json)、[锚点和裁切参数](../../art/drafts/dojo-001/anchors.json)、[逐文件校验记录](../../art/drafts/dojo-001/validation.json)。

| 资产 ID | 交付物相对路径 | 生成来源尺寸 | 导出尺寸 | 字节 / 上限 | 文件检查 |
|---|---|---:|---:|---:|---|
| `mortal_scene` | `assets/mortal/background.webp` | 941×1672 | 1440×2560 | 765,552 / 800,000 | pass |
| `male_mortal` | `assets/characters/male_mortal.png` | 1159×1356 | 1080×1920 | 1,131,470 / 1,200,000 | pass |
| `female_mortal` | `assets/characters/female_mortal.png` | 1159×1357 | 1080×1920 | 1,056,507 / 1,200,000 | pass |
| `mortal_foreground` | `assets/mortal/foreground.png` | 同背景母图 | 1440×2560 | 548,211 / 600,000 | pass |
| `mist` | `assets/shared/mist.png` | 同背景母图雾带 | 1024×1024 | 220,728 / 400,000 | pass |

表中的资产位于 `art/drafts/dojo-001/`。同名相对路径对应集成契约中的正式路径。模型记录为 ChatGPT 图像生成，服务未返回具体模型版本。原始提示词、参考、源文件和运行尺寸均已登记，素材许可由用户复核。

## 制作和检查

先用聊天中的原整体 UI 概念图与《青绿山水静居图》生成单屏成品目标。仓库约定路径 `docs/references/ui-concept-v1.png` 在本次基线上不存在，参考文件名和哈希已登记。若需要仓库内可独立读取的概念原图，请项目负责人补档。保留目标图中的草庐、溪石、松枝和晨雾构图，从该图编辑去除人物与 UI。目标与生成底图中石台位置偏高，在导出阶段将底图可坐位置从约 `(0.5016, 0.6519)` 校准到 `(0.50, 0.72)`。导出背景采用 Q89 WebP。前景从同一张导出底图取像素并羽化，雾层从母图雾带提取亮度和色彩。先核对男修落座与长屏，再用同一画布和落座锚点渲染女修。昼夜为同场景后期调色，仅交付预览。

| 验收项 | 结果 | 证据或限制 |
|---|---|---|
| 宋画风格、场景连贯、坡石接地 | pass | 执行者检视。草庐、石台和松树位置在各层固定。目标图与实际合成的细节以交付图为准。总控需独立审看。 |
| 尺寸、文件字节、SHA-256、颜色 | pass | 五项均逐文件解码、读取 ICC 与 PNG 头、重算哈希。四张透明图均为每通道 8 位的 RGBA PNG。 |
| 透明和前景保护区 | pass | 前景核心区检查 1,284,525 像素，非零 Alpha 为 0。允许区域外非零 Alpha 为 0。男、女修背景含真实零 Alpha，保留半透明轮廓。 |
| 雾层水平拼接 | pass | 首尾列 RGBA 最大通道差为 0。 |
| 男女统一坐标 | pass | 透明边界横向中心为 540 px，下缘均为 1766 px。纹理框取视口高 42%，下摆映射到 `(0.50, 0.72)`。男、女可见高度分别占视口约 24.1% 和 23.5%。 |
| 四边都压在 5%–8% 透明边距内 | fail | 左右约 7.0%，底边约 8.0%。男、女顶部透明区约 34.6%、36.0%，用于保留坐姿比例。若总控将区间视为严格上限，该项需复核。 |
| 丹田固定坐标 | pass | 指引图标出 `(0.50, 0.56)`，两人采用同一坐标。背向化身实际解剖位置与原生光晕效果为 `not_verified`。 |
| 9:16 与 9:20、HUD 阅读 | pass | 四张清晨合成及两张夜间合成经目视检查。9:20 居中裁掉原画每边 144 px，草庐门廊、石台与溪流主段在画面内。HUD 字、数字、按钮、图标由静态合成独立排版。720 步和 36 修为标明为模拟。 |
| 原生背景分辨率 | fail | 母图为原生 941×1672，运行时尺寸通过缩放取得。未得到 1440×2560 或 2160×3840 原生底图。 |
| 完全独立、可移动的前景 | not_verified | 前景基于同图羽化裁片，静态对齐可复核。大幅视差需要重绘背景遮挡区。 |
| 36 MB 纹理预算 | fail | 四个全尺寸纹理用 RGBA8888 估算共 41,979,904 B。随附 [720×1280 前景](../../art/drafts/dojo-001/optional/foreground-720x1280.png)，替换后单角色约 30,920,704 B，男女同时驻留约 39,215,104 B。实际设备和缓存用量为 `not_verified`。 |
| Flutter 调试包、系统安全区、设备与发布授权 | not_verified | 本次仅做美术交付。工程源码、构建配置、正式清单和任务状态文件保持原样。 |

像素检查按 PNG 坐标的像素索引除以宽、高计算。单场景纹理估算按 `宽 × 高 × 4` 计算，未计解码缓存、像素副本或切换瞬态。可针对五项交付文件运行 `sha256sum`，与元数据的 `sha256` 比对。

请总控用昼夜对照和锚点图复核构图及角色辨识度，再决定是否接受顶部透明留白和缩放母图，以及采用哪种前景尺寸。进入工程集成和签批以总控复核和用户确认结果为准。
