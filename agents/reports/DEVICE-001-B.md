# DEVICE-001 / B · 凡人道场切换缓存复测

2026-12-29 · Codex · submitted，待总控复核。分支 `phase/m1-art-slice`，开工 `25339f8bb8932f33683d3b513b794b7d80ec08d6`。仅限 [M1.4 离线补证](../tasks/DEVICE-001-offline.md)。

**36,000,000 B 预算保持不变，切换峰值验收仍为 blocked。** 本次主机自然切换中，Flutter `ImageCache.currentSizeBytes` 的采样最大值为 **32,870,400 B**。采样间隙、驱逐后仍被引用的图像、同一键的旧实例、解码临时缓冲与渲染管线均可能漏计。无法据此给出真实驻留峰值或上界。未连接设备，GPU 纹理、RSS/PSS 和真机时序均未测。

## 旧证据复核与修正

- Flutter 3.50.2 源码 `packages/flutter/lib/src/painting/image_cache.dart` 第 447–452、519–567 行显示 `tracked = pending || keepAlive || live`。仅 `pending` 与 `keepAlive` 互斥。旧探针先判断 `tracked`，后续两个分支不可达。[旧 CSV](../../docs/verification/device-001/data/switch_peak_imagecache.csv) 的 400 行中有 159 行 `pending_images > 0` 且 `pending_bytes = 0`，三轮快速切换的末行各有 5 项在途。[原报告](DEVICE-001.md) §5 的全程无在途及已排除超预算风险两项推断均无法成立。
- `image_provider.dart` 第 616–622 行调用默认 `evict(includeLive: true)`。`image_cache.dart` 第 244–272、602–611 行显示，缓存会移除 live 跟踪，部分句柄推迟到帧后释放。因此 untracked 仍可能有外部持有者。新[辅助类](../../test/rendering/device_001_cache_observation.dart)按缓存键去重，单列 live 和仅 live，分开记录全局缓存、已缓存图片的 RGBA8 估算、在途及仅 live 的假设解码字节，后三项不累加。主机与版本取自运行环境。
- 旧单向组仅首轮切换，后九轮重复同一目标。新[探针](../../test/rendering/device_001_switch_peak_probe_test.dart)按 A→B→A 往返，在切换前、驱逐前后、缓存请求后、重建后、异步让出及 pump 后采样。自然组不预缓存。每次让出约 2 ms，再推进测试时钟 16 ms。等待组以目标六种 `RawImage` 路径、尺寸匹配且全局 pending 归零为就绪条件，再复查一轮。快速组仅末次等待。

## 主机复测

Windows Flutter 3.50.2（框架 `7ba05ddf9b`、引擎 `243fd89367`）与 Dart 3.14.2。390×844、DPR 1、晴、减少动态开启、低功耗关闭、65% 模拟进度。四组各往返 10 轮，共 80 次切换。下表时间为包含采样开销的主机首次观测就绪耗时。各组首末缓存差均为 0 B，未采到超预算点，无法测算超限后的回落时间。

| 组别 | 采样行 / 含在途行 | 最多在途键 | 若在途图全部解码的最大 RGBA8 估算（B） | 正向 / 反向就绪中位（ms） |
| --- | ---: | ---: | ---: | ---: |
| 清晨男 ↔ 清晨女 | 280 / 120 | 1 | 8,294,400 | 40.47 / 38.05 |
| 清晨男 ↔ 月夜男 | 698 / 418 | 4 | 20,381,696 | 68.79 / 78.21 |
| 清晨男 ↔ 月夜女 | 742 / 422 | 5 | 28,676,096 | 71.19 / 87.56 |
| 同组合快速往返 | 477 / 442 | 5 | 28,676,096 | 仅末次 80.64 |

首轮组合切换重建后，缓存仅 4,194,304 B，6 个 live 中有 5 个 pending。快速组前 19 次末尾均有在途项，最后一次回到 32,870,400 B、0 pending。自然组未观测到仅 live 的键。另在卸载场景后强制预缓存两套图片的并集，性别、昼夜、组合分别为 41,164,800、51,302,400、59,596,800 B。该合成对照仅校验记账能力，不能推断生产切换的峰值或淘汰收益。

## 自测和复现

独立副本 `$HOME\xiantu-lab\cache-check`。使用 `$HOME\xiantu-lab\sdk\flutter\bin` 下的工具链。按锁文件解析依赖，锁文件 SHA-256 未变。开发资产门禁通过，`--release` 负向检查匹配退出码 1、18 项阻断、`release_ready=false`。静态分析 0 错误、0 警告、33 条 info，含原探针沿用的 Material 弃用提示。

```powershell
$bin = Join-Path $HOME 'xiantu-lab\sdk\flutter\bin'
$flutter = Join-Path $bin 'flutter.bat'
$dart = Join-Path $bin 'cache\dart-sdk\bin\dart.exe'
& $flutter pub get --enforce-lockfile
& $dart run tool/verify_assets.dart
& $dart run tool/verify_assets.dart --release
& $flutter analyze --no-pub --no-fatal-infos
$targets = @('test/rendering/device_001_cache_observation_test.dart', 'test/rendering/device_001_switch_peak_probe_test.dart')
$previous = $env:XIANTU_DEVICE001_PROBE
try {
  $env:XIANTU_DEVICE001_PROBE='0'
  & $flutter test --no-pub --concurrency=1 --reporter expanded $targets test/rendering/dojo_draft_preview_test.dart test/rendering/motion_and_audio_integration_test.dart
  $env:XIANTU_DEVICE001_PROBE='1'
  & $flutter test --no-pub --concurrency=1 --reporter expanded $targets
} finally {
  $env:XIANTU_DEVICE001_PROBE=$previous
}
```

默认组 33 通过、1 探针按设计跳过。启用后 5 通过，含 [4 项默认回归](../../test/rendering/device_001_cache_observation_test.dart)，用合成小图与真实 ImageCache 验证状态交叠、重复键、外部持有、禁用缓存及无关缓存项。未跑全量 Golden、远端 CI 和真机构建。本次仅改测试和本报告，原证据保留，未提交推送。

原始文件归档为[逐点 CSV](../../docs/verification/device-001-offline/cache/switch_peak_imagecache.csv) 和[汇总 JSON](../../docs/verification/device-001-offline/cache/switch_peak_imagecache.json)。单独用 PowerShell 复算全部 2,197 行的键分组和字节、80 次切换请求与 7 组摘要，均一致。每次复测创建独立目录，行数与耗时随调度变化。

| 文件 | 字节 | SHA-256 |
| --- | ---: | --- |
| `switch_peak_imagecache.csv` | 1,230,329 | `624F554E8AED0868C0F7B05E75A686174385D7F08001A729429EE106C0300697` |
| `switch_peak_imagecache.json` | 70,303 | `607296D70D9DD016A9AB34DB1C76C453B085F1260872AA0F0022A6A7EE0A8CC4` |
