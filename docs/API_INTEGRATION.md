# 测试后端接入

开发分支：`codex/youju-api-integration`，从新版 UI 分支创建，未改动 preview/v2 分支。
交接来源：用户提供的 `youju-codex-handoff/docs/CODEX_HANDOFF.md` 与 `contracts/openapi.yaml`。
交接契约与本仓库契约内容一致，仅换行格式不同。本次未修改契约。

## 运行

```powershell
flutter pub get
flutter run --dart-define=TEST_BACKEND=true --dart-define=API_BASE_URL=http://10.0.0.82:5011
```

不要同时开启 `DEVELOPMENT_MOCK`。`TEST_BACKEND` 只允许 debug/profile，release 拒绝连接测试后端；HTTP 需要明确开启测试模式。
Android debug manifest 允许局域网 HTTP，release 未放开明文访问。
测试数据使用独立的本地收藏/对话存储空间，不混入开发 mock 或默认账户空间。
真机必须能访问 `10.0.0.82:5011`；不会访问生产端口5010，也不会直接访问供应商 API。

网页：

```powershell
flutter run -d web-server --web-hostname=127.0.0.1 --web-port=3000 --dart-define=TEST_BACKEND=true --dart-define=API_BASE_URL=http://10.0.0.82:5011
```

后端已允许 `http://127.0.0.1:3000` 与 `http://localhost:3000`。原8787预览端口不在白名单。
使用 HTTP 本地网页，避免 HTTPS 页面访问 HTTP API 的混合内容问题。
iOS 需 Mac/Xcode；当前交接地址为 HTTP IP，需在本机 debug 配置中确认 ATS/本地网络权限后再联调，本次未验证 iOS。
Google 地图底图保持关闭，直到配置平台 Key 并显式设置 `GOOGLE_MAPS_ENABLED=true`；网页不显示 Google 底图。

## App 测试路径

- 启动市场自动搜索默认 Toronto；出售/出租、搜索词与已确认筛选条件发送到 API。
- 卡片点击详情实际调用 `getListing`，详情可左右切换。缺图统一占位，锁定内容不进入 UI 数据对象。
- 工具/收藏 → API 联调测试：逐项读取配置、字典、区域、市场分类/模块、搜索、地图、学校、新闻、收藏鉴权、Credit鉴权和搜索结果详情；显示 HTTP 状态和错误码。
- 诊断只运行读取与搜索，不创建订阅、不扣费、不执行分析、不写账户数据。
- 测试记录始终标注 `test-only-fixture`，不是真实房源。无图片授权时不拼接或猜测 URL。

## 已知服务范围

- 配置、房屋类型字典、搜索、公开/锁定详情、地图查询可用。
- 市场模块、分类和区域接口返回200空集合；因此不会伪造精选轮播或地区列表。
- 房屋类型筛选使用后端字典的真实ID和`label`；不将中文标签当作ID。空市政/社区字典不生成规范ID。
- 新闻返回503；学校能力pending；登录、云端收藏同步、Agent生成、订阅、Credit与分析尚未接入成功流程。
- 当前地图业务API可在诊断页测试；原生地图交互仍使用已有客户端聚合，未完成服务端聚合/成员分页的完整联动。
- 金额展示响应中的币种/周期；字段缺失显示未知，不假设CAD、月租、0卧室或学校阈值。
- 交接后端错误响应将可选`violations`/`pendingDecisions`写成null，而当前契约仅允许省略或数组；客户端容忍这些未使用字段，后端需修正序列化或先确认契约变更。本次未擅改契约。

## 验证命令

本次结果：`flutter analyze` 无问题；默认测试27项通过（联网测试默认跳过）；单独启用真实后端的测试文件7项通过，其中包含1项联网集成测试。
Android debug APK 构建通过，未安装真机。浏览器实际验证市场搜索、详情及API测试页，3000端口跨域请求成功。
测试页结果：配置、字典、搜索、地图和公开/锁定详情200；区域/市场分类/模块200空集合；学校与新闻503；收藏/Credit未登录401。
尚未验证iOS编译、签名、ATS与真机渲染；Google底图、服务端聚合联动、Agent及账号同步不在已完成能力内。

```powershell
dart run tool/generate_api_contract.dart
dart format lib/data/api_contract.g.dart
flutter analyze
flutter test
flutter test test/api_client_test.dart --dart-define=RUN_API_TESTS=true --dart-define=TEST_BACKEND=true --dart-define=API_BASE_URL=http://10.0.0.82:5011
flutter build apk --debug --dart-define=TEST_BACKEND=true --dart-define=API_BASE_URL=http://10.0.0.82:5011
```

`api_contract.g.dart` 的端点、方法和schema从唯一契约生成，测试检查其与契约一致。
HTTP请求集中在`lib/data/api_client.dart`，页面只通过repository读取；失败不会回退到本地样例。

## 修改文件

- `pubspec.yaml`、`pubspec.lock`：显式HTTP依赖。
- `tool/generate_api_contract.dart`、`lib/data/api_contract.g.dart`：契约派生协议元数据。
- `lib/data/api_client.dart`、`lib/data/repository.dart`：集中HTTP、错误、游标分页与领域映射。
- `lib/data/app_state.dart`、`lib/data/models.dart`、`lib/core/catalog.dart`：隔离测试存储、未知字段及学校阈值。
- `lib/ui.dart`、`lib/features/market/market_page.dart`：搜索/详情/字典、数据标识、模块读取与诊断入口。
- `lib/features/tools/api_test_page.dart`：逐项API测试页面。
- `lib/features/map/property_map.dart`：排除锁定/无坐标的点，不复用学校默认阈值。
- `android/app/src/debug/AndroidManifest.xml`：仅debug允许局域网HTTP。
- `test/api_client_test.dart`、`test/contract_test.dart`：协议一致性、分页、权限脱敏、错误与可选真实后端测试。
- 本文件：联调说明、限制与文件清单。
- `README.md`：补充测试后端启动入口。
