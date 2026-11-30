# Rankumi · 番谱

> 看过的番，终有一谱。
>
> 仓库：<https://github.com/StarryCognet/rankumi>（私有）

把 Bangumi 收藏和 B 站番剧放进同一张谱：**分级 S/A/B、数字 1→N、评分分组、两两对决**，排完导出 PNG / JSON。

Windows + Android，同一套 Flutter 代码。

## 状态

本地版功能闭环：项目骨架、SQLite 存储、Bangumi/B 站数据层、登录（个人令牌优先，OAuth 可选）、全局状态与撤销重做、首页、四种排序视图、选番页、设置/登录、PNG/JSON 导出都已实现。

- `flutter analyze`：无 error/warning（仅 5 条 window_manager legacy 弃用提示）。
- `flutter test`：16/16 通过。
- Windows debug 构建通过并启动验证；Android debug APK 构建通过（`build/app/outputs/flutter-apk/app-debug.apk`）。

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
