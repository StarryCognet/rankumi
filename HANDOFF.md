# Rankumi · 番谱 — 交接说明

> 更新时间：2026-11-30（第二轮）
> 路径：`E:\DSHub\Rankumi`
> 仓库：`https://github.com/StarryCognet/rankumi`（私有，`main` 分支）
> 当前状态：**本地版功能闭环**。骨架、数据层、状态层、首页、四种模式、选番页、设置/登录、PNG/JSON 导出全部实现；登录默认走**个人令牌**（无需注册 OAuth 应用）；`flutter analyze` 无 error/warning，只剩 5 条 window_manager legacy 弃用提示；`flutter test` 16/16；Windows debug 构建成功并启动通过；Android debug APK 构建成功（`build/app/outputs/flutter-apk/app-debug.apk`）。

## 1. 产品与命名

- 英文名：**Rankumi**（rank + bangumi），用于仓库/域名/包名。
- 中文名：**番谱**（用户可见），完整名 `Rankumi · 番谱`。
- Slogan：**看过的番，终有一谱。**
- 定位：把 Bangumi 收藏（以及 B 站番剧）放进同一张谱，用分级、数字、评分、两两对决四种方式排名，导出 PNG / JSON。
- 命名查重：GitHub 0、npm/PyPI/pub.dev 404、Google Play 与 B 站无同名。

## 2. 已确定的决策

- 平台：Windows + Android，Flutter 单代码库；iOS 后续（需 macOS）。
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
- 常用命令（Git Bash）：

```bash
cd /e/DSHub/Rankumi
unset CL   # 重要：profile 里的 CL 会让 MSVC 误判找不到编译器
export PUB_CACHE=E:/pub-cache GRADLE_USER_HOME=E:/gradle-home TMP=E:/tmp TEMP=E:/tmp
flutter pub get
flutter analyze
flutter test --concurrency=1    # 串行更稳，避免本机内存/页文件压力
flutter run -d windows
flutter build windows --debug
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

## 4. 已实现的文件

```
lib/
  main.dart                 # 桌面 FFI SQLite + window_manager(legacy) + 启动
  app.dart                  # MaterialApp、主题、中文本地化
  core/
    constants.dart          # 名称/UA/API 地址/收藏状态
    platform.dart           # isDesktop/isAndroid
    errors.dart             # ApiException/AuthException
    http_json.dart          # 统一 UA、超时、502/429 重试
  data/
    app_database.dart       # SQLite：boards(data JSON) + settings；openAt 供测试
    models/anime_ref.dart   # 统一条目 + dedupeKeys（跨源去重）
    models/tier.dart        # 档位 + S/A/B/C/D + 夯/顶级/人上人/一般/拉 预置
    models/board.dart       # Board/BoardItem/BoardStyle/DuelState + demo()
    repositories/board_repository.dart
    repositories/settings_repository.dart
    sources/secure_store.dart      # Client Secret / token（Keychain/凭据管理器）
    sources/bangumi_api.dart       # 搜索、条目、/v0/me、用户收藏（分页）
    sources/bangumi_auth.dart      # OAuth 授权码、桌面回环 53682、刷新、parseCode
    sources/bilibili_api.dart      # 番剧索引 + 详情，30 分钟内存缓存
    sources/title_match.dart       # 标题归一化 + 跨源匹配
  state/
    app_state.dart          # 全局：DB/仓库/API/登录态/榜单列表/主题/桌面登录
    board_controller.dart   # 撤销重做、增删改、拖拽、评分移动、对决、自动保存
  ui/
    theme.dart              # 墨色 + 珊瑚橙 + 暖金，亮/暗
    pages/home_page.dart    # 首页、榜单卡片、新建/导入
    pages/editor_page.dart  # 编辑器外壳（四种模式 + 导出入口）
    pages/library_page.dart # 选番：Bangumi 收藏 / B 站索引 / Bangumi 搜索
    pages/settings_page.dart# OAuth 配置、桌面/粘贴登录、用户名、主题、关于
    widgets/poster_card.dart
    widgets/mode_switcher.dart
    widgets/item_sheet.dart # 条目详情：改分/移除/打开来源
    modes/tier_view.dart    # 分级视图
    modes/rank_view.dart    # 数字 1→N，ReorderableListView
    modes/score_view.dart   # 评分 10→1 分组，拖拽改分
    modes/duel_view.dart    # 两两对决：未开始/进行中/完成
    export/board_layout.dart    # 版式引擎：四种模式、分页、页码/水印矩形
    export/export_renderer.dart # Canvas + TextPainter 自绘，封面裁剪/占位图
    export/export_service.dart  # 拉封面、PNG、桌面另存为、相册、分享、JSON 读写
    export/export_page.dart     # 样式选项 + 实时预览 + 导入导出
tool/
  windows_plugin_junctions.py   # 未开开发者模式时的 junction 补丁
test/
  helpers/test_env.dart     # 内存 SQLite + 真实 AppState
  tier_logic_test.dart
  rank_logic_test.dart
  duel_logic_test.dart
  json_roundtrip_test.dart
  export_layout_test.dart
```

## 5. 本轮完成的内容

1. `BoardController.moveItemToRate(key, rate, index)`：改分并按 effectiveRate 分组插入，**不改 tierId**；新增 `reorderRankItem`（适配 Flutter 新版 `onReorderItem` 已调整的 newIndex），`updateStyle(..., record: false)` 供导出页减少撤销栈噪音。
2. `rank_view.dart` / `score_view.dart` / `duel_view.dart` 三个模式视图。
3. `library_page.dart`：三个入口 + 多选/全选 + 去重（b）标记 + 502/401 可操作提示。
4. `settings_page.dart` + `AppState.loginWithToken/loginDesktop`：**个人令牌登录**（打开 `next.bgm.tv/demo/access-token` → 创建令牌 → 粘贴/读剪贴板 → 自动验证并保存），OAuth 收进「高级：自建 OAuth 应用」；另有用户名导入、退出登录、主题、关于。
5. 导出三件套 + `export_page.dart`：1080/1440 宽、2–6 列、亮暗、评分/名次/水印开关；实时预览；PNG 超过约 12000px 自动分页；桌面另存为、Android 存相册/分享；JSON 导入导出。
6. Android 清单：`INTERNET`、`WRITE_EXTERNAL_STORAGE (maxSdk 29)`、`requestLegacyExternalStorage`；应用名改成「番谱」。
7. 测试：tier / rank / duel / JSON 往返 / 导出排版，共 16 个用例，全部通过。
8. **首页空白修复**：`_BoardCard` 的 Column 里用了 `Spacer()`，但卡片在 `Wrap` 的 `SizedBox(width: …)` 中高度无界，`RenderFlex` 布局直接失败。改成固定 `SizedBox(height: 14)` 后首页正常渲染（已截图验证）。
9. GitHub：仓库 `StarryCognet/rankumi`（私有）。本机 git 推送 schannel 握手失败，已设仓库级 `http.sslBackend=openssl`；首次推送用了显式代理。

## 6. 关键设计约束（别改坏）

- **`Board.items` 是唯一真源**：四种模式都是视图。数字榜顺序 = items 顺序；分级用 `tierId` + items 顺序；评分按 `effectiveRate` 分组 + items 顺序；对决完成后把结果写回 items 顺序。切换模式不能丢数据。
- **撤销/重做**：`BoardController` 每次变更前把整张 Board 序列化进栈（上限 60），撤销=整体还原。新增写操作必须走 `_pushUndo()` + `_changed()`。
- **自动保存**：500ms 防抖写 SQLite；`flush()` 用于返回/导出前。
- **存储**：SQLite 当文档库（`boards(id,title,mode,data,updated_at)`），JSON 导入导出天然一致。
- **条目去重**：统一走 `AnimeRef.dedupeKeys`（`bgm:id` / `bili:id` / `title:显示标题`），控制器和选番页共用。
- **对决算法**：初始 sorted 为空，待排队列逐个取出，二分插入到 sorted；比较次数 O(n log n)，支持中断续排（状态存在 `duel` 里）；跳过条目不进 sorted，收尾时按原顺序补到末尾。
- **导出与屏幕无关**：`BoardLayoutEngine` 只算矩形，`ExportRenderer` 只画 Canvas；预览和保存走同一条管线，避免两套版式漂移。

`BoardController` API 速查：`updateTitle/updateSubtitle/setMode/updateStyle`、`addRefs/removeItem/setRate/moveItem/reorderRank/reorderRankItem/moveItemToRate/moveItemBy`、`addTier/renameTier/setTierColor/deleteTier/moveTier`、`startDuel/restartDuel/chooseDuel/skipDuel`、`undo/redo/flush`。

## 7. 下一步顺序与验收

1. **真机运行已构建的 APK**：`build/app/outputs/flutter-apk/app-debug.apk`，验证选番、OAuth 粘贴登录、导出存相册/分享、返回首页自动保存。
2. **登录验证**：设置页「个人令牌登录」→ 打开令牌页（`https://next.bgm.tv/demo/access-token`，需先登录新站）→ 创建令牌 → 复制 → 回来点「从剪贴板粘贴并登录」。默认推荐这条路，零注册、零回调配置。
3. **可选：注册 Rankumi OAuth 应用**（`https://bgm.tv/dev/app`，桌面回调 `http://127.0.0.1:53682/callback`，移动端 `https://rankumi.app/oauth/callback`），然后走设置页的「高级：自建 OAuth 应用」。参考项目 xiaoyvyv/bangumi 和 czy0729/Bangumi 都是内置自家 Client ID/Secret + WebView 拦截回调；**不要复用它们的凭据**，那是它们各自的应用身份。
3. **导出视觉打磨**：真实封面（B 站需要 Referer）检查裁剪、超长标题、分页边界、深色水印可读性。
4. **依赖清理**：`flutter_web_auth_2` 当前没有代码引用，但会让 Gradle 报 KGP 兼容警告；确认不做 WebView 登录后可以删掉，同时评估 `webview_flutter` 是否保留。
5. **window_manager 迁移**：从 `legacy.dart` 换成 0.6 原生 `WindowManager.instance.getCurrent()` API，清掉最后 5 条 analyze info。
6. **B 站数据**：索引接口的 year/area 参数已失效（见第 8 节），后续要么接番剧详情/搜索，要么只保留索引 + 本地过滤。
7. **二期 Toy**：先写最小 Toy 验证 `fetch`/XHR 是否被平台允许，再决定架构，不要先写后端。

## 8. Bangumi / B 站接口与登录（含本轮实测）

- Bangumi API base：`https://api.bgm.tv`；**必须带可识别 User-Agent**。
- 关键接口：`GET /v0/me`、`GET /v0/users/{username}/collections?subject_type=2&limit=50&offset=`、`POST /v0/search/subjects`、`GET /v0/subjects/{id}`。
- **个人令牌（推荐）**：`https://next.bgm.tv/demo/access-token`。先在新站 `next.bgm.tv/demo/login` 登录，再创建令牌（可自选有效期），令牌与 OAuth access token 等价。设置页支持粘贴或读剪贴板，验证 `/v0/me` 成功后写系统凭据存储；没有 refresh token，过期时间按 10 年记，启动时不会误走刷新。
- OAuth：授权 `https://bgm.tv/oauth/authorize`，换 token `https://bgm.tv/oauth/access_token`；token 7 天 + refresh；scope 未实现。
- 应用注册：`https://bgm.tv/dev/app`，回调必须与代码一致：
  - 桌面：`http://127.0.0.1:53682/callback`
  - 移动端预留：`https://rankumi.app/oauth/callback`（目前用“粘贴回调 URL/code”，WebView 拦截留到后续）
- 参考项目结论：xiaoyvyv/bangumi 内置 `APP_ID/APP_SECRET` + `http://localhost/callback`，czy0729/Bangumi 同样内置自家 OAuth 应用并在 WebView 里截 code；两者的“简单登录”都依赖自己的应用身份，不能直接拿来用。真正零注册的是个人令牌。
- **实测**：公开收藏接口在国内网络仍可能 502；代码里已给中文提示并优先走带 token 的请求。
- **B 站索引实测（2026-11-30）**：
  - `area`、`year` 参数**已被服务端忽略**：不同年份/地区返回同一批结果；只有 `page/pagesize` 生效。
  - 因此 `library_page` 不再展示假的年份/地区筛选，改成“加载索引 + 本地标题过滤 + 加载更多”。
  - `GET /pgc/view/web/season?season_id=` 详情接口仍可用（评分/简介/集数），封面请求需 UA + `Referer: https://www.bilibili.com/`。
- B 站搜索接口返回 412（需要 WBI + cookie），V1 不接；用索引缓存 + 本地标题过滤。
- 封面：`cached_network_image` 已配置相同 UA/Referer；导出时走 `DefaultCacheManager`，并发 6 张。

## 9. B 站 Toy 二期的硬约束（未变）

- **包内禁止外链 / 第三方脚本 / iframe / 热更新**；资源必须全部本地，唯一允许的远程脚本是官方 SDK。
- **云存档 value ≤ 1024 字节、单 Toy ≤ 128 个 key**；云存档/共享存档/排行榜按 Toy 共享调用额度。
- **排行榜 board 固定 1–5**，`submitScore` 只保留历史最高分，分数为整数（约 ±1677 万）。
- `getUserProfile` 首次必须用户手势触发，只返回昵称/头像/toyOpenId。
- `setContainerMode` 的 Promise 不是成功回执，要等 `onContainerChange`；`navigate` / `openChargePanel` 必须在 click 里调用。
- `checkInputSafety` 返回 `unavailable` **不等于通过**，不能放行。

结论：**Toy 版大概率不能直接读 Bangumi 账号或外部 API**，更可能只能做“本地手动选番 + 榜单 + 云存档（小体积）”。二期第一步是写最小 Toy 验证 `fetch`/XHR 是否被平台允许。

## 10. 已知问题 / 待验证

- Windows 构建依赖 junction 补丁（未开开发者模式）；`flutter clean` 后要重跑 `tool/windows_plugin_junctions.py`。
- `flutter analyze` 只剩 5 条 `window_manager` legacy 弃用 info（`main.dart`），功能正常。
- 导出预览会按当前样式全量渲染一次（封面走缓存），条目很多时首次预览偏慢；后续可做降采样或缓存 plan。
- 对决完成后新增/删除条目不会自动重置 `duel.finished`，会显示“当前 items 顺序 + 旧比较次数”；暂时不影响数据。
- Android 端 OAuth 还没有 WebView 自动拦截，只能粘贴回调 URL/code。
- Gradle 构建依赖 `E:/gradle-home/init.gradle` 的阿里云 URL 改写；换网络/换机器要恢复或调整。
- `flutter_web_auth_2` 未被代码引用，但会触发 Gradle 的 KGP 兼容警告（“未来 Flutter 版本会失败”）；当前构建正常，后续清理依赖。
- `android/gradle.properties` 的 Gradle 堆已从 8G 调到 4G，是为本机页文件/C 盘空间做的取舍；性能机器可调回。
- `share_plus` 只在移动端暴露分享按钮；Windows 走“另存为”。
- Windows 真实封面加载依赖网络与 B 站 Referer；离线时导出会使用渐变占位图。
- `test/widget_test.dart` 仍是占位测试。

## 11. 新会话开场提示（直接复制）

> 读 `E:\DSHub\Rankumi\HANDOFF.md`。本地版功能已闭环，analyze 无 error、tests 16/16、Windows debug 构建通过。优先做第 7 节的 Android 真机验证与第 3 节的环境前置（`unset CL`、junction 脚本、TMP 指到 E 盘），再处理导出视觉和 window_manager 迁移。
