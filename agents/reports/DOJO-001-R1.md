# DOJO-001-R1 · 凡人道场美术精修交付

**状态** `submitted`，全部素材 `draft`，等待项目总控 GPT 独立验收。  
**美术基线** `art/dojo-001` @ `68c265a59748bf5fcf04cfb99935ff8f8b496e1c`。  
**任务及规范基线** `phase/m1-art-slice` @ `533440f863c47b7ac961b61a3933ee4c19e941eb`。  
**日期** 2026-12-10。

## 审阅入口

- [清晨与月夜对照](../../art/drafts/dojo-001/previews/comparison.webp)覆盖 9:16 与 9:20，另附 [9:19.5 清晨](../../art/drafts/dojo-001/previews/male-day-9x19.5.webp) 和 [9:19.5 月夜](../../art/drafts/dojo-001/previews/female-night-9x19.5.webp)。
- [原正面和精修背影身份对照](../../art/drafts/dojo-001/previews/identity-r1.webp)。男修采用高束髻、收起垂发、褐色交叠腰带。女修采用较低的椭圆髻、单束垂发、灰青窄腰带。保留盘坐方向、青灰布衣和相同落座位置。
- [男修下丹田标定](../../art/drafts/dojo-001/previews/male-anchor-guide.webp)、[女修下丹田标定](../../art/drafts/dojo-001/previews/female-anchor-guide.webp) 和独立的 [清晨光晕预览](../../art/drafts/dojo-001/previews/male-glow-preview.webp)、[月夜光晕预览](../../art/drafts/dojo-001/previews/female-glow-preview.webp)。光晕只出现在两张标明模拟的特效预览中。
- [资产元数据与来源](../../art/drafts/dojo-001/asset-metadata.json)、[锚点与配对](../../art/drafts/dojo-001/anchors.json)、[校验结果](../../art/drafts/dojo-001/validation.json)。

## 与 CODEX-002 的并行衔接

提交前核对集成分支的新提交 [4420591](https://github.com/Wen11180/xiantu/commit/442059111df72c30dad0959c8b497723bfd372eb)。其中五项草稿固定取自初版 68c265a，道场光晕仍引用临时坐标 (0.50, 0.56)。该提交未改美术任务或集成契约。R1 候选的文件与男女坐标一起交给总控复核，待决定是否在 CODEX-002 中切换引用。

## 实际资产

| 文件 | 尺寸 | 字节 | 交付处理 |
|---|---:|---:|---|
| [清晨底图](../../art/drafts/dojo-001/assets/mortal/background.webp) | 1440×2560 | 765,552 | 与 R0 字节一致 |
| [男修](../../art/drafts/dojo-001/assets/characters/male_mortal.png) | 1080×1920 | 1,124,176 | 精修背影，真透明 RGBA8 |
| [女修](../../art/drafts/dojo-001/assets/characters/female_mortal.png) | 1080×1920 | 989,302 | 精修背影，真透明 RGBA8 |
| [完整前景](../../art/drafts/dojo-001/assets/mortal/foreground.png) | 1440×2560 | 548,211 | 与 R0 字节一致 |
| [雾纹](../../art/drafts/dojo-001/assets/shared/mist.png) | 1024×1024 | 220,728 | 与 R0 字节一致 |
| [可选月夜底图](../../art/drafts/dojo-001/optional/background-night.webp) | 1440×2560 | 471,384 | 同画布夜景派生，Q89 WebP |
| [清晨配对前景](../../art/drafts/dojo-001/optional/foreground-720x1280.png) | 720×1280 | 271,767 | 同坐标清晨底图 RGB 加经允许区裁切的 2×2 BOX Alpha |
| [月夜配对前景](../../art/drafts/dojo-001/optional/foreground-night-720x1280.png) | 720×1280 | 222,164 | 同坐标月夜底图 RGB，Alpha 与清晨配对图逐像素相同 |

### 夜景与前景

使用清晨底图作为场景几何。以本轮局部无日轮图修补原太阳位置，月夜习作提供低频天光和高处月轮附近细节，保留清晨底图的山脊、松树、草庐、石阶和溪流。草庐在原两扇窗内保留暖色亮点，向窗下地面做有限溢光。月夜背景和同名配对前景已包含夜色，静态验证中人物与雾单独着色。前景固定在母图坐标，无独立视差。

月亮和窗灯烘焙在夜景派生底图中，使用清晨或月夜整套配对切换。正式资产 ID 仍为五项，夜景和其配对前景作为可选文件提交。清晨低分辨率前景已重新导出，若 CODEX-002 采用 R1，需记录该版本提交 SHA 和所用文件的实际 SHA-256。

### 丹田投影

| 角色 | 纹理像素 | 世界归一化 | 落座位置 | 可见高度 |
|---|---:|---:|---:|---:|
| 男修 | (556, 1452) | (0.50622, 0.65131) | (0.50, 0.72) | 23.98% |
| 女修 | (553, 1400) | (0.50506, 0.63994) | (0.50, 0.72) | 22.84% |

道场按化身选用腰带下方的背视投影。角色 PNG 的可见下缘都位于纹理 y=1766，纹理框统一为场景高 42%。在 1440×2560 母画布内先算落座和光晕，再经同一居中 cover 裁切。锚点来自衣袍视觉标定，仅适用道场背视。R0 的 ny=0.56 留在对照图中，便于识别位置变化。

## 可复现检查

在仓库根目录运行。实测环境为 Python 3.12.16、Pillow 13.0.0、NumPy 2.3.5。

```sh
python -m pip install Pillow==13.0.0 numpy==2.3.5
python art/drafts/dojo-001/verify_assets.py --write-json /tmp/dojo-001-r1-validation.json
diff -u art/drafts/dojo-001/validation.json /tmp/dojo-001-r1-validation.json
```

| 检查 | 结果 | 实测证据 |
|---|---|---|
| 文件规格、ICC sRGB、SHA-256 与出处 | pass | 五项核心与三个可选文件逐文件核验，溯源核对 12 个去重文件。两份旧正面图来自《仙途》历史聊天的 `image-gen-3.png` 和 `image-gen-4.png`，原始字节供身份审查。 |
| 清晨构图延续 | pass | 底图 SHA-256 与 R0 一致，目标 UI 原稿、母图、石台落点一致。 |
| 日轮、月光与窗灯 | pass | 旧日轮抽样中心与周边亮度差由 19.77 降至 0.33，月亮局部亮度差为 131.19。夜窗 R−B 的 95 分位分别为 42、76，屋顶为 6。像素抽样提供回归证据，最终观感由总控复核。 |
| 前景配对与 Alpha | pass | 两张低分辨率图各检查禁区 321,719 像素，非零 Alpha 均为 0。允许带之外均为 0。以 720×1280 解码后的同坐标底图对照，所有非透明点的 RGB 最大通道差均为 0，透明合成改变底图像素数均为 0。 |
| 坐标、裁切与身份 | pass | 两张立绘在各自光晕像素的 Alpha 均为 253。落座和三个屏幕比例经坐标及合成检查。旧正面和精修背影供总控并排复核。 |
| 哈希和透明禁区负例 | pass | 在临时副本中篡改男修 1 字节，脚本以 SHA-256 不符退出。向低分辨率前景中央写入非透明像素并更新该副本的哈希，脚本仍以禁区不合格退出。 |
| 原生分辨率与顶部安全留白 | draft exception | 原背景仍为 941×1672 母图经放大。纹理可见上缘分别为 y=670 与 y=722，顶部留白分别约 34.9%、37.6%，为保留盘坐比例的草稿特例。 |
| 设备性能与发布许可 | not_verified | 单角色情况用一张 1440×2560 底图及配对低分辨率前景，纹理估算 30,920,704 B。双角色并驻约 39,215,104 B，兼驻两张底图还会增加开销。Flutter 渲染和真机切换峰值待 CODEX-002 验证。生成服务未给出具体模型版本，发布许可待用户核验。 |

仓库基线缺少 `docs/references/ui-concept-v1.png`。原概念板和草庐参考的文件名、哈希沿用初版记录。全稿等待独立验收及最终签批。
