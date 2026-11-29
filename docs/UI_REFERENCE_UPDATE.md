# 参考图视觉与交互更新

依据用户提供的 market1.jpg、agent1.jpg、agent2.jpg、agent3.jpg 更新 Flutter UI。参考其排版、透明材质和交互，保留 Youju 自有导航与房产功能；不引入参考 App 的订阅、积分或收费规则。

## 本轮实现

- `GlassNavigationBar`：五项半透明悬浮胶囊底栏；选中背景平滑移动、图标缩放、文字状态渐变。Agent 的输入区和导航组成连续的底部玻璃面板。
- Agent 输入框支持多行；聚焦时增高。外层 Scaffold 统一避让键盘，再把原始键盘状态传入 Agent，避免重复使用 inset。键盘显示时隐藏底栏，输入区位于键盘上方。
- 推荐问题改为带线性图标的纵向列表，靠近输入框；“查看全部找房灵感”展开更多固定问题。
- 历史栏不再使用 Drawer 或模态卡片。菜单/左边缘拖动推开整个 Agent 前景，包含输入区和底部导航；支持点击露出的前景、左箭头、反向拖动或返回关闭。历史支持本地搜索。
- 市场打开即独立加载预设房源合集：轮播精选、城市公寓横向小卡、家庭住宅分隔列表、社区瀑布流、租房列表。无需先点击任何推荐搜索词。
- 分类标签筛选预设合集；附近房源保留独立的定位/出售出租/筛选查询。编辑推荐不被附近查询意外替换。
- 新增共用玻璃面板、透明边框与低饱和背景层次；缩小字号和卡片，统一圆角。桌面浏览内容最大宽度 560，避免手机卡片被拉伸至整屏。
- 浅色、深色、跟随系统仍可切换；收藏、锁定脱敏、详情、地图结果 ID 传递继续沿用。

## 数据边界

此次没有修改 `contracts/openapi.yaml`，也没有实现未经确认的 HTTP 协议。
`assets/config/development.json` 的 `developmentPreset`、标题和模块查询映射仅用于明确的 development mock；真实后台的模块/搜索解析仍需契约确认。
所有合成房源与图片继续使用原开发样例，界面保留 DEVELOPMENT MOCK 标识。真实模式无样例回退。

## 修改文件

- lib/widgets/glass.dart：玻璃材质、导航与主题入口。
- lib/features/agent/agent_page.dart：Agent 页面、输入框、推移历史。
- lib/features/market/market_page.dart：独立推荐模块、轮播/标签/小卡/瀑布流/分隔列表。
- lib/ui.dart：整合新页面与键盘状态，调整收藏按钮。
- lib/core/theme.dart：字体层级、中性色、强调色和控件主题。
- lib/data/models.dart、lib/data/repository.dart、assets/config/development.json：开发预设模块与独立查询。
- test/widget_test.dart：适配新导航并增加模块自动展示、动画中间态、侧滑、键盘避让测试。
- tool/capture_ui.dart、docs/screenshots/v2-*.png：更新市场浅/深色、Agent、侧滑和模拟键盘截图。
- README.md、docs/DESIGN.md、docs/V2_HANDOFF.md、docs/V2_FILES.txt：同步当前交付说明。

## 验证

- flutter analyze --no-pub：通过，无问题。
- flutter test：21 项通过；覆盖 320×640 小屏、实际选中背景位移、历史前景位移、边缘滑入、输入框聚焦变高及模拟 280px 键盘后的位置。
- flutter test tool/capture_ui.dart：5 项通过，输出手机尺寸截图。
- 网页在 390×844 下人工复核：市场轮播/分类/小卡、Agent 列表及完整前景右移。
- Android debug APK 已重新构建，见聊天交付结果。

截图中的键盘测试通过系统 inset 模拟，截图下方空白是预留键盘区域，不是自绘键盘。原生 IME 动画、iOS 键盘、安全区以及玻璃模糊的真机性能仍需设备复核。真实 API、登录/同步、Google Maps Key 等原有限制不变。
