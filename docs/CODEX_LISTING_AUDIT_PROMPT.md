# 给前端 Codex：核对并补齐物业展示

请在前端仓库实际检查并修复「接口有值、页面漏显或误标」的问题。唯一契约是交接包中的 `contracts/openapi.yaml`。联调地址 `http://10.0.0.82:5011`。不要扩展契约、直连 AMP、读取内部表或用 mock 补值。

**2026-12-02 回填、重启后验收：先把这三条真实详情在页面上跑通。** 下表均为 `GET /v1/listings/{listingId}` 的实测值，ID 只用于验收，不硬编码进产品。

| listingId | 场景 | 详情 parkingSpaces | 页面预期 |
|---|---|---:|---|
| `fbb8edeb-213c-4f64-ac19-b865fb595e59` | sale / Sold，有图 | 1 | 停车位 1；`garageSpaces` 为 null，不显示成车库 1 |
| `1ed4ea70-3de9-4b0a-b44e-56ff76e1cb5b` | sale / Sold | 0 | 停车位 0，不被 truthy 判断隐藏 |
| `0ec14041-aa14-4dd1-b009-1a204438b60f` | rent / Active | null | 未提供，不写成 0 |

新版附近推荐、市场模块和已售卡片直接返回 `listingId`（MLS）、`garage`（车库类型）、`garageSpaces`、`parkingSpaces`、`parkingTotal`、`officeName`。不要逐卡请求详情；打开详情仍用 `id`。推荐模块先读 `/v1/market/modules`；没有已发布模块时不要编造模块 ID。

**1.5.0-draft 联调。** 首页推荐、已售和附近的公开卡片从 `items[]` 直接读取 `bedroomsAboveGrade` 和 `bedroomsBelowGrade`，保留 0；未知为 null。市场卡片也直接提供 `closePrice`、`closeDate`、`listingDate`、`city`、`postalCode`、`cityRegion`。详情仍在 `ampProperty` 读取相应源字段。`price` 是挂牌价/挂牌租金。字段对照见 `docs/proptx/LISTING_DETAIL_FIELDS.md`。

1. **先查实际请求。** 查看当前页面使用的 base URL、请求体、响应和缓存键。分别测试 `sale` 和 `rent`；`statuses` 省略时默认仅 `Active`。看出售成交房源应发送：
   ```http
   POST /v1/listings/search
   Content-Type: application/json

   {"selection":{"kind":"filters","filters":{"transaction":"sale","statuses":["Sold"]}},"page":{"limit":20}}
   ```
   查看所有契约已知状态要显式传 `["Active","Sold","Delisted"]`。不要把 `rent + Sold` 当成出售成交。打开详情时用响应的 opaque `id` 请求 `GET /v1/listings/{listingId}`；不要用卡片缓存或地图摘要替代详情。已验证的出售成交详情示例：`http://10.0.0.82:5011/v1/listings/1ed4ea70-3de9-4b0a-b44e-56ff76e1cb5b`。
2. **逐字段追踪。** 对同一 ID 检查网络 JSON → 反序列化/运行时校验 → 领域模型/缓存 → 卡片和详情组件。按 `PublicListing` 和 `PublicListingDetail` 列全字段。注意 `price.amount` 是十进制字符串，币种和周期来自 `price.currency/period`；`propertyType` 用 `label.zh/en`，`municipality/community` 用 `.name`，`location` 用 `latitude/longitude`，`description` 是详情独有的 `zh/en` 对象。`source` 是来源信息，不是 MLS 编号；`photos[].url` 原样使用。检查语言回退、字段改名、严格校验丢字段、默认值、缓存和组件条件（真实的 `0` 不等于 `null`）。如果有图但加载失败，记录资源错误，不要把它当成 API 没有照片。
3. **缺失时如实显示。** `price` 用中性“价格”，不根据 `Sold` 改标“成交价”；不猜 CAD、月租、面积单位，不用 `id` 冒充 MLS，不用地址、坐标或样本范围猜城市/社区。两个车位字段独立展示，不求和。`null`/空数组显示“未提供”或按产品设计隐藏，不填 0。`access:"locked"` 只展示通用锁定占位，不能回填此前缓存的数据。401、503 和成功但字段为空分别处理。
4. **检验分页。** 按契约在请求体 `page` 传 `limit`，下一页将返回的 `page.nextCursor` 原样传入 `page.cursor`，保持筛选不变。新版按请求体分页。
5. **交付结果。** 实际修改前端并列出文件、三条验收记录的网络值与页面结果，以及一张表：`字段 | 网络响应（有值/null/无此键） | 卡片/详情是否正确展示 | 原因 | 责任方`。覆盖公开 Active、出售 Sold、出租、Delisted、locked 和空图。分别列出前端已修复、源数据为空、待后端或契约支持的项目。
