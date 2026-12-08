# Handoff (3) / OpenAPI 1.5 接入验收

来源：`C:/Users/hslon/Downloads/youju-codex-handoff (3)`。已读取 README、CODEX_HANDOFF、CODEX_LISTING_AUDIT_PROMPT、CONTRACT_VERSION、详情字段说明及合成样例。样例仅作字段参考，没有放入真实市场。

契约已原样同步到 contracts/openapi.yaml，版本1.5.0-draft，SHA256 `547c242419151b3d73c7e723fe9f065420ea8630e134a1091f2a6a0bae687ee9`，与交接包记录一致。只使用测试 API http://10.0.0.82:5011；未使用5010、AMP、数据库或提供商凭据。

## 本次接入

八个新增顶层摘要字段：closePrice→ClosePrice、closeDate→CloseDate、listingDate→ListingContractDate、city→City、postalCode→PostalCode、cityRegion→CityRegion、bedroomsAboveGrade→BedroomsAboveGrade、bedroomsBelowGrade→BedroomsBelowGrade。与已确认详情字段共用展示槽，0保留，null不代填；独立解码详情且详情ampProperty优先，不让摘要null覆盖详情。

卡片排版保持用户最新确认：只有首页文字在图外；更多列表文字全部在图面渐变上。已售/已租用真实closePrice；其他用挂牌价；地区行小字体左对齐；卧室以2+1拼接；停车以total(garage+parking)拼接，车库未知时不画+；状态/产权/房型为纯文字，来源最后跟裸MLS编号。

CityRegion是文字，不作为community.id传给筛选；不根据邮编、地址或坐标猜地区。Property.area同步使用已返回City/CityRegion供原有组件展示。市场模块、推荐和搜索均使用同一个decodeProperty，不增加逐卡详情请求。

## 真实接口验收

POST /v1/listings/search 分别发送 sale/Active、sale/Sold、rent/Active、rent/Sold、sale/Delisted，page.limit=4；共20条公开摘要，均HTTP200。请求/原始响应位于 docs/api-evidence/handoff3/*-request.json 和 *-response.json。金额以price.currency为准；挂牌price与closePrice分开。

| 场景 | MLS | 实际接口值 | 前端结果 |
|---|---|---|---|
| 出售成交 | N13521984 | price=399000 / closePrice=380000；Markham/L6B 1A8/Rural Markham | 卡片380000成交价，日期与地区可见，不冒充399000挂牌价 |
| 出租成交 | N13825524 | closePrice=999；transaction=rent/status=Sold | 已租语义与999成交租金；冻结真实响应Widget回放通过 |
| 两类卧室都有值 | N14134928 | bedroomsAboveGrade=1 / bedroomsBelowGrade=1 | 1+1，不做加法 |
| 退市 | N13244474 | status=Delisted，closePrice=null | 退市，使用挂牌价；不生成成交价 |
| 空图 | 多条真实记录 photos=[] | 图片数组为空 | 共用占位图，未拼接媒体URL |
| locked | 本轮20条没有锁定样例 | 没有声称线上验收 | 带新增敏感字段的locked回归测试确认解码后无地址/图片/ampProperty；真实锁定端点需有样例后再验 |

三套指定停车样例均实际GET详情：

| opaque id | garageSpaces | parkingSpaces | parkingTotal | 解码/展示预期 |
|---|---|---|---|---|
| fbb8edeb-213c-4f64-ac19-b865fb595e59 | null | 1 | 1 | garageCount=null；停车分项1，卡片1(1) |
| 1ed4ea70-3de9-4b0a-b44e-56ff76e1cb5b | null | 0 | 1 | 0不隐藏，卡片1(0)，总数与分项独立 |
| 0ec14041-aa14-4dd1-b009-1a204438b60f | null | null | null | 不补0；停车数量项隐藏 |

三条完整响应位于同目录 *-detail.json。它们完成真实GET+解码回归，浏览器另外验收首页实时推荐及已售卡片，不将模型测试冒充三套真机逐页验收。

## 字段追踪（20条本次公开搜索样例）

| 字段 | 有值 / null / 无键 | 展示与原因 | 责任 |
|---|---|---|---|
| listingId | 20 / 0 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| officeName | 20 / 0 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| closePrice | 8 / 12 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| closeDate | 8 / 12 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| listingDate | 20 / 0 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| city | 20 / 0 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| postalCode | 20 / 0 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| cityRegion | 20 / 0 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| bedroomsAboveGrade | 12 / 8 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| bedroomsBelowGrade | 2 / 18 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| garageSpaces | 0 / 20 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| parkingSpaces | 12 / 8 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |
| parkingTotal | 12 / 8 / 0 | 已映射；有值展示，null保留未知，不生成默认0 | 字段漏解析已由前端修复；null为接口源值 |

## 验证、修改和剩余事项

完整Flutter回归83通过，1个默认网络测试跳过；静态检查No issues found。现场API读取独立于该跳过项，已保存证据。测试覆盖真实五类状态摘要、八字段、0、详情优先、locked清空、三套停车，以及出售/出租成交卡片不请求详情的Widget回放。

修改：contracts/openapi.yaml、lib/data/api_contract.g.dart、lib/data/repository.dart；新增test/handoff15_card_fields_test.dart、docs/api-evidence/handoff3/和本文。日志 build/handoff3-suite.log、build/handoff3-analyze-final.log。

已解除此前“摘要缺少成交/日期/位置/地上地下卧室字段”的契约阻塞；并不保证每条来源都有这些值。源数据null仍按未知处理，未倒推车库或地下卧室。最新上市/成交排序、学校/新闻/AI/Credit服务、登录云同步、Google Maps Web和真机验收没有因此自动完成。未改分支、未commit/push。
