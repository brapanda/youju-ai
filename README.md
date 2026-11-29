# Youju AI · Flutter UI v2

Android / iOS 优先的新版 UI 原型。启动页为市场，底栏为 Agent、地图、市场、新闻、工具/收藏。
默认运行不加载任何合成房源。当前没有真实后端。

## 分支与契约

新版在 `codex/youju-ui-v2`；旧分支 `codex/youju-ui-preview` 保持原提交。
`contracts/openapi.yaml` 是唯一 API 契约，目前为 **待确认草案**。
`ApiClient` / `ApiRepository` 明确返回未接入错误，不调用假设的域名或接口。
草案未定义 API 域名、登录提供商、credit 或税费计算规则。

## 运行

工程已含 Android / iOS runner，无需重新生成。Flutter 3.47.9 / Dart 3.13.7 已用于验证。

```sh
flutter pub get
flutter run
# 仅供开发评审：明确标识的本地合成样例
flutter run --dart-define=DEVELOPMENT_MOCK=true
```

开发 mock 在 release 构建中被拒绝；本地记录与默认真实模式使用不同存储命名空间。
当前 debug APK 为开发 mock，不是生产版本。素材沿用旧原型中的视频裁切，仅供内部评审。

## Google Maps

已移除 Mapbox 依赖与实现。Google Maps 仅在已配置的 Android/iOS 启用。

Android：在本机 Gradle 用户属性或环境变量中设置 `GOOGLE_MAPS_API_KEY`。
iOS：复制 `ios/Flutter/Maps.xcconfig.example` 为同目录 `Maps.local.xcconfig` 并填平台受限 Key；该文件被 Git 忽略。
Google Cloud 中需启用对应平台的 Maps SDK。配置后运行：

```sh
flutter run --dart-define=DEVELOPMENT_MOCK=true --dart-define=GOOGLE_MAPS_ENABLED=true
```

没有 Key 时保持此标志关闭，显示配置说明和可用的列表入口。Web runner 仅用于 UI 预览，不展示地图。
开发阈值/卡片配置来自 `assets/config/development.json`，生产配置等待已确认的 API。
学校阈值独立设置，房源默认 20；不把学校样例排名当作真实教育数据。

## 验证与交付

```sh
flutter analyze
flutter test
flutter test tool/capture_ui.dart
flutter build apk --debug --dart-define=DEVELOPMENT_MOCK=true
```

详见 [交付说明](docs/V2_HANDOFF.md)、[设计说明](docs/DESIGN.md)、[设备测试](docs/APP_TESTING.md)。
`design/` 保留为旧版独立浏览器原型；不是此次 Flutter v2 的运行产物。

## 参考图视觉更新

新版已加入玻璃胶囊导航、Agent 键盘上浮输入区及推移历史、自动加载的市场预设合集。修改与验证见 [视觉更新记录](docs/UI_REFERENCE_UPDATE.md)。
本机预览：flutter run -d web-server --web-hostname=127.0.0.1 --web-port=8787 --dart-define=DEVELOPMENT_MOCK=true。
