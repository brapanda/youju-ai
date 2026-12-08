# 单行卡片及更多页比例调整（2026-12-06）

本次只调整卡片展示；不更改API、字段映射或真实数据。首页保持文字在图片下方，更多页保持文字在图片渐变蒙版上。

- 窄推荐卡位置行只显示City和PostalCode，不显示CityRegion。宽列表/更多卡片保留实际地区。
- 价格、日期、地址、位置、房间数量、属性、公司及编号全部限制为单行，不换行、不用省略号截断；按可用宽度等比缩小。Text仍保留完整内容和语义。
- 更多页卡片改为宽:高=4:3。蒙版实体只占下半部50%，上半部没有额外渐变着色。
- 更多页顺序：价格/日期、地址、城市邮编地区、属性与数量同行、公司编号。属性在左，卧室/卫生间/停车在右；基础字号16、图标20，组合超过一行时整行同步缩小。
- 图标使用ColorScheme.primary，继承浅色/深色主题。
- 多字体/窄屏下，整个信息块也会缩小以保持在下半部；不向上扩展蒙版、不裁掉字段。

修改文件：

- lib/features/market/listing_card_content.dart：公共单行缩放文本、价格/日期/地址/来源、位置行显示开关。
- lib/features/market/market_page.dart：数量同行、系统色图标、更多页布局、4:3比例和半高蒙版。
- test/recommendation_card_order_test.dart：适配更多页属性/数量共同行及浮点坐标容差。
- test/card_single_line_layout_test.dart：新增12组宽度220/320/600、字号1.0/1.8和两种卡片布局检查，覆盖长地址、长公司名、0值/拼接继承、文字边界及蒙版高度。

验证：Flutter全量95通过、1默认网络测试跳过；静态检查No issues found；git diff --check无空白错误。日志 build/card-fit-suite.log、build/card-fit-analyze.log。

上一轮浏览器已核对窄推荐卡位置行和单行效果。继续此任务时浏览器工具报告 Local browser access is unavailable for this chat，因此新版更多页未完成本轮实际网页截图复核；上述尺寸和边界结论来自Flutter布局测试，不冒充网页/真机验收。

当前分支codex/youju-api-integration保留，未commit/push。API仍只来自契约1.5。很长文本在很窄卡片上字号会相应变小，这是按本次“每行不换行”的要求处理。


## 后续修正：日期贴右及位置单行

- CardSingleLine增加对齐参数；价格行的日期/天数使用填满右侧区域的Expanded和右对齐，解决原来落在中部的问题。
- 日期基础字号从11提高到窄卡14、更多卡16；长日期仍按右侧可用宽度缩放，保持单行。
- 紧凑横向卡片在日期区域和收藏按钮之间保留8像素；推荐卡收藏位于照片中，更多卡收藏位于上半图面，与下半信息块分离。
- 更多页明确保留City · PostalCode · CityRegion，由一个单行缩放组件呈现；窄推荐卡继续省略CityRegion。
- 本次修改：lib/features/market/listing_card_content.dart、lib/features/market/market_page.dart、test/card_single_line_layout_test.dart及本文。
- 验证：99个测试通过、1默认网络测试跳过；静态检查No issues found。增加Active/Sold长日期在320/600宽度及1.8倍字号下的贴右与收藏间距检查；原12组窄卡/更多卡测试增加日期右边界及三字段位置行断言。日志build/card-date-suite.log、build/card-date-analyze.log。
- 本地预览已热重启。浏览器控制仍不可用，本轮未新增网页截图验收，不将布局测试冒充截图验证。未改API、未commit/push。

最新比例修正：用户明确指定更多页整张卡片宽:高=4:3，采用 height=width*3/4；300宽对应225高，400宽对应300高。半高蒙版、日期贴右和文字自适应保留。

模块化更新：卡片实现已迁至lib/widgets/property_cards/，原页面只保留兼容导出；规则集中property_card_data.dart，布局不变。地图也统一复用紧凑卡；价格/地址间距2px。参见 PROPERTY_CARD_MODULES.md。
