# 房源卡片模块与页面接入

## 唯一公共入口

`lib/widgets/property_cards/property_cards.dart`。

共享卡片库不导入ui.dart、MarketPage或市场页面实现。页面只选择布局并提供Property、AppState和onOpen，不重新解释字段。

| 模块 | 职责 |
|---|---|
| property_card_data.dart | PropertyCardData、成交/挂牌价格选择、日期规则、位置/来源、卧室和停车字符格式、属性标签集合 |
| property_card_fields.dart | 单行缩放、日期右对齐、价格、地址、位置、数量图标、属性与来源字段；推荐和更多的字段排版 |
| property_card_components.dart | 图片/坏图占位、收藏按钮及watchlist动作、受限房源隐私占位 |
| recommendation_card.dart | SmallPropertyCard、PropertyCarousel；兼容PropertyCard入口 |
| image_card.dart | LargePropertyCard，保持整张卡片4:3、文字在图片下半渐变上、蒙版不超过50% |
| compact_card.dart | PropertyTableRow/PropertyTable，左侧图片撑满高度、右侧文字 |

`lib/data/property_details.dart`集中保存复用的详情领域值与空值/0/单位处理。原`features/property/detail_data.dart`改成兼容导出，不保留第二份实现。

## 各页面使用同一模块

- 市场推荐/配置轮播/瀑布：SmallPropertyCard，文字在图片下方。
- 更多房源：LargePropertyCard，保留图面渐变排版。
- 搜索、附近、已售、收藏、Agent及Generative UI房源列表：PropertyTable/PropertyTableRow。
- 地图聚合拖动列表：MapPropertyResults → PropertyTable → PropertyTableRow。
- 地图单点选中卡片：MapSelectedPropertyCard → PropertyTableRow。
- 学校卡片仍属学校模块，不把学校错误替换成物业卡片。

地图仅负责选择、排序和详情跳转；点击列表先关闭聚合弹层再执行原有onOpen。收藏仍走同一watchlist弹层；受限房源仍只展示通用占位，不暴露地址、图片或成交字段。

## 布局与行为保证

- 首页图下、更多图上、紧凑左图右文三种结构保留。
- 新模块沿用4:3、半高蒙版、单行缩放、窄推荐卡隐藏CityRegion、日期右对齐、主题图标色，以及卧室4+2/停车3(1+2)格式。
- 紧凑卡片改为“价格+地址”两行独立列，收藏按钮在其右侧；价格与地址固定2px间距，不再被32px收藏按钮撑高价格行。
- 公司后跟裸MLS编号；价/地/数量等字段只有一份实现和一套规则。
- 旧ui.dart、market_page.dart公共名称保留兼容导出；旧listing_card_content.dart为薄导出层。新代码直接导入公共入口。
- 未增加HTTP调用，未改API契约或真实数据规则。OpenAPI SHA256仍为547c242419151b3d73c7e723fe9f065420ea8630e134a1091f2a6a0bae687ee9。

## 变更文件

新增lib/widgets/property_cards/下7个模块、lib/data/property_details.dart、lib/features/map/map_property_cards.dart、test/map_shared_property_cards_test.dart及本文。

调整lib/ui.dart、lib/features/market/market_page.dart、listing_card_content.dart、market_recommendations.dart、recommendation_list.dart；lib/features/map/property_map.dart；Agent和Generative UI的卡片导入；lib/features/property/detail_data.dart兼容导出。三个原测试文件只清理旧导入。

## 验证

Flutter全量104通过、1默认网络测试跳过；静态检查No issues found；diff空白检查通过。日志build/modular-suite-final.log、build/modular-analyze-final.log。

新增5项地图/间距测试：真实PropertyMap列表入口复用紧凑卡并关闭弹层回调、选中卡收藏并变红、锁定卡不泄露敏感值、字号1.0/1.8下价格地址间距2px且收藏不遮挡。原卡片尺寸/日期贴右/0值/成交价/单行及半高蒙版等回归保持通过。

预览已热重启。当前浏览器控制工具不可用，未完成本轮网页截图和真实移动端Google Maps SDK手势验收；上述地图流程指Flutter测试中的地图列表入口和选中卡组件，不冒充真机marker点击验证。

保持当前codex/youju-api-integration分支及工作区原有修改，未commit/push。
