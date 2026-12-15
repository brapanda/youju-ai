# 图片存储与链接设计

## 目标与边界

- 新图片存储与旧系统 `house/{MLS}/` 完全分开。
- 不移动、不重命名、不删除旧图片。
- 不因为测试 fixture 去调用 AMP 下载真实图片。
- 图片规模按千万物业、千万级图片以上设计。
- 旧系统图片后期优先盘点、索引、对账；AMP 只作为缺口补充，不作为第一优先级。

## 目录层级

新存储由 `IMAGE_STORAGE_ROOT` 指定，目录结构：

```text
<root>/<source>/<region>/<h1>/<h2>/<listing-bucket>/<order>_<hash>_<media>.<ext>
```

示例：

```text
/data/youju-ai/images/proptx-on/on/4f/a2/3c91d0a8b7e65421/0000_a18f3c92d1b4_photo-1.jpg
```

层级说明：

| 层级 | 作用 |
|---|---|
| `source` | 来源，例如 `proptx-on`、`legacy-treb`、`test-fixture` |
| `region` | 地区，例如 `on` |
| `h1` | 哈希第 1 段，2 位十六进制 |
| `h2` | 哈希第 2 段，2 位十六进制 |
| `listing-bucket` | 房源稳定键的 16 位哈希，避免单个目录堆积 |
| 文件名 | 顺序 + 哈希 + media key，`status` 不写进文件名 |

`h1 + h2` 提供 `16^4 = 65,536` 个分片。按 1,000 万套房、每套 10 张图估算：

- 约 1 亿张图片
- 平均每个分片约 1,500 张图片
- 平均每个分片约 150 个房源目录

不会出现单个目录承载千万文件的情况。

房源键使用 `house_id`；旧数据没有 `house_id` 时使用 `source + region + listing_key` 哈希。MLS/listing key 和 house id 保留在数据库，不直接作为任意目录名，避免大小写、斜杠、中文和特殊字符问题。

## 数据库链接

`image_assets` 现在同时支持：

- 旧系统本地文件
- AMP 媒体元数据
- 测试 fixture
- 未来其他来源

关键字段：

```text
source              来源代码
region              地区
listing_key         MLS/供应商 listing key
external_listing_id 供应商房源 ID
listing_id          新 listings.id
property_media_id   property_media.id
media_key           供应商 MediaKey
house_id            房源稳定 house id
origin              amp / legacy / test-only-fixture
storage_root        存储根目录
relative_path       新分片相对路径
file_path           实际绝对路径
source_url          内部 AMP 链接，不对外返回
extension           文件扩展名
sort_order          图片顺序
status              资产处理状态
license_status      图片许可状态
checksum_sha256     文件校验
file_size           文件大小
width / height      尺寸
fetched_at          实际落盘/获取时间
```

唯一约束防止重复：

```text
(source, region, listing_key, file_path)
(source, region, listing_key, media_key)
(source, storage_root, relative_path)
(property_media_id)
```

## 状态约定

`origin`：

```text
amp                  AMP 媒体元数据
legacy               旧系统已有文件
test-only-fixture    仅测试数据
```

`status`：

```text
pending-license      只有链接/元数据，尚未获准下载
pending-download     已获准，等待下载
downloaded           已落盘，待校验或已校验
indexed              旧系统文件已索引
missing              记录存在但文件缺失
failed               下载/校验失败
test-only-fixture    仅测试文件
```

`license_status`：

```text
pending-review       许可未确认
approved             已明确确认
blocked              不允许使用
test-only-fixture    仅测试
```

没有明确许可时，AMP 资产只能是 `pending-license` / `pending-review`。

## 旧系统整合

旧系统目录：

```text
/var/www/storage/img
/data/recovered/treb/house
```

处理顺序：

1. 只读扫描旧目录，默认 dry-run。
2. 按 `house/{MLS}/` 记录 `listing_key`、绝对路径、顺序、大小、校验值。
3. 写入 `image_assets`，标记 `origin=legacy`、`status=indexed`。
4. 用 `listing_key + region + source` 对账新 `listings`，匹配后才关联 `listing_id` / `house_id`。
5. 无法匹配的记录保留为待人工审计，不猜测、不合并、不删除。
6. 不移动旧文件；新目录只用于新增资产。

旧系统已有图片优先复用。只有旧系统缺失、且图片许可明确确认后，才从 AMP 下载缺口。

## API 与授权

- `photos` 目前仍返回 `[]`。
- 不返回 `file_path`、`source_url`、`MediaURL` 或内部存储目录。
- 只有图片许可确认后，才新增对外图片 URL 转换。
- 受限房源不进入图片、坐标、数量或边界。

## 测试数据

测试 fixture 会生成 3 个本地 1x1 PNG：

- 公开 fixture：2 张
- 锁定 fixture：1 张

全部标记：

```text
origin=test-only-fixture
status=test-only-fixture
license_status=test-only-fixture
```

文件写入：

```text
/home/dell/youju-ai-backend-dev/storage-test/images/...
```

测试脚本带三重保护：

- `APP_ENV=test`
- `TEST_FIXTURES_ENABLED=true`
- 数据库名以 `_test` 结尾
- 存储根目录字符串必须包含 `test`
- 不接受任何 PropTx token

这些文件不是 AMP 下载，也不会成为生产 fallback。

## 执行命令

应用新增迁移并刷新测试图片：

```bash
/home/dell/youju-ai-backend-dev/update_test_images.sh
```

或双击：

```text
update-test-images.desktop
```

它会执行：

1. 确保测试 env 含 `IMAGE_STORAGE_ROOT`
2. `alembic upgrade head`
3. 重新播种测试 fixture 和图片
4. 只读验证图片资产与文件
