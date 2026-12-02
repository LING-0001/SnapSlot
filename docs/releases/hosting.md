# 发布分支、GitHub 打包与官网部署

日常在 `main` 开发和推送。`Verify SnapSlot` 运行源码版本、网站、原生界面及两端编译检查，不生成正式安装包，不创建 Release。

## Mac App Store 构建

官网发行与商店发行共用源码，通过编译配置区分，不改 Bundle ID。商店版不能读取其他应用的辅助功能选区或模拟复制按键；文字快捷键改为“收取已复制文字”，另可通过系统“服务”显式传入选区。原有图片收取、新建/编辑、离线 OCR、悬浮窗和拖放继续保留，实际跨应用行为须由商店签名构建验收。

本地开发验证（不是正式商店包）：

```sh
./scripts/build-macos.sh --app-store
python3 scripts/check-macos-app-store.py
```

产物为 `artifacts/macos-app-store/RimNote.app`，采用开发用 ad-hoc 签名并启用沙盒。Swift 的 `APP_STORE` 和 NativeUI 构建常量必须一起使用；脚本会同步设置。沙盒文件访问仅开放用户选中文件只读，WKWebView 加载离线资源需要网络客户端 entitlement；UI 的 CSP 禁止远程连接。商店版不包含 GitHub 更新检查，由 App Store 更新。沿用 Bundle ID，切换发行渠道先退出旧版；不自动迁移或清空官网版数据，也不承诺同时运行。

正式商店包在用户本机编译、签名和打包。证书、私钥、profile、签名配置、审核联系人及未公开送审素材只保存在本机私有目录；不写入公开仓库、GitHub Secrets、Actions 日志或 artifacts。公开 CI 只验证源码和无凭据的开发沙盒包，不承担商店签名或上传。

本机流程仍须核验 profile 的有效期、团队与显式 App ID，以及应用和安装器身份。官网 Developer ID 证书不能替代 Mac App Distribution / Mac Installer Distribution。商店包不走官网公证流程，也不创建 GitHub Release。商店签名工具与个人配置由本机私有运维入口维护。下载的 profile 只复制内容字节；签名前清除构建副本中的 `com.apple.quarantine`，打包后展开 PKG 再检查全部文件，防止触发 ITMS-91109。不修改原始下载文件的隔离属性。

用 Transporter 上传 PKG 后，在 App Store Connect 选择 macOS 构建，填写价格/地区、年龄分级、出口合规、隐私声明、支持链接和真实截图。隐私政策源码与离线政策同源，公开地址为 `https://rimnote.linglinglab.top/zh-Hans/privacy/`（其他五语言同路径）；必须先部署并确认该 URL 可访问，不能将仅有源码的页面视为已上线。

审核备注说明菜单栏入口、顶部停留展开、快捷键“先复制后收取”、macOS Services、正常退出清理临时会话与离线 OCR。先用 TestFlight 验证真实安装、拖放、Services 菜单、全局快捷键、多屏和自启，再送审。现有版本号不会因这项改造自动提升。

## 明确要求发布时

用户说“推送到 release 分支”或“releasev1.2.0”后：

1. 在 main 准备版本号、发布说明及 README，提交并推送。明确版本号优先；未指定时使用当前未发布版本，已经发布则默认递增 patch。
2. 将该 main 提交正常推送到 `release`、`releasev1.2.0` 或 `release/v1.2.0`。例如 `git push origin main:releasev1.2.0`。日常 main push 和手工 tag push 均不触发正式发布。
3. `Publish release` 校验发布者是 `LING-0001`，重跑者也是该账号；源码提交须在远端 main 历史中，版本须与版本分支、两端项目和网站一致。已经公开的版本会被拒绝，不覆盖安装包或标签。
4. GitHub 的 macOS runner 导入 Developer ID 证书到独立临时钥匙串，从这个提交编译 Mac 双架构应用及 Windows x64 自包含应用。Mac 应用启用 Hardened Runtime 和安全时间戳，完成签名、公证、附加票据和 Gatekeeper 检查后执行原生冒烟检查；生成 DMG 后再签名、公证、附加票据和验证，最后生成清单与 SHA-256。Windows runner 实际安装、运行界面冒烟检查并卸载，确认用户文件保留。
5. Ubuntu runner 刷新六语言截图、引导、GIF / MP4 和 README，并构建包含完整安装包的静态网站。
6. 全部检查通过后，以最初触发的提交 SHA 创建 `v1.2.0` 标签，先上传并验证草稿附件，再公开 GitHub Release。

失败后可由同一个 owner 重跑；草稿可为同一提交续传，也可由 owner 用后续 main 提交更新；已有标签不得改指向。发布前还会检查分支是否已前进，过期构建不会公开。失败不公开半成品。并发发布串行执行，新的 main 开发不会取消发布。未更改版本不得再次发布已经公开的版本。

正式发布不需要本地 Swift 双架构编译、.NET 自包含发布、NSIS、dmgbuild 或演示录屏。仅本地开发测试时按需使用这些工具。

## 只有 owner 可以修改 release 分支

仓库服务端启用 Ruleset **Release branches — owner only**，配置源文件是 `.github/release-branches.ruleset.json`，匹配：

- `release`
- `releasev*`
- `release/v*`

规则限制创建、更新、删除和非快进推送，只允许管理员绕过。目前这是个人仓库，唯一管理员为 `LING-0001`；普通写权限协作者和 GitHub Actions 未获绕过权限。规则不影响 main。

新增管理员、迁移仓库到组织或修改绕过列表时，必须重新审查“仅 owner”是否仍然成立。workflow 内的 actor 校验是额外防线，不能代替服务端分支保护。

## Release 附件

- `SnapSlot-X.Y.Z-macOS-universal.dmg`：macOS 13+，Apple Silicon / Intel，拖入“应用程序”安装。
- `SnapSlot-X.Y.Z-windows-x64-setup.exe`：Windows 10 / 11 x64，包含 .NET；缺少 WebView2 时从微软官方地址联网安装。
- `manifest.json`、`SHA256SUMS.txt`：安装包路径、版本、大小和校验值。
- `SnapSlot-X.Y.Z-website.zip`：可直接部署的完整静态网站，包含本站下载文件。
- `SnapSlot-X.Y.Z-media.zip`：本次生成的 README、六语言截图、引导素材和 GIF / MP4。发布后可将此 ZIP 中的 README 与 docs 素材同步回 main，无需重新生成；不要回写 release 分支。

同步经过校验的媒体 ZIP 后，先提交 `docs/media`，再执行 `python scripts/readme-build.py --pin-assets-only`。该模式保留 CI 已验证的发行说明及安装状态，只把本地素材引用固定到实际图片提交，不需要为了更新图片链接再下载两端安装包。最后提交 README 与 `docs/readme`，只推送 main。

历史 Release 保留。安装包不再跟踪在 Git 中；已有历史提交和 v1.1.0 Release 不改写。

## 官网部署

保留相对下载 URL `/downloads/vX.Y.Z/...`，浏览器直接下载本站安装包。可以直接解压本版 `website.zip` 到站点目录；也可以在服务器拉取 main 后构建：

```bash
git pull --ff-only
npm ci --prefix apps/website
npm run build --prefix apps/website
```

构建默认从源码版本对应的 GitHub Release 下载两个安装包、清单和 SHA-256。只更新官网、继续使用已发布客户端时，可显式指定下载版本：

```bash
NEXT_PUBLIC_SNAPSLOT_RELEASE_VERSION=1.1.1 npm run build --prefix apps/website
```

指定版本必须已经公开，页面链接和附件校验使用同一版本；正式标签构建必须使用自身版本。已有完整且校验通过的缓存会直接复用；下载不完整或校验失败会阻止构建。构建产物为 `apps/website/out/`，须同步整个目录，包括 downloads。

服务器只需要 Node.js，不需要 Swift、.NET 或安装包工具。如果要单独准备缓存：

```bash
node scripts/fetch-release.mjs
node scripts/verify-release.mjs
```

只有 CI 源码预览可设置 `SNAPSLOT_SOURCE_CHECK_ONLY=1`。这个模式只验证版本并构建页面，不下载、不包含安装包，不属于可部署产物。

Nginx 的 root 指向静态产物目录，保持已有附件下载与 Range 配置。项目自带静态服务器同样支持 HEAD、附件 MIME、ETag 和单段 Range。部署后检查 DMG / EXE 为 200，断点请求为 206。

## Mac Developer ID 与公证配置

已公开的 v1.1.2 Mac 包仍为 ad-hoc 签名、未公证；新流程需要以下配置和实际公证通过后才能发行签名包，不覆盖已经公开的附件或校验值。Windows 签名状态不变。

在 `LING-0001/RimNote` 的 GitHub Actions Secrets 中配置：

| Secret | 用途 |
| --- | --- |
| `MACOS_CERTIFICATE_P12_BASE64` | 包含私钥的 Developer ID Application 证书 `.p12`，以 Base64 编码 |
| `MACOS_CERTIFICATE_PASSWORD` | 该 `.p12` 的导出密码 |
| `APPLE_ID` | 开发者 Apple 账号 |
| `APPLE_APP_SPECIFIC_PASSWORD` | 该账号为公证生成的 App 专用密码，不能使用登录密码 |
| `APPLE_TEAM_ID` | 证书所属的 10 位 Developer Team ID |

证书应为 **Developer ID Application**；Apple Development / Apple Distribution 不能代替官网分发证书。Xcode 的 Apple Accounts → Manage Certificates 可以创建证书。公证密码由账号持有人在 Apple 账号的安全设置中生成；不要写入源码、文档、日志或聊天，也不要提交 `.p12` 或私钥。创建证书及将凭据存入 GitHub Secrets 前由账号持有人授权。

`setup-macos-signing.sh` 在 runner 上验证证书团队和公证凭据，并将临时钥匙串加入签名搜索范围，保留原有搜索项与默认钥匙串；`cleanup-macos-signing.sh` 在成功或失败后恢复搜索列表并删除独立钥匙串。打包脚本只在资源齐全后做最终签名，不授予额外的 Hardened Runtime 例外权限。应用与 DMG 均须由 Apple 返回 `Accepted`，并通过 `stapler validate` 与 `spctl`；凭据缺失、超时、拒绝或验证失败都会阻止发布，不回退到临时签名。

`manifest.json` 保存实际签名方式、团队和两次公证的 submission ID。校验值在最终 DMG 附加票据后计算。首次公证处理可能较慢；每次最多等待 60 分钟，先记录 submission ID 再等待。失败时 CI 保存 `mac-notarization-checkpoint`，其中只有提交的签名包及其 ID、团队、摘要，没有凭据。超时后须先查询原 submission 状态及日志，不能把“已上传”当作“已通过”，也不要立即重复提交。macOS 仍可能出现正常的首次打开确认，签名与公证不等于取消所有系统提示。

恢复原提交时，必须先从检查点还原同一份应用产物，不能重新编译后仅凭旧 ID 复用公证。只有恢复了原产物，才可在恢复期间设置 Actions variable `SNAPSLOT_NOTARY_REUSE_APP_SUBMISSION` 为原 ID。流程核对原状态为 `Accepted`，对实际签名的应用获取并验证匹配票据，再通过 Gatekeeper；任何一步失败均停止。标准流水线重新编译时应移除该 variable，为最终构建提交新的公证。恢复结束后同样移除临时 variable；DMG 仍须完成自己的公证与票据验证。

要求来自 [Apple 的 macOS 公证说明](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)；本地 `scripts/build-macos.sh` 仍使用开发用 ad-hoc 签名，不能作为正式下载包。
