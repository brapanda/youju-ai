# 上轮需求复核与推荐卡片修正（2026-12-06）

> 数据更新：Handoff (3) 已发布1.5并完成八个摘要字段接入，成交/日期/地区/分层卧室字段的旧契约阻塞已解除，见 HANDOFF3_INTEGRATION.md；以下是此前审计记录。

> 卡片布局部分已被用户后续明确纠正，以 MARKET_CARD_LAYOUT_2026-12-06.md 为准：只有首页信息放图外，更多页仍用图片渐变蒙版。

本次按上一轮“卡片/停车/Rooms/图片浏览 + Generative UI”要求复核当前代码，并兼顾此前相关详情页要求。依据是当前代码、contracts/openapi.yaml 1.3、本地保存的真实响应、自动测试及浏览器；未重新声称后端服务已新增字段。

之前“18种组件已完成”只代表注册/Mock渲染，并不代表正式AI对话或全部交互已上线。下表区分代码已完成、部分完成、未完成和未验收。

## 本次已经修正：推荐卡片

市场小卡、配置轮播和“更多”大卡共用图片+文字布局。图片只保留照片/收藏；价格、状态/产权/类型标签均在图外。

文字顺序固定为：

1. 挂牌价/真实成交价与真实日期（已有契约数据时）
2. 地址
3. City · PostalCode · CityRegion（有值才出现）
4. Bedrooms / Bathrooms / Parking 图标信息
5. OfficeName 与房源编号（不加 ListingID 字样）
6. 独立补充标签行：status、category、propertyType，避免插入上述信息序列中

搜索、已售和附近紧凑卡片也调整为位置→数量→来源/编号，不再把公司及编号塞在房间数量前。编号前缀统一移除。

注意：字段没有返回，无法通过布局修正变出该字段。列表的成交/日期/邮编和CityRegion缺口仍见下表，不能把本次UI修正描述成后端数据已齐全。

## 房源功能复核

| 要求 | 当前情况 | 剩余工作 |
| --- | --- | --- |
| 推荐卡价格、标签不放照片上，信息顺序一致 | 本次已修正，包括更多大卡；此前只改了小卡且次序仍错 | 无，后续按此共享布局修改 |
| status 取代 Active 文案 | 已由 status+transaction 得出在售/在租/已售/已租/退市；英文 For sale/For lease | 若要求展示原始 status 而非语义文案，仍需明确；没有硬编码 Active 标签 |
| 所有卡片补充成交价、成交日、挂牌日及位置 | 部分完成：有数据时的格式/划线/日期规则存在；当前本地契约列表仍无 ClosePrice/CloseDate/ListingContractDate/PostalCode/CityRegion | 后端先在唯一契约发布摘要字段；前端再对齐。已有 municipality/community 名称可显示，但实际样例为空 |
| MLS和OfficeName | 已接入契约1.3 listingId、officeName；本次移除编号前缀 | 部分对象可能null，按真实空值隐藏 |
| 车库/停车/总数三字段 | 已分开读取：GarageParkingSpaces、ParkingSpaces、ParkingTotal；0保留，不反推未知车库 | 实际GarageParkingSpaces仍大量为空；不是前端临时填数 |
| Overview停车合并单元 | 已合并，并可显示ParkingType1/2/Features | **仍有遗漏**：GarageType有值但GarageParkingSpaces为空时，parkingDetails没有单独显示GarageType；停车类型与数量仅并列，没有更细的关联说明 |
| Bedrooms above+below、空值隐藏、信息分类、土地、ClosePrice/CloseDate | 详情已有对应映射与分组；无值隐藏，0保留 | 只覆盖当前契约允许字段。未发布字段不解析，源数据缺口需后端解决 |
| Rooms统一表头/默认m/切换 | 表头统一，默认选中m；已知单位支持换算 | **未知单位不能换算**，点击会提示并保留原值。需要后端提供单位，或用户明确未知数值就是米 |
| 主图→图片列表→全屏 | 已实现；全屏contain、缩放、左右滑动；统一占位 | 全屏与列表的手机手势还未真机验收 |
| Virtual tour | 当前契约4个HTTP(S)链接字段已接入，非空显示入口，支持多链接选择 | 仅外部应用/浏览器打开；未内嵌媒体播放器；真实外部链接/应用尚未端到端验收 |
| 三语/明暗模式 | 应用有三语切换/字典，主要详情字段已覆盖，继承主题 | **未完成全部本地化**：Generative UI文案、Photos等部分页面及后端英文枚举/文本仍未全面翻译 |
| 描述原文/AI摘要/翻译，优先数据库后AI | 原文、收起/展开及不可用状态存在 | **摘要/翻译获取与数据库缓存流程尚未接入**，不能把按钮UI当成服务完成 |
| RentIncludes | 按实际已有项显示图标与大卡，空/None隐藏，标题在框内 | 源数据All Inclusive只显示实际该值，不展开成未经返回的项目 |
| 收藏夹/新增/多选/冲突名/保存取消 | 本地流程已实现，红心显示已收藏 | **登录后云端同步未完成** |
| 分享 | 系统分享与复制摘要已实现，按钮在收藏旁 | 微信小程序仍禁用；不能保证所有设备系统分享表都有微信/短信，缺原生小程序配置 |
| 地址复制/导航含City | 已实现；iOS检查Apple/Google，Android检查Google或系统geo | 未枚举全部第三方导航App；真机安装检测、跳转尚未验收 |
| Location/静态地图/社区boundary/附近搜索 | 位置字段、坐标与附近条件跳转已有，移动端地图接入代码已有 | **社区boundary未接数据；Web不是Google Maps SDK**；Android/iOS真实key与交互尚未验收 |
| 最新上市/最新成交推荐 | 已有真实API筛选结果和分页入口，混合分类 | **仍按价格排序，未真正按上市/成交时间排序**；当前明确提示等待API支持，不是最新推荐已经完成 |

## Generative UI 复核

| 要求 | 当前情况 | 剩余工作 |
| --- | --- | --- |
| JSON Schema、多组件、有序混排、Registry/Renderer | 基础层已完成，18种类型有注册/参数schema/渲染入口，未知类型安全降级 | 不等于正式Agent已使用该协议 |
| 正式Agent消息不再仅字符串 | **未完成正式接入**。AgentPage仍保存字符串提问、调用repository.ask；ApiRepository.ask抛NOT_CONFIRMED | 先确认正式消息/Agent API契约，再调整repository、消息模型与对话页面 |
| 文字/多个图表/地图/卡片/计算器/问题推荐Mock | 已有显式Development Mock页面，debug入口；18组件均可渲染 | 演示问题点击仅提示，不会生成新的真实AI回复 |
| FL Chart图表、多系列、多颜色、图例 | 折线/柱/饼/散点/面积用FL Chart，内联有图例；heatmap为Flutter网格适配 | heatmap不是FL Chart原生组件；仍是基础强度网格 |
| 图表点击、Tooltip、全屏 | 基础交互已实现 | **全屏只展示图体，没有保留图例**；尚无业务钻取、系列开关，不能称为完整分析交互 |
| 金额/百分比/面积/日期格式化 | 共用格式函数和部分Tooltip/指标卡已实现 | **没有完整格式元数据**：金额固定$，面积固定m²；X/Y轴不能分别配置日期/单位/币种，表格也没有按列格式化schema |
| 数据表横滚/排序 | 已实现，数值按数值排序 | 缺少列类型/单位/格式配置，长表分页/虚拟化未实现（原要求未明确分页） |
| 房源卡收藏/详情/地图 | 通过UiHost回调复用现有卡片，有安全的已授权ID解析 | 正式AI房源ID到repository的解析尚未接入；comparison只有地址/价格/卧室/卫生间基础表，缺完整物业比较体验 |
| Google Maps | 复用移动端PropertyMap代码 | Web SDK未接，移动端真机未验收；不能将网页提示视图当成可用Google地图 |
| SSE流与动态插入 | UTF8/SSE解析、schema事件验证、reducer顺序插入/替换/去重/缺口检测已有；Mock确实经此解析 | **没有真实HTTP SSE连接、鉴权、取消、重连/恢复或超时处理**；正式事件端点尚未确认 |
| loading/empty/error/unknown | 渲染分支和Mock样例已实现 | 生产组件请求失败/重试与数据生命周期未接；不是完整服务加载流程 |
| 历史重渲染 | Mock快照可本地保存、重新解析渲染 | **正式Agent历史仍是旧字符串结构；服务器历史、登录同步未接** |
| 可复用独立组件 | 图表/表格/计算器/图片等已有公共Widget，Renderer可带不同宿主复用 | **部分类型仍是Registry里的内联builder**，未全部拆成独立组件文件；尚未在工具/详情全面复用新组件 |
| Light/Dark | 组件使用当前Theme，窄屏两主题测试通过 | 完整三语及设备实测未完成 |
| 安全/协议文档 | 本地Schema、props白名单、action白名单；没有执行AI代码/HTML/JS；contracts内有共享协议 | 历史/snapshot目前做部分信封检查与渲染时组件验证，尚非严格的完整消息Schema校验；上线前需补齐协议版本协商和消息验证 |

## 建议处理顺序

1. 本次已修正卡片展示，不能再用旧渐变大卡绕开共享布局。
2. 后端补齐搜索/推荐摘要日期、成交、位置字段及稳定新旧排序；确认单位和停车来源，避免前端假数据或N+1。
3. 补齐停车已知类型展示、地图boundary、三语与图表全屏/格式细节。
4. 确认正式Generative UI端点/历史/SSE契约，再接入Agent消息模型、真实SSE生命周期、云端历史和收藏同步。
5. Android/iOS真机验收地图、导航、分享、照片手势。

本次只修正推荐卡片及同步的紧凑卡片顺序；其他清单条目仍未改动，不能从此报告推断已全部修复。

## 本次修改与验证

修改 lib/features/market/market_page.dart、lib/features/market/listing_card_content.dart；新增 test/recommendation_card_order_test.dart 和本文。未修改API契约、未新增模拟房源、未改分支、未commit/push。

新增4组小/大卡及字体1.0/1.5的顺序和图片边界回归；完整Flutter测试77通过、1默认网络测试跳过；静态检查无问题。日志 build/card-order-suite.log、build/card-order-analyze.log。浏览器已核对真实API首页的价格、标签、数量、公司/裸编号顺序，位置空值没有伪造。
