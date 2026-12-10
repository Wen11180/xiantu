# DEVICE-001 · 独立洁净检出复核记录

> 目的：证明交付内容不依赖执行者本机状态——任何人 clone `phase/m1-art-slice` 后都能复现报告中的门禁结果与证据哈希。
> 执行方式：把远端分支 `--single-branch` 克隆到**全新目录**（非工作副本），在该目录内重跑全部门禁。
> 执行者：Codex（DEVICE-001）。本记录为自证材料，不是总控验收结论。

## 1. 检出对象

| 项 | 值 |
|:--|:--|
| 远端 | `https://github.com/Wen11180/xiantu.git` |
| 分支 | `phase/m1-art-slice` |
| 检出方式 | `git clone --branch phase/m1-art-slice --single-branch`（全新目录，无本地缓存/未跟踪文件） |
| 检出 HEAD | `c0b3c0d95a0a6d80a5bfdd402beb80cd4af65b5a` |
| `core.autocrlf`（该克隆） | `true`（Windows 默认；用于证明哈希不受行尾转换影响） |
| Flutter | `3.50.2` stable / Dart `3.14.2` |
| 首次检出 HEAD（行尾修复前） | `ca189c614d372832ab778f1614fc9a5e823e56d3` |

## 2. 门禁复跑结果（洁净检出内）

| 检查 | 命令 | 结果 |
|:--|:--|:--|
| 依赖解析 | `flutter pub get` | PASS |
| 开发资产门禁 | `dart run tool/verify_assets.dart` | **PASS**，exit 0：`Total 18 / approved 0 / draft 11 / pending 7 / release_ready false` |
| 正式发布门禁（负向） | `dart run tool/verify_assets.dart --release` | **预期 exit 1**：`mode: RELEASE_GATE`、`release_ready: false`、`Asset verification FAILED (18 issue(s))` |
| 静态分析 | `flutter analyze --no-fatal-infos` | **0 error / 0 warning / 33 info** |
| 非 Golden 全量测试 | `flutter test <7 目标>` | **62 passed / 1 skipped / 0 failed**（`+62 ~1: All tests passed!`） |
| 切换峰值探测 | `XIANTU_DEVICE001_PROBE=1 flutter test …switch_peak…` | PASS，数字见 §3 |
| 帧成本/节奏探测 | `XIANTU_DEVICE001_FRAME_PROBE=1 flutter test …host_frame_cost…` | PASS，数字见 §3 |
| Android profile 构建 | `flutter build apk --profile --target-platform android-x64`（ASCII 路径副本，源码逐字节一致） | **PASS**，`38,974,821 B`，SHA-256 `A1886B62909ABD104A8D93D2D57D15234357D3D20CDBB1EDABF995A759B01670` |

## 3. 探测数字复现（洁净检出 vs 报告）

| 指标 | 报告记载 | 洁净检出复跑 | 一致 |
|:--|--:|--:|:--|
| 男女切换峰值（ImageCache/residency） | 32,870,400 B | **32,870,400 B** | ✅ |
| 昼夜切换峰值 | 32,870,400 B | **32,870,400 B** | ✅ |
| 组合切换峰值 | 32,870,400 B | **32,870,400 B** | ✅ |
| 快速往返 ×10 峰值 | 32,870,400 B | **32,870,400 B** | ✅ |
| 反事实（不淘汰）男女 | 41,164,800 B | **41,164,800 B** | ✅ |
| 反事实（不淘汰）昼夜 | 51,302,400 B | **51,302,400 B** | ✅ |
| 反事实（不淘汰）组合 | 59,596,800 B | **59,596,800 B** | ✅ |
| 低功耗节流帧数（120 tick / 1.92 s） | 57 帧 / 29.69 fps | **57 帧 / 29.69 fps** | ✅ |
| 正常模式帧数（同窗口） | 120 帧 | **120 帧** | ✅ |

> 切换收敛耗时（`settle_ms`）随机器负载浮动（本次 17.9–27.3 ms / 往返 290.49 ms，报告记录为 13.5–24.0 ms / 256.36 ms），属主机调度抖动，**不作为性能判据**；峰值字节数为确定量，逐项一致。

## 4. 证据索引可复现性（发现并修复的缺陷）

首次在 `ca189c6` 上做洁净检出复核时，`docs/verification/device-001/INDEX.json` 的 **29 条记录中有 17 条**哈希/字节数不匹配：

| 现象 | 原因 |
|:--|:--|
| 同一文件在产出机与洁净检出中字节数不同（如 `audio_seam_analysis.json` 检出后多出 45 个 CRLF） | 仓库无 `.gitattributes`，且 `core.autocrlf=true`，git 在 checkout 时改写行尾 |
| 因此记录在 INDEX 里的 SHA-256 只在产出机上成立 | 同上 |

修复：新增 `.gitattributes`，把 `docs/verification/**` 标记为 `-text`（git 按二进制存储、不做行尾转换），并显式钉住图片/音频/视频/字体/APK 为 `binary`；随后 `git add --renormalize` 并**用真实字节重建 INDEX.json**（并写入说明字段，解释哈希为何稳定）。源码的行尾策略未变。

修复后复核（同一 `core.autocrlf=true` 环境，检出 `c0b3c0d`）：

```
index_errors = 0 of 29
INDEX_self_included = 0
```

即 **29/29 条哈希与字节数全部匹配**，索引可被任何人独立校验。

## 5. 结论与边界

- 交付树在**洁净检出**下门禁全绿、探测数字逐项复现、证据哈希可校验。
- 上述一切仍限于**主机（非设备）** 口径：真机帧时间、GPU 显存、RSS/PSS、温升/功耗与人工试听仍未执行，见 `agents/reports/DEVICE-001.md` §2.2 与 §7。
- 本记录由执行者自测，**不构成** accepted / approved；最终验收归总控与项目负责人。