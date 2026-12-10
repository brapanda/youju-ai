import 'package:flutter/material.dart';

class LanguageScope extends InheritedWidget {
  const LanguageScope({
    super.key,
    required this.language,
    required this.onChanged,
    required super.child,
  });
  final String language;
  final ValueChanged<String> onChanged;
  static LanguageScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LanguageScope>();
  @override
  bool updateShouldNotify(LanguageScope oldWidget) =>
      language != oldWidget.language;
}

String appLanguage(BuildContext context) =>
    LanguageScope.maybeOf(context)?.language ?? 'zh-Hans';
String tr(BuildContext context, String source) =>
    translateLabel(source, appLanguage(context));

// Only use for structured enum/feature fields, never addresses or free-form remarks.
String translatePropertyTerms(BuildContext context, String source) =>
    source.split(' · ').map((part) => tr(context, part)).join(' · ');

String providedText(
  BuildContext context,
  Map<String, String?> variants,
  String fallback,
) {
  final key = appLanguage(context) == 'en' ? 'en' : 'zh';
  final preferred = variants[key];
  if (preferred != null && preferred.trim().isNotEmpty) return preferred;
  final other = variants[key == 'en' ? 'zh' : 'en'];
  return other != null && other.trim().isNotEmpty ? other : fallback;
}

String translateLabel(String source, String language) {
  final enumValue =
      _enumLabels[source] ?? _enumLabelsLower[source.toLowerCase()];
  if (enumValue != null) {
    return enumValue[language == 'en'
        ? 1
        : language == 'zh-Hant'
        ? 2
        : 0];
  }
  if (language == 'zh-Hans') return source;
  final found = _labels[source];
  if (found != null) return found[language == 'en' ? 0 : 1];
  if (source.contains('\n')) {
    return source
        .split('\n')
        .map((line) => translateLabel(line, language))
        .join('\n');
  }
  for (final pattern in _templates.entries) {
    final match = pattern.key.firstMatch(source);
    if (match != null) {
      var result = pattern.value[language == 'en' ? 0 : 1];
      for (var i = 1; i <= match.groupCount; i++) {
        result = result.replaceAll('{$i}', match[i] ?? '');
      }
      return result;
    }
  }
  // Numeric domain summaries are translated without touching IDs/addresses or user prose.
  return source.replaceAllMapped(
    RegExp(r'(\d+(?:\.\d+)?|—)\s*(卧|卫|车库|停车位|停车|车位)'),
    (m) {
      final unit = language == 'en'
          ? {
              '卧': 'beds',
              '卫': 'baths',
              '车库': 'garage',
              '停车位': 'parking',
              '停车': 'parking',
              '车位': 'parking',
            }[m[2]]!
          : {
              '卧': '臥',
              '卫': '衛',
              '车库': '車庫',
              '停车位': '停車位',
              '停车': '停車',
              '车位': '車位',
            }[m[2]]!;
      return '${m[1]} $unit';
    },
  );
}

final _templates = <RegExp, List<String>>{
  RegExp(r'^查看全部 \((\d+)\)$'): ['View all ({1})', '查看全部（{1}）'],
  RegExp(r'^房源列表 \((\d+)\)$'): ['Listings ({1})', '房源列表（{1}）'],
  RegExp(r'^(\d+) 套房源$'): ['{1} listings', '{1} 套房源'],
  RegExp(r'^数据来源 · (.*)$'): ['Source · {1}', '資料來源 · {1}'],
  RegExp(r'^排名 #(.*) · 成绩 (.*)$'): [
    'Rank #{1} · Score {2}',
    '排名 #{1} · 成績 {2}',
  ],
};

final _enumLabels = <String, List<String>>{
  for (final row in _propertyTerms.trim().split('\n'))
    row.split('|')[1]: row.split('|'),
  'Freehold': ['自由产权', 'Freehold', '自由產權'],
  'Condo': ['公寓产权', 'Condominium', '公寓產權'],
  'Commercial': ['商业物业', 'Commercial', '商業物業'],
  'Active': ['有效挂牌', 'Active', '有效掛牌'],
  'Sold': ['已售', 'Sold', '已售'],
  'Delisted': ['已撤牌', 'Delisted', '已撤牌'],
  'Detached': ['独立屋', 'Detached', '獨立屋'],
};

const _propertyTerms = '''
全包|All Inclusive|全包
是|Yes|是
否|No|否
已租|Leased|已租
半独立屋|Semi-Detached|半獨立屋
联排别墅|Att/Row/Townhouse|聯排別墅
公寓住宅|Condo Apartment|公寓住宅
公寓住宅|Condo Apt|公寓住宅
公寓联排|Condo Townhouse|公寓聯排
空地|Vacant Land|空地
农场|Farm|農場
店铺|Commercial/Retail|店舖
办公室|Office|辦公室
工业物业|Industrial|工業物業
商住两用|Store W/Apt/Office|商住兩用
生意转让|Sale Of Business|生意轉讓
两层|2-Storey|兩層
三层|3-Storey|三層
平房|Bungalow|平房
分层平房|Bungalow-Raised|分層平房
错层|Sidesplit|錯層
复式|Multi-Level|複式
已装修|Finished|已裝修
未装修|Unfinished|未裝修
全部|Full|全部
部分|Part Fin|部分
无|None|無
有窗|Window|有窗
独立入口|Separate Entrance|獨立入口
直通庭院|Walk-Out|直通庭院
中央空调|Central Air|中央空調
强制送风|Forced Air|強制送風
天然气|Gas|天然氣
电力|Electric|電力
电力|Electricity|電力
热泵|Heat Pump|熱泵
热水|Water|熱水
油暖|Oil|油暖
踢脚线暖气|Baseboard|踢腳線暖氣
砖|Brick|磚
石材|Stone|石材
混凝土|Concrete|混凝土
木结构|Wood|木結構
乙烯基外墙|Vinyl Siding|乙烯基外牆
沥青瓦|Asphalt Shingle|瀝青瓦
公用污水|Sewers|公共污水
化粪池|Septic|化糞池
钢筋混凝土|Poured Concrete|鋼筋混凝土
连体车库|Attached|連體車庫
内置车库|Built-In|內置車庫
地下停车|Underground|地下停車
车棚|Carport|車棚
私人车道|Private|私人車道
地面层|Ground|地面層
主层|Main|主層
二层|Second|二層
三层|Third|三層
四层|Fourth|四層
底层|Lower|底層
上层|Upper|上層
地下室|Basement|地下室
客厅|Living Room|客廳
餐厅|Dining Room|餐廳
家庭厅|Family Room|家庭廳
厨房|Kitchen|廚房
主卧|Primary Bedroom|主臥
卧室|Bedroom|臥室
次卧|Bedroom 2|次臥
第三卧室|Bedroom 3|第三臥室
第四卧室|Bedroom 4|第四臥室
书房|Den|書房
办公室|Office Room|辦公室
娱乐室|Recreation|娛樂室
洗衣房|Laundry|洗衣房
浴室|Bathroom|浴室
硬木地板|Hardwood Floor|硬木地板
复合地板|Laminate|複合地板
地毯|Broadloom|地毯
瓷砖地板|Ceramic Floor|瓷磚地板
开放式布局|Open Concept|開放式格局
大窗|Large Window|大窗
飘窗|Bay Window|凸窗
衣柜|Closet|衣櫃
步入式衣柜|Walk-In Closet(s)|步入式衣櫃
四件套卫浴|4 Pc Ensuite|四件套衛浴
两件套卫浴|2 Pc Bath|兩件套衛浴
直通车库|W/O To Garage|直通車庫
直通露台|W/O To Deck|直通露台
阳台|Balcony|陽台
与厨房相连|Combined w/Kitchen|與廚房相連
与餐厅相连|Combined w/Dining|與餐廳相連
房主自住|Owner|屋主自住
租客居住|Tenant|租客居住
空置|Vacant|空置
可协商|Flexible|可協商
立即入住|Immediate|即時入住
按协议|TBA|待協商
英尺|Feet|英呎
米|Metres|公尺
米|Meters|公尺
英亩|Acres|英畝
平方英尺|Square Feet|平方英呎
平方米|Square Metres|平方公尺
不规则|Irregular|不規則
矩形|Rectangular|矩形
按限制允许|Restricted|受限制
允许|Allowed|允許
不允许|Not Allowed|不允許
保安|Security Guard|保全人員
门禁|Security System|門禁系統
健身房|Gym|健身房
室内泳池|Indoor Pool|室內泳池
派对室|Party Room|派對室
礼宾服务|Concierge|禮賓服務
访客停车|Visitor Parking|訪客停車
公共烧烤区|BBQs Allowed|公共燒烤區
公园|Park|公園
学校|School|學校
公交|Public Transit|公共運輸
中央吸尘系统|Central Vacuum|中央吸塵系統
混凝土砌块|Concrete Block|混凝土砌塊
瓦片|Shingles|瓦片
住宅用途|Residential|住宅用途
污水管网|Sewer|污水管網
地下室已装修|Finished / Full|地下室已裝修
无地毯|Carpet Free|無地毯
主层洗衣|Main Level Laundry|主層洗衣
地下室洗衣|Lower Level|下層
燃气壁炉|Gas Fireplace|燃氣壁爐
电壁炉|Electric Fireplace|電壁爐
锅炉供暖|Radiant|輻射供暖
市政供水|Municipal|市政供水
井水|Well|井水
不规则地块|Irregular Lot|不規則地塊
平坦|Level|平坦
朝东|East|朝東
朝西|West|朝西
朝南|South|朝南
朝北|North|朝北
东北|North East|東北
西北|North West|西北
东南|South East|東南
西南|South West|西南
建筑保险|Building Insurance|建築保險
楼宇维护|Building Maintenance|樓宇維護
中央空调|Central Air Conditioning|中央空調
公共区域|Common Elements|公共區域
供暖|Heat|供暖
水|Water|水
园林维护|Grounds Maintenance|園林維護
外部维护|Exterior Maintenance|外部維護
内部维护|Interior Maintenance|內部維護
电费|Hydro|電費
停车|Parking|停車
铲雪|Snow Removal|鏟雪
热水器|Water Heater|熱水器
高速网络|High Speed Internet|高速網路
私人垃圾清运|Private Garbage Removal|私人垃圾清運
康乐设施|Recreation Facility|康樂設施
有线电视|Cable TV|有線電視
管理员|Caretaker|管理員
室内清洁|In-Suite Janitorial|室內清潔
其他|Other|其他
电话|Telephone|電話
''';

final _enumLabelsLower = {
  for (final entry in _enumLabels.entries) entry.key.toLowerCase(): entry.value,
};

final _labels = <String, List<String>>{
  for (final row in _catalog.trim().split('\n'))
    row.split('|')[0]: row.split('|').skip(1).toList(),
};
const _catalog = '''
取消|Cancel|取消
已售|Sold|已售
车库车位|Garage spaces|車庫車位
总停车位（车库+停车）|Total parking (garage + other)|總停車位（車庫+停車）
挂牌|List|掛牌
售于|Sold for|售於
租于|Leased for|租於
天|days|天
保存到收藏夹|Save to watchlists|儲存至收藏夾
新建收藏夹|New watchlist|新增收藏夾
文件夹名称|Folder name|資料夾名稱
创建|Create|建立
保存|Save|儲存
成交价|Sale price|成交價
成交租金|Leased price|成交租金
成交日期|Closing date|成交日期
展开描述|Read more|展開描述
收起描述|Show less|收起描述
搜索房源|Search properties|搜尋房源
输入关键词后搜索，结果会显示在这里。|Enter a search term to see matching properties.|輸入關鍵詞後搜尋，結果會顯示在這裡。
搜索结果|Search results|搜尋結果
没有匹配的房源|No matching properties|沒有符合的房源
请尝试其他关键词或调整筛选。|Try another search term or adjust the filters.|請嘗試其他關鍵詞或調整篩選。
在租|For lease|在租
已租|Leased|已租
退市|Delisted|退市
出租包含|Rent includes|出租包含
居住状态|Occupancy|居住狀態
房间总数|Total rooms|房間總數
入住时间|Possession|入住時間
入住说明|Possession details|入住說明
土地资料|Land|土地資料
土地宽度|Lot width|土地寬度
土地进深|Lot depth|土地進深
土地单位|Lot units|土地單位
土地形状|Lot shape|土地形狀
土地面积|Lot area|土地面積
土地尺寸|Lot dimensions|土地尺寸
土地不规则说明|Lot irregularities|土地不規則說明
土地面积范围（英亩）|Lot area range (acres)|土地面積範圍（英畝）
规划用途|Zoning|規劃用途
外部特色|Exterior features|外部特色
内部特色|Interior features|內部特色
地基|Foundation|地基
屋顶|Roof|屋頂
阳台|Balcony|陽台
连接建筑|Linked building|連接建築
零售面积|Retail area|零售面積
污水系统|Sewer|污水系統
岸线|Shoreline|岸線
岸线预留地|Shoreline allowance|岸線預留地
岸线朝向|Shoreline exposure|岸線朝向
地形|Topography|地形
临水宽度|Water frontage|臨水寬度
滨水特色|Waterfront features|濱水特色
水景|Water view|水景
地址 / 社区|Address / community|地址 / 社區
ListingId 搜索待后端支持|Listing ID search awaits API support|ListingId 搜尋待後端支援
地址搜索结果显示在下方房源列表，可继续调整筛选。|Address results appear in the listing section below. Filters still apply.|地址搜尋結果顯示在下方房源列表，可繼續調整篩選。
搜索|Search|搜尋
住宅出租|Homes for rent|住宅出租
公寓出租|Condo rentals|公寓出租
上市推荐|Listing highlights|上市推薦
已售推荐|Sold highlights|已售推薦
学区房源|School-area homes|學區房源
当前按价格升序；最新上市排序待后端接入|Price ascending for now; newest-listing order awaits API support|目前按價格升序；最新上市排序待後端接入
当前按价格升序；最近成交排序待后端接入|Price ascending for now; recent-sale order awaits API support|目前按價格升序；最近成交排序待後端接入
学校排名、学区边界与推荐规则待后端确认|School rankings, boundaries and recommendation rules await confirmation|學校排名、學區邊界與推薦規則待後端確認
学区推荐待接入 · 不生成排名或演示房源|School recommendations pending · No invented rankings or listings|學區推薦待接入 · 不產生排名或示範房源
推荐待接入|Recommendations pending|推薦待接入
分类交错展示，不代表跨类别的时间或价格排名|Categories are interleaved, without a global date or price ranking|分類交錯展示，不代表跨類別的時間或價格排名
已显示全部房源|All listings shown|已顯示全部房源
卡片样式参考|Card style reference|卡片樣式參考
以下仅为布局示意，不是房源数据|Layout examples only, not listing data|以下僅為版面示意，並非房源資料
大图横滑卡 · 适合最新上市|Large photo carousel · New listings|大圖橫滑卡 · 適合最新上市
双列图片卡 · 适合学区专题|Two-column photo cards · School themes|雙欄圖片卡 · 適合學區專題
紧凑信息卡 · 适合最近成交|Compact information rows · Recent sales|精簡資訊卡 · 適合最近成交
价格 / 地址|Price / Address|價格 / 地址
物业分类 · 基本信息|Category · Property facts|物業分類 · 基本資訊
住宅|Residential|住宅
商业|Commercial|商業
Freehold住宅|Freehold homes|Freehold住宅
公寓|Condo|公寓
商业房源|Commercial listings|商業房源
商业出售|Commercial for sale|商業出售
商业出租|Commercial for lease|商業出租
公寓出售|Condos|公寓出售
公寓出租|Condo rentals|公寓出租
住宅出售|Houses|住宅出售
住宅出租|House rentals|住宅出租
未提供|Not provided|未提供
测试 API · 数据以服务器返回为准|Test API · Data supplied by the server|測試 API · 資料以伺服器回傳為準
公寓房源|Condos|公寓房源
住宅房源|Freehold homes|住宅房源
出租房源|Rentals|出租房源
预设搜索 · 默认 Toronto · 价格低到高|Preset search · Default Toronto · Price ascending|預設搜尋 · 預設 Toronto · 價格低到高
加载更多房源|Load more listings|載入更多房源
服务器重复返回分页游标，已保留已加载房源，请稍后重试。|The server repeated its page cursor. Loaded listings are retained; please retry later.|伺服器重複回傳分頁游標，已保留已載入房源，請稍後重試。
服务器重复返回已加载房源，请稍后重试。|The server returned listings already loaded. Please retry later.|伺服器重複回傳已載入房源，請稍後重試。
地图|Map|地圖
市场|Market|市場
新闻|News|新聞
工具/收藏|Saved|工具/收藏
工具与收藏|Tools & saved|工具與收藏
生活工具|Tools|生活工具
语言|Language|語言
语言设置|Language settings|語言設定
房间|Rooms|房間
尺寸|Dimensions|尺寸
该房源未提供尺寸单位，暂不能换算|The listing has no dimension units; conversion is unavailable.|該房源未提供尺寸單位，暫不能換算
未提供原始单位，尺寸按原值展示|Original units unavailable; dimensions shown as supplied|未提供原始單位，尺寸按原值展示
左右滑动查看完整表格|Swipe horizontally to see all columns|左右滑動查看完整表格
未标注单位的房间尺寸保留原值|Room dimensions without known units remain as supplied|未標註單位的房間尺寸保留原值
特色|Features|特色
基本资料|Basic details|基本資料
物业资料|Property information|物業資料
室内空间|Interior|室內空間
冷暖设施|Utilities|冷暖設施
建筑资料|Building|建築資料
其他资料|Other details|其他資料
房龄|Approximate age|房齡
建筑风格|Architectural style|建築風格
地下室|Basement|地下室
挂牌日期|Listing date|掛牌日期
在市天数|Days on market|在市天數
居住面积范围|Living area range|居住面積範圍
厨房|Kitchen|廚房
总停车位|Total parking|總停車位
管理费|Maintenance fee|管理費
公共设施|Amenities|公共設施
年度地税|Annual tax / year|年度地稅
经纪公司|Listing office|經紀公司
城市|City|城市
储物柜|Locker|儲物櫃
车库类型|Garage type|車庫類型
包含物品|Inclusions|包含物品
卧室总数|Total bedrooms|臥室總數
地上卧室|Bedrooms above grade|地上臥室
地下卧室|Bedrooms below grade|地下臥室
空调|Cooling|空調
供暖方式|Heating type|供暖方式
供暖能源|Heating source|供暖能源
物业管理公司|Property management|物業管理公司
楼宇名称|Building name|樓宇名稱
宠物规定|Pets|寵物規定
建筑材料|Construction materials|建築材料
安保设施|Security features|安保設施
物业特色|Property features|物業特色
景观|View|景觀
交叉路口|Cross street|交叉路口
路线说明|Directions|路線說明
房源描述|Public remarks|房源描述
原文|Original|原文
暂无翻译|Translation unavailable|暫無翻譯
暂无摘要|Summary unavailable|暫無摘要
AI 摘要|AI summary|AI 摘要
位置|Location|位置
附近成交|Nearby sold|附近成交
附近出租|Nearby rentals|附近出租
查看完整地图|View in full map|查看完整地圖
导航|Navigate|導航
选择导航软件|Choose navigation app|選擇導航軟體
无法打开导航软件|Unable to open navigation|無法開啟導航軟體
地图预览暂不可用|Map preview unavailable|地圖預覽暫不可用
房源编号已复制|Listing ID copied|房源編號已複製
复制地址|Copy address|複製地址
地址已复制|Address copied|地址已複製
房源详情|Property details|房源詳情
房源信息|Property information|房源資訊
分享房源|Share property|分享房源
总数|Total|總數
微信、短信及其他应用|WeChat, messages & other apps|微信、簡訊及其他應用
可用应用由系统提供|Available apps are provided by your device|可用應用由系統提供
复制房源摘要|Copy property summary|複製房源摘要
房源摘要已复制|Property summary copied|房源摘要已複製
微信小程序|WeChat Mini Program|微信小程式
小程序分享暂未开通|Mini Program sharing is not configured|小程式分享暫未開通
当前无法打开系统分享，可复制房源摘要|Sharing is unavailable. You can copy the property summary.|目前無法開啟系統分享，可複製房源摘要
概览|Overview|概覽
房屋属性|Property|房屋屬性
交易信息|Listing|交易資訊
位置与来源|Location & source|位置與來源
基本属性|Basic details|基本屬性
空间与停车|Rooms & parking|空間與停車
价格与挂牌|Price & listing|價格與掛牌
显示挂牌价，不代表成交价|Listing price shown, not sale price|顯示掛牌價，不代表成交價
在售|For sale|在售
成交价未提供|Closing price unavailable|成交價未提供
虚拟看房|Virtual tour|虛擬看房
房源照片|Photos|房源照片
出租中|Active|出租中
显示挂牌租金，不代表成交租金|Asking rent shown, not agreed rent|顯示掛牌租金，不代表成交租金
地理位置|Location|地理位置
数据来源|Data source|資料來源
房源编号|Listing ID|房源編號
币种|Currency|幣種
计价周期|Price period|計價週期
不适用（出售）|Not applicable (sale)|不適用（出售）
市政|Municipality|市政
社区|Community|社區
地址|Address|地址
纬度|Latitude|緯度
经度|Longitude|經度
数据时间|Data timestamp|資料時間
来源链接|Source link|來源連結
原文：简体中文|Original: Simplified Chinese|原文：簡體中文
原文：英文|Original: English|原文：英文
上一套|Previous listing|上一套
下一套|Next listing|下一套
查看地图|View map|查看地圖
查看全部|View all|查看全部
当前筛选暂无房源预览|No preview listings for this search|目前篩選暫無房源預覽
正在恢复房源卡片…|Loading listing cards…|正在恢復房源卡片…
重新加载房源卡片|Retry loading listing cards|重新載入房源卡片
房源目录|Listing catalog|房源目錄
已提交问题，等待回复…|Question sent. Waiting for a reply…|已提交問題，等待回覆…
你|You|你
左右滑动切换房源|Swipe to change listing|左右滑動切換房源
出售|For sale|出售
出租|For rent|出租
卧室|Bedrooms|臥室
卫生间|Bathrooms|衛生間
车库|Garage|車庫
停车位|Parking|停車位
物业类别|Property category|物業類別
房屋类型|Property type|房屋類型
交易方式|Transaction|交易方式
房源状态|Listing status|房源狀態
关于这套房源|About this property|關於這套房源
位置|Location|位置
待提供|Not provided|待提供
价格待提供|Price not provided|價格待提供
地址待提供|Address not provided|地址待提供
状态待提供|Status not provided|狀態待提供
暂无房源图片|No property photos|暫無房源圖片
暂无房源描述|No description available|暫無房源描述
坐标暂未提供|Coordinates not provided|座標暫未提供
详情加载失败|Could not load details|詳情載入失敗
没有可查看的房源|No listings to view|沒有可查看的房源
请返回市场重新搜索。|Return to Market and search again.|請返回市場重新搜尋。
收藏房源|Save property|收藏房源
取消收藏|Remove from saved|取消收藏
收藏|Saved|收藏
查看收藏|View saved|查看收藏
游客收藏保存在此设备；账号同步等待 API 接入。|Guest saves stay on this device. Account sync is not connected.|訪客收藏保存在此裝置；帳號同步待接入。
留住心动的家|Save a place you love|留住心動的家
点击房源卡片或详情页的爱心，保存到这里。|Tap the heart on a listing to save it here.|點選房源卡片或詳情頁的愛心，儲存到這裡。
收藏暂不可用|Saved listings unavailable|收藏暫不可用
发现好房，也发现新的生活。|Find a home. Discover a new way to live.|發現好房，也發現新的生活。
附近房源|Nearby listings|附近房源
附近房源暂不可用|Nearby listings unavailable|附近房源暫不可用
Toronto · 默认区域|Toronto · Default area|Toronto · 預設區域
Toronto · 定位不可用|Toronto · Location unavailable|Toronto · 定位不可用
附近 · 5 km|Nearby · 5 km|附近 · 5 km
附近 5km|Within 5 km|附近 5km
定位中|Locating|定位中
定位服务未开启|Location services are off|定位服務未開啟
定位权限未授权|Location permission not granted|定位權限未授權
未获取定位，已使用 Toronto。你可以手动筛选区域。|Location unavailable. Using Toronto; you can select another area.|未取得定位，已使用 Toronto。你可以手動篩選區域。
按分类浏览|Browse|按分類瀏覽
全部|All|全部
热门|Popular|熱門
城市公寓|City condos|城市公寓
家庭住宅|Family homes|家庭住宅
品质出租|Featured rentals|精選出租
房源精选|Featured homes|房源精選
为你推荐|For you|為你推薦
多伦多及周边 · 开发精选|Toronto & area · Development preview|多倫多及周邊 · 開發精選
让通勤与生活，都近一点|Closer to work and everyday life|讓通勤與生活，都近一點
留给家人的空间|Room for your family|留給家人的空間
三卧及以上 · 开发精选|Three bedrooms and up · Development preview|三臥及以上 · 開發精選
社区里的好生活|Life in the neighbourhood|社區裡的好生活
不同街区，不同生活方式|Different neighbourhoods, different lifestyles|不同街區，不同生活方式
租一处喜欢的家|Rent a home you love|租一處喜歡的家
月租房源 · 开发精选|Monthly rentals · Development preview|月租房源 · 開發精選
暂无已发布的推荐模块|No published collections yet|暫無已發佈的推薦模組
下方可测试默认 Toronto 房源搜索。|Browse the default Toronto search below.|下方可測試預設 Toronto 房源搜尋。
这个分类暂无推荐|No collections in this category|這個分類暫無推薦
试试其他分类。|Try another category.|試試其他分類。
暂无精选房源|No featured homes|暫無精選房源
暂无推荐房源|No recommended homes|暫無推薦房源
推荐暂时无法加载|Could not load collections|推薦暫時無法載入
暂时无法加载市场|Could not load Market|暫時無法載入市場
暂无匹配房源|No matching listings|暫無符合的房源
调整筛选或尝试其他区域。|Adjust your filters or try another area.|調整篩選或嘗試其他區域。
稍后再来看看。|Please check back later.|稍後再來看看。
搜索市场|Search Market|搜尋市場
搜索地址、社区|Search an address or community|搜尋地址、社區
筛选|Filters|篩選
筛选房源|Filter listings|篩選房源
筛选字典读取失败|Could not load filter options|篩選選項載入失敗
重置|Reset|重設
应用筛选|Apply filters|套用篩選
不限|Any|不限
交易|Transaction|交易
状态|Status|狀態
排序|Sort|排序
价格低到高|Price: low to high|價格低到高
价格|Price|價格
价格高到低|Price: high to low|價格高到低
卧室多到少|Most bedrooms|臥室多到少
最低价格（币种由服务确认）|Min price (service currency)|最低價格（幣種由服務確認）
最高价格|Max price|最高價格
卧室至少|Minimum bedrooms|臥室至少
卫生间至少|Minimum bathrooms|衛生間至少
停车位至少|Minimum parking|停車位至少
一级市政|Municipality|一級市政
二级社区|Community|二級社區
房屋类型（API 字典）|Property type (API options)|房屋類型（API 選項）
独立屋|Detached|獨立屋
半独立屋|Semi-detached|半獨立屋
联排别墅|Townhouse|聯排別墅
公寓|Condo|公寓
商业物业|Commercial|商業物業
当前使用附近 5km；选择市政将改为区域搜索。|Currently within 5 km. Selecting a municipality switches to area search.|目前使用附近5km；選擇市政將改為區域搜尋。
当前区域字典为空，使用默认 Toronto；车库/停车口径及价格币种仍待确认。|Area options are empty; using Toronto. Parking definitions and currency are pending.|目前區域選項為空，使用預設Toronto；車庫/停車定義及幣種仍待確認。
请输入有效价格，最低价格不可超过最高价格。|Enter valid prices; minimum must not exceed maximum.|請輸入有效價格，最低價格不可超過最高價格。
登录|Sign in|登入
登录查看|Sign in to view|登入查看
登录后查看|Sign in to view|登入後查看
登录查看房源|Sign in to view properties|登入查看房源
受限房源|Restricted listing|受限房源
受限房源，登录查看|Restricted listing. Sign in to view.|受限房源，登入查看
登录服务待接入|Sign-in service pending|登入服務待接入
登录服务尚未接入。账号认证方式确认并接入后，可在这里继续登录。|Sign-in is not connected yet. You can sign in here once authentication is available.|登入服務尚未接入。帳號認證方式確認並接入後，可在這裡繼續登入。
继续浏览|Continue browsing|繼續瀏覽
登录与云同步尚未接入|Sign-in and cloud sync are not connected|登入與雲端同步尚未接入
外观|Appearance|外觀
跟随系统|System|跟隨系統
浅色|Light|淺色
深色|Dark|深色
重试|Retry|重試
API 联调测试|API diagnostics|API 聯調測試
检查中…|Checking…|檢查中…
重新检查|Check again|重新檢查
尚未设置 API_BASE_URL|API_BASE_URL is not configured|尚未設定 API_BASE_URL
test-only-fixture · 测试数据，非真实房源|test-only-fixture · Test data, not real listings|test-only-fixture · 測試資料，非真實房源
测试 API · test-only-fixture · 非真实房源|Test API · test-only-fixture · Not real listings|測試 API · test-only-fixture · 非真實房源
DEVELOPMENT MOCK · 合成样例，非真实房源|DEVELOPMENT MOCK · Synthetic examples, not real listings|DEVELOPMENT MOCK · 合成範例，非真實房源
API 数据|API data|API 資料
未配置 API 地址，请设置 API_BASE_URL。|API address is not configured. Set API_BASE_URL.|未設定 API 位址，請設定 API_BASE_URL。
仅测试读取接口与搜索，不创建订阅、不扣 Credit、不运行分析。HTTP 200 空列表仍为空状态；401 表示需要登录，501 待确认，503 数据未就绪。|Read and search checks only. No subscriptions, credits or analysis are executed. 200 may be empty; 401 requires sign-in; 501 is pending; 503 means data unavailable.|僅測試讀取介面與搜尋，不建立訂閱、不扣 Credit、不執行分析。200空列表仍為空；401需登入；501待確認；503資料未就緒。
房贷计算|Mortgage calculator|房貸計算
土地转让税|Land transfer tax|土地轉讓稅
社区边界|Community boundaries|社區邊界
学校排名|School rankings|學校排名
学校|Schools|學校
学校列表|School list|學校列表
展开列表|Expand list|展開列表
收起列表|Collapse list|收起列表
售价范围（CAD）|Sale price range (CAD)|售價範圍（CAD）
租金范围（CAD）|Rent range (CAD)|租金範圍（CAD）
卧室（多选）|Bedrooms (select multiple)|臥室（多選）
所有|All|所有
不筛选|No filter|不篩選
今天|Today|今天
明天|Tomorrow|明天
七天内|Next 7 days|七天內
停车位按房源总车位数筛选。|Parking uses the reported total number of spaces.|停車位按房源總車位數篩選。
坐标视图 · 无底图|Coordinate view · no basemap|座標視圖 · 無底圖
缩小|Zoom out|縮小
放大|Zoom in|放大
回到初始范围|Reset view|回到初始範圍
展开聚合房源|Open listing group|展開聚合房源
地图房源刷新失败|Unable to refresh map listings|地圖房源重新整理失敗
地图房源加载失败|Unable to load map listings|地圖房源載入失敗
聚合房源加载失败|Unable to load listing group|聚合房源載入失敗
范围已改变，请重新选择聚合房源。|View changed. Select a current group.|範圍已改變，請重新選擇聚合房源。
此范围暂无公开房源|No public listings in this view|此範圍暫無公開房源
学校暂不可用|Schools unavailable|學校暫不可用
学区房源|School-area listings|學區房源
显示边界|Show boundary|顯示邊界
清除边界|Clear boundary|清除邊界
向上拖动浏览 · 价格低到高|Drag up to browse · Lowest price first|向上拖動瀏覽 · 價格低到高
学区房查询需已确认的学校边界 API。|School-area searches require confirmed catchment boundaries.|學區房查詢需要已確認的學校邊界 API。
Google Maps 尚未启用|Google Maps is not enabled|Google Maps 尚未啟用
请配置 Android/iOS Maps SDK Key，再启用 GOOGLE_MAPS_ENABLED。|Configure the Android/iOS Maps key and enable GOOGLE_MAPS_ENABLED.|請設定 Android/iOS Maps SDK Key，再啟用 GOOGLE_MAPS_ENABLED。
当前没有展示伪造的地图。|No simulated map is displayed.|目前沒有顯示模擬地圖。
基础入口已就绪。计算规则、税率或边界数据需经确认的 API 提供，当前不可用。|Calculation rules, tax rates and boundary data are not available yet.|計算規則、稅率或邊界資料需要經確認的 API 提供，目前不可用。
暂无新闻|No news yet|暫無新聞
新闻暂不可用|News unavailable|新聞暫不可用
阅读原文|Read original|閱讀原文
无法打开原文链接|Could not open the source link|無法開啟原文連結
对话|Chat|對話
新对话|New chat|新對話
对话历史|Chat history|對話歷史
关闭历史|Close history|關閉歷史
对话历史 · 保存在此设备|Chat history · On this device|對話歷史 · 保存在此裝置
这里会留下你的找房对话|Your property chats will appear here|這裡會留下你的找房對話
搜索历史|Search history|搜尋歷史
关于家的每一个问题。|Every question about home.|關於家的每一個問題。
询问 Youju|Ask Youju|詢問 Youju
添加附件|Add attachment|新增附件
发送|Send|傳送
全部推荐房源|All recommended listings|全部推薦房源
查看全部找房灵感|Explore all ideas|查看全部找房靈感
收起找房灵感|Hide ideas|收起找房靈感
Toronto 百万以内|Toronto under one million|Toronto 百萬以內
地铁附近两居室|Two bedrooms near transit|地鐵附近兩居室
适合家庭的三卧|Three-bedroom family homes|適合家庭的三臥
比较不同社区|Compare communities|比較不同社區
查看租房选择|Explore rentals|查看租房選擇
Agent 暂不可用|Agent unavailable|Agent 暫不可用
附件上传尚未接入|Attachments are not connected|附件上傳尚未接入
开发样例回复 · 未执行 AI 推理；以下为固定样例，不代表真实搜索结果。|Development preview · No AI inference. These are fixed examples, not real search results.|開發範例回覆 · 未執行 AI 推理；以下為固定範例，不代表真實搜尋結果。
本地记录读取失败，请检查设备存储。|Could not read local records. Check device storage.|本機紀錄讀取失敗，請檢查裝置儲存空間。
本地保存失败；当前更改仅保留在本次会话。|Could not save locally; changes last for this session only.|本機儲存失敗；目前變更僅保留在本次工作階段。
''';

/// UI labels only. API content keeps its original language unless a provided variant exists.
class LText extends StatelessWidget {
  const LText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.semanticsLabel,
    this.textDirection,
    this.textScaler,
  });
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final String? semanticsLabel;
  final TextDirection? textDirection;
  final TextScaler? textScaler;
  @override
  Widget build(BuildContext context) => Text(
    tr(context, data),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
    softWrap: softWrap,
    semanticsLabel: semanticsLabel == null
        ? null
        : tr(context, semanticsLabel!),
    textDirection: textDirection,
    textScaler: textScaler,
  );
}

String languageName(String value) => switch (value) {
  'en' => 'English',
  'zh-Hant' => '繁體中文',
  _ => '简体中文',
};

class LanguageMenu extends StatelessWidget {
  const LanguageMenu({super.key});
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    key: const Key('language-menu'),
    tooltip: tr(context, '语言设置'),
    icon: const Icon(Icons.language_rounded, size: 21),
    initialValue: appLanguage(context),
    onSelected: LanguageScope.maybeOf(context)?.onChanged,
    itemBuilder: (_) => [
      for (final value in ['zh-Hans', 'zh-Hant', 'en'])
        PopupMenuItem(
          value: value,
          child: Row(
            children: [
              Expanded(child: Text(languageName(value))),
              if (appLanguage(context) == value)
                const Icon(Icons.check, size: 17),
            ],
          ),
        ),
    ],
  );
}
