# Youju AI 市场推荐与详情 API 实测导出

测试服务：http://10.0.0.82:5011；取数时间见每个request.json的capturedAt。仅测试环境，无账号凭证。所有response.json是本次HTTP响应原文，未裁剪字段或照片；不是本地mock，也不是房源全量导出。

## 文件怎么读

同名 `.request.json` 包含method、完整url、headers、body和HTTP status；`.response.json` 是完整返回JSON。

- 市场推荐：`recommendation-类别-买租-状态.*.json` 共9组，每组首批20条（商业已售为空）。
- 详情：`detail-房源ID.*.json` 共10组，一条响应对应一套房源。
- 截图房源查询：`screenshot-address-search.*.json`。
- `app-config`、`market-modules`：当前服务配置和运营模块原始返回。
- `index.json`：每组查询返回数量、后端total及首个公开房源ID。total是API报告值，不表示前端已获取全部。

## 市场推荐实际请求

POST http://10.0.0.82:5011/v1/listings/search
Content-Type: application/json

住宅出售上市示例请求体：

```json
{"selection":{"kind":"filters","filters":{"transaction":"sale","category":"Freehold","statuses":["Active"],"sort":"priceAsc"}},"page":{"limit":20}}
```

公寓改为category=Condo，商业为Commercial；出租改为transaction=rent；已售推荐使用sale及statuses=[Sold]。全部分类由各类别查询交错展示，不是“最近上市”的全局时间排序。最新上市/最近成交排序尚无已确认公开字段。

当前 GET http://10.0.0.82:5011/v1/market/modules 返回items=[]。市场现在显示的是前端预设推荐主题调用真实搜索API的结果；没有伪称来自已发布运营模块。学区推荐待学校API/契约，不生成学区房源样例。

## 截图房源详情链接

GET http://10.0.0.82:5011/v1/listings/282533e4-6eb6-4160-9c2e-bf2b62928c25

完整返回：`detail-282533e4-6eb6-4160-9c2e-bf2b62928c25.response.json`。

实测：address=134 Frederick Wilson Avenue，price=777000.00 CAD，bedrooms=4，bathrooms=5，parkingSpaces=2，garageSpaces=null，photos=10张；municipality/community/location/description为null。详情链接为GET；市场搜索为POST，不能仅在地址栏打开来复现搜索，需带request.json中的body。

## 资料还缺什么

| 资料 | 当前公开返回 | 展示方式/缺口 |
|---|---|---|
| 地址、价格、状态、类型、卧卫 | 有公开字段，部分房源值为空 | 按实际值显示，0保留；null不补0 |
| 停车位 | 搜索摘要可能null，详情有1/0/2等实际值 | 打开房源单独读取详情，不用摘要覆盖 |
| 车库 | 本次截图房源及验收样本均null | 不能以停车位替代；详情未提供 |
| city / community | 契约municipality/community对象；截图房源均null | 有name时显示在地址下方，无值不猜城市 |
| 房源描述 | 本次10套详情均null | 显示暂无描述，需后端回填已公开description |
| 图片 | photos[]有值或空数组 | 使用API完整URL；空数组统一占位 |
| 地图坐标 | 样本多为null | 不自行地理编码或编造坐标 |
| 面积、面积单位、土地尺寸、房龄、MLS、独立成交价/日期 | 当前契约无这些独立公开键 | 需先确认更新契约，再后端返回、前端接入 |
| 管理费、楼宇设施、租金包含项、公共备注原文 | 交接明确仅为提案 | 不把内部入库当成已公开，不使用未确认patch |
| 最近上市/成交排序、学区推荐 | 缺已确认字段或数据源 | 当前仅价格排序；需契约和后端支持 |

price是挂牌价格/挂牌租金，不能把Sold自动标成成交价；source.provider不是MLS编号。所有缺口依据公开JSON及交接契约，不读取供应商/内部表。

## 本次UI修改

移除价格上方“价格”；交易、状态和类型彩色标签移到地址及城市/社区下方。Active中文按出售显示“在售”，出租显示“出租中”，避免“有效挂牌”的生硬文字。现有简体、繁体、英文切换保留。城市与社区已有显示逻辑，只显示API提供的真实名称。
验证：Flutter analyze 无问题；详情与界面回归24项通过。本次修改lib/features/property/property_detail.dart和lib/core/app_language.dart，并新增本目录的实测导出。契约未变更。
