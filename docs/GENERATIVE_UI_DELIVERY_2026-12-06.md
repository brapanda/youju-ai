# 2026-12-06 房源卡片修正及 Generative UI 交付

## 本次完成

- 根据用户指定测试主机最新交接包，同步 OpenAPI 1.3.0-draft，重新生成本地定义。只接入已声明字段：列表 listingId/garage/parkingTotal/officeName；详情 ParkingType1/ParkingType2/ParkingFeatures 和四种 VirtualTourURL。
- 市场小卡和配置轮播价格/标签置于图片外；更多大卡保留渐变图面，卧室/卫生间/停车靠右；搜索和紧凑列表同样将图标信息靠右。通用 PropertyCard 复用小卡，避免旧字段布局漂移。
- 所有卡片优先读真实 ParkingTotal，明确区分 GarageParkingSpaces、ParkingSpaces、ParkingTotal。只有实际字段有值才显示，保留0，不反推缺失车库数量。图标总数有三者时显示 total (garage+parking)，没有 total 时保留实际分项而不冒充总数。
- Overview 和物业资料的停车信息归入一个单元，包含已有车库数量/类型、ParkingSpaces、ParkingType1/2、ParkingFeatures、总数。
- 标签由 status + transaction 得出：在售/在租/已售/已租/退市。英文在售改为 For sale，避免翻译成 Active。未收到对异议的进一步解释，沿用用户之前确认的语义状态规则。
- Rooms 默认选中 m；原始单位明确时可 m/ft 换算。尚无用户确认“未知单位数值也按米”，因此未知单位保留原值并提示，避免错误换算。
- 详情点击主图先进入纵向照片列表，再点照片全屏左右浏览、缩放；全屏使用 contain 保留完整图片。真实虚拟看房链接有值时在图片顶部显示按钮，多条可选择后打开外部媒体；空值隐藏。
- 新增18种生成式组件，统一 Registry/Renderer/JSON Schema；组件可从独立宿主复用。五类图表使用 FL Chart（面积为折线填充），热力图为独立网格适配器；支持多系列/图例/点击/Tooltip/全屏、表格排序/横滚、房源动作、地图、图片、交互计算器。
- 提供安全白名单动作、组件参数验证、未知/无效组件降级、loading/empty/error、SSE字节解析/顺序插入/幂等/缺口检测，以及快照历史重渲染。演示持久化与生产历史隔离。
- Debug 模式 Agent 顶部组件图标 → Generative UI · MOCK → Play demo。清晰标注全部为 DEVELOPMENT MOCK，演示没有连接真实 AI 服务。右上历史按钮可恢复已保存的演示快照。

## 真实 API 证据及仍缺少的数据

测试根地址 `http://10.0.0.82:5011`。交接包 `http://10.0.0.82:8123/youju-codex-handoff.zip`；本次仅从包读取 contracts/openapi.yaml，没有探测未授权服务文档路径。

- POST `/v1/listings/search`：请求及响应保存于 `docs/api-evidence/2026-12-06/search-request.json` / `search-response.json`。
- GET `/v1/listings/71bbf920-8834-483b-8e82-28978657820a`：响应保存于同目录 `detail.json`。
- 真实样例 N13836326：列表 parkingTotal=2、parkingSpaces=1、garageSpaces=null；详情 GarageParkingSpaces=null、ParkingFeatures=[Private]、ClosePrice=735900、CloseDate=2026-12-10、ListingContractDate=2026-09-28。
- 列表摘要仍没有 ClosePrice/CloseDate/ListingContractDate/PostalCode/CityRegion；样例 municipality/community 也为空。详情已有 City/CityRegion/PostalCode。卡片的展示代码支持有契约来源的数据，但本次不能声称所有列表已展示这些字段，不能逐卡请求详情规避接口问题。
- 图片列表中的照片内容来自 API 完整 photos[].url；后端若多张文件相似，前端不替换或编造照片。

给后端的具体任务（需先更新并确认唯一 OpenAPI 契约）：

> 请将市场推荐、搜索、地图列表返回的公开摘要补齐页面必要字段，覆盖 MLS编号、经纪公司、挂牌价、成交价、挂牌日期、成交日期、City、PostalCode、CityRegion、GarageParkingSpaces、ParkingSpaces、ParkingTotal。明确每个 JSON 字段名/类型/null语义/AMP来源，所有列表端点保持一致。status=Sold 且 transaction=rent 表示已租；price保留挂牌价，成交价单独返回，不能互相覆盖。停车三字段必须独立，不把车库类型当数量；未知null、实际0，均不得推断。municipality/community有规范字典时返回名称与ID；没有字典但有City/CityRegion时，请契约明确文本来源，不编造ID。对 locked 对象只返回允许的安全摘要；禁止匿名返回敏感成交字段及媒体URL。提供 sale Active、rent Active、sale Sold、rent Sold、Delisted 和 locked 的真实请求/响应验收样例；分页去重、稳定排序，禁止给前端按卡N+1详情请求。先确认 contracts/openapi.yaml 再实现对应字段。

## 新增文件

- contracts/generative-ui.schema.json：消息、18种组件参数及流式事件 Schema。
- contracts/GENERATIVE_UI.md：FastAPI 校验示例、单位/格式语义、SSE、扩展与边界。
- lib/features/generative_ui/protocol.dart：本地 Schema 校验、SSE decoder/reducer。
- lib/features/generative_ui/renderer.dart：注册表、渲染宿主及复用组件。
- lib/features/generative_ui/charts.dart：图表与格式化。
- lib/features/generative_ui/demo_page.dart：隔离的混合消息演示和本地历史。
- test/generative_ui_test.dart：18组件/安全/SSE/计算/停车/窄屏明暗测试。
- docs/api-evidence/2026-12-06/*：真实 API 证据。

## 修改文件

contracts/openapi.yaml、lib/data/api_contract.g.dart、lib/data/repository.dart、lib/core/app_language.dart、lib/ui.dart、lib/features/agent/agent_page.dart、lib/features/market/market_page.dart、lib/features/market/listing_card_content.dart、lib/features/property/detail_data.dart、lib/features/property/property_detail.dart、pubspec.yaml、pubspec.lock；相应旧断言更新在 property_detail_v11_test.dart、property_share_test.dart、watchlist_and_listing_cards_test.dart、widget_test.dart。

## 未完成/未声称支持

- 真实 AI/SSE/历史服务、取消/重连端点、云同步、Credit规则尚未确认。当前提供协议/适配层和Mock演示，不新增猜测的HTTP URL。
- Android/iOS Google Maps、真机键盘/地图及外部媒体应用未做真机验收；Web仍为项目已有地图提示视图，未接Google Maps Web SDK。区域bound仍待后端提供。
- 虚拟看房仅对真实HTTP(S)链接提供受控外部打开，不实现任意HTML嵌入；多媒体内容取决于来源。
- Generative UI演示文案为中英混合，继承主题；没有连接AI翻译或声称完成所有图表数据的多语言翻译。
- 搜索摘要缺少的成交/日期/邮编等字段仍待后端契约发布；不从详情缓存假装摘要已经提供。
- 保留当前分支及工作区原有修改，未commit/push，未重写历史。

## 验证

完整回归 73 项通过、1 项默认网络测试跳过；静态检查 No issues found。最后 contain 照片适配追加 34 项针对性回归全部通过，追加静态检查也通过。日志在 build/gen-verified-analyze.log、build/gen-verified-suite.log、build/photo-analyze.log、build/photo-test.log。浏览器已验证市场新字段、详情真实价格与停车总数、照片列表→全屏、混合消息图表演示；截图保存在本次 visualizations 目录。
