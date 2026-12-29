# DEVICE-001 / C · Android 进程内存采集工具补证

2026-12-29，Codex 工程执行。分支 `phase/m1-art-slice`，开工 HEAD `25339f8bb8932f33683d3b513b794b7d80ec08d6`。按[离线分工](../tasks/DEVICE-001-offline.md)交付 C，待总控复验。**离线自测通过，原报告 D-06 真机采样仍为 blocked / not_run。**

## 交付与边界

- [采集器](../../tool/device_001/collect_memory.dart)只用 Dart 标准库。先验证 `--authorized`、场景和新输出文件，再根据 `adb devices -l` 选定唯一在线目标。多条记录必须明确选择临时传输编号。每次用 `adb -t` 定向执行两次 `pidof com.xiantu.xiantu`，中间执行 `dumpsys meminfo --local -s com.xiantu.xiantu`。进程名、摘要中的 PID、前后 PID 和本轮首次 PID 必须一致。
- [离线自测](../../tool/device_001/self_test.dart)注入合成响应，核对调用序列、设备选择、主进程变化、缺字段、单位、重复与错误摘要、ADB 退出码与错误流、时间序列、失败中止、拒绝覆盖及 JSON 字段白名单。另用本地 Dart 子进程检查双输出流和超时。合成输出显式标为 `synthetic`，临时测试文件在结束时清理。
- [一页说明](../../tool/device_001/README.md)列出授权后采样命令、模式、60 秒和 20 分钟参数、退出码及证据判读。JSONL 逐行落盘，记录场景、模式、计划间隔、相对时间、采样耗时及 PSS/RSS。失败不写可疑点，不计算整轮最大值，不输出标识符、原始日志或异常文本。

## 实际复验

将两份独立 Dart 脚本复制到项目外的 `$HOME\xiantu-lab\collector`，使用 `C:\flutter\bin\cache\dart-sdk\bin\dart.exe` 测试，版本为 `3.12.1 stable / windows_x64`。未安装或切换 Flutter，未解析项目依赖。总控可从仓库根目录将 `dart tool/device_001/self_test.dart` 作为 CI 独立步骤，成功退出 0。本会话未改动或运行 CI。

以下 PowerShell 命令从仓库根目录复现。临时目录已存在。

```powershell
$lab = "$HOME\xiantu-lab\collector"
$dart = 'C:\flutter\bin\cache\dart-sdk\bin\dart.exe'
Copy-Item -LiteralPath .\tool\device_001\collect_memory.dart, .\tool\device_001\self_test.dart -Destination $lab
Push-Location -LiteralPath $lab
try {
    & $dart --version
    & $dart format --output=none --set-exit-if-changed collect_memory.dart self_test.dart
    & $dart analyze --fatal-infos .
    & $dart .\self_test.dart
    & $dart .\collect_memory.dart --help
    & $dart .\collect_memory.dart --scene combined --out blocked.jsonl
    $LASTEXITCODE
    Test-Path -LiteralPath .\blocked.jsonl
} finally {
    Pop-Location
}
```

| 检查 | 最终实测 |
| --- | --- |
| 格式与静态分析 | 2 个文件，0 处格式变化。`No issues found!`，均退出 0 |
| 合成自测 | `PASS: 81 offline checks (synthetic only, no adb).`，退出 0 |
| 帮助及未授权路径 | 帮助退出 0。未传 `--authorized` 退出 64，输出文件不存在 |
| 交付一致性 | 工作区与实测副本的两份 Dart 文件逐一比对 SHA-256，均一致 |

本机实测文件的 SHA-256 如下，换行转换会影响字节摘要。

| 文件 | SHA-256 |
| --- | --- |
| `collect_memory.dart` | `61F250E2FF987C1E7169ADCE44C79ADD3A846AE255AF08E01ED318A5AE02B898` |
| `self_test.dart` | `3ADA4C4C0C4A1B4A221DA4C80F3AC32CC7C9A1B7453788CA4B1430246C42C896` |

初测发现 JSON 断言的动态类型错误、缺传输编号时的错误归类，已修正后复跑。脱敏检查使用字段白名单，避免把耗时数值误判为传输编号。

**P2 冷启动复验**。新增正例在原实现上复现误拒。修正后，只有 `devices -l` 退出 0 且标准错误流恰好为默认端口 `tcp:5037` 的两行启动成功提示时，才继续解析设备列表。接受 LF、CRLF 和可选的末行换行。新增 18 项检查覆盖正常启动、有提示但无设备、非零退出、提示残缺或乱序、错误端口、混入其他文本或空行、重复提示，以及 `pidof` 前后检查和 `dumpsys` 收到相同提示时拒绝采样。原有文件保护用例确认同名输出退出 74、保留原内容且不调用 ADB，说明已提示换名重试。

## 限制与交接

本轮未调用 ADB，未连接或操作设备。需负责人后续明确授权并接机，才能核验实际 ROM 格式、采样开销和进程内存走势。旧版缺 RSS 或不支持摘要时中止，相同 PID 在采样间被复用仍可能漏检。PSS/RSS 是整个主进程的离散快照，可能漏过短时峰值，无法据此验收 GPU 纹理驻留、36,000,000 B 预算或 Flutter 帧时。

本次仅新增上列 3 个文件及本报告。未改状态板、历史证据、应用、依赖或 CI，未暂存、提交或推送。回退时只需撤下这 4 个新增文件。后续集成和状态更新由总控负责。

命令与格式依据见 [ADB 传输选项](https://android.googlesource.com/platform/packages/modules/adb/+/refs/heads/main/docs/user/adb.1.md)、[Android dumpsys](https://developer.android.com/tools/dumpsys#meminfo)、[AOSP 进程选择与摘要选项](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/am/ActivityManagerService.java#12209)和 [App Summary 格式](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/app/ActivityThread.java#3629)。
