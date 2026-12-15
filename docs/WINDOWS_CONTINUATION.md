# Windows / Codex / Claude 前端继续开发交接

## 工作区与分支

- GitHub：`https://github.com/brapanda/youju-ai`
- 前端：`codex/youju-api-integration`，默认目录
  `C:\Users\hslon\Documents\ChatGPT\YoujuAi`。
- 后端：同仓库独立 `backend` 分支，默认相邻 `YoujuAiBackend` 目录。
- 本次前端基于已完成的 `8fd85376b6a64d964d0210315b0313a2e8f1ab67`，
  再加入此交接说明。具体提交以迁移包 `manifest.json` 为准。
- 不要在前端目录切换到后端分支；保留 Windows 现有未提交修改并先行比较。

## 启动与验证

Flutter 3.47.9；运行：

```powershell
git status --short --branch
git rev-parse HEAD
flutter pub get
flutter analyze
flutter test --concurrency=1
flutter run -d chrome --web-port 3000 --dart-define=TEST_BACKEND=true --dart-define=API_BASE_URL=http://192.168.50.166:5011
```

若 Windows 在另一层路由，API 地址可能用 `http://10.0.0.82:5011`；
应先验证连通性，不能因 LAN 地址存在就声称跨路由可用。
不要同时开启 DEVELOPMENT_MOCK。生产需要 HTTPS，不使用上述测试开关。

`contracts/openapi.yaml` 是唯一接口契约，与后端字节一致：
SHA256 `e3995918dc7691ee694c70893d2b0dec0135cdeb144f97c5c5db64caf43216e6`。
Windows 自动换行时，应以 Git blob 或 LF 规范化内容核对，不能改契约来消除联调错误。

## 已实现与真实限制

- 最新前端包含地图筛选/坐标视窗/卡片/标记、滚动与拖动修复、字体、
  Agent 卡片/区域报告等共享更新。不要只应用早期局部补丁而漏掉其他改动。
- Windows 是开发主机，不是已经验收的原生 App 平台。
  Google Maps 底图目前只在配置好的 Android/iOS 分支启用；Web 预览不等于真实底图验收。
- `/tmp/opencode/real-map-preview/` 的 8124 页是独立 OSM/Leaflet 诊断工具，
  **不是 Flutter 产品**，不能用它代替产品验收。
- 运行中的 5011：学校 4,945；学校聚合阈值 10，房源阈值 20。
  测试 API 29/29 契约/CORS/学校检查通过，不包含模型调用。
- 真实 AMP sale/Active 样本 648 条，坐标为 0；不要用唯一合成 fixture 验收真实房源地图。
- Agent 模型的最后已知问题是配置缺失 503；本次未作模型调用，
  所以不能声称实际 Agent 服务已经就绪。前端 fixture/mock 不能替代正式服务。
- 后端最新源码已修复空 exact-ID 查询的 `func.false()` SQL 问题；
  是否被运行中的 5011 加载需按实际测试核对，不能仅看代码就算部署完成。
- 登录、真实账号、Credit 等未确认流程不自行补成成功状态。

## 学校边界状态

- 现有 API 的权威审计快照：4,945 校中 2,317 未标异常、2,575 缺失，
  50 关联 review、3 几何无效。Toronto 为 92 / 723 / 4。
- 51 已处理全部 2,575 缺失目标：922 校有有效几何候选，其中 66 校部分组需核查；
  共 1,030 组通过初步身份检查的有效几何。其余明确分为身份 review、空边界、
  未匹配、请求失败或几何无效。
- crea_new 只读复核修正了前导零联表缺陷：再找回 57 所 TDSB 缺失校的
  64 组候选；地址、学校电话均匹配，其中 Bayview Middle School 点位需核查。
- TDSB 的 517 个缺失目标中：旧库候选 408，51 候选 393，
  合并去重 433，仍无通过检查候选 84。上述是**候选**，不是已导入 API。
- 旧库约 2021 年为用户回忆估计；API 现在可访问也不证明边界较新。
- 候选坐标、原始库快照和学校电话报告留在 Ubuntu 内部研究目录，
  不进入此 Git 分支或迁移包。校名/范围/版本/例外规则应分别核对。
- 不用圆或附近范围冒充招生区；不跨年级/项目合并资格；保留 inclusion/exclusion。
- 成绩为 Youju 自算 EQAO 0–10，不分发 Fraser；缺边界不能阻止成绩展示。

## 安全交接

迁移包只含代码 Git bundle、文档与校验文件，不含 `.env`、生产/旧库密码、
模型/AMP token、私钥、数据库转储、真实房源图片或研究候选坐标。
后端独立代码分支可供审查；继续前端联调时直接用 Ubuntu 5011，
无需在 Windows 上先运行数据库迁移、同步 worker 或生产服务。

接手时先读取 git 状态，再按用户当前提出的 UI 问题逐项修正；
不要把交接说明当作已经完成的 Windows 运行或 GitHub 推送回执。
