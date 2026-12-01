# Rankumi · 番谱 v0.3.3

热重载启动脚本修复。

## 更新内容

- 修复 `tool/dev.sh` 在未开启 Windows 开发者模式时启动失败：
  - 先 `flutter pub get`；
  - 再补 `windows/flutter/ephemeral/.plugin_symlinks` 目录联接；
  - 最后用 `flutter run --no-pub` 启动，避免 Flutter 再次 pub get 把链接删掉。
- VS Code 启动配置增加 `--no-pub`，并增加 `prepare-windows-plugins` preLaunchTask / `dart.flutterRunAdditionalArgs`。
- 实测 `bash tool/dev.sh` 可以启动，`r` 热重载返回 `Reloaded`。

## 说明

- 这次没有改变 App 运行功能，只修开发脚本与 IDE 配置。
- 项目使用 GPL-3.0 的 prism_ui；源码见本仓库，分发请遵守 GPL-3.0。
