# 市场房源恢复与预设搜索（2026-12-01）

测试地址：`http://10.0.0.82:5011`。未修改 OpenAPI、后端或旧分支。

## 实测问题

搜索 HTTP 200；出售响应 total=699，Condo=215，Freehold=371，出租=574。数量为当次服务端报告，可能变化。
市场模块/分类接口仍返回空集合，CORS 允许 127.0.0.1:3000。

按契约将 limit/cursor 放入 POST body.page，后端反复返回第一页（20 条）和同一个 nextCursor。
即使请求 limit=100，响应仍为 limit=20。旧客户端自动取完所有页，检测循环后丢弃整批结果，导致市场没有房源。
后端应按已确认契约处理 body.page.cursor；前端没有猜测其他分页参数或路径。

## 本次变更

- `lib/data/repository.dart`：增加单页搜索结果和重复游标检测。
- `lib/ui.dart`：市场先展示第一页；显式加载更多，失败保留已有数据；查询变化使旧分页请求失效。
- `lib/features/market/market_page.dart`：后台没有发布模块时，显示公寓、Freehold 住宅、出租三个预设搜索横向卡片区；使用已确认 API 筛选与价格升序，默认区域按契约。后台发布模块后优先展示后台配置。各推荐区错误独立显示。
- `lib/data/app_state.dart`、`lib/core/app_language.dart`：测试环境标识改为数据以服务器返回为准，新增文案支持三语。
- `test/api_client_test.dart`：增加重复分页回归；联网检查使用单页搜索。

预设推荐独立于用户当前搜索，均从 API 读取；附近搜索仍保留定位后默认 5km。
没有定位时，默认区域由后端按契约解释；返回的部分地址为 Markham，区域为空，需后端确认默认区域筛选映射。
没有把 source.asOf 当作上市时间。当前 sort 仅 priceAsc/priceDesc/bedroomsDesc，缺少上市日期，最新上市推荐待契约确认后实现。
部分响应价格为 1 CAD、租金周期为空、图片为空；不自行推断或补齐。

## 验证

`flutter analyze` 无问题；`flutter test` 36 通过、1 联网测试默认跳过。
实际访问搜索、公寓/住宅/出租筛选和 CORS 均成功。
网页确认三个推荐区和房源列表可见；点击加载更多出现分页异常提示，原有列表保持显示。
后端分页问题尚未修复，当前无法通过该接口继续获取第二页。

## 住宅与商业分页

市场顶部增加住宅/商业切换，默认住宅；附近列表默认 Freehold，可切换 Condo，均保留出售/出租。
住宅是界面分组，对应契约 Freehold/Condo，不发送未定义的 Residential 值。
商业分页统一发送 category=Commercial。切换大类清理价格、卧卫、类型等旧筛选，保留交易、位置和半径；定位与重置保留当前类别。
预设推荐分别查询四种住宅组合和两种商业组合；后台模块结果按已有类别隔离，无法判定类别的模块记录不混入另一分页。

实际检查出租第一页各20条：商业 bedrooms/bathrooms 均为 null；Freehold、Condo 两组卧卫均有值。
商业卡片隐藏未提供的卧卫项目；有值时保留真实0及小数。详情的空卧卫标记“未提供”，不推算数值。

本次修改：`lib/data/models.dart`、`lib/data/repository.dart`、`lib/ui.dart`、`lib/features/market/market_page.dart`、`lib/core/app_language.dart`、`test/api_client_test.dart`、`test/widget_test.dart`、本文件。
新增分类隔离请求测试及商业空字段测试。`flutter analyze` 无问题；全套37通过、1联网测试默认跳过；浏览器实际验证住宅与商业内容切换。
契约和后端未修改。卧卫等缺失数据、图片数据及分页重复仍需后端处理。

## 顶部文字分页

住宅/商业移到原市场标题位置，移除胶囊分段控件。选中项字号29、未选中18，使用260ms字号/字重/颜色过渡。
点击标题或在页面非横向卡片区域左滑进入商业、右滑返回住宅；卡片列表继续独立横向滚动。
窄屏工具按钮另起一行，长标题按可用空间缩放，支持三语。
本次修改 `lib/features/market/market_page.dart`、`test/widget_test.dart` 和本文件。
18项界面测试通过（含点击、双向滑动、过渡中字号、分类请求隔离及英文/繁中布局）；静态检查无问题。浏览器确认选中商业放大、住宅缩小。
