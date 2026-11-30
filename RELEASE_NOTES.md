# Rankumi · 番谱 v0.3.1

更新检查稳定性补丁。

## 更新内容

- 更新检查优先使用 **Releases Atom feed**（`releases.atom`），不消耗 GitHub API 的匿名配额；API 被限流（403）时也能正常检查。
- Atom 不返回资产大小时，直接按发布脚本固定的资产名拼下载地址：`app-release.apk`、`rankumi-<tag>-windows-x64.zip`、`sha256sums.txt`。
- 下载仍会校验 SHA-256、文件大小（API 可用时）和 APK/ZIP 的 PK 文件头。
- 启动 2 秒后自动检查、24 小时一次、「稍后」不重复弹同版本。

## 说明

- Windows 版解压运行 `rankumi.exe`；Android 版为 release APK（debug 签名）。
- 项目使用 GPL-3.0 的 prism_ui；源码见本仓库，分发请遵守 GPL-3.0。
