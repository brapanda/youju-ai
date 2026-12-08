# 市场模块和测试房源如何设置

市场不是通过前端点击搜索词后才生成模块。App 自动读取后端：

1. `GET /v1/market/categories`：分类标签。
2. `GET /v1/market/modules`：已发布且可见的模块，按 `order` 升序。
3. `GET /v1/market/modules/{moduleId}/listings`：每个模块独立的房源与游标分页。

本次复查：分类和模块均为200空列表；默认出售搜索只有2条记录，`hasMore=false`，不是App截断。需在测试后端补充fixtures和发布配置。
交接包只有契约、说明和生成schema，没有后端应用、数据配置目录或管理页面。契约也没有已确认的管理写入/发布API，因此这里不能凭空增加后台操作按钮或调用猜测的POST地址。

## 交给 OpenCode 的具体任务

将以下任务交给维护 Ubuntu 测试后端的 OpenCode：

> 依据现有 contracts/openapi.yaml，仅更新5011测试环境的数据初始化和市场配置，不触碰5010生产、旧数据库或真实供应商数据。补充约24条明确标记test-only-fixture的测试房源，覆盖出售/出租、Freehold/Condo/Commercial、Active/Sold/Delisted、多种价格/户型和锁定记录，至少可验证两页游标结果。所有ID由测试后端建立，切勿沿用示例占位ID。图片授权未确认仍返回photos=[]。锁定响应必须只有id/access。发布3个分类和4个独立的listingCollection模块：推荐轮播carousel、城市公寓horizontal、家庭住宅masonry、租房精选table；按order排序，设置visible=true，categoryIds引用真实创建的分类ID，selection使用契约FilterSelection或IdSelection。模块房源端点必须执行各自selection及权限，不能全部返回同一份未筛选列表。管理写入API尚未确认，不新增猜测的公开管理端点，优先使用测试后端已有的fixture/seed/config机制。完成后验证三个GET接口及每个模块房源分页，并反馈实际配置文件/命令，之后才能形成用户可操作的管理流程。

这是测试数据扩充建议，不是已经执行的后端改动。

## 单个模块的契约示例

以下仅说明结构，不能当作现有后台导入文件或实际ID；应由后端按其已存在的配置机制写入：

```json
{
  "id": "REPLACE_WITH_BACKEND_MODULE_ID",
  "type": "listingCollection",
  "layout": "horizontal",
  "title": {"zh": "城市公寓", "en": "City condos"},
  "subtitle": {"zh": "出售公寓精选", "en": "Condos for sale"},
  "order": 20,
  "visible": true,
  "categoryIds": ["REPLACE_WITH_BACKEND_CATEGORY_ID"],
  "selection": {
    "kind": "filters",
    "filters": {"transaction": "sale", "category": "Condo", "sort": "priceAsc"}
  }
}
```

`layout` 可使用当前App支持的 `carousel`、`horizontal`、`masonry`、`table`。
`visible=false` 的模块不应从公共模块接口返回；修改后在市场下拉刷新即可重新读取。
新增/修改API字段或正式管理端流程，必须先修改并确认唯一契约，再实现。

## 当前前端修正

- 空模块提示占满内容宽度并居中。
- 收藏使用缩略图加文字的紧凑行，不再使用详情大卡。
- 锁定房源点击直接打开登录页；图片框和文字框分别做毛玻璃，模糊sigma=2.6、表面遮罩alpha=0.12，前景锁和13px“登录查看”清晰。当前接口仅id/access，不接收或藏入真实敏感字段。缩略图底部到列表外框保留至少28px（行内14px、列表底部14px）。
- 登录页目前为明确标注未接入的入口，不收集密码、不虚构登录接口或登录成功。

本轮修改文件：`lib/ui.dart`、`lib/features/market/market_page.dart`、新增 `lib/features/auth/login_page.dart`、`test/widget_test.dart`、`README.md` 和本说明；未修改契约和后端。
验证：13项页面测试通过，包含锁定房源直达登录、收藏行高度小于125、空状态水平居中，以及390/600屏宽下标题、买租行和列表左右外延一致（内容区两侧20px）；静态检查无问题。Android debug APK 更新构建；未安装真机。
