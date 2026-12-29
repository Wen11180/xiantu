# DEVICE-001 · 总控独立复核 01

2026-12-29，M1.4 开发预览，分支 `phase/m1-art-slice`。

**建议保留本次离线交付，DEVICE-001 真机验收仍为 `blocked`。** 负责人选择暂不接手机。本次完成 Android ARM64 私有预览包、缓存与节奏复测、进程内存采集工具。36,000,000 B 纹理预算保持不变。未签批资产、发布、合并 main 或进入 M2。

## 复核依据

- [负责人签批](M1.4-owner-approval.md) · [原任务](../tasks/DEVICE-001.md) · [三会话分工](../tasks/DEVICE-001-offline.md) · [上轮报告](../reports/DEVICE-001.md)
- 上轮实现 `af5ba1374fe058b7059f148f8ae464a8d5666d84`，交付 `25339f8bb8932f33683d3b513b794b7d80ec08d6`。[交付提交的 CI](https://github.com/Wen11180/xiantu/actions/runs/48561249657) 日志确认 Flutter 65 通过、3 跳过。逐项复算[原证据索引](../../docs/verification/device-001/INDEX.json)，36 项文件长度与 SHA-256 均匹配。
- 本轮工程提交 [ebd0328](https://github.com/Wen11180/xiantu/commit/ebd03289d0e27142ec35ce669a06699a81074c00) 仅修改测试、采集工具和 CI。与上轮交付比对，应用源码、平台配置、依赖及锁文件、资产、截图基准均未改变。[新增证据索引](../../docs/verification/device-001-offline/INDEX.json)覆盖两轮原始采样和节奏复测。

## 三项交付

### A · Android 私有预览

独立复核[构建报告](../reports/DEVICE-001-A.md)对应的成品。构建副本基于 `25339f8`。使用 `aapt dump badging` 和 `apksigner verify -v` 验证包名 `com.xiantu.xiantu`、版本 `0.2.5+6`、最低 API 24、目标 API 36 和 v2 签名。拆包核对 5 个原生库都在 `arm64-v8a` 下，清单和 11 项草稿 SHA-256 与仓库一致，7 项 pending 均未打包。

最终包 37,483,562 字节，SHA-256 为 `DF6FD098FD0223B7CC784E005B63221BE7237D62CBEE5C22DEC1B57045540FC7`。该数值为 APK 文件大小，纹理预算另行核算。安装包仅留本机，未安装或实机启动。

### B · 缓存切换与节奏

**P1　撤回上轮“切换峰值符合预算”的推断。** 旧探针先判断 `tracked`，该条件已经包含在途、缓存和活动引用，后续两个分支无法执行。旧 CSV 有 159/400 行存在在途图片，但对应在途字节为零。旧单向场景首次切换后，后九次仍重复同一目标。参见[修正说明和自动回归](../reports/DEVICE-001-B.md)。

两次采样均使用 Flutter 3.50.2、Dart 3.14.2、390×844、DPR 1、65% 模拟进度、减少动态开启、低功耗关闭。性别、昼夜、组合、快速组合各十轮往返。逐行按图片键和像素尺寸复算，核对每轮切换请求与七组汇总。异步调度影响采样行数。

| 来源 | 请求 | 采样行 | 含在途行 | 同时在途最多 | 缓存观测最大值 |
| --- | ---: | ---: | ---: | ---: | ---: |
| B 会话 [CSV](../../docs/verification/device-001-offline/cache/switch_peak_imagecache.csv) · [JSON](../../docs/verification/device-001-offline/cache/switch_peak_imagecache.json) | 80 | 2,197 | 1,402 | 5 | 32,870,400 B |
| 总控独立复跑 [CSV](../../docs/verification/device-001-offline/cache-review/switch_peak_imagecache.csv) · [JSON](../../docs/verification/device-001-offline/cache-review/switch_peak_imagecache.json) | 80 | 2,175 | 1,380 | 5 | 32,870,400 B |

每轮有 60 次常规切换等待目标加载。20 次快速请求中仅最后一次等待就绪，前 19 次不能计为已显示的完整画面。强制同时预缓存两套图时，性别、昼夜和组合分别记录到 41,164,800、51,302,400 和 59,596,800 B，仅用于校验计数。缓存驱逐后的外部引用、采样间隙及 GPU 纹理仍有盲区。

**P2　更正更新节奏和耗时口径。** 固定 16 ms 的输入是 62.5 Hz。保留原有 187 次输入，另用绝对时间戳模拟 60、90、120 Hz，逐次检查实际监听通知和驱动计数。三秒内正常模式分别通知 180、270、360 次，低功耗均为 90 次。[独立两秒复测](../../docs/verification/device-001-offline/cadence/host_frame_cost.json)在 60 Hz 下分别得到 120 和 60 次。另行记录的 `pump` 时间包含空闲时钟推进，`toImage` 为主机软件光栅耗时。手机呈现帧率及 UI/raster 分位数保持未测。

### C · Android 进程内存采集

按[采集器说明](../../tool/device_001/README.md)复跑 `dart tool/device_001/self_test.dart`，81 项合成检查通过。首次设备枚举允许 ADB 成功启动时的两行标准提示，其余异常仍中止。验证了多设备选择、进程变化、字段与单位缺失、超时、脱敏和文件防覆盖。[专项报告](../reports/DEVICE-001-C.md)列有命令和限制。未采集手机数据，PSS/RSS 仅用于分析应用进程。

## 回归、声音与后续

- Windows 上按锁文件获取依赖，69 项非截图回归通过。两个按需探针分别显式开启并通过。静态分析 0 错误、0 警告、33 条信息提示。开发资产校验通过，正式发布校验按预期退出 1，拦截 11 项 draft 与 7 项 pending。
- [工程提交的 CI](https://github.com/Wen11180/xiantu/actions/runs/52481483213) 成功。核对实际检出 SHA 及日志，Flutter 测试含截图回归共 72 通过、3 跳过，两项探针和录屏按配置跳过。另有 81 项采集器检查通过，Web 编译通过。
- 两条环境音复算 SHA-256 一致。用 `ffprobe` 及 `ffmpeg -af ebur128=peak=true` 复测，均为 60 秒、44.1 kHz、双声道、160 kbps、−18.4 LUFS。清晨和月夜真峰值分别为 −8.1、−7.8 dBFS。同一意图重复提交的回归中，模拟后端调节音量 25 次并到达 0.65。设备实播与[人工试听](../../docs/verification/device-001/manual-audition-checklist.md)均未执行。
- 仍需授权接机后测 Android 正常、低功耗和减少动态场景，检查 UI/raster、GPU 与进程内存、20 分钟稳定性、温升、耗电和实播中断恢复。iOS 需 macOS、Xcode 和设备。素材许可及最终签批归项目负责人。
- 回退测试和采集器时可单独 `git revert ebd03289d0e27142ec35ce669a06699a81074c00`，保留历史采样并在任务板注明回退。此次无生产代码或业务数据迁移。
