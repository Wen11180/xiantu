# 仙途 Xiantu — AI 美术资产接入与审批操作手册

本手册规范 M2 及后续阶段将外部 AI 生成或美术制作的正式资产接入 Flutter 工程的标准流程。所有资产必须经过 **路径校验、实体文件校验、授权登记、SHA-256 校验、人工视觉审批** 五道门禁，禁止未审批素材进入正式发布包。

---

## 1. 四种资产状态定义

在 `assets/manifest.json` 中，每项资产的 `status` 仅允许以下四种取值：

| 状态 | 含义 | Debug / Profile 渲染行为 | Release 正式包渲染行为 |
| --- | --- | --- | --- |
| `pending` | 尚未生成或未入库 | 渲染国风留白占位槽位 | 渲染国风留白占位槽位（发布门禁拦截） |
| `draft` | 已产出初稿，待人工视觉评审 | 仅当在「开发者与资产调试入口」开启**开发预览模式**且文件已打包时预览，并强制叠加 `开发预览 · 未审批` 水印 | **严格禁止渲染**，强制回退占位（发布门禁拦截） |
| `approved` | 已通过人工视觉、身份一致性、构图与授权审查 | 校验文件存在、授权字段与 SHA-256 一致后正常渲染 | 正常渲染正式资产 |
| `rejected` | 评审驳回（如风格偏离、手部/衣褶瑕疵、非透明通道） | 禁止渲染，禁止列入 `pubspec.yaml` | 禁止渲染，发布门禁拦截 |

---

## 2. 接入完整步骤（以 `mortal_scene` 为例）

### 第一步：生成并导出规范格式文件
按照 `docs/ART_BIBLE.md` 规格准备无损母版与运行时文件，放入 `assets/` 对应路径：
- 场景母图：`assets/mortal/background.webp`、`assets/qi/background.webp`（竖屏 9:16，≥ 1440×2560）
- 人物透明立绘：`assets/characters/male_mortal.png` 等（带完整 Alpha 透明通道，保持脸型/身形/发型身份一致）
- 周天化身：`assets/practice/meridian.png`（素纸盘坐，**不含经脉金线**，金线由程序层独立叠加）
- 前景/云雾遮罩：`assets/mortal/foreground.png`、`assets/qi/foreground.png`、`assets/shared/mist.png`
- 突破视频：`assets/breakthrough/qi.mp4`（H.264 MP4，8 秒固定镜头，无文字、无爆炸）
- 环境音：`assets/shared/ambient.mp3`（无缝循环，支持静音）

### 第二步：计算文件 SHA-256 校验和
```bash
sha256sum assets/mortal/background.webp
```
复制输出的 64 位十六进制摘要。

### 第三步：登记 `assets/manifest.json`
在评审前先标记为 `"draft"`，填写完整的溯源与授权字段：
```json
{
  "id": "mortal_scene",
  "type": "scene",
  "path": "mortal/background.webp",
  "status": "draft",
  "source": "internal_art_pipeline",
  "license": "commercial-owned-v1",
  "model": "<实际生成模型名称与版本>",
  "reference": "docs/references/ui-concept-v1.png",
  "prompt": "<完整正向与负向提示词>",
  "sha256": "<64位SHA256十六进制字符串>"
}
```

### 第四步：在 `pubspec.yaml` 中声明打包路径
在 `pubspec.yaml` 的 `flutter.assets` 下显式添加对应文件路径：
```yaml
flutter:
  assets:
    - assets/manifest.json
    - assets/mortal/background.webp
```

### 第五步：开发预览与人工视觉评审
1. 在 Debug 构建中运行 App，进入 **吾身 → 开发者与资产调试入口**。
2. 开启 **开发预览模式（仅 Debug/Profile 允许预览 draft）**，在道场/修炼/吾身中实机核验构图、65%–75% 人物位置、安全区与文字对比度。
3. 人工确认无瑕疵后，将 `assets/manifest.json` 中对应条目的 `"status"` 修改为 `"approved"`。若未通过，请改为 `"rejected"` 并从 `pubspec.yaml` 移除该路径。

### 第六步：执行自动化校验工具
```bash
# 开发期 CI 校验（校验所有 approved 资产的文件、授权、SHA-256 与 pubspec 注册，并拦截已打包的 rejected 资产）
dart run tool/verify_assets.dart

# 正式发布门禁校验（要求全部清单资产均达到 approved 并通过校验）
dart run tool/verify_assets.dart --release
```

---

## 3. 运行时门禁保障

- `ArtAssetRegistry.loadFromBundle()` 在应用启动时对每一项资产逐一校验：路径安全性、状态、授权信息、应用包内文件存在性以及运行时实际读取字节流的 **SHA-256 摘要比对**。
- 任意一项未通过时，`ArtAssetSlot` 自动拒绝加载该文件，回退为安全留白占位。
- `kReleaseMode == true` 时，`ArtAssetRegistry.resolve()` 在代码层硬编码屏蔽 `devDraftPreview`，确保未审批素材绝无可能进入正式发布版本。
