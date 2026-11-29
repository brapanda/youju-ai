# UI v2 交付记录

## 检查基线

- 原工作目录为空；从 `brapanda/youju-ai` 克隆。
- 已读取 README、docs/DESIGN.md、main.dart、ui.dart、catalog/theme、Mapbox 实现、现有测试与启动脚本。
- 远端唯一分支/默认分支 `codex/youju-ui-preview`，原提交 `cd22d47306c6cd59b8fa4cb5a36dc77ad9508c5e`。
- 新分支 `codex/youju-ui-v2`。旧分支及 origin 引用仍指向原提交；不 force push、不合并旧分支。
- 原仓库没有 contracts/openapi.yaml。用户允许先拟定契约；草案已创建，确认问题已发出，仍待答复。

## 本次范围

市场默认启动、五项导航、黑白绿主题及系统/手动切换；模块配置的开发适配；Toronto/定位 5km 查询；出售/出租和完整筛选 UI；卡片/详情收藏、结果横滑和地图传参；Agent 快捷问题、查看全部、边缘历史抽屉；本地偏好/游客历史/收藏；统一图片占位和锁定卡。

Mapbox 已替换为 Google Maps SDK；实现价格/聚合文字 marker、单点高亮简卡、阈值分流、最大缩放列表、可拖动列表、学校排名标记与样例边界。新闻中英切换、原文链接处理、四个工具基础入口。

默认真实模式没有样例回退。只有显式 development mock 可加载合成数据，且 release 禁用。本地 mock 数据独立命名空间，未来不可直接同步到真实账号。

## 未实现或未验证能力

- **真实 API client 尚未实现网络传输**：目前是明确失败的独立 client/repository 骨架。契约草案待确认；没有 API 域名、token 提供商及真实后端。
- 真实 Agent 推理、回复/房源的历史恢复、云端对话分页、游客自动合并同步、账号隔离与登录解锁未实现。当前本地历史保存用户问题；不声称有云同步。
- 后台管理界面/生产配置拉取、预设查询内容配置、区域/类型 taxonomy 选项、API 分页、完整详情图库和更多属性未实现。
- 开发样例的筛选由本地 repository 执行；地图为本地网格聚合，未接服务端视窗/聚合查询，不能声称已验证大量真实房源性能。
- 学区房入口暂显示未接入提示，未按圆形范围冒充精确边界匹配。学校分数/排名/边界均为明确标识的开发样例。
- 地图未配置 Google Key，未做真机渲染、Key 失败、原生 loading/error 回调、位置权限和网络异常验证。默认无 Key 时展示配置说明及列表。
- 土地转让税、房贷、社区边界只提供基础入口和诚实的未接入说明，无未经确认的计算规则。
- Android APK 已编译，但未安装设备；iOS 未在 Mac/Xcode 构建/签名。发行标识、签名与上架流程未完成。
- 旧图片来自视频裁切，只供内部设计参考，不能用于公开房源目录。

## 验证

- Flutter 3.47.9 / Dart 3.13.7。
- `flutter pub get`：通过，锁文件保留。
- `flutter analyze`：通过，无静态检查问题。
- `flutter test`：21 项通过，包含旧 catalog 回归、契约 YAML/引用校验、新 repository 边界及移动端 widget 测试。
- `flutter test tool/capture_ui.dart`：5 项通过，生成市场浅/深色、Agent、推移历史和模拟键盘截图。
- `flutter build apk --debug --dart-define=DEVELOPMENT_MOCK=true`：成功。产物 `build/app/outputs/flutter-apk/app-debug.apk`，仅内部开发评审。
- 构建有 Android SDK XML/Java 过时级别与插件弃用提示，无阻断错误。
- 原生 Google SDK、iOS、真实 API E2E 未验证。

## 修改文件

详见同目录 `V2_FILES.txt`，包含所有修改/新增路径（含平台 runner、截图与锁文件）。主要改动：

| 路径 | 用途 |
| --- | --- |
| lib/main.dart、lib/ui.dart | 应用入口、五页 UI、筛选、房源详情 |
| lib/core/catalog.dart、theme.dart | UI 模型补充与黑白绿主题 |
| lib/data/models.dart、repository.dart、app_state.dart | 独立数据层、本地记录与明确 mock |
| lib/features/map/property_map.dart | Google Maps 与聚合/学校交互 |
| contracts/openapi.yaml | 唯一待确认契约草案 |
| assets/config/development.json | 仅开发模式模块与阈值配置 |
| android/、ios/、web/、.metadata | 平台工程及 Maps/定位配置 |
| pubspec.yaml、pubspec.lock、analysis_options.yaml | 依赖替换、锁定与检查 |
| test/、tool/capture_ui.dart | 回归验证及实际 Flutter 截图 |
| tool/configure_android.dart、.gitignore | 移除 Mapbox 专属配置与本机 Key 忽略 |
| README、docs/DESIGN、docs/APP_TESTING、docs/V2_* | 当前操作与交付边界 |

旧 `design/` 与其浏览器快照不代表 v2，保持原样。

本轮参考图视觉更新及文件清单：见 UI_REFERENCE_UPDATE.md。生产接口与账号能力的限制仍然有效。
