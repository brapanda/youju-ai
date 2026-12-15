# 隔离 FastAPI 房贷 fixture

`python -m fixtures.mortgage` 是独立的单进程测试入口，只绑定 `127.0.0.1`。它不挂载到现有 FastAPI，不读取业务 `.env`、房源库、身份服务、模型或 Credit。`contracts/` 保存 `1.6.0-review.3` 的原样副本；只实现 `mortgage-zero` 场景，不代表其余候选操作均已实现。`fixture-monthly-v1` 是 CAD 合成测试公式，不是贷款报价。

## 本机复验

在后端仓库根目录：

```sh
.venv/bin/python -m pytest -q tests/test_mortgage_fixture.py
```

测试包含真实回环 TCP/HTTP/SSE，结束后关闭临时服务。要手工查看，可在 Ubuntu 单独开启前台进程：

```sh
STATE=$(mktemp -d)
.venv/bin/python -m fixtures.mortgage --state-dir "$STATE"
```

从 Uvicorn 启动信息读取本次随机端口；`Ctrl+C` 停止。重启时传同一目录可恢复历史，换目录即为新环境。状态目录权限须为 `0700`。`subjects.json`（`0600`）内是仅本 fixture 接受的临时 Bearer，`A` 和 `B` 代表不同获准测试主体，`not-admitted` 用于验证 403。只在本机终端读取，不将凭据放入 ZIP、URL 或回执。`mortgage-fixture.sqlite3` 只保存合成会话、事件、水位、幂等键和快照。

## 请求顺序

组件表示为 `application/vnd.youju.agent-ui.v1+json`。以下操作使用 A 的 `Authorization: Bearer …`。ID 从实际响应读取，不把测试样例中的 `r1`、`m1` 当作真实地址。

| 操作 | 请求及预期 |
|---|---|
| 列场景 | `GET /v1/agent/fixture-scenarios`，Accept 组件表示，只列 `mortgage-zero`。 |
| 提交 | `POST /v1/agent/messages`，Content-Type 和 Accept 均选组件表示。请求见下方。取得 `runId`、`message.id`、`conversationId` 和初始水位 1。 |
| 消费与续播 | `GET /v1/agent/runs/{runId}/events`，Accept `text/event-stream`。按 `id: <runId>:<seq>` 连续应用；已有水位 2 时用 `afterSeq=2` 或 `Last-Event-ID: <runId>:2`，不重放帧 2。断线不取消。 |
| 判定结果 | 收到最后一帧 `complete` 后 `GET /v1/agent/runs/{runId}` 读组件快照，看 `status`；首轮完成为 `1000.00 CAD`。主动取消用 `POST /v1/agent/runs/{runId}/cancel`。 |
| 显式重算 | `POST /v1/agent/messages/{messageId}/interactions`，两个媒体头都用组件表示。使用确认快照的 `messageVersion`，重算取得新 run，原 message/组件 ID 不变。按前两步消费和取快照。 |
| 历史 | `GET /v1/me/conversations` 用 `application/json`；`GET /v1/me/conversations/{conversationId}/messages` 用组件表示返回最新快照，旧 `application/json` 返回文本。列表支持 `limit` 和归属/查询绑定的 `cursor`。 |

```json
{"clientConversationId":"local-c1","clientMessageId":"local-m1","message":"测试零利率月供","fixtureScenarioId":"mortgage-zero"}
```

```json
{"clientInteractionId":"local-i1","componentId":"loan","expectedMessageVersion":2,"operation":"recalculateMortgage","parameters":{"principal":60000,"annualRate":0,"years":10}}
```

预期月供 `500.00 CAD`；改用 `72000`、新的交互键和最新修订则为 `600.00 CAD`。相同操作的相同请求重试复用原 run；同键改变参数、旧修订或同时重算返回 `409`。B 访问 A 的资源返回 `404`。超时/取消保留已经可见的部分组件；事件终帧与终态在同一 SQLite 事务写入。终态起 24 小时后事件返回 `410`，7 天后快照返回 `404`，不隐式重新提问。

这里没有客户端的 45 秒空闲恢复 UI，也不是身份签发服务。真实 Windows Flutter 与这个进程之间的传输、凭据注入和端到端恢复尚需单独验收。
