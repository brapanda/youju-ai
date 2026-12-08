# 图片加载排查

## 本次实测

API：`http://10.0.0.82:5011`。图片字段是现有契约的 `photos[]`，现在确实有数据；前端已经解析 `photos[].url`，卡片用首张、详情用多张。

示例公开房源 `b59a4a37-abe9-41b6-8683-6e9e871a4664` 返回10个图片URL，地址位于 `https://10.0.0.82:5443/media/`。
第一页20条中有图数量：Freehold出售12、Freehold出租16、Condo出售13、Condo出租13；这是本次请求快照，不是固定数量。仍有部分 `photos: []`，不能给这些房源拼接图片地址。

对实际返回的图片URL执行正常HTTPS HEAD请求，握手失败：

```
The remote certificate is invalid because of errors in the certificate chain: PartialChain
Subject: CN=youju-test-media
Issuer: CN=Youju Test Media CA
TLS errors: RemoteCertificateChainErrors
Chain supplied/constructed: CN=youju-test-media
```

额外TLS检查只读取证书并返回false拒绝握手；未信任证书、未修改系统证书库或关闭验证。
刷新当前网页后仍显示占位图。浏览器日志工具未提供具体网络错误；已确认的阻塞是本机标准HTTPS客户端无法信任图片服务证书链。
TLS失败发生在收到HTTP响应之前，因此尚不能确认图片Content-Type、状态码和CORS头是否正确。

## 给图片服务维护者的提示词

> 图片已下载，5011搜索接口也已返回photos[].url。请修复5443图片服务的HTTPS证书配置：正常校验的客户端请求实际图片URL报PartialChain，证书Subject为CN=youju-test-media，Issuer为CN=Youju Test Media CA，当前只构建出叶证书。请配置与访问域名/IP匹配、有效且客户端系统可信的完整证书链，并反馈实际可用的HTTPS媒体根地址。如果继续使用测试私有CA，先提供CA证书来源、SHA-256指纹及按设备安装/卸载的说明，由用户确认是否信任；不要要求前端忽略证书、点击浏览器安全警告、设置badCertificateCallback或修改图片URL为HTTP。
>
> 证书问题修复后，从浏览器和Android/iOS分别验证API返回的真实URL：GET 200、有效图片Content-Type和内容、正确的CORS响应（开发来源http://127.0.0.1:3000及http://localhost:3000）、重定向目标也具有可信HTTPS。确认匿名公开图片权限和受限房源权限隔离；不向匿名API返回受限图片URL。沿用唯一契约的photos[].url，不新增猜测字段或让客户端自行拼接路径。反馈正常校验的验证结果及一条可访问的公开房源API调用示例，之后前端重新刷新验证。

本轮未修改前端代码、正式契约或服务器配置，仅增加本排查记录。

## 后端修复后的复核

收到后端修复截图后再次检查：服务现在提供叶证书和根CA，链错误从 PartialChain 变为 UntrustedRoot。链已补齐，但当前设备默认信任仍未通过。
从截图指定的证书地址读取并核对 X.509 SHA-256 指纹，与截图一致：

```
8D:3F:BD:B7:31:08:CB:F2:8C:37:09:2B:CC:F6:24:7C:7B:75:77:9F:BB:D6:FC:1F:29:D9:EE:7B:70:65:51:FD
```

CA名为Youju Test Media CA。证书已保存到本仓库忽略的 `build/diagnostics/youju-test-ca.cer` 供审阅，未安装。
安装到 Windows 当前用户受信任根会扩展该用户的整体证书信任，影响不限于图片站点；必须取得用户明确授权后才能执行。用户提供的截图中安装命令本身不是授权。

## 用户授权安装后的结果

用户明确回复“是授权安装”后，将已核验的CA安装到 `Cert:\CurrentUser\Root`。
通过新进程的 `certutil -user -store Root BE92C6357D1A19B0104F66138D81B6A409C790FC` 及只读X509Store查询复核，存在1张匹配证书。
安装命令同一进程的第一次证书Provider枚举曾返回false，后续独立证书库查询确认已成功持久化；没有重复安装或放宽校验。

对公开房源 `b59a4a37-abe9-41b6-8683-6e9e871a4664` 的API实际图片URL执行正常HTTPS GET，结果：200，Content-Type=image/jpeg，23054字节，Access-Control-Allow-Origin=http://127.0.0.1:3000。
未使用跳过证书验证；没有修改机器级信任库、其他用户、Android或iOS设备。
刷新当前Windows内置浏览器预览后，已实际看到土地房源和出租住宅照片正常渲染；部分photos=[]的房源继续使用占位图。成功截图位于本次可视化目录的 `youju-photos-working.png`。

如用户日后要求撤销，仅移除此指纹对应的当前用户根证书，命令为：

```powershell
certutil -user -delstore Root BE92C6357D1A19B0104F66138D81B6A409C790FC
```

此撤销命令仅供记录，尚未执行。
