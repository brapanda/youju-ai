# 物业详情 1.1 接入与未完成项（2026-12-05）

## 已实现

从用户此前提供的交接服务 `http://10.0.0.82:8123/youju-codex-handoff.zip` 获取最新版。读取 CODEX_HANDOFF.md、LISTING_DETAIL_FIELDS.md 及唯一契约，将仓库 contracts/openapi.yaml 同步为包内 1.1.0-draft 原文件，并重新生成 api_contract.g.dart。没有自行增加服务端字段、状态枚举或URL。测试端口5011，未使用生产5010。

- 打开详情单独请求 getListing；新增 ampProperty / rooms 仅存于公开详情，不回填搜索卡片。locked 仍只解析id/access。
- Sold且ClosePrice有值：左侧Sold/Leased（rent+Sold），原挂牌价缩小并划线，后面显示成交价格；没有成交价保留原价格。金额沿用实际币种，无币种不猜CAD。
- 右侧ListingId与复制；与路径opaque id严格区分，不能用opaque id冒充ListingId。
- 地址复制包含真实地址、City及PostalCode；点击地址导航。下行City/PostalCode和可点击CityRegion，点击社区滚至下方位置。
- 指标按指定优先级选最多4个已知值：卧室、卫生间、车库、停车、厨房、管理费、居住面积范围、税额/税年、ListingId、类型。空和not provided不显示，0保留。卧室有两个分量时4+2，不制造缺失分量；停车与车库独立，不使用GarageType冒充数量。
- Overview和Property分类只展示发布且有值的资料。基本资料、物业资料、室内、冷暖、建筑、其他按组展示；无资料组不出现。移除Listing、Location&source标签，增加Rooms。
- Rooms按楼层分组表格，m/ft切换；仅显式已知单位可转换。未知单位保留原数值或原尺寸，不猜面积/单位，不由房间名猜楼层。
- PublicRemarks优先原文；为空时可回退已公开description。两者均空则整个区块隐藏。原文默认；摘要、翻译尚无契约服务，按钮不可调用，不伪造成功。
- Rent includes图标组件已实现；空、只有None时隐藏，None不显示，实际包含项点亮。**真实API映射未实现**：1.1未发布RentIncludes，不将AssociationFeeIncludes替代。
- Location显示真实City、CityRegion、CrossStreet、Directions。Directions是路线说明，不冒充房屋朝向。
- 有root location坐标时提供附近成交(sale/Sold)、附近出租(rent/Active)、完整地图按钮，传坐标及5km默认半径等结构化Query，并实际切换到地图页。缺坐标时不制造坐标或显示不能工作的附近搜索。
- 原生Google地图启用且有坐标时提供不可拖动地图预览和物业marker；社区polygon绘制入口已预留，边界未提供时不画虚构形状。当前不是后端静态图URL服务。
- 导航：iOS检测Apple Maps、Google Maps，Android检测Google Maps/系统地图；单项直接打开，多项选择，无原生处理程序时Google网页版回退。Web不能检测手机已安装软件。平台导航尚未真机验收。

## 本次修改文件

- contracts/openapi.yaml；lib/data/api_contract.g.dart：同步交接契约与生成元数据。
- lib/core/catalog.dart；lib/data/repository.dart：公开详情扩展，按契约白名单保留字段。
- lib/features/property/property_detail.dart：重排详情与各交互、原生地图预览。
- lib/features/property/detail_data.dart：可见值、金额、字段分组、在市天数、房间单位转换。
- lib/features/property/property_navigation.dart：平台导航检测与选择。
- lib/features/property/rent_includes.dart：租赁包含项展示组件（未接API）。
- lib/ui.dart；lib/features/market/market_page.dart、market_recommendations.dart、recommendation_list.dart：传递结构化地图条件，返回主地图页。
- lib/core/app_language.dart：新增简体/英文/繁体标签。
- android/app/src/main/AndroidManifest.xml；ios/Runner/Info.plist：导航URL schemes查询声明。
- test/widget_test.dart、listing_detail_acceptance_test.dart：同步新产品展示规则；test/property_detail_v11_test.dart：新增复杂值、复制、换算、地图Query和租赁包含项测试。
- 本文与 docs/api-evidence/2026-12-05/*.response.json：真实网络证据。

## 尚未实现/需后端确认

| 需求 | 1.1契约情况 | 当前行为 |
|---|---|---|
| GarageParkingSpaces、ParkingUnderground | 无键 | 不读取猜测键；车库root garageSpaces有值可展示，但不可宣称已接入指定新字段 |
| RetailArea | 无键 | 不展示该项 |
| PossessionDate / PossessionType、OccupantType | 无键 | 不猜入住时间或占用情况 |
| RoomsTotal、Kitchen总数 | 无键；只有KitchensAboveGrade | 只展示明确地上厨房源值，不汇总房间数组来假装RoomsTotal |
| LinkYN、ExteriorFeatures、BalconyType、Roof、InteriorFeatures、FoundationDetails、房屋朝向 | 无对应键 | 不把ConstructionMaterials或Directions代替这些数据 |
| LotWidth/Depth/Shape/Area、Irregularities、Dimensions、RangeAcres、Units、Zoning | 无键 | 土地组隐藏，不猜单位或面积 |
| Sewer、Shoreline/Allowance/Exposure、Topography、Waterfrontage/Features/WaterView | 无对应键 | 其他组仅展示已公开View |
| RentIncludes | 无键 | 组件已设计，真实房源整个区块隐藏，待映射 |
| 摘要、翻译数据库优先查询、缓存未命中再AI生成 | 没有契约操作或返回schema | 未调用数据库、AI或收费服务；不能完成成功流程 |
| 社区bounds | 尚未提供与CityRegion关联的边界 | 不画边界；domain polygon入口就绪 |
| 网页地图、Google Key、真机导航识别 | 网页底图尚未接入；无本次设备 | 网页不能验收手机已安装应用；原生需Key和真机 |

TaxAnnualAmount/TaxYear、ClosePrice、ListingId、City/CityRegion、PostalCode均按契约大小写读取；用户提到TaxAnnualYear时对应已发布字段TaxYear。Listing status契约仍仅Active/Sold/Delisted，不新增Leased枚举，rent+Sold显示Leased。

## 给后端的接续说明

请先在唯一contracts/openapi.yaml确认并发布上述缺失字段的准确大小写、类型、nullable、授权、来源、单位和租售适用范围，再返回真实JSON与至少一套有值样本。不要只证明内部数据库有数据。GarageParkingSpaces、ParkingTotal和ParkingSpaces需明确独立口径；面积与土地字段必须声明单位。RentIncludes需与AssociationFeeIncludes区分。房屋朝向与路线说明Directions需区分。

摘要/翻译请提供契约化服务：按房源公开权限验证后，先查询数据库缓存，使用原文版本/内容哈希、目标语言及摘要版本区分缓存；命中直接返回，未命中再在后端调用AI并持久化。明确pending/ready/error、原文版本、来源与更新时间、重试/并发去重和是否涉及Credit。不要让前端直接访问数据库或把密钥放客户端；费用与Credit未确认前不得自行扣费。端点和schema待确认，前端不预先猜URL。

## 真实网络验收

3条详情完整响应保存在docs/api-evidence/2026-12-05。
- 134 Frederick Wilson Avenue：ListingId N14130864，City Markham，rooms=10，ClosePrice=null，PublicRemarks=null，location=null。
- 5247 Major Mackenzie Drive：ListingId N13836326，挂牌699000 CAD，ClosePrice=735900，City Markham，rooms=8；网页验证成交价和划线原价、Berczy社区。
- 12-13 90 Nolan Court：rent/Active，ListingId N13099392，City Markham，rooms=[]，PublicRemarks=null，location=null。空房间/描述区隐藏。

API样本坐标为空，因此真实样本上不展示附近搜索/地图预览；Query传递用自动化测试的明确合成坐标验收，没有将合成坐标放进真实房源。

## 导航实现参考

官方Google Maps URL：https://developers.google.com/maps/documentation/urls/get-started
Google iOS URL scheme：https://developers.google.com/maps/documentation/urls/ios-urlscheme
Apple Map Links：https://developer.apple.com/library/archive/featuredarticles/iPhoneURLScheme_Reference/Articles/MapLinks.html
## 验证结果

- Flutter analyze：No issues found。
- 完整flutter test：50通过，1项默认联网测试跳过。
- 显式联网详情验收：3通过（真实JSON获取后经过页面GET链路验收）。
- 新交互测试覆盖：成交金额、原价划线、ListingId/地址复制、4+2与0、未知值隐藏、申明字段白名单、房间m/ft转换、社区滚动定位、附近成交/出租Query、RentIncludes的None-only隐藏与图标点亮。
- Android/iOS导航配置XML解析通过；没有真机，不声称已验证已安装导航程序识别或原生地图渲染。
- 网页真实打开已售N13836326，确认699000挂牌/735900成交、Markham/邮编/Berczy与8间房间表格。
- 该已售样本房间数值没有单位，网页保留原值并提示，不能强行当米转换。134 Frederick Wilson Avenue的部分房间显式为Meters，可转换；未声明单位的房间仍保留原值。

## 房间表简化（2026-12-05）

本次仅修改：lib/features/property/property_detail.dart、detail_data.dart、lib/core/app_language.dart、test/property_detail_v11_test.dart，以及本说明。

- 统一为一张Table，房间/尺寸/特色表头仅在顶部出现一次；楼层改为细色条；统一列宽、减少行间距；窄屏整张表左右滚动，空数据列隐藏。
- 米/英尺按钮不再静默禁用：无任何可确认单位时不选中任一单位，点击明确提示该房源未提供尺寸单位，暂不能换算；原尺寸保持原值。有单位时正常切换；混合数据仅转换已知单位的房间。
- 可从契约已声明的RoomLengthCm/RoomWidthCm或RoomLengthIn/RoomWidthIn成对取得明确单位数据。不能以单个厘米字段搭配未知单位宽度。
- 最新实测N13836326的8间房间：RoomLengthWidthUnits、长度宽度Cm/In字段全部null，因此目前不能真实转换这套房源；后端需补原始单位或明确单位的成对尺寸。未改契约、未假定米。
- 验证：Flutter analyze无问题；6项详情相关测试通过，覆盖统一表头、缺单位点击反馈、已知米/英尺/厘米/英寸换算及既有交互。网页真实核对单表头与楼层条，预览已更新。

## 详情头部与分享调整（2026-12-05）

本轮修改文件：
- lib/features/property/property_detail.dart：地址复制图标紧随文字；成交状态/原价18、成交金额24，缩小比例差；ListingId移到城市下方属性标签行右侧，保留复制；城市邮编14、社区按钮13并缩减按钮高度。Inclusions最后且独占整行。
- lib/features/property/detail_data.dart：室内信息Inclusions末尾；Overview停车汇总使用真实garageSpaces、AMP ParkingSpaces（缺失回退详情parkingSpaces）及ParkingTotal，显示Garage 1 + Parking 2 (Total 3)。缺少分项省略，0保留，不反推车库。
- lib/features/property/property_share.dart（新增）：分享面板、公开房源摘要、复制、系统分享。锁定对象不输出敏感字段；无契约公开分享链接，不拼接测试/API URL。
- lib/core/app_language.dart：分享相关中英繁文案与总数字段。
- pubspec.yaml、pubspec.lock：增加share_plus 13.3.1及其解析依赖。
- test/property_share_test.dart（新增）：停车0/缺失、Inclusions顺序、锁定分享过滤、摘要复制、系统分享参数和iPad锚点。
- docs/PROPERTY_DETAIL_V11.md：本说明。

验证：完整Flutter test 55通过、1项默认联网测试跳过。390px宽度测试覆盖详情复制、标签、分享面板，系统分享调用使用模拟通道，未实际向任何联系人发送内容。网页以实际API房源N13836326验证：原价$699,000.00划线、成交$735,900、紧随地址的复制、城市/社区比例、属性行编号及分享摘要均正常。Flutter analyze最终结果见交付。

尚未实现/待配置：微信小程序卡片需要已绑定的微信开放平台移动应用、小程序原始ID与真实详情路径，当前入口禁用并注明未开通；没有构造AppID或小程序路径。手机分享可用应用由操作系统与已安装应用决定，不保证固定应用清单，尚无真机实测。当前分享内容为文字摘要；API没有公开房源分享链接。网页支持受浏览器Web Share能力限制，可以复制摘要。

系统分享实现参考：https://pub.dev/packages/share_plus 、https://pub.dev/documentation/share_plus/latest/share_plus/ShareParams-class.html 。

最终静态检查：Flutter analyze — No issues found（本轮完成后）。

### 地址与间距补充（2026-12-05）

本次修改property_detail.dart、property_navigation.dart、property_detail_v11_test.dart及本说明。压缩分享按钮占位到32px、价格与地址间距由8降到2px；地址复制仍采用地址+City+邮编，导航改为优先同一完整地址（即使房源有坐标），无地址才回退坐标。6项详情测试通过，含带坐标房源导航仍传City的断言；Flutter analyze无问题。
