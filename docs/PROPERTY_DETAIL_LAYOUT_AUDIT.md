# 详情布局、土地和搜索验收（2026-12-05）

## 本轮修改

- contracts/openapi.yaml：从后端既有交接地址 http://10.0.0.82:8123/youju-codex-handoff.zip 同步1.2.0-draft，文件SHA-256为BAEE3426D0EA9A665484AAA050895C46F88E61BE01B6C7A9A25B3149BD9DB2D1。没有自行增加端点或字段。
- lib/data/api_contract.g.dart：由契约重新生成，新增32个AMP详情字段白名单。
- lib/data/repository.dart：接入已声明RentIncludes，不混用AssociationFeeIncludes。
- lib/features/property/detail_data.dart：土地分组、建筑/其他新字段、入住与居住信息、GarageParkingSpaces。0与false保留，无值字段与全空分组隐藏。不推算面积或单位。
- lib/features/property/property_detail.dart：基本指标框上下各16px；选中Tab17/未选中15；基本指标值18、标签12且值可缩放；宽屏两列较大字体，窄屏左标签右值、自然换行；房间表及描述区统一GlassPanel。
- lib/features/property/rent_includes.dart、lib/core/app_language.dart：中英繁字段名与常见枚举/房间/特色/公用设施字典；未知值保留原文。地址、公司名、Inclusions及PublicRemarks自由文本不作硬编码翻译。
- lib/features/market/market_page.dart：地址/社区和ListingId两种入口、搜索提交按钮、清楚提示结果位置与筛选仍有效。ListingId由于接口不支持而禁用，避免伪装成零房源。
- test/property_detail_responsive_test.dart（新增）、test/property_detail_v11_test.dart、test/widget_test.dart：契约新字段、窄屏左右布局、字体放大、统一容器及搜索入口测试。
- docs/api-evidence/2026-12-05/layout-audit：真实请求和响应证据。

## 土地真实数据

GET http://10.0.0.82:5011/v1/listings/71bbf920-8834-483b-8e82-28978657820a

该房源N13836326返回LotWidth=13.12、LotDepth=79.95、LotSizeUnits=Feet、LotSizeArea未返回。页面展示土地宽度、进深及源单位，不用宽x深伪造总面积。旧前端契约1.1没有这些字段，因此白名单原先过滤了它们。

## 搜索当前能力

POST http://10.0.0.82:5011/v1/listings/search

相同filters条件：transaction=sale、statuses=[Active,Sold,Delisted]、sort=priceAsc。
- query=Major Mackenzie：返回10项。
- query=N13836326：返回0项，但上面详情明确返回ListingId=N13836326。

query通用地址检索可用；ListingId当前不支持。契约里的selection.kind=ids对应listing.id不透明ID，不可拿AMP的ListingId/MLS编号替代。前端不会抓取所有搜索页逐一请求详情模拟全库编号搜索。

## 给后端的实施提示词

请基于唯一contracts/openapi.yaml补充并确认ListingFilters.query的匹配语义：支持公开房源地址、社区及ampProperty.ListingId（MLS编号），编号去除两端空白、忽略大小写并优先精确匹配；如不沿用query而增加独立字段，先确认字段名/类型/互斥规则并更新契约。保持transaction/status/category/区域等筛选语义明确，不静默忽略；访问权限仍决定返回PublicListing或LockedListing，不因编号搜索绕过权限。区分listing.id和来源ListingId。提供N13836326在sale+Sold的真实成功请求、Active筛选下预期行为、错误/无匹配/受限响应及分页测试。发布契约与可用样本后前端再启用ListingId入口，不能把零匹配当已实现。

## 验证及限制

完整Flutter test：60通过，1项默认联网测试跳过。新增320简中、390繁中（1.35倍字）、760英文（1.2倍字）布局检查均通过。静态检查无问题。

PublicRemarks的原文/AI摘要及翻译服务仍需后端契约；目前仅补本地UI和结构化枚举字典，不把机器翻译原文冒充已接入。未知专业词保留源值，可继续按真实数据增补。未做真机验收，旧分支未切换或重写。
