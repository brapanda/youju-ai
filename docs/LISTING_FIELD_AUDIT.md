# 房源字段展示验收 — 2026-12-02

## 交接与实现

读取 `C:/Users/hslon/Downloads/youju-codex-handoff (2)/docs/CODEX_HANDOFF.md`、`docs/CODEX_LISTING_AUDIT_PROMPT.md` 和 `contracts/openapi.yaml`。与仓库契约逐字符归一化换行后相同；未修改契约，未使用提案补丁。

测试入口为 http://10.0.0.82:5011。列表读取 searchListings，打开公开房源通过 getListing 单独读取详情。`PropertyPage.details` 是页面内独立的 Future 缓存，不使用列表对象覆盖详情；列表不会逐卡发起详情请求。已验证这条现有链路，无需重写。

本次修改：
- `lib/data/repository.dart`：车库、停车位的 null 统一映射为“未提供”；真实0仍保留。卡片仅展示已知值，详情独立列出未知项。
- `lib/features/property/property_detail.dart`：价格上方显示中性“价格”；Sold 场景注明挂牌价/挂牌租金，避免与成交价混淆；指标统一16px，未知文字不会挤满列。增加可定位指标的键供验收。
- `lib/core/app_language.dart`：新增价格说明的英文、繁体中文翻译。
- `test/listing_detail_acceptance_test.dart`：三种停车位值的摘要/详情隔离回归；显式 RUN_API_TESTS 模式获取三个真实详情 JSON，再经页面GET响应链路验收。测试ID未进入产品代码。真实网络保留正常验证，图片在widget测试中使用占位；真实图片另在浏览器确认。
- 本报告为新增交付文档。

## 三条真实详情验收

| ID | 交易/状态 | 搜索parkingSpaces | 详情parkingSpaces | 详情garageSpaces | 页面 |
|---|---|---|---|---|---|
| fbb8edeb-213c-4f64-ac19-b865fb595e59 | sale / Sold | null（按ID搜索实测） | 1 | null | 停车位1，车库未提供；浏览器实际打开确认15张图，可翻看 |
| 1ed4ea70-3de9-4b0a-b44e-56ff76e1cb5b | sale / Sold | null（按ID搜索实测） | 0 | null | 停车位0，车库未提供；无图统一占位 |
| 0ec14041-aa14-4dd1-b009-1a204438b60f | rent / Active | null（按ID搜索实测） | null | null | 停车位未提供，车库未提供，不写0或默认月租 |

## 字段追踪

| 字段 | 网络响应 | 卡片/详情是否正确展示 | 原因 | 责任方 |
|---|---|---|---|---|
| id/access | 有值 | 是；locked详情只显示通用占位 | 不以id冒充MLS；locked不复用公开资料 | 前后端 |
| price.amount/currency/period | 三条金额及CAD有值，period=null | 是；CAD显示$，保留小数；未知周期不补/月 | price是挂牌金额，Sold不能推断成交金额 | 前端 |
| address | 有值 | 是 | 原样展示 | 前端 |
| municipality/community | 三条均null | 区域不编造；位置分类显示待提供 | 没有公开区域值，不能解析地址猜测 | 后端数据 |
| bedrooms/bathrooms | 两条Sold有值；商业出租null | 数字与小数保留；卡片未知隐藏，详情未提供 | 真实0保留 | 前端 |
| garageSpaces | 三条null | 卡片隐藏，详情未提供 | 不能把parkingSpaces当车库 | 前端/后端数据 |
| parkingSpaces | 详情1/0/null | 分别1/0/未提供 | 摘要、详情分离，已通过回归 | 前端 |
| transaction/status/category | 有值 | 按契约显示 | sale和rent独立；sale Sold推荐不包含rent Sold | 前端 |
| propertyType.label.zh/en | en有值、zh=null | 英文回退显示真实类型 | 不将类型ID当标签，不杜撰翻译 | 前端 |
| description | 三条null | 暂无房源描述 | 契约未提供内容，不生成备注 | 后端数据 |
| photos[].url | 第一条15张；后两条空数组 | 有图真实加载，无图统一占位 | URL原样使用；不拼接供应商路径 | 前后端 |
| location | 三条null | 地图无点、详情位置待提供 | 不以0坐标或猜测地址放点 | 后端数据 |
| source.provider/asOf/referenceUrl | provider/asOf有值，referenceUrl=null | 来源分类显示，缺失链接待提供 | source不是MLS | 前端 |
| 独立成交价/成交日期、MLS、面积单位/区间、房龄 | 无公开键 | 不展示猜测值 | 尚未发布契约 | 后端/契约 |
| 管理费、设施、租金包含项、公共备注原文 | 无公开键 | 未实现 | patch仅为提案 | 后端/契约 |

## 其他场景与限制

只读实测sale Active总数688、sale Sold163、rent Active570、sale Delisted335；各首批返回20条。各场景存在空图，使用统一占位。租赁首批有1条locked，实际返回ID a6ca4f82-bc88-445b-a28f-36c5ef443a75，其搜索和详情均只有id/access。回归测试验证锁定字段即使误传入也不会绘制。

分页仍受后端限制：请求体page.limit被忽略，下一页游标重复；客户端保留已加载数据并停止重复请求，未使用未声明查询参数绕过。不能声称加载全部房源。

未进行新的Android/iOS真机验收；本次没有实现尚未公开字段或登录、同步等业务能力。
## 验证结果

- Flutter analyze：No issues found。
- 完整 flutter test：46通过，1项默认联网测试跳过。
- 显式联网详情验收：3通过；网络值1/0/null与页面展示一致。
- 浏览器真实打开 VERDALE 和 Ninth Line 两套：停车位分别1和0，车库均未提供，照片有/无分别正确展示。网页已热更新。
