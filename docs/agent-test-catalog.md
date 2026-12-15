# 游客 Agent：AMP 格式的合成房源库

原始输入由 `scripts/agent_fixture_properties.py` 固定生成，不连接 AMP。使用现有
`map_property` 解析 `Property`，不另建一套 Agent 表：`provider_raw_records` 保存原始
`ListingKey` 和字段，`listings` 保存标准化结果（`ListPrice` 和 `ClosePrice` 分列），
`listing_points` 用于半径检索。测试自然键为来源、区域和 `ListingKey`，房源 UUID
由固定键生成，重建库后测试地址和 ID 不变。

在已运行 Alembic 迁移的隔离 PostgreSQL/PostGIS `*_test` 库中，使用已有的测试环境配置运行：

```sh
.venv/bin/python scripts/seed_test_fixtures.py --skip-dictionary --agent-catalog
```

须启用 `APP_ENV=test`、`TEST_FIXTURES_ENABLED=true`、测试图片目录，并清空 PropTx
凭据。默认不带 `--agent-catalog` 的旧种子流程不变。前端 48363 的隔离启动器已选用
扩展库，无需导入房源文件。同一库重复执行不应增加行数。

每组 24 套，分布在 Toronto 的两个测试区域和 Markham 的一个测试区域。
72 套 `Agent Fixture Lane`、18 套 `Fixture Trend Lane` 和原有基础房源 2 套，总计 92 套。
挂牌、成交日期均为固定样例，不是近期市场数据。

| 在 Agent 输入 | 在没有额外上下文时的核对点 |
|---|---|
| 查 101 Agent Fixture Lane 周围 2 公里内已售公寓，列出成交价和日期 | 5 套，预览 3 套；109 号成交 720,000 CAD，110 号成交 735,000 CAD，111 号成交价未知。 |
| 同一地址、同一范围，改查已租公寓 | 3 套已租公寓（119–121 号），其中 119、120 号的合成租约明确为月租；121 号周期未知。 |
| 查 201 Agent Fixture Lane 周围 2 公里的已售独立屋 | 214 号；不混入第一组的 114 号。 |
| 查 123 Agent Fixture Lane 附近的成交 | 中心没有坐标，要求补充位置；不退回全城搜索。 |
| 2026 年 10 月到 11 月多伦多 Condo 哪个区域涨最多、哪个跌最少？ | Test Ridge +10%；在下跌的区域中 Test Park −2%（Test Grove −6%）。各期每区 3 套，都是成交中位价，不是预测。 |
| 上一个地址周围公寓的投资回报，2026 年 2 月和全市比 | 对 101 号、2 公里范围，4/5 笔有效售价、2/3 笔有效月租。成本未知不填零。 |
| 多伦多居民的收入、语言、族群结构呢？ | 引用多伦多市发布的 2021 年普查资料；收入参考年 2020。不能作为某个街区或个人的数据。 |
| 这个地址的学区呢？ | 沿用明确地址并提供教育局核验入口，不把距离或测试地址当作已核实的入学资格。 |

每组都有已撤牌、受限和缺坐标的记录，首屏只返回公开预览。学校评级、学区归属、净收益与市场预测没有合成结论。
