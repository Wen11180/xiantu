# DEVICE-001 · Android 主进程内存采集

只读采样 `com.xiantu.xiantu`。PSS 按比例计入共享页，RSS 计入驻留页。两者保留 Android 报告的 KB 单位，**不能据此判定 36 MB GPU 纹理预算或 Flutter 帧时**。

## 离线自测

仓库根目录执行 `dart tool/device_001/self_test.dart`。只用 Dart 标准库、合成响应和本机 Dart 子进程，无需 ADB、Flutter 构建或设备。成功退出 0。`dart tool/device_001/collect_memory.dart --help` 可离线查看参数。

## 真机命令仅供负责人明确授权并接机后使用

1. 核验私有 profile 包、开发预览水印和场景，预热后再采。确保新版 Android Platform-Tools 在 PATH 中。在本机查看 `adb devices -l`，勿保存或分享原始列表。多条记录时必须用目标设备当前的 `transport_id`，重连后重新核对。单条在线设备可省略 `--transport`。`--authorized` 只表示操作者已获授权。
2. 从仓库根目录用 PowerShell 运行。**已有结果文件不会被覆盖。失败后也要先换新文件名再重试**，例如把下方 `$outputFile` 改为 `"$HOME\combined-02.jsonl"`。操作人员自行切换场景并记录相对时间。

```powershell
$dart = 'C:\flutter\bin\cache\dart-sdk\bin\dart.exe'
$tool = '.\tool\device_001\collect_memory.dart'
$target = Read-Host '目标设备本次的 transport_id 数字'
$outputFile = "$HOME\combined-01.jsonl"
& $dart $tool --authorized --transport $target --scene combined --mode normal --samples 61 --interval-ms 1000 --out $outputFile
$result = $LASTEXITCODE
Write-Output "exit $result"
if ($result -in 0, 1) { Get-Content -LiteralPath $outputFile -Tail 1 }
```

3. 每场景至少 60 秒、3 轮。切换用 `gender`、`daynight`、`combined`、`rapid`，分别至少 10 次。长稳用 `--scene soak --samples 241 --interval-ms 5000` 覆盖至少 20 分钟。首点立即采，按首尾 `elapsed_ms` 差复核跨度。场景和模式均为人工标记，支持 `normal`、`low_power`、`reduced_motion`，默认 `unspecified`。其余场景见 `--help`。

## 判读与限制

- 仅当 `adb devices -l` 退出 0 时，允许标准错误流中出现默认端口 `tcp:5037` 上完整、有序的两行 ADB 冷启动成功提示。仍须通过选机检查。其他非空标准错误输出一律中止采集。
- 每份 JSONL 依次写入 `start`、逐点 `sample` 和 `end`。设备采集应核对 `source=adb_meminfo`、退出码 0、`status=complete`，且 `valid_samples` 等于 `planned_samples`。`synthetic` 只供自测。缺尾行、`failed` 或非零退出均不可作为完整轮次。
- `--samples` 默认为 1，范围 1–10000。`--interval-ms` 默认为 1000，范围 250–60000。`elapsed_ms` 是主机单调时钟记录的各次开始时间，`duration_ms` 含前后两次 PID 检查及中间的内存请求。串行执行，慢请求会拉长间隔。`pss_kb` 和 `rss_kb` 各自的 `observed_max_*` 只表示采到的最大值，采样有开销且可能漏过瞬时峰值。
- 每条 ADB 命令独立超时，`--timeout-ms` 默认 5000，范围 100–60000。退出 1 时查看末行 `reason`。无设备、选机不唯一、进程消失或改变、缺字段、命令异常或超时均立即中止。已验证点保留，失败点不补零。退出 64 表示缺授权标记或参数非法，74 表示输出错误。使用已有本地目录和全新 `.jsonl` 文件，避免个人信息、同步盘和共享路径。
- 需要 `adb -t`、`pidof` 和 `dumpsys meminfo --local -s` 的英文 `App Summary` 同时提供带 KB 表头的 `TOTAL PSS` 与 `TOTAL RSS`。不猜旧版列序。相同 PID 被快速复用可能无法识别。采集器不写序列号、传输编号、PID、文件路径或原始日志，不识别真机与模拟器，运行环境须另行核实。
