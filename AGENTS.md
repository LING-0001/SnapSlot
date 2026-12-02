# 项目协作规则

## 日常修改与正式发布

- 日常功能开发、修复和样式调整，修改相关代码、必要文档，并执行与改动相关的增量验证。用户要求 push 时，正常提交并推送即可，不附带版本发布流程。
- 只有用户明确要求打新的正式版本包（例如 v1.0.1）或发布新的 Release 时，才统一更新 GIF、演示录屏、宣传截图、README 展示素材、引导文案/流程/素材等发布配套内容。普通改动不要为了“同步”而重复生成或调整这些内容；用户单独明确要求修改其中某项时，按该要求处理。
- 普通修改不自动升级版本号、生成带新版本号的正式安装包、替换官网 Release 包、创建版本标签或发布 Release。按需进行本地构建和测试不受此限制，本地产物只保留最新一份。

## 发布分支与权限（持久约定）

- 日常在 `main` 开发和推送，只运行源码验证；普通 push 不触发正式安装包构建或发布。
- 用户明确说“推送到 release 分支”“releasevx.x.x”或同义发布指令时，先将准备好的改动提交、推送到 `main`，再把同一个 main 提交推送到指定发布分支。支持 `release`、`releasevX.Y.Z`、`release/vX.Y.Z`；口语中的 `relase` 视为 `release` 拼写错误，不创建错拼分支。
- 明确版本号时同步 `release.json`、两端版本、网站 package / lock、README 和发布说明；版本分支名称须与源码版本一致。未指定版本时使用尚未发布的当前版本；当前版本已发布时默认递增 patch，并在执行前告知采用的版本。
- 发布分支必须来自已推送的 main，使用正常的快进推送；不自动 force push、改写历史、移动或覆盖已发布标签。需要处理分支分叉时先检查原因并保留现有提交。
- 仅 `LING-0001` 可以创建、更新、删除上述 release 分支。GitHub Ruleset `Release branches — owner only` 在个人仓库中仅允许管理员（当前唯一管理员为 `LING-0001`）绕过限制；不得向其他协作者、机器人或 GitHub App 添加绕过权限。若增加新的管理员或迁移到组织，必须重新审查此限制。
- 发布流水线校验原始触发者、重跑者、仓库、分支、main 提交来源和版本，阻止其他账号触发正式发布；权限必须在 GitHub 服务端执行。
- 正式编译、DMG / EXE 打包、Windows 安装与卸载检查、演示素材生成在 GitHub runner 执行；本地仅做轻量验证和文本准备，不先构建安装包再 push。
- CI 检查全部通过后，自动给该 main 提交创建 `vX.Y.Z` 标签，上传安装包、SHA-256、清单、官网部署 ZIP 和六语言素材 ZIP。先上传至草稿并核验附件，最后公开 Release；已公开版本不可覆盖。
- 安装包不再加入 Git。官网构建时自动从对应 GitHub Release 下载并校验安装包，继续使用本站直链。独立更新官网而不发行客户端时，可用 `NEXT_PUBLIC_SNAPSLOT_RELEASE_VERSION` 明确选择已公开的版本，仍须完整校验该版本清单与双端安装包；正式标签构建必须使用自身版本。仅源码 CI 使用 `SNAPSLOT_SOURCE_CHECK_ONLY=1`，该预览不包含安装包，不可拿来部署。
- 发布成功后可下载 CI 的 `media.zip`，将通过验证的 README / 图片 / GIF / MP4 同步回 main；此步骤只下载和提交素材，不重新录制或构建，不回写受保护的 release 分支。

## 产品与官网边界（留不变量，放开视觉演进）

- 产品对外品牌为 **边签 · RimNote**，独立公开仓库为 `LING-0001/RimNote`，官网地址为 `https://rimnote.linglinglab.top/`；内部目录、Bundle ID（`app.snapslot.desktop`）、可执行文件名与构建脚本标识保持 `snapslot` 兼容边界，macOS 应用包名为 `RimNote.app`，Windows 快捷方式与显示名为 `RimNote`。
- 本产品是独立桌面工具，官网与桌面 UI 可按产品定位独立演进视觉风格、配色与布局，不强迫与主站皮肤一致；无产品后端，不依赖私有 API 或内部库。
- 技术栈：官网 Next.js / React / TypeScript；macOS AppKit / WKWebView；Windows WPF / WebView2；共享桌面 UI 保持 `apps/native-ui` 机制。素材授权遵守 `BRANDING.md`，不附带私有参考/验证资料或弃用的旧系统壁纸。
- 官网平台识别（`useDesktopPlatform`）在静态 HTML 阶段不得预写 `data-os="win"` 或 `aria-pressed="true"` / `aria-selected="true"`，且首帧绘制前禁用平台切换过渡，避免 macOS 刷新时闪动。
- 网页交互演示明确只操作当前页面，不冒充控制真实桌面；默认不固定，引导仅在用户实际完成动作后推进，已学会步骤不重复，支持重新体验重置。保留整卡拖拽、双击选字、快捷键、复制小反馈、放大/离线 OCR、独立悬浮窗与 Esc/焦点恢复。
- 语言菜单等 Portal 浮层须与页面主题同步；尊重 `prefers-reduced-motion` 与响应式可读性。
- GitHub README 六语言与 About 围绕真实产品能力（不描述为主动截屏工具），生成入口为 `scripts/readme-build.py`，录制入口为 `apps/website/scripts/readme-media.mjs`；README 图片引用固定到实际图片提交，更新媒体时先提交图片再重新生成 README。

## 桌面端功能对齐与商店沙盒边界

- macOS 与 Windows 共用 `apps/native-ui` 的离线 React 界面并复用官网便签样式，不维护第二套便签渲染。宿主负责真实剪贴板、选中文字、全局快捷键、托盘、显示器定位、离线 OCR、独立悬浮窗、开机自启（macOS `SMAppService`）与跨应用拖放。
- 桌面端不增加首次引导、教学浮层、壁纸、Dock 或周报草稿（这些仅属于官网演示）。
- 核心行为不变量：默认不固定、收取不自动固定、临时展示 4 秒、离开宽限 450ms；普通复制文字不自动收取，不能从旧剪贴板冒充选中文字；放大阅读保持当前固定状态，关闭只返回便签；多张便签时轻量显示 `当前位置 / 现有总数`（单张与空会话不显示）；支持 Space 放大与离线 OCR、`N` 新建文字便签、`F` 拆出独立悬浮窗、Delete 移除、Esc 关闭阅读层或收起。
- 菜单、外观、六语言、开机自启及可编辑全局快捷键在双端保持一致；macOS 状态符号与固定小点使用系统模板图自适应对比，固定才有小点；Windows 菜单按真实托盘/鼠标位置弹出并限制在屏幕内。
- 客户端更新检查仅允许 `github.com/LING-0001/RimNote` 与 `rimnote.linglinglab.top`。
- **Mac App Store 沙盒版**使用 `scripts/build-macos.sh --app-store`：通过 Swift `APP_STORE` 与 NativeUI 构建常量同时隔离官网更新检查与跨应用模拟按键（`AXUIElement` / `CGEvent`）；文字快捷键明确为“收取已复制文字”，另通过 macOS“服务”显式传入选区；启用沙盒与用户选中文件只读权限，界面 CSP 禁止远程连接。隐私政策由 `apps/website/lib/privacy.json` 同源生成，并与 `PrivacyInfo.xcprivacy` 一致。
- Mac App Store 的正式编译、签名、打包和上传仅在用户本机完成，证书/私钥/profile/审核资料只留本机私有目录，绝不进入公开仓库、GitHub Secrets、Actions 日志或 artifacts。
- 已确认图标 PNG 为唯一母版；macOS 图标集与 Windows ICO 均由 `scripts/make-icon.swift` 从同一母版生成。

## 保存、收取与文案边界

- 当前 App 与网页最多 30 张，满额移除最早一张。网页刷新/退出重置；App 为临时会话，正常退出清理，不是长期备份（不承诺崩溃/删除失败时即时擦除全部临时文件）。
- App 自动收取新复制图片；选中文字必须由用户选中并显式快捷键触发；系统/应用禁止选取或复制的内容不支持。
- 本机处理、不主动截屏、不上传便签的承诺以实际源码为准；网页复制/粘贴/拖出后由接收方处理，不扩大为整机承诺。
- 官网保留真实静态下载与系统要求（macOS 13+ Apple Silicon/Intel；Windows x64 Windows 10 1809+/11 + WebView2 Runtime）；用户手动切换平台后不被视口变化覆盖。
- 浏览器 DOM 拖拽不等于跨应用拖拽，网页改动不代表原生同步验收通过。
