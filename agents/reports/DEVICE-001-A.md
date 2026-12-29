# DEVICE-001 / A · Android ARM64 私有开发预览包

2026-12-29 · Codex · `submitted`，待总控复核。按[离线分工](../tasks/DEVICE-001-offline.md)补充[原报告](DEVICE-001.md)第 3 节。分支 `phase/m1-art-slice`，实际构建提交 `25339f8bb8932f33683d3b513b794b7d80ec08d6`。

**M1.4 ARM64 profile 构建和静态验包通过。真机验收仍为 `blocked`。** 仅限本地开发预览，未安装、启动或连接设备，未上传安装包。模拟器、真机帧时、36 MB 纹理预算、进程内存、温升耗电、播放器实播和人工试听均未在本项验证。未重跑完整 CI 或 Golden，未改变任何发布或资产审批状态。

## 本地交付与复核值

| 核对项 | 最终 APK 实测 |
| --- | --- |
| 项目相对路径 | `build/private/xiantu-25339f8-arm64-v8a-profile.apk`，已确认被 Git 忽略 |
| 文件 | 37,483,562 B，复制后再次读取并复验 |
| APK SHA-256 | `df6fd098fd0223b7cc784e005b63221be7237d62cbee5c22dec1b57045540fc7` |
| 应用与入口 | `com.xiantu.xiantu`，`com.xiantu.xiantu.MainActivity`，`versionName=0.2.5`，`versionCode=6` |
| Android | minSdk 24，targetSdk 36，compileSdk 36，`application-debuggable`，`native-code` 仅 `arm64-v8a` |
| 签名 | `apksigner verify` 退出 0，1 个 Android Debug 签名者，RSA 2048，APK Signature Scheme v2 有效，v1 / v3 / v3.1 / v4 均为 false |
| 完整性 | ZIP 583 个条目无重名，CRC 检查通过。`zipalign -c -P 16 4` 退出 0，5 个 ELF 的 LOAD 段对齐均至少 16 KiB |

Gradle 的 `output-metadata.json` 显示 `variantName=profile`，ABI 过滤器为 `arm64-v8a`。逐文件检查 `lib/arm64-v8a/` 下的 `libapp.so`、`libflutter.so`、`libvmservice_snapshot.so`、`libdartjni.so`、`libdatastore_shared_counter.so`，全部为 ELF64 小端、AArch64（机器码 183）。包内无 `kernel_blob.bin`。用 NDK `llvm-readelf -h -n` 核对以下 Build ID，剥离符号前后的标识一致。

| 库 | 对照来源 | Build ID |
| --- | --- | --- |
| libapp.so | 本次 Flutter AOT 输出 arm64-v8a/app.so | `938fe02885a9c79392c70372c8d20f7f` |
| libflutter.so | Flutter SDK 的 android-arm64-profile/flutter.jar | `efe71b298f0c7dab4f38ea07f6109724c434695d` |
| libvmservice_snapshot.so | 同一 profile 引擎包 | `636ec881e11bc746c5242106105c324f` |

## 构建输入和资产

- Windows x64，Flutter stable 3.50.2（框架 `7ba05ddf9b`，引擎 `243fd89367`），Dart 3.14.2，与 CI 钉版和锁文件最低要求相符。Temurin JDK 17.0.19+10，Gradle Wrapper 9.5.0，应用 AGP 9.3.1，Kotlin 2.4.20，Android 平台 35 和 36，Build-Tools 36.0.0，NDK 28.2.13676358，CMake 3.22.1。SDK 内两项 profile 引擎库与 Gradle 获取的同版本 Maven 库逐项 SHA-256 一致。
- 独立 ASCII 副本构建前后 `pubspec.lock` 均为 19,298 B，SHA-256 `08905ea6b05a550897f907b2bc537157f8e3a545a6e6963eb6a8846aaa19671b`。锁定模式离线解析成功。逐一核对 76 项 hosted 版本及 Pub 缓存摘要记录，另 4 项解析到选定 SDK。构建后副本已跟踪文件无差异。交付时共享分支已到 `ebd03289d0e27142ec35ce669a06699a81074c00`，复核基线的 76 个文件（lib 42、android 19、assets 12、pubspec 两项、原有校验工具 1）均与共享区字节相同。
- 直接读取 APK 的 `assets/flutter_assets/`，解码 `AssetManifest.bin` 的 StandardMessageCodec 映射。12 个键及其变体路径与 `pubspec.yaml` 和包内项目文件一致。包内 `assets/manifest.json` 与副本逐字节相同，SHA-256 `98ace6ea548d80effb1856f995eefca86dd4ecbc48ddf67759fa66f2059420f4`。9 张图与清晨、夜间 2 个 MP3 合计 6,653,960 B，11/11 文件与源文件和清单 SHA-256 一致。7 项 pending 均未打包，含正式 `ambient_audio`。18 项许可字段均为空，0 项 approved。
- 开发门禁 `DEV_CI` 退出 0。发布负例 `RELEASE_GATE` 退出 1，`release_ready=false`，逐条核对 18 项阻断。资产测试单并发 **7 通过、0 失败**。源码确认预览默认关闭，非 release 可在「吾身 → 开发者与资产调试入口」开启，通过路径、文件及 SHA 校验后显示草稿水印。此项只核对代码与自动测试，未在设备目视。

## 构建过程与限制

1. 首次通过代理解析 Maven 依赖遇到 HTTP 403，去掉本次进程的代理参数后恢复。一次构建中断，恢复时停止了重复任务，后续串行执行。Gradle 分发包从官方地址获取并校验 SHA-256，依赖预热使用了网络。未改系统配置或接受新许可。
2. 只指定 `--target-platform android-arm64` 时，初包仍有 armeabi-v7a 和 x86_64 的 JNI 与 DataStore 库。改用 `--split-per-abi` 后仅余 ARM64，但自动版本码为 2006。在隔离的 Gradle 用户目录设置 Flutter 支持的 `force-version-code-ignoring-abi=true`，重新打包保留原版本码 6。两个中间包均未交付。
3. 缓存就绪后在该目录的 `init.d/device001-offline.gradle` 设置 `gradle.startParameter.offline = true`。最终增量构建日志确认离线，`:app:packageProfile` 实际执行，`BUILD SUCCESSFUL in 27s`，19 项执行、182 项复用，Flutter 退出 0。编译过程提示 Gradle 旧 DSL / Kotlin 插件弃用，以及码点 128842 的 IconData 未指定字体，设备显示效果待核实。
4. 调试签名仅供本地预览。换用新调试证书会改变 APK 哈希，签名不同的同包名应用不能直接覆盖安装。复建时核对版本、ABI、签名有效性、引擎及资产，独立记录新包摘要。撤回本次交付只需移除上述私有副本，无工程变更需回滚。

## 复现与验包

PowerShell 7，预先将当前进程的 `JAVA_HOME` 和 `ANDROID_HOME` 指向上述 JDK 和 Android SDK。实际开工在固定提交直接执行 `git clone --local --no-hardlinks . $copy`。下例用 Git 2.54 的 `--revision` 适配后续分支推进。若首次缺少 Pub 缓存，先执行 `flutter pub get --enforce-lockfile`。新建 Gradle 用户目录需要预热依赖，缓存齐全后可按上节开启离线并重复构建。

```powershell
$base = '25339f8bb8932f33683d3b513b794b7d80ec08d6'
$copy = Join-Path $HOME ('xiantu-lab\android-recheck-' + [guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $copy) { throw '复验须另选未占用的 ASCII 路径' }
git clone --local --no-hardlinks --revision=$base . $copy
if ($LASTEXITCODE) { throw 'clone failed' }
Set-Location -LiteralPath $copy
if ((git --no-optional-locks rev-parse HEAD) -ne $base) { throw '基线不一致' }
$env:Path = "$HOME\xiantu-lab\sdk\flutter\bin;$env:JAVA_HOME\bin;$env:Path"
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:ANDROID_SDK_HOME = Join-Path $copy '.lab'
$env:ANDROID_USER_HOME = Join-Path $copy '.lab\.android'
$env:GRADLE_USER_HOME = Join-Path $copy '.lab\gradle'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:DART_SUPPRESS_ANALYTICS = 'true'
$env:CI = 'true'
New-Item -ItemType Directory -Force -Path $env:GRADLE_USER_HOME,$env:ANDROID_USER_HOME | Out-Null
@'
org.gradle.jvmargs=-Xmx2048m -XX:MaxMetaspaceSize=768m -XX:ReservedCodeCacheSize=256m -Dfile.encoding=UTF-8
org.gradle.workers.max=1
org.gradle.daemon=false
kotlin.incremental=false
kotlin.compiler.execution.strategy=in-process
android.builder.sdkDownload=false
force-version-code-ignoring-abi=true
'@ | Set-Content -Encoding ascii -LiteralPath (Join-Path $env:GRADLE_USER_HOME 'gradle.properties')
flutter --no-version-check --version
$lock = (Get-FileHash -LiteralPath pubspec.lock).Hash
flutter --no-version-check pub get --offline --enforce-lockfile
if ($LASTEXITCODE) { throw '依赖解析失败' }
dart run tool/verify_assets.dart
if ($LASTEXITCODE) { throw '开发门禁失败' }
$negative = dart run tool/verify_assets.dart --release 2>&1
$rc = $LASTEXITCODE
$out = $negative -join [Environment]::NewLine
if ($rc -ne 1 -or $out -notmatch 'mode\s+:\s+RELEASE_GATE' -or
    $out -notmatch 'release_ready\s+:\s+false' -or
    $out -notmatch 'Asset verification FAILED \(18 issue\(s\)\)' -or
    ([regex]::Matches($out,'(?m)^  - ')).Count -ne 18) { throw '发布负例不符' }
flutter --no-version-check test --no-pub --concurrency=1 --reporter expanded test/core/art_asset_registry_test.dart
if ($LASTEXITCODE) { throw '资产测试失败' }
flutter --no-version-check build apk --profile --target-platform android-arm64 --split-per-abi --no-pub --verbose
if ($LASTEXITCODE) { throw '构建失败' }
if ((Get-FileHash -LiteralPath pubspec.lock).Hash -ne $lock) { throw '锁文件有变化' }
git --no-optional-locks diff --exit-code HEAD --stat
```

以下命令在副本核验产物。复核本地交付时，在项目根目录将下方首行的 `$apk` 改为上表的私有包相对路径。Python 3 仅使用标准库。

```powershell
$apk = 'build/app/outputs/flutter-apk/app-arm64-v8a-profile.apk'
$tools = Join-Path $env:ANDROID_HOME 'build-tools\36.0.0'
(Get-FileHash -Algorithm SHA256 -LiteralPath $apk).Hash
(Get-Item -LiteralPath $apk).Length
& "$tools\aapt2.exe" dump badging $apk | Select-String '^package:|SdkVersion:|^native-code:|^launchable-activity:' | ForEach-Object { $_.Line }
if ($LASTEXITCODE) { throw 'badging failed' }
& "$tools\apksigner.bat" verify --verbose --print-certs $apk
if ($LASTEXITCODE) { throw 'signature failed' }
& "$tools\zipalign.exe" -c -P 16 4 $apk
if ($LASTEXITCODE) { throw 'alignment failed' }
@'
from collections import Counter
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile
import json, sys
if not __debug__: raise RuntimeError('Run without -O')
with ZipFile(sys.argv[1]) as z:
    files = z.namelist()
    assert z.testzip() is None and len(set(files)) == len(files)
    libs = [n for n in files if n.endswith('.so')]
    assert {n.split('/')[1] for n in libs} == {'arm64-v8a'}
    assert {'libapp.so', 'libflutter.so', 'libvmservice_snapshot.so'} <= {n.split('/')[-1] for n in libs}
    for name in libs:
        b = z.read(name)
        assert b[:6] == bytes.fromhex('7f454c460201') and int.from_bytes(b[18:20], 'little') == 183
        print(name, len(b), sha256(b).hexdigest())
    root = 'assets/flutter_assets/assets/'
    data = z.read(root + 'manifest.json')
    assert data == Path('assets/manifest.json').read_bytes()
    rows = json.loads(data)['assets']
    assert Counter(r['status'] for r in rows) == {'draft': 11, 'pending': 7}
    expected = {root + 'manifest.json'}
    for r in rows:
        name = root + r['path']
        if r['status'] == 'pending':
            assert name not in files
            continue
        expected.add(name)
        b = z.read(name)
        assert b == (Path('assets') / r['path']).read_bytes() and sha256(b).hexdigest() == r['sha256']
    assert {n for n in files if n.startswith(root) and not n.endswith('/')} == expected
    print(len(expected), 'project files verified')
'@ | python - $apk
if ($LASTEXITCODE) { throw 'APK 内容复核失败' }
```
