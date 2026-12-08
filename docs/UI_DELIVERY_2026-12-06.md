# Youju UI 交付与后端缺口（2026-12-06）

## 已完成的界面与交互

- ListingId字号14，详情顶栏按搜索、收藏、分享排列；收藏为红色。房源切换移至底栏并兼容320px英文放大字体。
- 出租包含位于描述之前，标题在卡片内；只展示真实RentIncludes项目，None/空值隐藏，逐项大图标与较大文字。All Inclusive保持源项目，不把它猜成某一组全部费用。
- 收藏支持本地多watchlist、多选、新建、保存/取消；同名忽略大小写比较，自动加(1)、(2)。确认保存之前所有变更是草稿。迁移已有收藏至默认文件夹，保留原有dev/test/API地址隔离。尚未接入登录或云端watchlist API。
- 搜索结果使用紧凑满高左图卡；返回市场正常。网页预览规避当前Flutter Tooltip overlay在分数视口下的断言，保留辅助功能标签；移动端tooltip行为不变。
- 更多页使用随主题变化的Atmosphere与透明Scaffold，信息全部置于照片渐变蒙版上；status/category/property style集中在左上角，去掉底部重复标签。
- 地址按可用宽度和文字缩放自适应字号，最多两行，必要时省略，保证不横向越界；下一行展示接口有值的City/PostalCode/CityRegion。
- 分类横向滚动，英文Browse/House rentals/Condo rentals等简化文字。
- 共用价格组件：有真实ClosePrice时划线挂牌价，次行Sold for/Leased for显示成交价；租售状态由status+transaction共同决定。日期右置，小于30天显示天数；Active以设备本地日历今天减ListingContractDate，Sold以CloseDate减ListingContractDate，达到30天显示相应源日期。缺日期/成交价不编造。
- 停车严格分GarageParkingSpaces（或root garageSpaces）、ParkingSpaces、ParkingTotal。详情基本指标显示total (garage+parking)，分项不完整则仅显示可确认的数；0保留。总数缺失时不制造API总数，仅展示已有分项。Overview单列车库数量、车库类型、其他停车位数量和实际总数。

## 本轮修改文件

lib/core/catalog.dart、lib/core/app_language.dart、lib/data/app_state.dart、lib/main.dart、lib/ui.dart；lib/features/property/detail_data.dart、property_detail.dart、rent_includes.dart、watchlist_sheet.dart（新增）；lib/features/market/market_page.dart、market_recommendations.dart、recommendation_list.dart、listing_card_content.dart（新增）。

test/watchlist_and_listing_cards_test.dart（新增）、test/market_search_and_detail_test.dart、test/widget_test.dart、test/property_share_test.dart；本说明。API契约没有新增字段，生成文件保持契约生成。

## 无法由前端补齐的真实数据

当前唯一契约仍为后端交接的1.2.0-draft。实测POST /v1/listings/search的PublicListing只有id/access/transaction/price/address/municipality/community/bedrooms/bathrooms/garageSpaces/parkingSpaces/status/propertyType/category/photos/location/source，**没有**来源ListingId、OfficeName、ClosePrice、CloseDate、ListingContractDate、PostalCode、ParkingTotal等详情字段。

已有详情的页面/对象可以显示这些真实字段；初始市场、附近、已售推荐和搜索列表仍不能完整展示。前端没有用内部UUID代替ListingId、provider代替OfficeName，也没有为每一张卡额外调用详情来模拟完整列表。明确的数据接入位置是AMP ListingId、ListOfficeName、ClosePrice、CloseDate、ListingContractDate、City、PostalCode、CityRegion、GarageParkingSpaces、GarageType、ParkingSpaces、ParkingTotal。

契约没有ParkingType1、ParkingType2、ParkingFeatures（实际名称/大小写/类型待后端确认），因此Overview没有伪造这些行。GarageType不等同于车库数量；如果只有两个停车类型名称和ParkingSpaces合计，也不能擅自平分每类的数量。

## 可直接交给后端的提示词

请先更新并确认唯一contracts/openapi.yaml，再实现搜索摘要增强。为PublicListing（不是LockedListing）发布可复用的卡片摘要字段，保留来源字段准确名称、类型和nullable：ListingId、ListOfficeName、ClosePrice、CloseDate、ListingContractDate、City、PostalCode、CityRegion、GarageParkingSpaces、GarageType、ParkingSpaces、ParkingTotal。建议复用已经确认的AMP字段定义，并明确最终响应层级，避免新增多套大小写别名。不要用内部listing.id作为ListingId，也不要用source.provider作ListOfficeName。列表与详情必须来自同一授权投影，受限房源仍只返回id/access。

另请确认并发布ParkingType1、ParkingType2和ParkingFeatures的真实字段名/类型/字典、GarageParkingSpaces与ParkingSpaces的口径、ParkingTotal是否为已入库总数、不同类型是否有独立计数字段。无类型分项数量时，前端只展示类型集合与ParkingSpaces合计，不推算分配。

请提供Active sale、Sold sale、Active rent、Sold rent（Leased语义）、Delisted以及全部0/部分null的可访问真实搜索和详情样本；核验ClosePrice不是挂牌价、CloseDate不是下架日期、OfficeName确实是经纪公司、MLS编号与listing.id不同。同步更新交接包及变更说明，提供完整请求响应以便前端确认后接入。分页必须返回不重复游标/房源。

此前ListingId query检索仍未被后端实现；搜索页面统一提交query，不构造未声明筛选字段。请按此前搜索补充说明确认其匹配语义。

## 验证

完整Flutter test 67通过、1项默认联网测试跳过；静态检查无问题。额外覆盖本地文件夹多选/取消/重名/重启恢复、0值停车字段、成交日历天数、320px英文1.35倍字体、紧凑列表到详情链路。真实网页验证Kennedy搜索及返回、N14175996顶栏红色收藏/编号和RentIncludes在描述之前。未做Android/iOS真机验收；小程序卡片、AI摘要/翻译、登录同步仍需既有后端/平台配置。

最终补充：停车/详情定向10项检查通过；字典支持来源枚举大小写匹配；出租包含仅一个项目时使用整行宽度。
