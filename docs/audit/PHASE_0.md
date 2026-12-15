# Youju AI 后端升级｜Phase 0 审计与实施决策稿

审计日：2026-12-06（Ontario）。范围：当前 Ubuntu 主机、`/home/dell/youju-ai-backend-dev`、已有审计输出、5011 测试 HTTP 与 5443 测试媒体。本文为技术提案，不是发布契约。

**结论：保留运行中的 .NET/MySQL 和 FastAPI/PostGIS 两套系统。** 可以在隔离环境设计新的数据访问边界；还不能选定旧库表做全量导入、把测试样本作为 Ontario 市场统计，或将登录、收费、模型和订阅投入使用。**Phase 0 应用侧盘点完成，旧 MySQL 库内验收待只读授权**。运行服务、数据库和契约未变更。

## 1. 现状、证据与边界

| 项目 | 现场结果 | 对升级的意义 |
|---|---|---|
| 主机和存储 | Ubuntu 24.04.5 LTS；项目 Python 3.12.16、FastAPI 0.115.6、SQLAlchemy 2.0.36。`/data` 约 13T、已用 90%、可用约 1.3T；系统分区可用约 332G。 | 不在生产卷直接进行双份全库复制或历史图片遍历。先估算只读副本和预计算的增量成本。 |
| 旧版系统 | `/var/www/web/youju` 有 `Youju.Web/Repository/Model/Service`、`MySql.Data.dll`；`/var/www/task/proptx` 是独立旧任务部署。两处 `MysqlConn` 的目标均为本机 `crea_new`，配置使用高权限账号；只核对了连接属性，不复用该身份。 | 旧 API 和 JobRunner 有独立生命周期。模型、后台和 Text-to-SQL 不使用旧应用凭据。 |
| MySQL | `127.0.0.1:3306`、内网 `:3307` 都返回协议版本字符串 **5.7.31**。没有用 SQL 核实 `VERSION()`、实例 UUID、主从关系或两端是否同一实例。宿主机没找到 `mysql`/`mariadb` 客户端；当前身份无 Docker socket / 免密 sudo 权限。 | 不能按 “MySQL 不存在” 或按 “MySQL 8” 设计。也不能因 3307 有响应就认定它是只读副本。库内表、字段、索引、精确行数、历史起止日期均未签收。 |
| 新版数据库 | PostgreSQL 16 `main` 在 `127.0.0.1:5432` online；安装包 PG 16.15、PostGIS 3.4.2。`app/core/db.py`、`app/models/domain.py`、`migrations/` 属于此栈；代码有 35 个显式 ORM 表，迁移头 `0006_listing_card_office`。`youju_ai_test` 无密码只读连接被拒绝。 | ORM 表数不是任一现场数据库实表数；迁移头不是正在运行的库版本。已有 JSONB、PostGIS、PG upsert 和任务行锁，不是只换连接字符串就能平移 MySQL。 |
| Docker / Nginx / 服务 | `docker`、`containerd`、`nginx`、PG cluster 的 systemd 服务 active；Docker 容器清单未获授权。Nginx 监听 80/443；`youju.conf` 有到 5000 的配置；图片站点配置根目录 `/var/www/storage/img`。5000、5085、3306、5432、6379 有本机监听；5011、5443、8123 有测试服务监听。5010 此次无监听。 | 配置文件、TCP 监听不是旧版 App 端到端验收。无变更、无重启、无容器操作；保留旧代理与支付服务。6379 未核实是否可供本项目使用。 |
| 图片 | `/var/www/storage/img` 是 `/dev/sdd1[/recovered]` 的挂载，旧图在 `treb/house`；没有重扫这个历史库。独立 `storage-test/images/proptx-on` 本次计数 **19,999** 个图片文件、**6,352,355,933** 字节。5011 返回的一套公开详情含 15 张图片；使用项目测试 CA 正常验证 5443，实取一张为 `200 image/jpeg`、JPEG 文件头正确。 | 复用 `image_assets`、分片路径、授权门控、媒体 URL 和旧库只读索引。测试 CA、测试图片授权和单张验证均不等于面向公众的生产许可。 |
| 协议 | 本地 OpenAPI 3.1.0，`1.3.0-draft`，SHA-256 `3de230693c3506cafd1881b84eecc20884dce8d962571e35adf478968ef7444e`；32 个 operation、32 个具名路由。上游固定基线 `04b9bb0752564e60cc0dbad7baf04abab0069505`，本地扩展并未发布至该基线。 | 以 `contracts/CONTRACT_VERSION.md` 为版本记录。当前工作区不是 Git 仓库，本次未对 Flutter 源码或客户端实际反序列化做验收。 |

### API 与可复用能力

- 搜索/详情/附近/市场模块：`app/repositories/listing_repository.py` 和 `app/services/{listing_service,map_service,module_service}.py` 已形成数据查询、访问过滤和卡片序列化路径；普通参数搜索不依赖 LLM。市场模块配置是数据，不应以硬编码的假 ID 补齐空模块。保留 `LockedListing={id,access}`、游标、错误信封和图片门控。
- PropTx：`proptx_client.py`、`proptx_adapter.py`、`proptx_mapping.py`、`proptx_repository.py`。授权 Property 完整实体入 `provider_raw_records`，按校验和关联当前规范化快照；挂牌、成交、房间、媒体、办公室、字典分开。按 `ModificationTimestamp + 资源键` 与 `@odata.nextLink` 分页，live、样本、backfill 游标分离；Worker 有来源开关和队列认领。照片/媒体的变更时间单独处理。历史记录：`HistoryTransactional` 曾返回 403，**未重新使用 AMP token 验证**。库有 `property_history` 表不代表有完整授权历史。
- 同步完整性风险（静态检查，不是线上漏数结论）：`sync_resource` 倒序抓取、有 `max_batches`、每批提交最后一行游标；须测试积压超过一轮上限、相同时间戳、断点和重放。`worker/main.py` 对运行中任务的崩溃恢复、并发入队、重试也需验证。先校准完整性再做趋势统计。
- Agent：`POST /v1/agent/messages` 当前直接 `503 DATA_UNAVAILABLE`。`app/api/deps.py` 不接受未经验证的 Bearer；受保护历史路由尚无可达成功路径，部分 handler 仍为占位。不能仅开启登录就视为会话可用。
- 学校查询/学区房缺数据返回 503，边界可为 pending；新闻有许可筛选。`pending.py` 中订阅/Credit/分析需先鉴权，业务成功协议未确认，保留 501；访客合并策略未确认。`credit.py` 有行锁、幂等键和台账事务；不等于已实现购买、预留、结算、退款和逐次 token 成本计算。
- `module_configs`、`sync_runs`、`subscriptions`、`conversation_messages`、`ai_analysis_versions/cache` 可作设计起点。没发现可供业务直接使用的多模型 Router、统一工具注册中心、统计指标服务、受控 SQL 执行器、版本化多组件消息、dataset 服务和 SSE 可恢复事件流。旧任务目录有统计/学校等名称并不证明结果表的口径、许可和覆盖。

## 2. 数据可用性 / 缺失清单

证据：`/tmp/opencode/youju-property-after.json`（本机 2026-12-06 11:43 的既有只读聚合结果）；本次重新请求 5011 对照。只代表 Toronto/Markham 有界 PropTx 样本，不是旧 MySQL、全省或任一自然月的交易普查。

| 已观测事实 | 可以使用 | 还不能推导 |
|---|---|---|
| 2,199 套，2,199 条关联到当前快照；566 个 Property 元数据字段。挂牌价、ListingContractDate、ModificationTimestamp、City、CityRegion、PostalCode 均 2,199 套有值。 | 联调检索与字段来源；`city / postalCode / cityRegion` 可从已存列读取，不需要重新采集。 | 城市标准 ID、地理边界；卡片契约目前还没有这三个顶层字段。 |
| 成交价、成交日期各 462 条有值；`sale/sold` 184、`rent/sold` 278，本次两次 5011 搜索 `page.total` 分别为 184、278。其余 1,737 条这两项为 null。 | 验证“出售成交”与“出租成交”分流，以及挂牌和成交价格不混用。 | 最早/最晚成交日、覆盖年份、完整城市月度成交量、历史重挂/撤销和库存；不能把 184/278 当成市场总量或折成年率。 |
| `BuildingAreaTotal` 和单位各 249 套有值；`LivingAreaRange` 1,937 套；`LivingAreaUnits` 全缺键；地产经纬度全样本缺键。`DaysOnMarket` 1,010 套有值。 | 精确数值且单位确认的子集可进面积计算；DOM 公布有效分母。 | 不用面积区间中点计算每平方尺价格；无坐标不声称附近、犯罪热图或学区命中。 |
| `ListPriceUnit` 260 套有值；`LeaseTerm` 867 套有值；管理费周期全缺。`BuildingName` 119 套有值，`ListOfficeKey` 全部缺键。 | 字段覆盖诊断、缺值解释。 | LeaseTerm 不是月租周期，楼名不是楼盘 ID，办公室名称不是唯一 key；不能无依据换算月租、净收益或合并楼盘。 |
| 缺授权学校三城市排名、年份/评分方法/学区边界；无已核验的人口、犯罪、按揭费率、土地转让税率及生效区间。 | 有批准的参数可实现纯计算器；其他工具按缺失原因返回不可用。 | 不以模型常识或测试 fixture 冒充排行、税额、社区统计。 |
| 成本、主体与渠道：模型帐号可用性、价目及缓存费率版本、用户身份、套餐与退款口径、WeChat 认证主体/地区/权限均未验。 | 先设计接口与 mock 验收。 | 不假设渠道认证，不将 Credit 等同 token，不以配置里出现费用常量作为商业规则。 |

**旧 MySQL 的补证路径（验收阻塞项）：** DBA 在 DBeaver 选择已批准的库、使用仅 SELECT 的帐号，在只读副本或快照运行同目录 `phase0-mysql-inventory.sql`。返回库版本/实例标识、表清单、列、索引列顺序和**估算**行数；不用提交口令或客户记录。按实际字段映射出挂牌、状态事件和唯一成交事实，在副本精确计数，按 **城市 × sale/rent × 成交月** 给出最早/最晚日、去重笔数、空价格/日期、币种及租期缺失数；单列无交易月份和未知覆盖月份。SQL 附有模板，不预设 `crea_new` 表结构。核对 3306/3307 是否同源、延迟、时区、币制、跨库 ID 和许可。没有这些结果，MySQL 可行性、历史回测和生产统计均不得标作通过。

## 3. 技术架构（待评审）

```text
Flutter / Web / 微信 / ChatGPT App → Channel Adapter → 身份与访问范围
  ├─ 结构化请求 → 预定义工具/现有服务 ────────────────────┐
  └─ AI 请求 → Orchestrator ↔ Model Router → Provider 适配器 │
                 └─ Tool Registry → 同一服务与权限策略 ──────┤
                                  数据访问接口 / Analytics ──┘
                       ├─ MySQL 授权只读视图或副本（历史）
                       └─ 现有 PostgreSQL/PostGIS 授权读模型（当前/空间）
      统计结果 → Dataset → Python 验证的组件与消息事件 → SSE / 历史回放
      独立工作队列 → 摄取、统计重算、订阅匹配、通知；成本与用户台账分别记账
```

1. **存储决策。** MySQL 优先作为合格的历史数据源，不把高负载分析放在旧 App 主库。Phase 1 先抽取只读接口并隔离 DB 方言。备选 A（低改动）：旧库/只读副本供历史，新库做授权读模型、空间、应用状态。备选 B（若必须以 MySQL 为新核心）：在独立实例验证版本、GIS、JSON、锁/幂等、索引和执行计划，再影子读比对、分流、可退回 A。MySQL 5.7 不按 8.0 的窗口函数、CTE、任务锁语义设计。两方案都不双写生产挂牌、不直接改旧库。
2. **模型与编排。** DeepSeek、OpenAI、OpenRouter、Gemini、Qwen、GLM、本地兼容服务实现统一接口；不假定所有提供商的工具调用、JSON、用量报告完全兼容。注册表保存模型 ID、URL、密钥引用、版本化输入/输出/缓存价、context/max output、工具/结构化/推理能力、超时、重试、备用链和启停状态。按权限/数据可发送范围→能力→复杂度→预算/延迟选路；普通筛选直达 DB，意图、分析、长报告分级。服务端校验输入输出和工具结果；多轮会话设步数、token、时间、费用上限，副作用需幂等及确认。故障切换不重复执行工具；每次尝试记录 provider、模型、延迟、实际 token 和计价版本，缺用量标未知，不报零。
3. **工具与分析。** Registry 定义名称、描述、版本、输入/输出 schema、权限、超时、数据依赖和错误码；HTTP 与模型共用同一实现。先复用 `search_properties/get_property_details`；历史、售租可比、租金估算、市场/社区/楼盘趋势、比较、学校、人口/犯罪均有独立可用性状态。按揭、税、毛/净收益和现金流由 Python 计算；订阅、报告分开授权。分析按国家/省/城市/社区/楼盘、物业/交易/状态、卧卫车位、价格/面积和日期组合；先按事件去重，单列停车位、储物间、单间及异常价。建立指标字典（均值/中位数、尺价、量、挂牌成交比、DOM、库存月数、收益率、环比/同比）。日/周/月物化与实时增量结合，支持按受影响分区手动重算。输出分子分母、样本数、来源、周期、方法版本、更新时间及质量状态；没有历史库存/可比租金则不算。
4. **受控 Text-to-SQL。** 工具无法覆盖时启用；用户范围先交给服务端查询策略，模型只见授权语义视图。独立只读帐号，按方言解析完整 AST，只准单条只读查询、准入列/表/函数；执行前做权限和计划检查，限制扫描范围、时长、行数、并发，取消超时查询，结构化记录脱敏审计。不向模型提供 DB 凭据；生产主库不承接自由分析查询。
5. **数据集、UI、SSE。** 授权 dataset 持久化 owner/scope、参数、列、行、来源、样本数、质量、时间和过期策略；缓存键含权限与数据版本。图表只能引用验证过的数据集列，Python 给出数值，模型选择组件和顺序；每个组件有唯一 ID 和判别类型 schema。覆盖文字、指标、全部图表、表格、房源卡片/列表/对比、地图、相册、学校、两种计算器、建议、动作和报告；不接受任意 JS/HTML。事件协议评审 `message_start/text_delta/tool_start/tool_result/component_add/component_update/usage_update/error/message_done`；先持久化再发送，用消息 ID＋单调序号去重和断点重放，支持取消、部分恢复和已完成消息快照。
6. **协议兼容。** 现有 `Message.content` 必填字符串，`Message`/`AgentReply` 禁止额外属性，且 v1 是 JSON 响应。不能直接把 content 改成数组或把成功响应替换为 SSE。建议保留 v1 文本摘要、selection 与 preview；单独协商新版消息/媒体类型、SSE 及 dataset 授权接口，由 Flutter 选择能力，不支持的组件有文本降级。先做共享契约差异与模拟客户端验收，再生成双方模型。锁定内容不进入工具结果、组件、缓存、历史或模型输入。
7. **账户与运营。** Google/Apple/微信身份映射到统一主体。模型实耗与用户计费分别建账；Credit 预留、结算、释放/按策略退款以业务幂等键绑定一次 run。预算覆盖日/月、用户/自动任务两类；管理配置有生效版本、权限、审计和回滚。订阅以结构化条件持久化，定时 DB 匹配不反复调用 LLM；保存去重键、时区、预算、暂停/恢复、手动刷新、通知偏好、运行记录。微信先验签去重并快速响应，再入队；按服务号权限降级文字/图片/H5，OAuth、token、素材和客服消息由独立适配器管理。所有密钥只用受控引用。

## 4. 分阶段实施、拟修改文件与验收

路径为**拟议落点**，新模块名、API 及迁移需评审；本阶段未创建实现。每期交付需附：版本、变更清单、实际测试命令/结果、数据来源/质量、剩余问题及下一期门槛。

| 阶段 | 实施与文件范围 | 出口验收 |
|---|---|---|
| 0 审计（本次） | 本报告、只读 SQL；证据来自运行主机、契约、代码、测试与汇总报告 | 应用基线已核；旧库补证未关。 |
| 1 数据层/协议 | `app/core/db.py`、`app/repositories/`、`app/services/listing_service.py`、`contracts/openapi.yaml`、`contracts/CONTRACT_VERSION.md`、`scripts/generate_schemas.py` 生成物、契约测试；如需只在独立库新增迁移。 | DBA 签收旧库字典与历史；确定来源优先级、锁定策略和 ID 映射；Flutter 同意契约差异；建议先交付市场推荐/已售卡片 `city / postalCode / cityRegion`，来自 `listings.city/postal_code/city_region`，不猜社区 ID，不改 locked 形状。新旧客户端和普通搜索无 AI 验收。 |
| 2 Router/Agent/Tools | 新 `app/services/ai/`、`app/services/tools/`；调整 `app/api/routes/agent.py` 和模型配置；受控 SQL 先禁用。 | 意图→合法条件、多工具组合、故障切换、成本记录；数据不可用为明确错误而非模拟成功；外部真实模型调用需预算与授权。 |
| 3 Analytics | 新分析服务和只读事实查询、预计算 worker；独立库迁移；受控 SQL 策略与审计。 | 已售/已租分开；租金收益、三个城市学校排序（数据未授权时按城市说明缺失）、分层样本与数据质量、SQL 权限和性能测试。 |
| 4 Dataset/UI/SSE | 经评审的新版契约、独立消息事件与数据集存储、Agent 路由、Flutter 渲染器。 | 多图共用同一 dataset；重复/断连/取消/恢复、历史组件一致、越权拒绝，旧客户端仍可读。 |
| 5 账户/Credit/后台 | `app/api/deps.py`、`app/repositories/credit.py`、`app/services/credit_service.py`；新身份适配器、用量/预留结算、后台角色和预算配置。 | 扣/退/预留重试与并发正确，不能跨用户读 dataset；普通搜索不扣费；先鉴权再启用真实工具与支出。 |
| 6 订阅/渠道 | `worker/`、`app/api/routes/pending.py` 及新订阅/通知/微信适配器。 | 定时/手动去重、预算与暂停恢复；微信重复回调只产生一个任务，快速响应，不具备渠道权限则禁用。 |
| 7 性能/部署 | `deploy/` 下独立服务模板、监控与测试环境负载脚本；不覆盖旧配置。 | 对照数据量下的 DB/SSE 延迟分位数、并发/取消、成本红线、授权隔离、灰度/回滚演练。先测基线再定阈值；未经批准不切生产流量。 |

## 5. 本次验证、修改与下一步

| 本次命令/检查 | 实际结果 |
|---|---|
| `PYTHONDONTWRITEBYTECODE=1 .venv/bin/python -m pytest -q -p no:cacheprovider` | **51 passed**，一条 Starlette/httpx 依赖弃用警告。覆盖现有功能，不表示上述未来 14 类场景已通过。 |
| `.venv/bin/python scripts/validate_contract.py`；`.venv/bin/python -m alembic heads` | 契约摘要通过；本地迁移 head `0006_listing_card_office`；没有执行 `upgrade`。 |
| 5011 的 app-config、market/modules、真实公开详情、售/租成交搜索；5443 的已列出图片 | HTTP 200；媒体经 CA 校验；`/docs`、`/openapi.json` 均 404（符合配置）。 |
| `ss -ltnp`、`pg_lsclusters`、服务状态、MySQL 初始握手、挂载/磁盘 | 已记录实测；`docker ps` 权限拒绝、sudo 非交互不可用、PG 测试库直连无口令。未登录旧 MySQL、未写库、未对生产压测。 |

**本次项目文件**：新增 `docs/audit/PHASE_0.md` 和 `docs/audit/phase0-mysql-inventory.sql`。未改业务代码、依赖、共享契约、运行配置、模型选择或服务状态。

**下一步签收**：① DBA 提供只读元数据与售/租历史分布；② 数据负责人确认 PropTx 历史、统计和对模型发送字段的许可；③ 前后端确认读模型选择、协议版本与登录/访问范围。三项未满足前，允许讨论 Phase 1 设计，不批准生产迁库、上线收费或宣称全市场统计可用。
