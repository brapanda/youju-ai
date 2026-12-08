# Youju Generative UI v1 — 组件消息协议（评审稿）

`generative-ui.schema.json` 是组件消息及 SSE 事件载荷的唯一 JSON Schema（Draft 7）。`openapi.yaml` 仍是唯一 HTTP API 契约。本文不声明新的服务 URL、鉴权或 Credit 扣费规则。真实 AI/SSE 服务尚未确认；当前只有显式 DEVELOPMENT MOCK 演示。

## 消息

```json
{
  "version": "1.0",
  "id": "message-1",
  "role": "assistant",
  "components": [
    {"id":"intro","type":"markdown","state":"ready","props":{"text":"## 置业比较\n以下为示例"}},
    {"id":"trend","type":"line_chart","state":"ready","props":{"title":"趋势示例","format":"money","series":[{"name":"住宅","color":"#16846B","points":[{"x":1,"y":720000},{"x":2,"y":740000}]}]}},
    {"id":"next","type":"suggested_questions","state":"ready","props":{"questions":["查看附近房源"]}}
  ]
}
```

按数组顺序渲染。组件 id 在一条消息内唯一且稳定。state 为 ready/loading/empty/error；message 可提供非敏感错误文字。状态变化也发送完整组件对象，props 始终满足相应 schema。

## 组件参数

| type | props | 行为 |
| --- | --- | --- |
| markdown | text | 受控 Markdown；禁用内嵌图片及自动链接执行；HTML 不作为网页执行 |
| line_chart / bar_chart / pie_chart / scatter_chart / area_chart / heatmap | title, series:[{name,color?,points:[{x,y}]}], format? | 多系列、图例、Tooltip/点击、全屏；面积图使用 FL Chart LineChart 填充 |
| metric_card | label, value, format? | 数值格式化 |
| data_table | columns:string[], rows:(string/number/null)[][] | 横向滚动、逐列排序，数值按数值排序 |
| property_card / property_list / property_comparison / map | ids:string[] | 只引用宿主已授权的 Property；没有对应数据则显示 unavailable，不编造房源 |
| image_gallery | urls:string[] | HTTP(S) 或应用 images 资产；统一坏图占位；点击全屏及缩放 |
| mortgage_calculator | principal, annualRate, years | 月利率=annualRate/1200；等额月付，零利率特殊处理 |
| rental_yield_calculator | price, monthlyRent | 毛租金回报率=monthlyRent*12/price*100；不计运营及融资成本 |
| suggested_questions | questions:string[] | 回调给宿主，演示只提示问题，不伪造 AI 回复 |
| action_buttons | actions:[{label,action,value}] | 仅 ask/detail/map 白名单；无任意 URL/函数/代码动作 |

format: number / money / percent / area / date。money 是 `$` 展示格式；percent 的 25 表示 25%，不是 0.25；area 是平方米；date 为 UTC Unix 毫秒。饼图把每个系列 y 的非负值求和，非正数据不绘制。heatmap 的强度按 abs(y)/100 截断到 0.15～1，适合百分比；FL Chart 没有原生 heatmap，使用独立 Flutter 网格适配器。其余五类图用 FL Chart。

房源仍受现有 API 访问控制约束。锁定房源不能通过 AI props 注入敏感字段，props 仅允许 ID；生产宿主须通过 repository/已授权缓存解析。不要为了卡片显示逐条请求详情。地图复用 PropertyMap 和 app config 聚合阈值，Android/iOS 配置 Google Maps SDK 后显示真实地图；网页当前显示现有 SDK 提示视图，不能声称已经验证 Web SDK。

## SSE

字节解码顺序：UTF-8 流解码 → 行分割 → SSE 空行提交 data → JSON → 事件 Schema → reducer。单事件最多 1,000,000 字符；结束时未提交的事件丢弃。支持 CRLF、多行 data、忽略 comment/event/id/retry 行；不执行其内容。

```text
data: {"seq":1,"messageId":"message-1","op":"snapshot","message":{"version":"1.0","id":"message-1","role":"assistant","components":[]}}

data: {"seq":2,"messageId":"message-1","op":"upsert","component":{"id":"intro","type":"markdown","state":"ready","props":{"text":"你好"}}}

data: {"seq":3,"messageId":"message-1","op":"upsert","afterId":"intro","component":{"id":"metric","type":"metric_card","state":"ready","props":{"label":"示例预算","value":700000,"format":"money"}}}

data: {"seq":4,"messageId":"message-1","op":"complete"}

```

- seq 为本流从 1 开始的连续整数；重复/旧事件忽略；序号跳跃停止并要求重新获取快照。重连策略/Last-Event-ID、端点与服务器保留期限待 API 契约确认。
- snapshot 替换一条消息；upsert 已有 id 原位更新，新 id 插入 afterId 后，无 afterId 则追加。未知 anchor 拒绝；最多100组件。
- remove 使用 componentId；complete 标记本轮结束，不修改组件。当前 reducer 保留已收到数据，网络失败由宿主显示错误及重试。
- 历史记录存完整 version/id/role/components 快照，不存 Flutter widget。演示用独立 SharedPreferences key，点击历史按钮重新解析、校验、渲染；未声称实现登录后的云同步。

## 安全与扩展

Schema 禁止未声明 props、限制组件数量、系列和点数量、文本长度及计算器范围。客户端只从本地 asset 加载 Schema，不取远程 $ref。消息生产端只发布已注册类型；流式事件为兼容升级允许未知类型的受限信封，客户端显示安全兼容提示，参数错误显示错误卡，不将字符串解析成代码。所有交互经过宿主白名单；Markdown 链接不自动打开。图片 URL 会导致图片 GET，后端应只返回其授权媒体来源。

新增组件：在本 Schema 添加 props 定义 → 独立 Widget → ComponentRegistry 注册 → 参数/布局/动作测试 → 后端评审。不要动态注册 AI 提供的组件代码。

Python FastAPI 可用 jsonschema.Draft7Validator 校验输出：

```python
import json
from jsonschema import Draft7Validator
schema = json.load(open('contracts/generative-ui.schema.json', encoding='utf-8'))
Draft7Validator.check_schema(schema)
Draft7Validator(schema).validate(message)
Draft7Validator({'$ref':'#/definitions/event', 'definitions':schema['definitions']}).validate(event)
```

上线前待确认：正式消息/SSE/历史端点、鉴权、取消/重连/重试、服务限额、数据来源、图表单位与币种语义、schema 版本协商、Credit 规则。不得自行新增 URL 或扣费逻辑。
