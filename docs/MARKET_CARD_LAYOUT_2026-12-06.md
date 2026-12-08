# 市场卡片最终排版（2026-12-06）

> 后续调整：窄推荐卡隐藏CityRegion、所有文字单行自适应；更多页改为5:4、蒙版仅下半部，属性和数量左右同排。详见 CARD_SINGLE_LINE_LAYOUT_2026-12-06.md。

本文件按用户最新更正替代此前把首页与更多页统一成图外文字的错误实现。

- 首页市场推荐、轮播、已售、附近卡片：信息位于图片外，全部左对齐。
- 点击更多进入的列表：全部信息叠放在图片底部渐变蒙版，保留收藏按钮。
- 两者共用文字字段顺序，不共用照片位置：价格 → 地址 → 小字体 City/PostalCode/Community(CityRegion) → 卧室/卫生间/停车 → 纯文字 status/category/type → OfficeName 后紧跟裸编号。
- 状态/产权/房型不再绘制标签框。
- 首行：Sold 或 Leased 只显示真实 ClosePrice，其他显示挂牌价；未返回 ClosePrice 时显示“成交价未提供”，不把挂牌价冒充成交价。日期继续使用已有真实数据。
- 卧室读取已声明的 BedroomsAboveGrade、BedroomsBelowGrade，拼成 4+2；不做加法。两字段缺失时只保留实际已有总卧室数，不生成未知的上下层数量。
- 停车格式 3(1+2)，其中3=ParkingTotal、1=GarageParkingSpaces、2=ParkingSpaces；车库未知时3(2)，0保留。没有总数时只展示已知分项，不反推总数。
- 缺少City/PostalCode/CityRegion等摘要数据时隐藏该行；未更改契约、没有逐卡请求详情，也未生成演示数据填充真实市场。

修改文件：lib/features/market/market_page.dart、lib/features/market/listing_card_content.dart、lib/core/app_language.dart；修正对应断言 test/widget_test.dart，扩展 test/recommendation_card_order_test.dart。

验证：78个Flutter测试通过，1个网络测试默认跳过；静态检查 No issues found；新增测试覆盖首页图外/更多图内边界、左侧字段顺序、字号放大、真实成交价优先、4+2、3(1+2)、无车库、0值。浏览器分别验证首页和更多页。

日志：build/market-correct-suite-final.log、build/market-correct-analyze-final.log。未commit/push，未修改分支。
