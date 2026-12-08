# 语言与房源详情字段

## 已确认的接口范围

已读取本仓库唯一契约及当前测试后端详情响应。当前字段为：id、access、transaction、price、address、municipality、community、bedrooms、bathrooms、garageSpaces、parkingSpaces、status、propertyType、category、photos、location、source、description。
source支持provider/asOf/referenceUrl；价格支持金额/币种/周期；描述及类型标签支持现有zh/en。

当前未提供面积、地块尺寸、楼龄、地税、产权费用、房间明细、装修/供暖等字段。不能从原型sqft或供应商名称推断这些数据；需要后端先提出并确认契约扩展。本次未改动契约、数据源或后端。

## 详情布局

头部保留图库、价格、地址、四项空间/停车摘要；下方四个分类标签：

- 概览：描述、基本分类。
- 房屋属性：物业类别、类型、卧室、卫生间、车库与停车。
- 交易信息：价格、币种、计价周期、挂牌状态、交易方式、不透明房源ID（不称作MLS编号）。
- 位置与来源：地址、市政、社区、已公开坐标、数据来源、时间及来源链接。

手机单栏，信息面板可用宽度至少500px时双栏；长ID、来源信息单栏换行。未知值不填0，出售不假设租金周期。时间保留原时区，不臆造更新时间。

## 简体、繁体、英文

市场右上角地球图标和工具/收藏里的语言设置，可选择简体中文、繁體中文或English。选择随本机偏好保存；切换不清空历史/收藏。
Flutter标准控件locale同步为zh-Hans、zh-Hant、en。导航、主要页面、筛选、登录、详情与设置标签使用集中词典；无远程翻译调用。
zh/en双语描述、类型和市场模块文案保留原始变体，选择已有版本。地址、人名/来源、用户对话与未知后端错误保持原文；不把原始数据翻译成另一套事实。
契约没有zh-Hant正文，繁体界面使用已有zh原文并标注“原文：簡體中文”；缺失目标语言回退到实际存在的原文。增加后端繁体内容字段需先确认契约。

## 修改与验证

- 新增`lib/core/app_language.dart`：界面词典、统一文本组件、语言菜单及原文选择。
- `lib/main.dart`、`lib/data/app_state.dart`：locale、选择与恢复。
- `lib/core/catalog.dart`、`lib/data/models.dart`、`lib/data/repository.dart`：保留双语字段和现有元数据，不新增wire字段。
- `lib/features/property/property_detail.dart`：分类标签、自适应信息栏、原文标记。
- `lib/ui.dart`、`lib/widgets/glass.dart`和Agent/地图/市场/新闻/登录/诊断界面：共用标签本地化，菜单入口。
- `test/widget_test.dart`：语言菜单、偏好恢复、英文API描述、标签切换和宽屏分栏；现有权限/布局/API测试继续覆盖。

全量35项测试通过（联网测试默认跳过）；随后加强了英文描述与双栏检查，17项页面测试通过。静态检查无问题。Android debug APK更新构建，未安装真机、未验证iOS。
