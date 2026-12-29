# 仙途 Xiantu

以现实运动为修炼方式的国风修仙应用。当前 Flutter 开发预览使用模拟运动事件，展示凡人到炼气的流程。四个页面为道场、修炼、仙途和吾身。

## M1.4 开发预览

从[任务板](agents/STATE.json)和 [DEVICE-001 总控复核](agents/reviews/DEVICE-001-review-01.md)查看进度。Android 真机性能、实际播放和人工试听仍待验证。现有美术和音频限开发预览，未获正式发布授权。

在仓库根目录使用与 CI 一致的 Flutter 3.50.2 执行离线回归。首次获取依赖需要网络或已填充的包缓存。

```sh
flutter pub get --enforce-lockfile
dart run tool/verify_assets.dart
dart tool/device_001/self_test.dart
flutter test test/rendering/device_001_cache_observation_test.dart test/rendering/motion_and_audio_integration_test.dart
```

完整截图回归使用 Ubuntu 22.04 和 `fonts-noto-cjk`，见 [CI 配置](.github/workflows/ci.yml)。[Android 内存采集说明](tool/device_001/README.md)区分离线自测与授权后的设备采样。

## 项目资料

- [协作约束](AGENTS.md) · [总控协议](agents/MASTER.md) · [首轮任务](CODEX_START.md)
- [产品规则](docs/PRODUCT.md) · [M1 范围](docs/VERTICAL_SLICE.md) · [里程碑](docs/ROADMAP.md)
- [美术规范](docs/ART_BIBLE.md) · [界面参考](docs/UI_REFERENCE.md) · [资产清单](assets/manifest.json)

名称暂定，发布前需核查商标与素材授权。
