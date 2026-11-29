# Android / iOS 测试

工程已包含平台 runner。Android minSdk 为 24，iOS deployment target 为 15。

1. `flutter pub get`。
2. 连接 Android 设备，或在 macOS 使用 Xcode 启动 iOS 模拟器。
3. 默认 `flutter run` 验证真实模式的未接入错误状态。
4. `flutter run --dart-define=DEVELOPMENT_MOCK=true` 验证带标识的样例 UI。
5. 真实底图需配置 README 中的平台 Maps Key，然后增加 `--dart-define=GOOGLE_MAPS_ENABLED=true`。

检查市场启动、五项导航、浅/深/系统模式、游客收藏跨重启、Agent 抽屉与历史、详情横滑、查看全部和地图携带条件。测试定位允许/拒绝/服务关闭；成功半径 5km，失败 Toronto。

地图需真机验证价格 marker、高亮、小聚合拖动列表、大聚合放大、最大缩放列表、学校边界和 Google Key 错误状态。UI 自动测试不覆盖 Google 原生 SDK 的实际渲染。

当前已成功构建 Android debug APK，尚未安装真机。iOS 需要 Mac/Xcode，本次未构建、未签名。当前 runner 保留 Flutter 默认应用 ID 与 debug 签名配置，发布前需确定正式标识/签名。

Web runner 用于 UI 辅助检查，不作为 Google Maps 支持目标。`design/` 是旧版 HTML 原型。
