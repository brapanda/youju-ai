# Youju AI Backend — 当前状态

## 已完成（非破坏性）

- 只读勘察 Ubuntu 24.04.5、Python 3.12、磁盘、nginx/systemd、旧 .NET/MySQL 配置与图片目录；未停止或改写旧资产。
- 新建独立项目骨架：`app/api`、`app/services`、`app/repositories`、`app/models`、`app/schemas`、`worker`、`migrations`、`deploy`、`scripts`、`tests`。
- 独立 venv 与固定依赖已安装；`pytest` 15 passed、`compileall` 通过，Alembic 离线 SQL 生成成功。
- 新建 PostgreSQL 16 + PostGIS 3.4.2 数据库 `youju_ai`；迁移 `0001_initial` 已执行。
- 已验证结果：`alembic_revision=0001_initial`、`postgis_version=3.4.2`、`table_count=25`、`missing_tables=[]`。
- 新增并已应用纯增量迁移 `0002_proptx_resources`：表数 25 → 36，不删除或改写任何现有表/列。
- `fetch_proptx_lookups.py` 已从静态名称清单改为从 `$metadata` 自动发现全部 `LookupName`，并输出 requested/with-values/missing 计数；等待用户重跑后补全字典。
- 已准备隔离测试库脚本：`bootstrap_test_postgres.sh`、test-only env、`run_alembic_test.sh`、`run_python_test.sh`、`run_api_test.sh`、`seed_test_fixtures.py`、`verify_test_db.py`；真正建库/迁移/播种仍需用户带 sudo 执行。
- 资源模型已覆盖：房源、受限字段分离、空间点、事件历史、边界、图片元数据/下载队列、同步任务、Credit 账户/台账/费率、收藏、会话、订阅、推送、新闻、AI 分析版本、模块配置、provider allowlist。
- Credit 台账事务化函数已实现（幂等键 + 行锁 + 余额不足回滚），仅应由 AI 调用触发。
- 图片索引器已实现为只读/默认 dry-run，支持 `house/{MLS}/` 路径；不搬动任何文件。
- 新增纯增量迁移 `0003_image_links`（待用户应用到测试/生产）：为 `image_assets` 增加 `listing_id`、`property_media_id`、`media_key`、`origin`、`storage_root`、`relative_path`、`source_url`、`extension`、`license_status` 及唯一/查询索引；旧文件不移动。
- 新增离线 API 文档：`docs/api-docs.html`（单文件，内联契约与 Redoc）；`./scripts/build_api_docs.sh` 重新生成，`./view-api-docs.sh` 或双击 `view-api-docs.desktop` 打开。运行中的 API 仍禁用 `/docs`、`/redoc`、`/openapi.json`，契约仍以 `contracts/openapi.yaml` 为准。
- 新图片目录采用 `source/region/h1/h2/listing-bucket/order_hash_media.ext` 两级十六进制分片（65,536 桶）+ 房源哈希桶，按千万物业/亿级图片设计；详见 `docs/IMAGE_STORAGE_DESIGN.md`。
- 旧系统图片优先只读索引和 `listing_key/region` 对账，`origin=legacy`；AMP 仅有链接元数据时保持 `pending-license`，不优先下载、不暴露 `MediaURL`。测试 fixture 生成 3 个本地 1x1 PNG，标记 `test-only-fixture`，API 仍返回 `photos=[]`。
- systemd/nginx/env/PostgreSQL bootstrap 和 sudo 包装脚本已提供；env 文件保持 root 专有 0600。

## 契约与 API

- 唯一契约已 vendored：`contracts/openapi.yaml`。
  - 仓库：`https://github.com/brapanda/youju-ai`
  - 分支：`codex/youju-ui-preview`
  - commit：`04b9bb0752564e60cc0dbad7baf04abab0069505`
  - OpenAPI：`3.1.0`，info.version：`1.0.0-draft`
  - SHA256：`81a7680ed71d813612d1f75adb45c422b9fbd5bc5df2a952a1a521cfe15716e3`
- `app/schemas/generated.py` 由该契约生成；测试会校验契约中的成功示例与 501 示例。
- 32 个契约 operationId 与路由一一对应，无额外路径。
- FastAPI 自动 docs/OpenAPI 保持关闭；契约文件是唯一协议来源。
- 已实现模块：App Config、Regions、Listing Options、Listings、Map/Clusters、Schools、Favorites、Agent、Guest Sync、Market Categories/Modules、News、Subscriptions、Credit、Analysis。
- 统一错误封装 `ErrorEnvelope` 覆盖 400/401/403/404/409/422/500/501/503 和未预期错误。
- 公开端点收到无效 Bearer 凭证时返回 401，不静默降级为匿名。
- 订阅、Credit、AI 分析按契约返回 501 `NOT_CONFIRMED`，不执行副作用、不扣费。
- 访客状态同步按契约返回 409 `SYNC_POLICY_UNCONFIRMED`，不写入账户。
- 房源/新闻/Agent 真实来源未接入时返回 503 `DATA_UNAVAILABLE`，不使用合成示例。
- 受限房源只序列化为 `{id, access:"locked"}`；列表、详情、地图均不泄露敏感字段或图片 URL。
- 游标不透明、绑定查询与访问主体；条件变化或伪造游标返回 409 `CURSOR_EXPIRED`。
- 学校独立阈值保持 `null`、`schools=pending`，未复用房源阈值。

## AMP/PropTx 文档要点（已阅读）

- 实现为 RESO Web API / OData v4；根地址 `https://query.ampre.ca/odata/`。
- 认证头：`Authorization: Bearer <access-token>`；元数据请求带 `Accept: application/json`。
- token 在 AMP `Show Token` 时仅显示一次，丢失需重新生成。
- 复制同步应避免 `$top/$skip`，使用 `ModificationTimestamp` + `ListingKey` 时间戳与唯一键分页；`@odata.nextLink` 可按服务端链接续页。
- `$top` 默认 100、上限 10,000；`$skip` 上限 100,000；`$expand` 时 `$top` 上限 100。
- 速率限制 60,000 请求/分钟/账户；429 带 `X-Rate-Limit-Retry-After-Seconds`。
- `PhotosChangeTimestamp`、`MediaChangeTimestamp` 不更新 `ModificationTimestamp`，图片/文档需单独处理。

## RESO 复杂数据结构（0002，待应用）

不为“省事”把全部 RESO 字段塞进 `listings`。`listings` 只保留契约需要的薄索引层；复杂对象拆分如下：

- `provider_raw_records`：原始 RESO JSONB 按资源/键/校验和单独留存，带过期时间与去重；不再写入 `listings.raw_payload`。
- `property_media`：`Media` 资源，图片/文档/虚拟漫游独立，含 `MediaKey`、`MediaURL`、`MediaType`、`MediaModificationTimestamp`。
- `property_rooms`：`PropertyRooms` 资源，房间独立，房间软删除状态单独保存。
- `property_open_houses`：`OpenHouse` 资源独立。
- `property_history`：`History Transactional` 按字段保存 before/after，便于状态/价格/下架事件。
- `reso_members` / `reso_offices`：经纪人与办公室独立，不与房源混存。
- `listing_offices`：`0005_listing_offices` 从已关联的当前 Property 快照回填，每条挂牌最多一个当前挂牌办公室。`listing_id` 关联 `listings.id`，`(source_id, office_key)` 关联 `reso_offices`。表内 `office_name` 是该挂牌的 `ListOfficeName`；目录接口为空也可按 `ListOfficeKey` 分组，无 key 不按名字猜测。后续 Property 同步随接受的新版本更新或清除关系。
- `reso_lookups`：枚举/字典独立；字段含义以 `$metadata` 为准，不靠示例猜测。
- `reso_queue`：变更指针独立，辅助增量同步排障。
- `provider_sync_cursors`：按 `source_id + resource_name + scope_key` 保存 `ModificationTimestamp + ListingKey` 检查点。
- `reso_field_metadata`：保存 `$metadata` 解析出的字段类型/主键信息，作为字段映射依据。

`attributes` JSONB 只用于稀疏的供应商扩展字段，并建 GIN 索引；它不是第二个“大杂烩表”。`listings.raw_payload` / `normalized_payload` 暂不删除：需要备份与明确确认后再做破坏性清理。

## 仍未确认/未实现

- 身份提供商与 Bearer 凭证格式（AUTH-01）未确认；受保护端点当前返回 401。
- AMP/PropTx token 已由用户安全写入 root 专有 env 文件；用户只读校验返回 `metadata_status=200`，token 有效。官方 endpoint 已设为默认 `https://query.ampre.ca/odata/`。
- `$metadata` 与 Lookup 字典已保存为 `/tmp/opencode/proptx_metadata.json`、`/tmp/opencode/proptx_lookups.json`（只含 schema/字典，不含 token）。旧静态名称抓取得到 151 值/12 个 LookupName；脚本现已改为自动发现 158 个名称，等待重跑。已按真实字段实现只读增量 adapter：`ModificationTimestamp + ListingKey` 游标、`@odata.nextLink` 逐字跟随、原始对象入 `provider_raw_records`、子资源分表写入。
- `docs/proptx` 文档生成器支持本地 JSON 与 `--from-db`，README/entities 会标明数据来源。`--from-db` 只反映已同步的字典值，不能用它替代完整本地 Lookup 文件；本地 JSON 重跑后需重新生成文档。
- 实测 AMP 的 `$filter` 不支持 `gt/ge`（返回 400 / 1109 Boolean 与 DateTimeOffset 不兼容），因此同步改用 `ModificationTimestamp desc,ListingKey desc` 服务端排序 + 本地游标比对，遇到游标即停止，不用 `$filter`。
- 实测账号未包含 `HistoryTransactional`、`Member`、`Queue` feed（403 / 1109），同步会把这些 resource 标记为 `provider denied resource` 并继续其他资源。`Office` 可访问但返回空集。默认启用资源为 `Property,Media,PropertyRooms,OpenHouse,Office,Lookup`；如需变更，写 `module_configs['proptx.resources']`。
- `Active Under Contract` 已确认含义为“已收到 offer，但仍属 Active”；映射为 `Active`，并在 `normalized_payload` / 原始记录中保留 `underContract`、`offerReceived` 标记，不新增契约外 API 字段。
- 新增 `--backfill` 模式：用 `backfill:<region>` 独立游标向更早数据推进，可重复续跑，不影响实时增量游标。
- DB->API：`listing-options.propertyTypes` 现在返回受控 PropertySubType 字典；Property 同步写入 `propertyTypeId/propertyTypeLabel`；列表/详情可返回 `propertyType`。`property_media` 元数据已接入服务层，但在图片授权未确认前不对外暴露 `MediaURL`，`photos` 仍为空数组。
- `0002_proptx_resources` 已应用；生产库同步与 backfill 已由用户执行，仍需用 `scripts/verify_proptx_sync.py` 复核计数。同步默认关闭，需显式执行 `scripts/enable_proptx_source.py --enable`（写 provider allowlist 与 ModuleConfig）后才会写数据。
- 独立 worker 已接入 PropTx sync handler：按 `sync_interval_minutes` 生成幂等 `SyncRun`，`FOR UPDATE SKIP LOCKED` 认领，受控配置关闭时标记 `skipped` 而不写数据；图片下载 handler 已实现，但只处理显式创建的 `image_jobs`，不会由元数据同步自动触发。
- 未知/未映射状态（例如 `Pending`、`Incomplete`）不再丢弃：原始状态小写存入 `listings.status`，`normalized_payload.sourceStatus` 保留原值；契约 `status` 是可选的，因此这些行照常返回但不猜成 `Active/Sold/Delisted`。未知 `TransactionType` 仍跳过，因为契约要求 `transaction`。
- 未知 `PropertyType` 也保留在内部 payload，契约 `category` 可选，不再因此丢弃整条房源；`propertyType` 仍按受控字典输出。
- 学校数据源、排名/成绩尺度、年份、边界版本与许可未提供；学校查询返回 503，边界仅返回 `pending` 空状态。
- 新闻来源、翻译责任与授权待确定；仅读取 `license_status=approved` 的已授权记录，否则返回 503。
- 契约未定义 push、tools、admin 管理写入、AI 分析版本详情的成功响应；`AgentReply` 也没有 `mapContext` 字段，客户端应使用 `selection` 查询地图；不独立发明路径或字段。

## 隔离测试库（已建立并验证）

- 目标库/角色：`youju_ai_test` / `youju_ai_test`；独立 env：`/etc/youju-ai/youju-test.env`（root 0600），不含 `PROPTX_API_KEY`。
- 包装脚本通过 `env -i` 清空继承环境，强制 `APP_ENV=test`、`TEST_FIXTURES_ENABLED=true` 和空 token；API 默认 `127.0.0.1:5011`，不触碰生产 5010。
- 播种器只在 `app_env=test` + `test_fixtures_enabled` + 数据库名 `_test` + 无 token 时运行，并再次核对 `current_database()`；非 fixture 行拒绝覆盖。
- 字典从本地 `$metadata`/Lookup JSON 导入 `reso_field_metadata`/`reso_lookups`；两个合成房源标记为 `test-only-fixture`，其中一个 `access_locked=true`，媒体只有内部元数据、无 `MediaURL`。
- 测试图片：公开 fixture 2 张、锁定 fixture 1 张，均为本地生成 1x1 PNG，写入 `IMAGE_STORAGE_ROOT`（测试路径），`image_assets` 标记 `origin/status/license_status=test-only-fixture`；未从 AMP 下载，API 仍 `photos=[]`。
- 测试库不创建 active provider allowlist，显式关闭 PropTx live sync；fixture 永不作为生产数据源。
- 用户执行顺序：`./deploy/bootstrap_test_postgres.sh` → `./deploy/run_alembic_test.sh upgrade head` → `./deploy/run_python_test.sh scripts/verify_db.py` → `./deploy/run_python_test.sh scripts/seed_test_fixtures.py --metadata /tmp/opencode/proptx_metadata.json --lookups /tmp/opencode/proptx_lookups.json` → `./deploy/run_python_test.sh scripts/verify_test_db.py` → `./deploy/run_api_test.sh`。
- 新增图片迁移/测试 fixture 一键刷新：`./update_test_images.sh`；执行 `0003_image_links`、重播种并验证 3 个测试图片文件。应用后需重启测试 API。
- 字典完整性还需用户先重跑 `./deploy/run_python.sh scripts/fetch_proptx_lookups.py`，确认 `lookup_name_filter_count=158`，再重新生成 `docs/proptx`，缺失值保持 missing。
- 用户已执行一键 setup：Lookup 实测 `6527` 值 / `151` 名称 / 仅 `7` 个名称仍缺值；测试库与测试 API 已运行。
- 为 Windows Codex 跨路由器访问，用户同意用 UPnP 添加两条临时映射：TCP `10.0.0.82:8123 -> 192.168.50.166:8123`（交接包）和 TCP `10.0.0.82:5011 -> 192.168.50.166:5011`（测试 API）。已实测两个地址均返回 200；`remove_upnp_ports.sh` 可删除映射。
- 实测 `/v1/app-config`、`/v1/listing-options`、`POST /v1/listings/search`、`POST /v1/map/listings` 均返回 200；公开 fixture 返回完整 contract 字段，`photos=[]`；锁定 fixture 仅返回 `{id, access:"locked"}`；无效 Bearer 返回 401 `AUTHENTICATION_REQUIRED`。
- 修复并回归：仓储层同时接受 wrapped/unwrapped `ListingSelection`，避免路由传 `.root` 后触发 500；`pytest` 32 passed。
- 地图聚合成员列表契约要求按价格升序；`by_ids` 已改为 `price ASC NULLS LAST, id ASC`，新增 SQL 回归测试；`pytest` 33 passed。运行中的测试 API 需重启后生效。

## Markham / Toronto 样本数据

- 一键入口：`./download_sample_batch.sh`（或双击 `download-sample-batch.desktop`）。默认目标：Markham + Toronto，2,000 套房源，每套最多 10 图，总计最多 20,000 图 / 30GB。重跑可恢复：先统计测试库已有样本房源，只补差额；样本游标独立，不重复下载已有图片。
- 图片文件名包含完整媒体身份的哈希，避免多个 MediaKey 共享前缀时截断后落到同一路径触发 `uq_image_asset` 冲突；非图片媒体（PDF、视频等）只保留元数据，不进入下载预算。
- 只写隔离库 `youju_ai_test` 和测试图片目录；脚本会拒绝非 `_test` 库、拒绝生产库 URL。生产 token 只在 root 进程内存中用于只读 AMP 请求，绝不写入测试 env、数据库或状态文件。
- `scripts/download_sample_batch.py` 先探测 AMP 是否接受 `City eq` 组合/单城市过滤；若都不接受则退化为按时间倒序扫描 + 本地城市过滤。样本使用独立游标 `sample:gta:v1:*`，不修改 live 增量游标。
- 所有 AMP 状态都会保留；未知状态不猜映射。Media 元数据按样本 listing key 分批拉取，图片路径使用分片目录；下载状态 `pending-license -> downloaded/missing/failed`，`license_status=pending-review`。
- 测试 API 通过 `ALLOW_DB_LISTINGS=true` 读取已同步数据；仅测试服务启用 `IMAGE_EXPOSE_PENDING_LICENSE=true`。`photos[].url` 指向 `https://10.0.0.82:5443/media/...`，由独立测试 HTTPS 媒体服务提供，以满足契约 `Photo.url` 的 `^https://` 约束；契约本身不改。生产保持关闭、不启动该媒体服务。
- 测试 HTTPS 媒体证书由本机测试 CA 签发。Windows 端先核对公开证书文件的 SHA-256，再导入当前测试用户的信任库；详见 `docs/CODEX_HANDOFF.md`。
- 进度文件：`/tmp/opencode/youju-sample-status.json`；交接服务运行时同时可访问 `http://10.0.0.82:8123/sample-batch-status.json`。只含计数，无 token、无 payload、无图片 URL。
- 校验：`./deploy/run_python_test.sh scripts/verify_sample_db.py`。完成后执行 `./restart_test_api_lan.sh`，它会先启动测试 HTTPS 媒体服务（5443），再重启 5011 API，使图片门控生效。
- 说明与限制见 `docs/SAMPLE_BATCH.md`。图片仍为 `pending-review`，只供测试联调，不能视为生产可公开素材。

## 运行方式

```bash
cd /home/dell/youju-ai-backend-dev
source .venv/bin/activate
pytest -q
python scripts/validate_contract.py
# 新库迁移（env 文件 root 专有时）
./deploy/run_alembic.sh upgrade head
./deploy/run_python.sh scripts/verify_db.py
# PropTx 同步（默认关闭；先确认许可，再显式开启）
./deploy/run_python.sh scripts/enable_proptx_source.py --enable
./deploy/run_python.sh scripts/sync_proptx.py --resources Property --max-batches 1
# API
uvicorn app.main:app --host 127.0.0.1 --port 5010
python -m worker.main
```

## 环境假设

- Ubuntu 24.04.5 LTS；Python 3.12.16（项目 venv）；PostgreSQL 16 / PostGIS 3.4.2。
- 新 API 使用 `127.0.0.1:5010`；旧 nginx `youju.ca -> localhost:5000` 未改动。
- 密钥只在 `/etc/youju-ai/youju.env`（root 0600）或受控环境变量中；仓库不含密钥。

## 未解决风险

- `/data` 已用 90%；`/var/www/storage/img` 约 6.2T，`/data/recovered/treb/house` 约 346.9 万个 MLS 子目录；图片索引/下载必须分批、限速、dry-run 审计后再执行。
- 旧 `Youju.JobRunner.dll` 仍在运行且 CPU 占用很高；未触碰，需另行确认是否与新 worker 并行。
- 旧 MySQL 未在本机发现服务/客户端；旧数据导入需先做只读快照和许可核对，且需单独计划确认。
- 图片文件未移动、重命名、转码或删除；索引器默认 dry-run。
