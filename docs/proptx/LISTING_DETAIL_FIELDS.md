# 房源详情与市场卡片字段来源（本地联调契约 1.5.0-draft）

`GET /v1/listings/{listingId}` 只读服务器 PostgreSQL。以下是开发者查阅的字段对照，`ampValue`、`ampState`、`comparison` 都不属于接口。前端只读取物业属性本身，例如 `ampProperty.LinkYN: false`。锁定详情仅有 `id` 和 `access`。

`ampProperty` 和每个 `rooms[]` 对象省略缺键、null、空白字符串、空数组及未授权值；`0`、`false` 是有效值。若没有任何可展示的物业属性，整个 `ampProperty` 省略；`rooms: []` 表示当前没有可展示的已同步房间。原契约要求存在的基础字段（如 `location`）仍可为 null，界面跳过空项。

## 地图、价格和停车位

`ampProperty.PublicRemarks` 来自已保存的 `Property.PublicRemarks`。公开房源可向服务端已验证的登录用户返回原文；匿名详情由 `AMP_PUBLIC_REMARKS_ALLOWED` 单独控制，默认关闭。5011 目前尚未接入登录身份验证。仅在前端隐藏备注不会改变直接请求 API 的响应。

| API | 服务器数据库 | AMP 来源 | 规则 |
|---|---|---|---|
| `location.latitude` | `listings.latitude` | `Property.Latitude` | 纬度 −90 至 90 |
| `location.longitude` | `listings.longitude` | `Property.Longitude` | 经度 −180 至 180；两项同时有效才返回坐标对象，否则 `location: null`。不从地址或城市中心补点。 |
| `price.amount` | `listings.price` | `Property.ListPrice` | 挂牌价/挂牌租金，不是 `ClosePrice` |
| `garageSpaces` | `listings.normalized_payload.detailSource.GarageParkingSpaces` | `Property.GarageParkingSpaces` | 明确的非负整数字符串才映射为车库数量。原字符串另见 `ampProperty.GarageParkingSpaces`。 |
| `parkingSpaces` | `listings.normalized_payload.detailSource.ParkingSpaces` | `Property.ParkingSpaces` | 详情保留明确的非负整数，包括 0；不用 `ParkingTotal` 代填。 |

## 物业属性

首页附近和已售列表使用 `POST /v1/listings/search`。附近请求示例：`{"selection":{"kind":"filters","filters":{"transaction":"sale","statuses":["Active"],"near":{"latitude":43.65,"longitude":-79.38},"radiusKm":5}},"page":{"limit":6}}`。坐标替换为设备定位；没有真实坐标的物业不参与半径查询。已售请求使用 `transaction:"sale"`、`statuses:["Sold"]`。市场已发布模块使用 `GET /v1/market/modules` 取得 ID，再请求 `GET /v1/market/modules/{moduleId}/listings`。

| 公开卡片字段（顶层） | AMP Property 来源 | 说明 |
|---|---|---|
| `listingId` | `ListingId` | MLS 字符串；打开详情用内部 `id`。 |
| `garage` | `GarageType` | 车库类型字符串。 |
| `garageSpaces` | `GarageParkingSpaces` | 可确定的非负整数，其他情况不推算。 |
| `parkingSpaces` | `ParkingSpaces` | 独立的停车位数，保留 0。 |
| `parkingTotal` | `ParkingTotal` | 来源总数，非求和值。 |
| `officeName` | `ListOfficeName` | 挂牌办公室名称；不要求同时有办公室 key。 |
| `bedroomsAboveGrade` | `BedroomsAboveGrade` | 地上卧室数；保留 0，缺值返回 null。 |
| `bedroomsBelowGrade` | `BedroomsBelowGrade` | 地下卧室数；独立于地上卧室和总卧室数，不按差值推算。 |
| `closePrice` | `ClosePrice` | 数据库 `listings.close_price`；与 `price.amount`（挂牌价）分开，按 sale/rent 区分出售和出租。 |
| `closeDate` | `CloseDate` | 数据库 `listings.close_date`，YYYY-MM-DD。 |
| `listingDate` | `ListingContractDate` | 同源当前快照回填至 `normalized_payload.detailSource.ListingContractDate`；不使用同步时间代填。 |
| `city` | `City` | `listings.city`，城市文本。 |
| `postalCode` | `PostalCode` | `listings.postal_code`，邮编文本。 |
| `cityRegion` | `CityRegion` | `listings.city_region`，来源地区文本，不是 `community.id`。 |

详情可以展示四个独立虚拟看房入口，直接使用相应的完整 HTTP(S) 链接。不用 `VirtualTourFlagYN` 推断链接，也不因为标志缺失而隐藏已有链接。不把带登录凭据、无主机或非网页协议的字符串作为链接。

下表从与当前房源匹配的数据库快照 `provider_raw_records.payload` 取值：`resource_name='Property'`，来源、房源 ID、ListingKey 和 `propertySnapshot` 校验和都须匹配。表中最后一列来自同目录 `listing-detail-example.json`，是通过实际详情路由读取临时数据库得到的 **test-only-fixture**，不是某套真实房产的数据。“省略”指这次响应没有该键，不代表所有物业没有该属性。金额、面积、计量单位和费用周期均不相互推算。

| API 路径 | AMP 原始字段 | 展示类型 | 示例 API 值 |
|---|---|---|---|
| `ampProperty.VirtualTourFlagYN` | `Property.VirtualTourFlagYN` | boolean | `true` |
| `ampProperty.VirtualTourURLBranded` | `Property.VirtualTourURLBranded` | URL | `"https://example.invalid/tour/branded"` |
| `ampProperty.VirtualTourURLBranded2` | `Property.VirtualTourURLBranded2` | URL | 省略 |
| `ampProperty.VirtualTourURLUnbranded` | `Property.VirtualTourURLUnbranded` | URL | `"https://example.invalid/tour/unbranded"` |
| `ampProperty.VirtualTourURLUnbranded2` | `Property.VirtualTourURLUnbranded2` | URL | 省略 |
| `ampProperty.ParkingFeatures` | `Property.ParkingFeatures` | string / string[] | `["Private"]` |
| `ampProperty.ParkingType1` | `Property.ParkingType1` | string / string[] | `"Owned"` |
| `ampProperty.ParkingType2` | `Property.ParkingType2` | string / string[] | 省略 |
| `ampProperty.AssociationFeeIncludes` | `Property.AssociationFeeIncludes` | string[] | `["Heat Included", "Water Included"]` |
| `ampProperty.ApproximateAge` | `Property.ApproximateAge` | string | `"6-10"` |
| `ampProperty.ArchitecturalStyle` | `Property.ArchitecturalStyle` | string / string[] | `["Apartment"]` |
| `ampProperty.AssociationFee` | `Property.AssociationFee` | number | `525.5` |
| `ampProperty.AssociationAmenities` | `Property.AssociationAmenities` | string[] | `["Concierge", "Gym"]` |
| `ampProperty.Basement` | `Property.Basement` | string / string[] | `["None"]` |
| `ampProperty.BuildingName` | `Property.BuildingName` | string | `"Fixture Building"` |
| `ampProperty.City` | `Property.City` | string | `"Toronto"` |
| `ampProperty.CityRegion` | `Property.CityRegion` | string | `"Fixture District"` |
| `ampProperty.CloseDate` | `Property.CloseDate` | YYYY-MM-DD | `"2026-11-12"` |
| `ampProperty.ClosePrice` | `Property.ClosePrice` | number | `640500.0` |
| `ampProperty.ConstructionMaterials` | `Property.ConstructionMaterials` | string / string[] | `["Brick"]` |
| `ampProperty.Cooling` | `Property.Cooling` | string / string[] | `["Central Air"]` |
| `ampProperty.CrossStreet` | `Property.CrossStreet` | string | `"Fixture Lane / Sample Street"` |
| `ampProperty.DaysOnMarket` | `Property.DaysOnMarket` | integer | `14` |
| `ampProperty.Directions` | `Property.Directions` | string | `"Sample directions"` |
| `ampProperty.GarageType` | `Property.GarageType` | string | `"Underground"` |
| `ampProperty.HeatSourceMulti` | `Property.HeatSourceMulti` | string / string[] | `["Gas"]` |
| `ampProperty.HeatTypeMulti` | `Property.HeatTypeMulti` | string / string[] | `["Forced Air"]` |
| `ampProperty.Inclusions` | `Property.Inclusions` | string | `"Sample appliances"` |
| `ampProperty.KitchensAboveGrade` | `Property.KitchensAboveGrade` | integer | `1` |
| `ampProperty.LegalApartmentNumber` | `Property.LegalApartmentNumber` | string | 省略 |
| `ampProperty.LegalStories` | `Property.LegalStories` | string | `"3"` |
| `ampProperty.ListingContractDate` | `Property.ListingContractDate` | YYYY-MM-DD | `"2026-10-29"` |
| `ampProperty.ListingId` | `Property.ListingId` | string | `"TEST-MLS-001"` |
| `ampProperty.ListOfficeName` | `Property.ListOfficeName` | string | `"Fixture Office"` |
| `ampProperty.LivingAreaRange` | `Property.LivingAreaRange` | string | `"700-799"` |
| `ampProperty.Locker` | `Property.Locker` | string | `"Owned"` |
| `ampProperty.ParkingSpaces` | `Property.ParkingSpaces` | integer | `0` |
| `ampProperty.ParkingTotal` | `Property.ParkingTotal` | number | `1.0` |
| `ampProperty.PetsAllowed` | `Property.PetsAllowed` | string / string[] | `["Restricted"]` |
| `ampProperty.PostalCode` | `Property.PostalCode` | string | 省略 |
| `ampProperty.PropertyFeatures` | `Property.PropertyFeatures` | string / string[] | `["Park"]` |
| `ampProperty.PropertyManagementCompany` | `Property.PropertyManagementCompany` | string | `"Test Management"` |
| `ampProperty.PropertySubType` | `Property.PropertySubType` | string | `"Condo Apartment"` |
| `ampProperty.PublicRemarks` | `Property.PublicRemarks` | string | 省略 |
| `ampProperty.SecurityFeatures` | `Property.SecurityFeatures` | string / string[] | 省略 |
| `ampProperty.SquareFootSource` | `Property.SquareFootSource` | string | 省略 |
| `ampProperty.TaxAnnualAmount` | `Property.TaxAnnualAmount` | number | `2150.75` |
| `ampProperty.TaxYear` | `Property.TaxYear` | integer | `2025` |
| `ampProperty.View` | `Property.View` | string / string[] | `["Park/Greenbelt"]` |
| `ampProperty.BathroomsTotalInteger` | `Property.BathroomsTotalInteger` | integer | `1` |
| `ampProperty.BedroomsAboveGrade` | `Property.BedroomsAboveGrade` | integer | `2` |
| `ampProperty.BedroomsBelowGrade` | `Property.BedroomsBelowGrade` | integer | `0` |
| `ampProperty.BedroomsTotal` | `Property.BedroomsTotal` | integer | `2` |
| `ampProperty.GarageParkingSpaces` | `Property.GarageParkingSpaces` | string | `"2"` |
| `ampProperty.Sewer` | `Property.Sewer` | string / string[] | 省略 |
| `ampProperty.Shoreline` | `Property.Shoreline` | string / string[] | 省略 |
| `ampProperty.ShorelineAllowance` | `Property.ShorelineAllowance` | string / string[] | 省略 |
| `ampProperty.ShorelineExposureMulti` | `Property.ShorelineExposureMulti` | string / string[] | 省略 |
| `ampProperty.Topography` | `Property.Topography` | string / string[] | 省略 |
| `ampProperty.WaterFrontage` | `Property.WaterFrontage` | number | 省略 |
| `ampProperty.WaterfrontFeatures` | `Property.WaterfrontFeatures` | string / string[] | 省略 |
| `ampProperty.WaterView` | `Property.WaterView` | string / string[] | 省略 |
| `ampProperty.Zoning` | `Property.Zoning` | string | 省略 |
| `ampProperty.ExteriorFeatures` | `Property.ExteriorFeatures` | string / string[] | 省略 |
| `ampProperty.FoundationDetails` | `Property.FoundationDetails` | string / string[] | 省略 |
| `ampProperty.InteriorFeatures` | `Property.InteriorFeatures` | string / string[] | 省略 |
| `ampProperty.LotDepth` | `Property.LotDepth` | number | `0.0` |
| `ampProperty.LotShape` | `Property.LotShape` | string / string[] | 省略 |
| `ampProperty.LotSizeArea` | `Property.LotSizeArea` | number | 省略 |
| `ampProperty.LotWidth` | `Property.LotWidth` | number | 省略 |
| `ampProperty.OccupantType` | `Property.OccupantType` | string / string[] | `"Owner"` |
| `ampProperty.PossessionType` | `Property.PossessionType` | string / string[] | 省略 |
| `ampProperty.PossessionDate` | `Property.PossessionDate` | YYYY-MM-DD | `"2027-01-29"` |
| `ampProperty.PossessionDetails` | `Property.PossessionDetails` | string | 省略 |
| `ampProperty.LinkYN` | `Property.LinkYN` | boolean | `false` |
| `ampProperty.RoomsTotal` | `Property.RoomsTotal` | integer | `4` |
| `ampProperty.Roof` | `Property.Roof` | string / string[] | `["Metal"]` |
| `ampProperty.RetailArea` | `Property.RetailArea` | number | 省略 |
| `ampProperty.BalconyType` | `Property.BalconyType` | string / string[] | 省略 |
| `ampProperty.RentIncludes` | `Property.RentIncludes` | string / string[] | 省略 |
| `ampProperty.AccessToProperty` | `Property.AccessToProperty` | string / string[] | 省略 |
| `ampProperty.LotIrregularities` | `Property.LotIrregularities` | string | 省略 |
| `ampProperty.LotSizeDimensions` | `Property.LotSizeDimensions` | string | 省略 |
| `ampProperty.LotSizeRangeAcres` | `Property.LotSizeRangeAcres` | string / string[] | 省略 |
| `ampProperty.LotSizeUnits` | `Property.LotSizeUnits` | string / string[] | 省略 |

## 房间明细

存于 `property_rooms`：`room_key`、`room_type`、`room_status` 为独立列，其他明细在 `attributes`。按同一来源及房源关联，仅返回 Active 房间，按 Order、RoomKey 排序。下表以 Order=1 的房间为例。

| API 路径 | AMP 原始字段 | 展示类型 | 示例 API 值 |
|---|---|---|---|
| `rooms[].RoomKey` | `PropertyRooms.RoomKey` | string | `"fixture-room-1"` |
| `rooms[].Order` | `PropertyRooms.Order` | integer | `1` |
| `rooms[].RoomType` | `PropertyRooms.RoomType` | string | `"Living Room"` |
| `rooms[].RoomStatus` | `PropertyRooms.RoomStatus` | string | `"Active"` |
| `rooms[].RoomLevel` | `PropertyRooms.RoomLevel` | string | `"Main"` |
| `rooms[].RoomDimensions` | `PropertyRooms.RoomDimensions` | string | `"4.2 x 3.5"` |
| `rooms[].RoomDescription` | `PropertyRooms.RoomDescription` | string | `"Synthetic room description."` |
| `rooms[].RoomLength` | `PropertyRooms.RoomLength` | number | `4.2` |
| `rooms[].RoomWidth` | `PropertyRooms.RoomWidth` | number | `3.5` |
| `rooms[].RoomHeight` | `PropertyRooms.RoomHeight` | number | 省略 |
| `rooms[].RoomLengthWidthUnits` | `PropertyRooms.RoomLengthWidthUnits` | string | `"Meters"` |
| `rooms[].RoomLengthWidthSource` | `PropertyRooms.RoomLengthWidthSource` | string | 省略 |
| `rooms[].RoomArea` | `PropertyRooms.RoomArea` | number | `14.7` |
| `rooms[].RoomAreaUnits` | `PropertyRooms.RoomAreaUnits` | string | `"Square Meters"` |
| `rooms[].RoomAreaSource` | `PropertyRooms.RoomAreaSource` | string | 省略 |
| `rooms[].RoomFeatures` | `PropertyRooms.RoomFeatures` | string / string[] | `["Hardwood Floor"]` |
| `rooms[].RoomFeature1` | `PropertyRooms.RoomFeature1` | string / string[] | 省略 |
| `rooms[].RoomFeature2` | `PropertyRooms.RoomFeature2` | string / string[] | 省略 |
| `rooms[].RoomFeature3` | `PropertyRooms.RoomFeature3` | string / string[] | 省略 |
| `rooms[].RoomLengthCm` | `PropertyRooms.RoomLengthCm` | integer | 省略 |
| `rooms[].RoomLengthIn` | `PropertyRooms.RoomLengthIn` | integer | 省略 |
| `rooms[].RoomWidthCm` | `PropertyRooms.RoomWidthCm` | integer | 省略 |
| `rooms[].RoomWidthIn` | `PropertyRooms.RoomWidthIn` | integer | 省略 |
| `rooms[].RoomHeightCm` | `PropertyRooms.RoomHeightCm` | integer | 省略 |
| `rooms[].RoomHeightIn` | `PropertyRooms.RoomHeightIn` | integer | 省略 |

## 实际测试库抽查

2026-12-05 在重启前的 5011（旧版 45 项）读取三套公开物业。`fbb8edeb-213c-4f64-ac19-b865fb595e59` 的 `parkingSpaces` 为 1，`1ed4ea70-3de9-4b0a-b44e-56ff76e1cb5b` 为 0 且有 3 个房间，`0ec14041-aa14-4dd1-b009-1a204438b60f` 为 null。三套 `location` 都为 null，响应均没有 `ampState`、`ampValue`。这不是新版新增属性的线上验收。

## 在 5011 验证

在已启动新版 5011 的情况下，用另一个终端运行：

```sh
./deploy/run_python_test.sh scripts/record_listing_details.py > ~/youju-listing-detail-audit.json
```

报告保留完整匿名 HTTP 响应和逐字段的 `ampField`、`ampState`、`ampValue`、`apiValue`、`comparison`；分别选择出售成交、出租成交、成交价空、有效房间、锁定案例。没有该类房源时标记 `no-sample`。`absent` 区别于 `null`；`zero`、`empty` 保留原值。未授权的备注只记录状态。锁定案例不读取源快照。该报告只留在本机，不打入前端交接包。

从旧版更新时，在 Ubuntu 项目目录执行 `./deploy/run_alembic_test.sh upgrade head && ./restart_test_api_lan.sh`。`0005_listing_offices` 会从当前已关联的 Property 快照回填挂牌办公室关系；物业详情同样直接读取已保存的快照，不必重新下载物业、房间或图片。仅在需要刷新房间来源数据时运行 `./deploy/run_sample_sync.sh scripts/refresh_sample_details.py --rooms-only`。

用搜索返回的真实房源 `id` 请求详情，检查 `ampProperty` 和 `rooms`；不要请求示例 JSON 的合成 ID。DBeaver 核对 Property 时，使用 `listings.normalized_payload->>'propertySnapshot' = provider_raw_records.checksum_sha256`，且来源、`listing_id`、`external_key`、资源名 `Property` 要匹配。不要随手选一条历史快照比较。房间表是 `property_rooms`，用同一 `listing_id`、`source_id` 和 `listing_key` 核对。
