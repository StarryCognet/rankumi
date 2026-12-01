# Rankumi · 番谱 v0.3.2

开发体验更新：热重载工作流。

## 更新内容

- 新增 `tool/dev.sh`：日常开发直接启动 Flutter 调试会话，`r` 热重载、`R` 热重启、`q` 退出。
- 新增 `.vscode/launch.json` / `settings.json` / `extensions.json`：
  - 启动配置 `Rankumi (Windows · 热重载)`、`Rankumi (Android · 热重载)`；
  - 保存文件自动热重载（`dart.flutterHotReloadOnSave: all`）。
- README / HANDOFF 增加开发说明：改 widget/build 用 `r`；改 main/initState/全局单例/插件/原生代码用 `R` 或重新 `flutter run`；改 pubspec/插件需重新 `pub get`。
- 实测 `flutter run -d windows` 下 `r` 热重载可用。

## 说明

- 这次没有改变 App 功能；仅开发脚本与 IDE 配置。
- Windows 版解压运行 `rankumi.exe`；Android 版为 release APK（debug 签名）。
- 项目使用 GPL-3.0 的 prism_ui；源码见本仓库，分发请遵守 GPL-3.0。
