# Rankumi · 番谱

> 看过的番，终有一谱。
>
> 仓库：<https://github.com/StarryCognet/rankumi>（公开）

把 Bangumi 收藏和 B 站番剧放进同一张谱：**分级 S/A/B、数字 1→N、评分分组、两两对决**，排完导出 PNG / JSON。

Windows + Android，同一套 Flutter 代码。

## 状态

本地版功能闭环，界面已整体换成 [`prism_ui`](https://github.com/chen08209/prism_ui) 的 iOS 风格：

- 响应式导航：宽屏（≥920px）左侧栏，700–919px 图标侧栏，窄屏底部悬浮 Dock（我的谱 / 发现 / 我的）；桌面窗口最小宽度 600px。
- **上传本地照片**：把任意本地图片作为一条「自定义条目」加进谱里，和番剧无关也能分级、评分、对决与导出；照片复制进应用数据目录，原文件移动/删除不影响，随全量备份一起打包换机恢复。照片会用于所有视图封面和导出 PNG；设置 → 数据与备份可清理未使用的照片。
- 首页内容优先：第一屏先出现「我的谱」和继续编辑，新手引导移到谱列表之后；谱卡带封面拼贴，宽屏 2–3 列。下方还有「今日新番」和「Bangumi 高分」两条横滑封面。
- 番剧详情：评分分布、简介、信息、关联条目、章节、角色、制作人员、短评；从谱内条目打开可直接改谱内评分，个人令牌登录后可直接改 Bangumi 收藏状态和评分。
- 首页「今日新番」：从 Bangumi 日历取当天动画，按评分倒序横滑，点封面进入条目详情；接口失败时整块隐藏。
- 分级/评分视图支持档位折叠、「只看未分级 / 只看未评分」，大谱不再无限往下拉。
- 分级 / 数字 / 评分视图支持封面大小无极缩放（60%–160%）：编辑器里拖滑块即时生效，松手后记住；点百分比恢复 100%。
- 分级视图「多选」：点卡片多选后，底部一键把一批番移到指定档位，支持全选 / 全选未分级。
- 修复选番/追番列表选中条目后跳回顶部：底部「已选」栏出现时不再重建整个列表。
- 选番页登录/用户名就绪后自动加载；Bangumi 状态改为下拉，B 站搜索/筛选/排序/刷新收成两行。
- 全局搜索：`Ctrl/⌘ + K` 或标题栏搜索，同时搜谱名和番名；「全部番剧」聚合页按明确的 Bangumi / B 站来源 ID 去重，显示每部番分别在哪些谱里。不同 ID 的同名作品（如不同季或剧场版）不会按标题自动合并，这是避免误合并的有意安全语义；无来源 ID 的手动条目才按标准化标题标识。
- 设置页改名「我的」，拆成入口页 + 账号 / 外观 / 网络 / 数据 / 关于二级页，新增「我的内容」快捷入口（全部番剧 / 数据洞察 / 回收站）。
- 标题栏品牌位换成新的番卡图标；页面栏自带底色，内容滚到下面时标题不再被压住。
- 主题系统：6 套配色 × 4 种风格 × 浅色/深色/跟随系统，全部持久化。
- 首页、四种排序视图、选番页、设置、导出页全部使用 prism 组件。
- 登录默认「邮箱 + 密码」，自动处理图形验证码；**不保存密码，只保存 cookie**。个人令牌作为兜底。
- B 站扫码登录：登录后可读取「我的追番」并直接导入；设置与选番页都能登录/退出。
- B 站番剧索引：类型/地区/年份/风格/状态/排序等官方筛选字段，年份支持区间；Bangumi 搜索支持类型、年份、评分、标签与排序。
- 首页有 Bangumi / 哔哩哔哩两个数据源模块，点开即可浏览收藏、追番或索引。
- 移动端：分级/评分卡片自动缩小，条目详情提供「移到分级 / 置顶 / 上移 / 下移 / 置底」，减少长距离拖动。
- **批量整理工作台**：谱内搜索、按档位/未分级/未评分筛选、多选后批量移档/改分/移除、按评分自动预分档、按评分排序、用 Bangumi 收藏评分填充，以及键盘 1–9 的逐张快速分拣。
- **短评/备注**：条目详情可写一句短评，随 JSON 保存；数据洞察里会标出有短评的条目。
- **档位预设**：一键在 S/A/B/C/D 与「夯 / 顶级 / 人上人 / 一般 / 拉」之间切换，按原序号保留已有分档。
- **导出增强**：一次可选多种模式导出、只导前 50/100/200 部，文件名带模式；预览显示第一个选中模式。
- **导出样式**：画布 720/1080/1440/2160 宽、2–8 列、深色背景；卡片间距、圆角、封面比例无极调节；标题 / 短评 / 个人评分角标 / 来源评分 / 名次 / 水印均可单独开关。
- **数据安全**：删除谱先进回收站，可恢复或彻底清空；设置里可导出/恢复全量备份（所有谱 + 主题 + 用户名）。
- **应用内代理与诊断**：设置里直接填 `127.0.0.1:7890`，保存即重建网络客户端；四项连通性自检（Bangumi API / B 站 API / 封面 CDN / GitHub Releases）。
- **数据洞察**：评分分布、和大众口味的分歧、最高分、来源构成。
- **B 站番剧详情**：索引/追番卡片上的详情按钮可看评分、简介、集数、地区，并直接选中。
- **首页体验**：可直接导入 JSON/全量备份；谱多时可按标题搜索；新增随机抽一部。
- 网络层：收藏 10 分钟缓存、五种状态并发、TLS 失败自动换连接重试、B 站/搜索缓存。
- 大谱性能：撤销栈轻量深拷贝、封面按显示尺寸解码且只加载视口内图片、导出逐页编码释放、编辑器自动保存不再触发全应用重建。
- **封面 URL 缩图**：Bangumi 走 `/r/200|400|800/`，B 站拼 `@240w.webp`，列表不再下载 2MB 原图；导出 PNG 仍用原图。
- **性能模式**（设置 → 性能）：关闭部分转场、ImageCache 降到 48MB、自动保存延到 1.2s、撤销栈减半，分级/评分每组只先渲染 16/12 张。
- **大谱分组上限**：150/300 部以上时每组先显示 48/24（评分 32/20）张，点「显示全部」再展开；首页谱列表先显示 12 张。
- 搜索框 200–240ms 去抖；首页谱卡封面只在滚进视口后加载。
- 布局：设置页限宽 760 居中，首页/发现限宽 1080；首页/发现宽屏多列，窄屏自动切底部 Dock。
- 应用内更新：设置里检查更新，启动时 24h 内自动检查一次；Android 下载校验后直接安装，Windows 下载 zip 并定位。GitHub 403/限流时会给出友好提示和「打开 Release 页面」入口。
- 已合入上游 PR #1 的稳定性修复：损坏数据隔离、保存串行化、代理保存前校验、导出预览限量、下载校验、搜索/选择一致性等。
- 首页未登录也能用；登录只用于更方便地导入自己的（含私密）Bangumi 收藏。
- 数据层、SQLite、撤销重做、PNG/JSON 导出保持原样；SQLite 已升到 v2（新增回收站表）。
- `flutter analyze`：无 error/warning（仅 window_manager legacy 与少量 lint info）。
- `flutter test`：66/66 通过。
- Windows / Android debug 构建见下方命令。

> **许可证提醒**：本项目按 **GPL-3.0** 授权，许可证正文见 [`LICENSE`](LICENSE)。`prism_ui` 同为 GPL-3.0，代码已 vendor 到 `third_party/prism_ui`（仅补了一个 Flutter 3.47 的 import）。对外分发本项目时，整体需要遵守 GPL-3.0。

**进度、架构约束、接口说明、构建坑和下一步顺序都在 [`HANDOFF.md`](HANDOFF.md)。**

## 运行

```bash
cd /e/DSHub/Rankumi
unset CL   # 本机 Git Bash 的 CL 会让 MSVC 找不到编译器
export PUB_CACHE=E:/pub-cache GRADLE_USER_HOME=E:/gradle-home TMP=E:/tmp TEMP=E:/tmp
flutter pub get
flutter run -d windows     # 或 flutter run -d <android-device>
flutter test --concurrency=1
flutter build windows --debug
flutter build apk --debug
```

Windows 构建有两种方式：开启系统“开发者模式”，或运行 `python tool/windows_plugin_junctions.py` 用目录联接补齐插件链接（无需管理员权限）。

Android 构建如遇 `Could not close incremental caches`（Kotlin 1 在 Windows 上的缓存句柄问题），`android/gradle.properties` 已设 `kotlin.incremental=false`；若仍失败，清掉 `build/*/kotlin` 并 `./gradlew --stop` 后重试。

## 目录

| 路径 | 内容 |
|---|---|
| `lib/core` | 常量、平台判断、HTTP、错误 |
| `lib/data` | 模型、SQLite、仓库、Bangumi/B 站数据源、OAuth |
| `lib/state` | 全局状态、榜单编辑控制器（撤销/对决/自动保存） |
| `lib/ui` | 主题、页面、四种模式视图、导出 |

## 命名

- 英文名 Rankumi（rank + bangumi），中文名番谱。
- Dart 包 `rankumi`，应用 ID `app.zcd.rankumi`。

## 开发（热重载）

日常开发不要反复 `flutter build` 再手动开 exe，用 `flutter run` 的常驻调试会话：

```bash
bash tool/dev.sh            # Windows
bash tool/dev.sh <device>   # Android，例如 emulator-5554
bash tool/dev.sh attach     # 附加到已运行的 debug 程序
```

启动后：

- `r`：热重载，保留页面状态，改 widget/build 方法用它
- `R`：热重启，改 `main()` / `initState` / 全局单例 / 插件注册用它
- `q`：退出

VS Code 打开仓库后选 **Rankumi (Windows · 热重载)** 或 **Rankumi (Android · 热重载)**；
`.vscode/settings.json` 已配置保存即热重载。

限制：改原生代码、`pubspec.yaml` 或新增插件后，需要停止、`flutter pub get` 再重新 `flutter run`；release 构建不支持热重载。

## 视觉捕获测试

此测试默认把截图写入系统临时目录下新建的唯一目录，不会覆盖旧截图；需显式运行：

```bash
flutter test tool/design_capture_test.dart
```

可通过 `RANKUMI_CAPTURE_OUTPUT_DIR` 指定输出目录，通过 `RANKUMI_CAPTURE_FONT_PATH` 指定字体文件（中文截图建议使用支持中文的字体）。目标文件若已存在，测试会拒绝覆盖。

PowerShell 示例：

```powershell
$env:RANKUMI_CAPTURE_OUTPUT_DIR = "$env:TEMP\rankumi-captures"
$env:RANKUMI_CAPTURE_FONT_PATH = "C:\Windows\Fonts\simhei.ttf"
flutter test tool/design_capture_test.dart
```

## 发布

**开发迭代期间不自动发版**：改完先热重载确认，等你确认整批改动满意后再统一发版。

发版时（Windows x64 zip + Android release APK）：

Android Release **不会使用 debug 签名**。发布前必须配置同一份、可长期保管的正式 keystore；本项目不会生成密钥。推荐在 `android/key.properties`（已加入 `.gitignore`）中填写：

```properties
storeFile=upload-keystore.jks
storePassword=<keystore-password>
keyAlias=<key-alias>
keyPassword=<key-password>
```

`storeFile` 相对 `android/` 目录解析。也可不用属性文件，改用环境变量 `RANKUMI_ANDROID_STORE_FILE`、`RANKUMI_ANDROID_STORE_PASSWORD`、`RANKUMI_ANDROID_KEY_ALIAS`、`RANKUMI_ANDROID_KEY_PASSWORD`；同名环境变量优先于属性文件。签名材料和密码必须由维护者安全提供、备份，不能提交到仓库；后续版本需继续使用相同签名身份。缺少任一字段时，Release APK 构建会明确失败，不会生成未签名或 debug 签名 APK。

```bash
# 先把 pubspec.yaml 的 version 改成新版本，例如 0.2.0+2
# 确认上方签名材料已配置，然后执行：
bash tool/publish_release.sh
```

脚本会跑静态分析和测试，构建两端，生成并上传统一命名的资产：

| 资产 | 说明 |
|---|---|
| `Rankumi-vX.Y.Z-windows-x64-setup.exe` | Windows 安装程序（Inno Setup，含开始菜单/桌面快捷方式与卸载） |
| `Rankumi-vX.Y.Z-windows-x64-portable.zip` | Windows 便携版，解压即用 |
| `Rankumi-vX.Y.Z-android.apk` | Android 安装包 |
| `Rankumi-vX.Y.Z-sha256sums.txt` | 上述文件的 SHA-256 校验 |

同名 Release 已存在时会覆盖上传资产。脚本还会额外上传旧命名别名（`app-release.apk`、`rankumi-vX.Y.Z-windows-x64.zip`、`sha256sums.txt`），让 v0.6.1 及更早版本的应用内更新仍能下载升级。

生成 Windows 安装程序需要 [Inno Setup 6](https://jrsoftware.org/isinfo.php)：默认查找 `E:/tools/InnoSetup6/ISCC.exe`，也可用环境变量 `ISCC` 指定路径。找不到时脚本会明确失败，不会漏发安装包。
