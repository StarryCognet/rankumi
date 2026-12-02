# Rankumi · 番谱

> 看过的番，终有一谱。
>
> 仓库：<https://github.com/StarryCognet/rankumi>（公开）

把 Bangumi 收藏和 B 站番剧放进同一张谱：**分级 S/A/B、数字 1→N、评分分组、两两对决**，排完导出 PNG / JSON。

Windows + Android，同一套 Flutter 代码。

## 状态

本地版功能闭环，界面已整体换成 [`prism_ui`](https://github.com/chen08209/prism_ui) 的 iOS 风格：

- 响应式导航：宽屏（≥920px）左侧栏，700–919px 图标侧栏，窄屏底部悬浮 Dock（我的谱 / 发现 / 我的）；桌面窗口最小宽度 600px。
- 首页内容优先：第一屏先出现「我的谱」和继续编辑，新手引导移到谱列表之后；谱卡带封面拼贴，宽屏 2–3 列。
- 首页「今日新番」：从 Bangumi 日历取当天动画，按评分倒序横滑，点封面进入条目详情；接口失败时整块隐藏。
- 分级/评分视图支持档位折叠、「只看未分级 / 只看未评分」，大谱不再无限往下拉。
- 分级视图「多选」：点卡片多选后，底部一键把一批番移到指定档位，支持全选 / 全选未分级。
- 修复选番/追番列表选中条目后跳回顶部：底部「已选」栏出现时不再重建整个列表。
- 选番页登录/用户名就绪后自动加载；Bangumi 状态改为下拉，B 站搜索/筛选/排序/刷新收成两行。
- 全局搜索：`Ctrl/⌘ + K` 或标题栏搜索，同时搜谱名和番名；「全部番剧」聚合页按标题去重，显示每部番分别在哪些谱里。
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
- 应用内更新：设置里检查更新，启动时 24h 内自动检查一次；Android 下载校验后直接安装，Windows 下载 zip 并定位。
- 首页未登录也能用；登录只用于更方便地导入自己的（含私密）Bangumi 收藏。
- 数据层、SQLite、撤销重做、PNG/JSON 导出保持原样；SQLite 已升到 v2（新增回收站表）。
- `flutter analyze`：无 error/warning（仅 window_manager legacy 与少量 lint info）。
- `flutter test`：55/55 通过。
- Windows / Android debug 构建见下方命令。

> **许可证提醒**：`prism_ui` 是 **GPL-3.0**。代码已 vendor 到 `third_party/prism_ui`（仅补了一个 Flutter 3.47 的 import）。
> 对外分发本项目时，整体需要遵守 GPL-3.0。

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

## 发布

**开发迭代期间不自动发版**：改完先热重载确认，等你确认整批改动满意后再统一发版。

发版时（Windows x64 zip + Android release APK）：

```bash
# 先把 pubspec.yaml 的 version 改成新版本，例如 0.2.0+2
bash tool/publish_release.sh
```

脚本会构建两端、打包 `rankumi-vX.Y.Z-windows-x64.zip`、上传 `app-release.apk`；
同名 Release 已存在时会覆盖上传资产。
