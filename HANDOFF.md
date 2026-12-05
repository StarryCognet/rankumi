# Rankumi · 番谱 — 交接说明

> 更新时间：2026-12-04（第八至十三轮，v0.6.1 发布）
> 路径：`E:\DSHub\Rankumi`
> 仓库：`https://github.com/StarryCognet/rankumi`（公开，`main` 分支）
> 当前状态：**v0.6.1 已发布**。第八轮修复首页重点、选番列表滚动、分级多选批量移档，第九轮补标题栏品牌图标与滚动时栏背景，第十轮把设置页拆成入口页 + 二级页并补齐回归测试，第十一轮加排序视图封面无极缩放与更细的导出样式，第十二轮补首页高分条与番剧详情（评分分布、关联条目、短评、谱内/Bangumi 评分），第十三轮做手机端边距与溢出审查。第五轮补齐大谱操作与数据安全：批量整理工作台、短评、档位预设、多模式与 Top N 导出、回收站、全量备份恢复、应用内代理与连接诊断、数据洞察、B 站番剧详情、首页 JSON 导入与谱搜索、随机抽番。第六轮按同类产品对照重构布局：首页内容优先（新手引导只在首次出现）、谱卡封面拼贴与宽屏多列、分级/评分档位折叠、选番自动加载与筛选收口、导航改名「我的」、全局搜索 `Ctrl/⌘+K`、全部番剧聚合页、700–919px 图标侧栏。第七轮性能：封面 URL 按宽度缩图（Bangumi `/r/`、B 站 `@Ww.webp`）、性能模式（关动画/48MB ImageCache/1.2s 自动保存/减半撤销栈）、分级评分分组限量 + 显示全部、首页封面懒加载、搜索去抖。`flutter analyze` 无 error/warning；`flutter test` 66/66。

## 1. 产品与命名

- 英文名：**Rankumi**（rank + bangumi），用于仓库/域名/包名。
- 中文名：**番谱**（用户可见），完整名 `Rankumi · 番谱`。
- Slogan：**看过的番，终有一谱。**
- 定位：把 Bangumi 收藏（以及 B 站番剧）放进同一张谱，用分级、数字、评分、两两对决四种方式排名，导出 PNG / JSON。
- 命名查重：GitHub 0、npm/PyPI/pub.dev 404、Google Play 与 B 站无同名。

## 2. 已确定的决策

- 平台：Windows + Android，Flutter 单代码库；iOS 后续（需 macOS）。
- UI：整体使用 [`prism_ui`](https://github.com/chen08209/prism_ui)（iOS 风格、Material-free）。该库是 **GPL-3.0**，已 vendor 到 `third_party/prism_ui` 并只补了一个 Flutter 3.47 的 import 兼容补丁；对外分发需遵守 GPL-3.0。
- 登录：**邮箱 + 密码**（BGm.tv 网页登录，自动处理图形验证码），只保存 cookie，不保存密码；个人令牌作为兜底。**首页未登录可用**，登录只影响收藏导入。
- 顺序：本地版优先，B 站 Toy 二期。
- Toy：用户已有发布入口/文档；Toy 版登录可选。
- 四种模式全做：分级 S/A/B、数字 1→N、评分分组 1–10、两两对决。
- 数据源：Bangumi 为主，B 站番剧索引/详情为补充。
- 本地版不引入后端；Toy 版才需要轻后端，且要先过 Toy 平台约束（见第 9 节）。

## 3. 环境与命令

- Flutter **3.47.7**（`D:\flutter`），Dart 3.13.5。
- JDK 17（Temurin），Android SDK：`E:\IDE\Android\Sdk`（build-tools 37.0.0）。
- Visual Studio 生成工具 2026（MSVC 14.51.36231，Windows SDK 10.0.26100）。
- 缓存已重定向，避免写满 C 盘：
  - `PUB_CACHE=E:\pub-cache`
  - `GRADLE_USER_HOME=E:\gradle-home`
  - 建议再加 `TMP=E:\tmp`、`TEMP=E:\tmp`（本轮 C 盘曾 100% 满，导致 flutter test 报磁盘不足、DartWorker 线程创建失败）。
- **日常开发用热重载**，不要每次 `flutter build` 再开 exe：
  ```bash
  bash tool/dev.sh            # Windows 调试 + 热重载
  bash tool/dev.sh <device>   # Android
  bash tool/dev.sh attach     # 附加到已运行的 debug 程序
  ```
  启动后 `r` 热重载、`R` 热重启、`q` 退出（已实测 `Performing hot reload... Reloaded`）。脚本顺序必须是「pub get → junction → flutter run --no-pub」，否则 `flutter run` 会重建插件目录并触发无开发者模式的 symlink 错误。VS Code 已带 `.vscode/launch.json` 和保存自动热重载配置；改 `main()`/`initState`/全局单例/插件/原生代码要 `R` 或重新 run，改 `pubspec.yaml`/插件后要重新 `pub get`。
- 常用命令（Git Bash，构建/发布才需要）：

```bash
cd /e/DSHub/Rankumi
unset CL   # 重要：profile 里的 CL 会让 MSVC 误判找不到编译器
export PUB_CACHE=E:/pub-cache GRADLE_USER_HOME=E:/gradle-home TMP=E:/tmp TEMP=E:/tmp
flutter pub get
flutter analyze
flutter test --concurrency=1    # 串行更稳，避免本机内存/页文件压力
bash tool/dev.sh               # 日常开发（热重载）
flutter build windows --debug  # 需要独立 exe 时
flutter build apk --debug
```

- **本机四个坑（都已实际踩过）**：
  1. **`CL` 环境变量**：Git Bash profile 设置了 `CL=/D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS`，MSVC 把它当成源文件，CMake 报 `No CMAKE_CXX_COMPILER could be found`。构建前 `unset CL` 即可。
  2. **插件符号链接**：未开启“开发者模式”时 Flutter 拒绝构建 Windows。绕过方式是预先用**目录联接（junction）**填好 `windows/flutter/ephemeral/.plugin_symlinks/`；已提供脚本：
     ```bash
     python tool/windows_plugin_junctions.py
     ```
     `flutter clean` 或重跑 `pub get` 后需要再执行一次。开启开发者模式后不再需要。
  3. **C 盘空间**：本机系统盘长期接近满，Flutter 的临时编译文件（`flutter_tools.*`）会写到 `TEMP`；务必把 `TMP/TEMP` 指到 E 盘，并在构建前清理旧 `%LOCALAPPDATA%\Temp\flutter_tools.*`。Gradle 堆也已从 8G 下调到 4G（见 `android/gradle.properties`），避免页文件把 C 盘撑满。
  4. **Gradle 网络**：`dl.google.com` 的 TLS 握手在本机被直接掐断（`Remote host terminated the handshake`，走代理也一样）。`E:/gradle-home/init.gradle` 已把 `google()` / `mavenCentral()` / `gradlePluginPortal()` 的 **仓库 URL 原地改写**成阿里云镜像；只“追加镜像”不够，Gradle 仍会先试 Google 并直接终止解析。
  5. **Bangumi 网络**：`bgm.tv`、`api.bgm.tv`、`lain.bgm.tv` 在本机**直连失败，必须走代理**（系统代理为 `127.0.0.1:7890`）。`dart:io HttpClient` 默认不读系统代理，所以新增了 `core/system_proxy.dart`：先读 `HTTPS_PROXY/HTTP_PROXY`，Windows GUI 启动时读注册表 `Internet Settings\ProxyServer`；`JsonHttp`、`BangumiAuth`、`BangumiWebSession`、封面缓存 `rankumiCacheManager` 都使用它。
  6. **prism_ui 兼容**：0.1.3 的 `ScrollCacheExtent` 在 Flutter 3.47 只由 `rendering.dart` 导出，而包只 import 了 `widgets.dart`。已 vendor 并在 `third_party/prism_ui` 里补 import；通过 `dependency_overrides` 指向本地。`flutter pub get` 后如插件链接被清掉，重跑 `python tool/windows_plugin_junctions.py`。
  7. **Windows release 包体积**：调试运行会在 `build/flutter_assets` 留下 `kernel_blob.bin`，`flutter build windows --release` 可能把它复制进 `build/windows/x64/runner/Release/data/flutter_assets/`，让 zip 从约 15MB 涨到 40MB。`tool/publish_release.sh` 已在打包前删除它；手动打包时也要先删。

## 4. 已实现的文件

```
lib/
  main.dart                 # 代理初始化 + 桌面 FFI SQLite + window_manager(legacy) + 启动错误页
  app.dart                  # PrismApp、prism 主题、中文 UiLocalizations、ViewScope
  core/
    constants.dart          # 名称/UA/API 地址/收藏状态/中文回退字体
    platform.dart           # isDesktop/isAndroid
    errors.dart             # ApiException/AuthException
    http_json.dart          # 统一 UA、超时、502/429 重试、系统代理
    system_proxy.dart       # 环境变量 + Windows 注册表代理解析
  data/
    app_database.dart       # SQLite：boards(data JSON) + settings；openAt 供测试
    cover_cache.dart        # 带代理的封面 CacheManager
    models/anime_ref.dart   # 统一条目 + dedupeKeys（跨源去重）
    models/tier.dart        # 档位 + S/A/B/C/D + 夯/顶级/人上人/一般/拉 预置
    models/board.dart       # Board/BoardItem/BoardStyle/DuelState + demo()
    repositories/board_repository.dart
    repositories/settings_repository.dart
    sources/secure_store.dart      # Client Secret / token / 网页 cookie
    sources/bangumi_api.dart       # 搜索、条目、/v0/me、用户收藏（分页）
    sources/bangumi_auth.dart      # OAuth 授权码、桌面回环 53682、刷新（兜底）
    sources/bangumi_web_session.dart # 邮箱密码登录、图形验证码、收藏页解析
    sources/bilibili_api.dart      # 番剧索引 + 详情，30 分钟内存缓存
    sources/title_match.dart       # 标题归一化 + 跨源匹配
  state/
    app_state.dart          # 全局：DB/仓库/API/登录态/榜单列表/主题
    board_controller.dart   # 撤销重做、增删改、拖拽、评分移动、对决、自动保存
  ui/
    theme.dart              # prism 主题（品牌珊瑚橙）、UiLocalizations 中文
    glyphs.dart             # prism 线性图标补充（add/settings/star/trash/...）
    dialogs.dart            # 文本/确认/颜色/验证码对话框
    pages/home_page.dart    # 首页、榜单列表、新建/导入（未登录可用）
    pages/editor_page.dart  # 编辑器外壳（四种模式 + 导出入口 + 批量整理/随机抽番）
    pages/organize_page.dart# 批量整理：搜索/筛选/多选/批量操作/自动预排/快速分拣
    pages/all_items_page.dart# 全部番剧：跨谱聚合去重视图
    pages/global_search_page.dart# 全局搜索（Ctrl/⌘+K）
    pages/stats_page.dart   # 数据洞察：评分分布/口味分歧/最高分/来源
    pages/trash_page.dart   # 回收站：恢复或彻底删除
    pages/library_page.dart # 选番：网页收藏 / B 站索引 / Bangumi 搜索
    pages/settings_page.dart# 「我的」入口页：账号摘要 / 我的内容 / 设置入口 / 关于
    pages/settings/          # 设置二级页：账号与登录、外观、网络与代理、数据与备份、关于
    widgets/bilibili_detail_sheet.dart # B 站番剧详情
    widgets/poster_card.dart
    widgets/item_sheet.dart # 条目详情：改分/移除/打开来源
    modes/tier_view.dart    # 分级视图
    modes/rank_view.dart    # 数字 1→N，PrismReorderableListView
    modes/score_view.dart   # 评分 10→1 分组，拖拽改分
    modes/duel_view.dart    # 两两对决：未开始/进行中/完成
    export/board_layout.dart    # 版式引擎：四种模式、分页、页码/水印矩形
    export/export_renderer.dart # Canvas + TextPainter 自绘，封面裁剪/占位图
    export/export_service.dart  # 拉封面、PNG、桌面另存为、相册、分享、JSON 读写
    export/export_page.dart     # prism 样式选项 + 实时预览 + 导入导出
third_party/
  prism_ui/                 # vendor 的 prism_ui 0.1.3（GPL-3.0）+ PATCHES.md
tool/
  windows_plugin_junctions.py   # 未开开发者模式时的 junction 补丁
test/
  helpers/test_env.dart     # 内存 SQLite + 真实 AppState
  tier_logic_test.dart
  rank_logic_test.dart
  duel_logic_test.dart
  json_roundtrip_test.dart
  export_layout_test.dart
  collection_parser_test.dart
```

## 5. 本轮完成的内容

1. **全量 UI 重写**：删除旧 Material 主题/页面/组件，整体换成 `prism_ui`；`PrismApp` + `PrismScaffold` + 浮动 AppBar，所有页面补 `context.contentTopPadding`，避免内容钻到 AppBar 下面。
2. **邮箱密码登录**：`BangumiWebSession` 走 `GET /login` → `POST /FollowTheRabbit`，处理 `chii_auth` cookie、跳转、登录错误；遇到图形验证码时拉取 `/signup/captcha` 并弹窗让用户输入。**不保存密码，只保存 cookie**。
3. **收藏导入**：登录后用 `/anime/list/{username}/{wish|collect|do|on_hold|dropped}` 抓 HTML，解析封面/标题/评分/集数，支持全部状态合并；未登录时仍按用户名走公开 API。首页不依赖登录。
4. **系统代理**：`core/system_proxy.dart` 读环境变量或 Windows 注册表，`JsonHttp` / `BangumiAuth` / `BangumiWebSession` / 封面缓存共用；否则 bgm.tv、lain.bgm.tv 在本机会直连失败。
5. **验证码**：`BangumiCaptchaRequired` 携带 GIF 字节，设置页循环弹验证码，直到成功或取消；密码错误与验证码错误分开展示。
6. **prism_ui 兼容**：vendor 0.1.3 到 `third_party/prism_ui`，补 `rendering.dart` import；`dependency_overrides` 指向本地，避免 pub 覆盖。
7. 四个模式视图、选番页、设置页、导出页全部 prism 化；导出仍复用原版式/渲染/文件服务。
8. 测试增至 **23 个**（新增收藏 HTML 解析、搜索筛选映射、B 站索引默认筛选等）。
9. **首页空白修复**：旧 `_BoardCard` 的 `Spacer()` 在无界高度里导致 `RenderFlex` 失败；新列表结构不再有该问题。
10. GitHub：`StarryCognet/rankumi`（公开）。本机 git 推送 schannel 握手失败，已设仓库级 `http.sslBackend=openssl`。
11. **产品化导航**：`AppShell` 宽屏（≥920px）用 `NavigationSidebar` 左侧栏，窄屏用 `NavigationDock` 底部悬浮 Tab（我的谱/探索/设置）；桌面最小窗口 600×640，可缩到窄屏布局；首页拆成 `HomeTab`，设置拆成 `SettingsTab`，新增 `ExploreTab`（收藏导入、B 站热门横滑、搜索入口）。所有 Tab 内容补 `contentTopPadding`/`bottomInset`。
12. **主题系统**：6 套配色（珊瑚/海盐/抹茶/葡萄/樱花/石墨）× 4 种风格（鲜明/柔和/沉浸/单色）× 浅色/深色/跟随系统；持久化到 settings（`theme_mode/theme_style/theme_seed`）。
13. **应用内更新**：`UpdateService` 优先读 `releases.atom`（不耗 API 配额），失败再读 `/releases/latest`；启动 2 秒后自动检查（24h 一次），设置 About 有手动入口；Android 下载 APK 后校验 SHA-256/大小/PK 头，通过 MethodChannel `rankumi/update_bridge` 调系统安装器；Windows 下载 zip 并在资源管理器定位。Release 现在附 `sha256sums.txt`。
14. **网络优化**：收藏 10 分钟内存缓存、五种状态并发拉取、TLS/HTTP 读取失败自动重建 HttpClient 重试、B 站 `forceRefresh`、搜索 5 分钟缓存；收藏分页 3 路并发后，实测 555 部「看过」首次导入约 12 秒，二次打开 2 秒内命中缓存；刷新保留旧列表。
15. **B 站扫码登录**：`BilibiliWebSession` 用 `passport.bilibili.com` 生成二维码并每 2 秒轮询；登录成功只保存 cookie + uid + 昵称；设置页和选番页都能扫码/退出，`qr_flutter` 负责渲染。
16. **B 站我的追番**：`/x/space/bangumi/follow/list` 分页读取全部/想看/在看/看过，选番页可直接多选导入；未登录时引导扫码，不影响索引浏览。
17. **B 站索引全字段筛选**：筛选定义来自 `/pgc/season/index/condition`（失败有本地兜底）；支持类型/配音/地区/状态/版权/付费/季度/年份/风格 + 5 种排序与升降序。**年份必须传区间字符串**，如 `[2022,2023)`；`area` 等字段同样直接传给 `/result`。
18. **Bangumi 搜索筛选**：`/v0/search/subjects` 支持类型、开播年份、最低评分、标签和排序（匹配度/热度/排名/评分），选番页用底部筛选面板配置。
19. **移动端选番/制谱**：分级和评分卡片在窄屏用 72px 小卡，对决双栏阈值降到 600；条目详情增加「移到分级 / 置顶 / 上移 / 下移 / 置底」，手机不必长距离拖动。
20. **首页数据源模块**：新增 Bangumi 与哔哩哔哩两张卡片，显示登录状态，点开进入对应收藏/追番/索引，多选后直接建谱；设置页同步展示 B 站账号状态。
21. **B 站索引无限滚动 + 真全选**：列表滚到接近底部自动追加下一页（仍保留「加载更多」兜底）；「全选」会按当前筛选以 100 部/页拉完整个索引（最多 60 页）后再全选，进度条显示 `已加载 / 总数`，超过 500 部先确认。追番和 Bangumi 收藏本身已是全量加载，全选即全量。
22. **性能优化（大谱不卡）**：
   - 撤销栈从 JSON 序列化改为 `Board.copy()` 轻量深拷贝（`AnimeRef` 共享），大谱每次操作不再整榜编码；`BoardItem/Tier/DuelState` 都有 `copy()`。
   - 分级视图去掉 `IntrinsicHeight`，改 Stack + Positioned 色条，避免每个档位先对整组卡片做一次 intrinsic 测量。
   - 封面按显示宽度 `memCacheWidth` 解码（不再按原图解码），并用 `VisibilityDetector` 只加载滚进视口的封面；300 部同档位不会一次发几百个图片请求。封面加载过的保持不动。
   - 编辑器自动保存 `notify: false`，不再每 500ms 让首页/探索/设置一起重建；返回或导出时 `flush()` 统一通知。
   - 导出逐页渲染、编码后立刻释放位图，封面解码宽度降到约 1.2×卡片宽，避免多页长图 + 300 张封面同时占内存。
   - 设置页内容限宽 760 居中，首页/探索限宽 1080；设置新增「存储与缓存」可一键清封面缓存。

23. **批量整理工作台**：`OrganizePage` 负责「改」，四种视图只负责「看」。支持按标题/别名搜索、按档位/未分级/未评分筛选、多选后批量移档/改分/移除、按 Bangumi/B站评分自动预分档、按评分排序、用收藏评分填充，以及逐张快速分拣（键盘 1–9 打档、空格跳过）。
24. **短评与档位预设**：`BoardItem.note` 接上 UI，随 JSON 保存；`Tier.memePreset()` 接上入口，套用预设时按原档位序号映射，已有分档不丢。
25. **导出增强**：导出页可选多种模式、前 50/100/200 部；`ExportService.savePngs/sharePngs` 支持逐张命名；预览显示第一个选中模式。
26. **回收站与全量备份**：SQLite v2 新增 `trash` 表；删除谱先进回收站；设置里可导出/恢复全量备份（所有谱 + 主题 + 用户名，不含 cookie/密码）。首页也提供「导入 JSON」。
27. **应用内代理与诊断**：`SystemProxy` 支持手动代理覆盖；保存后重建 `BangumiApi` / `BilibiliApi` / 两个 WebSession 的 HTTP client，并重置封面缓存；设置页四项连通性自检。
28. **数据洞察**：`StatsPage` 按明确的 Bangumi / B 站来源 ID 聚合，展示评分分布、与 Bangumi 评分分歧 Top 8、最高分 Top 5、来源构成；无来源 ID 的手动条目按标准化标题标识。不同来源 ID 的同名作品不自动合并，以避免不同季或剧场版误合并。
29. **B 站番剧详情**：选番卡片上的详情按钮调用已有的 `getSeason`，显示评分/简介/集数/地区，可直接选中。
30. **首页体验**：谱多时可按标题搜索；Hero 增加「导入 JSON」；编辑器「更多」增加「随机抽一部」。

31. **首页内容优先**：新手引导 `_OnboardingCard` 只在 `!homeGuideDismissed && boards.length <= 1` 时出现；日常首屏是「继续编辑 + 我的谱」。谱卡改成带 3 张封面拼贴的 `_BoardCard`，宽屏按 1000/680 断点分 3/2/1 列；统计、数据洞察、Bangumi 入口移到下方「统计与工具」。
32. **导航与响应式**：底部 Dock 改为「我的谱 / 发现 / 我的」，设置改名「我的」；700–919px 使用 `NavigationSidebar(expanded: false)` 图标侧栏；首页/发现限宽 1080，宽屏多列。
33. **全局搜索**：`GlobalSearchPage` 同时搜谱名和番名；`AppShell` 的 `CallbackShortcuts` 绑定 `Ctrl/⌘+K`，标题栏也有搜索图标。番剧结果点击后打开所属谱。
34. **全部番剧聚合页**：`AllItemsPage` 按明确的 Bangumi / B 站来源 ID 聚合所有谱条目；无来源 ID 的手动条目按标准化标题标识。不同来源 ID 的同名作品（如不同季或剧场版）不自动合并，这是避免误合并的有意安全语义。页面显示来源、最高分、短评、所在谱；这是视图层聚合，不改「每张谱自带条目」的存储模型。
35. **分级/评分折叠**：`TierView` 增加「只看未分级」、全部展开/收起、单档折叠；`ScoreView` 增加「只看未评分」、全部展开/收起、单分组折叠。折叠时不再构建卡片。
36. **选番收敛**：登录/用户名就绪后自动加载 Bangumi 收藏；状态改为下拉，搜索行只留「全选 + 刷新」；B 站索引把筛选/排序/全选/刷新收成两行，当前筛选 chips 横向滚动。
37. **我的内容入口**：设置页新增「全部番剧 / 数据洞察 / 回收站」快捷入口，回收站从「数据与备份」挪到这里。

38. **封面 URL 缩图**：`core/cover_url.dart` 统一把列表封面改写成小图。Bangumi `lain.bgm.tv` 走官方 `/r/100|200|400|800/` 前缀；B 站 `hdslb.com`/`biliimg.com` 拼 `@<宽>w.webp`。所有 `CachedNetworkImage` 的列表/卡片都接了这个 helper；导出 PNG 仍用原始大图。
39. **性能模式**：设置 → 性能。开启后 `MediaQuery.disableAnimations`、ImageCache 48MB/200 张、自动保存 1.2s、撤销栈 30、分级/评分每组只渲染 16/12 张。设置持久化到 `performance_mode`。
40. **大谱分组限量**：分级 >300/>150 部时每组先显示 24/48 张，评分 20/32；每组有「显示全部 N 部」按钮；顶部提示「大谱模式」。首页谱列表先显示 12 张。
41. **首页封面懒加载**：`_CoverThumb` 用 `VisibilityDetector`，滚进视口才发图片请求；谱卡最多 3 张封面。
42. **搜索去抖**：`core/debouncer.dart`；选番本地过滤、批量整理、全部番剧、全局搜索使用 200–240ms 去抖，避免每键重建几百张卡片。
43. **自动保存/撤销自适应**：性能模式 1.2s；大谱（>300 部）撤销栈从 60 降到 30。
44. **没有做的性能项**：真正的列表虚拟化（SliverGrid/横向 lane）、拖拽单 overlay + 几何落点、JSON/SQLite 进 isolate、帧时间自适应降级；这些需要改交互或数据路径，留到下一轮。
45. **首页重点前移**：`HomeTab` 首屏先出现「我的谱」标题、继续编辑和谱卡，新手引导 `_OnboardingCard` 移到谱列表之后；避免首次启动时引导卡把谱挤到屏幕外。
46. **首页今日新番**：新增 `_SeasonStrip`，调用 Bangumi 官方 `/calendar`（`BangumiApi.getCalendar`），按当天星期取条目并按评分倒序，横滑封面可进入 `SubjectDetailPage`；接口失败或没有数据时整块隐藏。缓存 10 分钟。
47. **分级视图多选**：`TierView` 顶部新增「多选」，进入后点卡片切换选中（覆盖高亮 + 勾选角标），底部操作条列出「未分级 + 各档位」，点一下把已选条目一次 `moveItemsToTier` 过去；同时提供「全选 / 全选未分级 / 清空选择」，多选期间禁用拖拽。
48. **选番列表选中回顶 bug**：根因在 vendor 的 `PrismScaffold`——`foot` 从 null 变为非 null 时会替换 body 的父级（`SafeArea` → `BottomInsetScope`），导致整个 body 子树重建、滚动位置归零。已改为始终包 `BottomInsetScope` 并始终使用桌面 `Stack`，body 子树保持稳定；同一修复也覆盖批量整理页的「已选」栏。
49. **标题栏品牌图标**：`_BrandTitle` 从原来的「谱」字色块换成新番卡图标，资源在 `assets/branding/rankumi.png`（由 `design/icon/out/rankumi-512.png` 复制，`cacheWidth: 102`）。
50. **标题栏滚动背景**：vendor `PrismScaffold` 的 `AppBar` 浮在 body 上且自身透明，内容滚到下面时标题看不清。现在页面栏用 `SurfaceLevel.page` 铺底，弹层（`ScaffoldSurface.isModal`）仍保持透明；状态栏图标亮度跟随栏底色。`PATCHES.md` 已记录。
51. **设置页拆分**：`SettingsPage` 变成入口页（账号摘要卡 + 我的内容 + 设置入口 + 关于），具体设置拆到 `lib/ui/pages/settings/` 下的账号、外观、网络、数据、关于五个二级页，统一用 `SettingsScaffold`；性能模式保留在入口页。返回、限宽、错误提示都复用同一套外壳。
52. **设置页回归测试**：`test/settings_pages_test.dart` 覆盖入口分组和进入外观二级页。注意 sqflite FFI 必须放在 `tester.runAsync` 里初始化，否则 `testWidgets` 的 fake-async 会让 `pumpWidget` 卡死；`PrismApp` 测试也要补 `ViewScope` 和 `RankumiLocalizations`，与生产 `RankumiApp` 一致。
53. **排序视图封面缩放**：`AppState.coverScale`（0.6–1.6，默认 1.0）持久化到 settings 的 `cover_scale`。编辑器模式切换下方加连续滑块，拖动只重建编辑器，松手写回设置；点百分比恢复 100%。分级 / 数字 / 评分三种视图分别缩放卡片宽度和数字榜缩略图；对决模式暂不缩放（两栏布局由屏幕宽度决定）。
54. **导出样式扩展**：`BoardStyle` 新增 `showTitle / showSource / showNote / gapScale / radius / coverRatio`，JSON 向后兼容（旧数据没有 `showSource` 时跟随 `showScore`）。`BoardLayoutEngine` 按新字段计算标题、短评、来源评分矩形和卡片高度；`ExportRenderer` 支持自定义圆角、隐藏标题、绘制短评；导出页新增 720/1080/1440/2160 宽度、2–8 列、间距 / 圆角 / 封面比例滑块，以及标题、短评、个人角标、来源评分、名次、水印开关。
55. **首页高分条**：`getCalendarTopRated()` 合并 `/calendar` 一周条目、按 id 去重后按评分倒序，首页在「今日新番」下方再显示一条「Bangumi 高分」，缓存 10 分钟。
56. **番剧详情增强**：`getSubjectDetail` 解析 `rating.count` 评分分布；新增 `getRelations`、`getComments`、`getMyCollection`、`updateMyCollection`。详情页增加评分分布条、关联条目横滑、短评列表；从谱内条目打开时可直接改谱内评分；个人令牌登录后可直接改 Bangumi 收藏状态和 1–10 评分（cookie 登录无法调用 v0 写接口，会显示提示）。`item_sheet` 增加「查看 Bangumi 详情」入口。
57. **更新检查 403 兜底**：`UpdateService` 先走 `releases.atom`，失败再走匿名 API；API 返回 403 时读取 `X-RateLimit-Remaining` 判断是否限流，抛出友好的 `UpdateException`。关于页失败弹窗改为「稍后再试 / 打开 Release 页面」，不再显示原始 `Exception: GitHub HTTP 403`。`kUserAgent` 补上正确的仓库 URL，下载与检查共用。
58. **手机端布局审查**：新增 `test/mobile_layout_test.dart`，在 360×800 下跑主页、编辑器、设置二级页、选番、批量整理、全部番剧、数据洞察、全局搜索、回收站和四种排序视图，捕获真实溢出。修复：首页谱标题行窄屏只保留「新建 + 更多」，导入收进菜单；编辑器保存状态行提示加省略；分级/评分顶部按钮收成一个展开/收起切换；分级档位标签的「更多」改成紧凑图标（修 15px 溢出）；账号页登录按钮改 Wrap（修 8.7px 溢出）；番剧详情评分/人数行加 Flexible；导出页窄屏预览高度从 440 降到 260/360。
59. **合并上游 PR #1（iqonli/main）**：带入损坏数据隔离、保存串行化与事务化移动、代理保存前校验、收藏/评分聚合修正、导出预览限量与重试、下载校验、异步搜索/选择一致性、Android CI 和 AGP 9.1.1。上游把 SDK 升到 Dart 3.14 / window_manager 0.7.2，但本机 Flutter 3.47.7 只有 Dart 3.13.5，发布时保留了 `sdk ^3.13.5` 与 `window_manager ^0.6.0`；等本机 Flutter 升级后再跟进。合并后测试 66/66。

## 6. 关键设计约束（别改坏）

- **`Board.items` 是唯一真源**：四种模式都是视图。数字榜顺序 = items 顺序；分级用 `tierId` + items 顺序；评分按 `effectiveRate` 分组 + items 顺序；对决完成后把结果写回 items 顺序。切换模式不能丢数据。
- **撤销/重做**：`BoardController` 每次变更前把整张 Board 序列化进栈（上限 60），撤销=整体还原。新增写操作必须走 `_pushUndo()` + `_changed()`。
- **自动保存**：500ms 防抖写 SQLite；`flush()` 用于返回/导出前。
- **存储**：SQLite 当文档库（`boards(id,title,mode,data,updated_at)`），JSON 导入导出天然一致。
- **条目去重**：统一走 `AnimeRef.dedupeKeys`；有来源 ID 的条目按明确 ID 匹配（`bgm:id` / `bili:id`），无来源 ID 的手动条目按标准化显示标题标识。不同来源 ID 的同名作品不会自动合并；控制器和选番页共用该规则。
- **对决算法**：初始 sorted 为空，待排队列逐个取出，二分插入到 sorted；比较次数 O(n log n)，支持中断续排（状态存在 `duel` 里）；跳过条目不进 sorted，收尾时按原顺序补到末尾。
- **导出与屏幕无关**：`BoardLayoutEngine` 只算矩形，`ExportRenderer` 只画 Canvas；预览和保存走同一条管线，避免两套版式漂移。

`BoardController` API 速查：`updateTitle/updateSubtitle/setMode/updateStyle`、`addRefs/removeItem/setRate/moveItem/reorderRank/reorderRankItem/moveItemToRate/moveItemBy`、`setRateMany/fillRatesFromCollection/setNote/moveItemsToTier/removeItems/autoAssignTiersByScore/autoRankByScore`、`addTier/renameTier/setTierColor/deleteTier/moveTier/applyTierPreset/clearTierAssignments`、`startDuel/restartDuel/chooseDuel/skipDuel`、`undo/redo/flush`。

## 7. 下一步顺序与验收

1. **第六轮布局验收**：首次启动应看到「三步做出一张谱」引导；关掉后首页首屏是「继续编辑 + 我的谱」，谱卡有封面拼贴，宽屏 2–3 列；`Ctrl/⌘+K` 打开全局搜索；700–919px 窗口出现图标侧栏；分级/评分视图试折叠和「只看未分级/未评分」；选番页登录后自动加载。
2. **第五轮功能验收**：新建一张 100+ 部的谱 → 编辑器「更多 → 批量整理」→ 试搜索、筛选、多选批量移档/改分/移除、自动预分档、快速分拣；条目详情写短评；分级页试档位预设。
3. **导出与备份验收**：导出页同时勾选分级+数字、选「前 50」，确认文件名带模式；设置 → 数据与备份 → 导出全量备份，再删一张谱去回收站恢复。
4. **代理验收**：设置 → 网络与代理填 `127.0.0.1:7890` → 保存 → 测试连接，确认四项结果；清空后恢复系统代理。
5. **真实 Bangumi 账号验证邮箱密码登录**：设置页 → 邮箱 + 密码 → 出现验证码时输入图片字符。当前已实测：登录 POST 能拿到验证码 GIF，公开收藏页能解析 115 条。
6. **验证私有收藏导入 + 封面**：登录后「Bangumi 收藏」应能读到私密条目；封面 CDN `lain.bgm.tv` 必须走代理（`rankumiCacheManager` 已接，代理设置会重建缓存管理器）。
7. **Android 真机**：`build/app/outputs/flutter-apk/app-debug.apk`，验证选番、登录、批量整理、导出存相册/分享、回收站、全局搜索。
8. **导出视觉打磨**：真实封面裁剪、超长标题、分页边界、深色水印可读性；宽屏/窄屏各看一遍。
9. **依赖清理**：`flutter_web_auth_2` / `webview_flutter` 已从依赖中移除（登录改成网页 cookie）；无关的旧 OAuth 代码仍保留，后续可单独评估清理。
10. **window_manager 迁移**：从 `legacy.dart` 换成 0.6 原生 API，清掉剩余 deprecation info。
11. **B 站数据**：索引筛选已按官方 condition 接口接通（年份用 `[YYYY,YYYY+1)`）；详情页已接 `getSeason`；后续可补 B 站关键词搜索（需要 WBI 签名）。
12. **二期 Toy**：先写最小 Toy 验证 `fetch`/XHR 是否被平台允许，再决定架构，不要先写后端。
13. **性能验收**：用 300+ 部的大谱分别开关「性能模式」，看分级/评分首屏、滚动、拖动、切换模式；用代理日志/开发者工具确认封面走的是 `/r/200/` 或 `@240w.webp`，不是原图；低端 Android 机重点看内存和掉帧。

## 8. Bangumi / B 站接口与登录（含实测）

- Bangumi API base：`https://api.bgm.tv`；**必须带可识别 User-Agent**。
- **邮箱密码登录（当前主路径）**：
  - `GET https://bgm.tv/login` 拿 `formhash` 和 `chii_sid/chii_sec_id` cookie；
  - `POST https://bgm.tv/FollowTheRabbit`，字段：`formhash`、`referer`、`dreferer`、`email`、`password`、`captcha_challenge_field`、`loginsubmit=登录`；
  - 成功下发 `chii_auth` cookie；失败返回 200 错误页。
  - **图形验证码**：失败页若含「验证码错误」，拉 `GET https://bgm.tv/signup/captcha?<随机数>`（GIF 160×60，绑定当前 cookie），弹窗输入后带同一个 `formhash`/cookie 重发。
  - **不保存密码**；只把 cookie（json）写入 `flutter_secure_storage`，登录后 `/settings` 里出现 `class="logout"` 即视为有效。
- **收藏导入**：`GET https://bgm.tv/anime/list/{username}/{wish|collect|do|on_hold|dropped}?page=N`，解析 `#browserItemList li.item`：
  - 条目 id：`a[href^="/subject/"]`；标题：`h3 a.l` + `small.grey`；封面：`img.cover`；
  - 个人评分：`.starstop-s .starlight.starsN` → N（0 视为未评分）；
  - 集数/日期：`p.info.tip`。
  - 登录后私密收藏同一结构可见；未登录时按用户名走公开 API。
- **代理**：本机 `bgm.tv`、`api.bgm.tv`、`lain.bgm.tv` 直连失败，必须走 `127.0.0.1:7890`。`core/system_proxy.dart` 读环境变量或 Windows 注册表；`JsonHttp`、`BangumiAuth`、`BangumiWebSession`、封面缓存共用。
- **个人令牌（兜底）**：`https://next.bgm.tv/demo/access-token`，令牌与 OAuth access token 等价；设置页「用个人令牌」输入。
- OAuth（旧路径保留代码）：授权 `https://bgm.tv/oauth/authorize`，换 token `https://bgm.tv/oauth/access_token`；需要自建应用和 Client Secret，已不在主 UI 暴露。
- 参考项目：xiaoyvyv/bangumi 内置自家 `APP_ID/APP_SECRET`，czy0729/Bangumi 同样用自己的 OAuth 应用 + WebView 截 code。**不要复用它们的凭据**；我们改为邮箱密码 + 网页 cookie，避免依赖任何第三方应用身份。
- **B 站索引实测（2026-12-01）**：
  - 筛选字段：`season_version/spoken_language_type/area/is_finish/copyright/season_status/season_month/year/style_id`，`st=1`，`order` 为排序字段（3 追番人数、0 更新时间、4 最高评分、2 播放量、5 开播时间），`sort=1` 升序。
  - **年份必须是区间字符串**：`year=[2022,2023)`；传 `2022` 会被忽略。已实测 `year=[2022,2023)&style_id=10017` 只返回 4 部符合条件的结果。
  - 筛选项定义来自 `GET /pgc/season/index/condition?season_type=1&type=1`；接口失败时使用本地兜底列表。
  - `GET /pgc/view/web/season?season_id=` 详情接口仍可用（评分/简介/集数），封面请求需 UA + `Referer: https://www.bilibili.com/`。
- **B 站扫码登录 / 追番**：
  - `GET https://passport.bilibili.com/x/passport-login/web/qrcode/generate` → `url` + `qrcode_key`；
  - 轮询 `/poll?qrcode_key=`，`data.code`：0 成功、86090 已扫码、86038 过期；
  - 成功后 cookie（SESSDATA 等）保存在 `flutter_secure_storage`，`/x/web-interface/nav` 校验并取 `mid/uname`；
  - 追番列表：`GET https://api.bilibili.com/x/space/bangumi/follow/list?type=1&follow_status=0&pn=1&ps=30&vmid=UID`，登录 cookie 可读私密列表。
- B 站关键词搜索仍需 WBI 签名，V1 不接；用官方索引筛选 + 本地标题过滤。
- 封面：`cached_network_image` 全部显式传 `rankumiCacheManager`；导出也走同一个缓存管理器，并发 6 张。

## 9. B 站 Toy 二期的硬约束（未变）

- **包内禁止外链 / 第三方脚本 / iframe / 热更新**；资源必须全部本地，唯一允许的远程脚本是官方 SDK。
- **云存档 value ≤ 1024 字节、单 Toy ≤ 128 个 key**；云存档/共享存档/排行榜按 Toy 共享调用额度。
- **排行榜 board 固定 1–5**，`submitScore` 只保留历史最高分，分数为整数（约 ±1677 万）。
- `getUserProfile` 首次必须用户手势触发，只返回昵称/头像/toyOpenId。
- `setContainerMode` 的 Promise 不是成功回执，要等 `onContainerChange`；`navigate` / `openChargePanel` 必须在 click 里调用。
- `checkInputSafety` 返回 `unavailable` **不等于通过**，不能放行。

结论：**Toy 版大概率不能直接读 Bangumi 账号或外部 API**，更可能只能做“本地手动选番 + 榜单 + 云存档（小体积）”。二期第一步是写最小 Toy 验证 `fetch`/XHR 是否被平台允许。

## 10. 已知问题 / 待验证

- **许可证**：`prism_ui` 是 GPL-3.0，vendor 在 `third_party/prism_ui`。仓库已公开，对外分发时整个 App 需按 GPL-3.0 处理。若要闭源分发，需要换 UI 库或取得授权。
- **`CachedNetworkImage` 的 `maxWidthDiskCache`**：本机 Windows + 自定义 `rankumiCacheManager` 下设置它会导致封面一直停在占位图（不报错、也不下载）。只保留 `memCacheWidth` 即可；不要为了省磁盘再加 `maxWidthDiskCache`。
- **prism_ui 兼容补丁**：vendor 版只加了 `rendering.dart` import（见 `third_party/prism_ui/PATCHES.md`）；升级 Flutter 后可尝试移除 override。
- **登录验证码**：Bangumi 在多次失败/风控时会要求图形验证码，当前能拉图并弹窗输入；输错会自动换一张。仍可能有 Passkey/两步验证账号无法用密码登录，需要改用个人令牌。
- **密码安全**：不保存密码，只保存 cookie；cookie 通过 `flutter_secure_storage` 存储。退出登录会清除 cookie/token。
- **网页结构依赖**：收藏页解析依赖 `#browserItemList`、`starsN` 等选择器，Bangumi 改版需要同步调整；已加解析单测。
- **代理依赖**：本机访问 `bgm.tv/lain.bgm.tv` 必须走系统代理；关掉代理后登录、API、Bangumi 封面都会失败（B 站仍可直连）。
- **OAuth 旧代码**：`BangumiAuth`/桌面回环仍在代码里，但主 UI 已不暴露；`flutter_web_auth_2`、`webview_flutter` 依赖已移除。
- Windows 构建依赖 junction 补丁（未开开发者模式）；`flutter clean`/`pub get` 后要重跑 `tool/windows_plugin_junctions.py`。
- `flutter analyze` 还有 window_manager legacy 与 `sort_child_properties_last` 等 info，无 error/warning。
- 导出预览只渲染第一个选中的模式；多模式导出在保存时才逐模式渲染，条目很多时耗时更长。
- 自动预分档按评分均分到现有档位；有评分条目少于档位数时会留空档，这是预期行为。
- 快速分拣只处理「未分级」条目；已分档的条目要用筛选/批量操作调整。
- 数据洞察和「全部番剧」按明确的 Bangumi / B 站来源 ID 聚合；没有来源 ID 的手动条目按标准化标题标识。不同来源 ID 的同名作品（包括不同季、剧场版）不会自动合并，这是刻意采用的安全语义，以避免仅凭标题误合并；该视图聚合不改变各榜单独立存储条目的模型。
- 「全部番剧」是视图层聚合，不改「每张谱自带条目」的存储模型；真正「收藏库 + 榜单视图」需要单独的数据层重构。
- 全量备份不含密码和登录 cookie，恢复后需要重新登录 Bangumi/B 站。
- 回收站目前不显示删除时间（表里已有 `deleted_at`，后续可展示）。
- 设置页在宽屏仍是单列 760；两栏布局、首页左列表+右预览的双栏版留到后续。
- 对决完成后新增/删除条目不会自动重置 `duel.finished`；暂时不影响数据。
- `share_plus` 只在移动端暴露分享按钮；Windows 走“另存为”。
- `test/widget_test.dart` 仍是占位测试；新增 `test/bulk_ops_test.dart`、`test/backup_trash_test.dart`、`test/cover_url_test.dart`、`test/calendar_test.dart`、`test/scaffold_scroll_test.dart`、`test/settings_pages_test.dart`、`test/subject_detail_api_test.dart`、`test/mobile_layout_test.dart`、`test/maintenance_regression_test.dart`，测试总数 66。

## 11. 新会话开场提示（直接复制）

> 读 `E:\DSHub\Rankumi\HANDOFF.md`。日常开发用 `bash tool/dev.sh` 热重载；本地版已闭环，UI 全换成 prism_ui，登录是邮箱密码 + 图形验证码（不保存密码、只存 cookie），tests 66/66。第五轮新增批量整理、短评、档位预设、多模式导出、回收站/全量备份、应用内代理与诊断、数据洞察、B 站详情；第六轮重构 UI 布局：首页内容优先、谱卡封面拼贴/宽屏多列、档位折叠、选番收敛、导航「我的」、全局搜索、全部番剧、图标侧栏；第七轮性能：封面 URL 缩图、性能模式、分组限量、首页封面懒加载、搜索去抖。先按第 7 节验收，再验证真实账号登录/私有收藏/封面。注意第 3 节的代理、`unset CL`、junction 和 prism vendor 补丁。

## 12. 发布流程（确认满意后执行）

用户要求：**开发迭代期间不要每个改动都发版；等整批改动确认满意后，再统一发 GitHub Release**。

1. 用户确认整批改动满意后，修改 `pubspec.yaml` 的 `version`（例如 `0.4.0+8`）。
2. 提交并推送代码。
3. 运行：
   ```bash
   bash tool/publish_release.sh
   ```
   脚本会：
   - `unset CL`、设置缓存/TMP、补 Windows 插件 junction；
   - `flutter build windows --release`；
   - `flutter build apk --release`；
   - 打包 `build/rankumi-vX.Y.Z-windows-x64.zip`；
   - 用 `gh release create` 创建 `vX.Y.Z`（已存在则 `gh release upload --clobber` 覆盖资产）；
   - 上传 Windows zip + `app-release.apk`，并输出 Release URL。
4. Release notes 默认用 `--generate-notes`；需要手写时：
   ```bash
   NOTES_FILE=RELEASE_NOTES.md bash tool/publish_release.sh
   ```
5. 发布前确认 GitHub 登录态（`gh auth status`）；仓库为私有，Release 继承仓库权限。
