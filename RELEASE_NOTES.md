# Rankumi · 番谱 v0.3.0

应用内更新功能。

## 更新内容

- **检查更新**：设置 → 关于 → 「检查更新」，读取 GitHub 最新 Release 并比较版本。
- **自动检查**：启动 2 秒后后台检查，24 小时内最多一次；同一版本「稍后」后不再自动弹。
- **Android 应用内安装**：下载 APK（进度/大小），校验 SHA-256、文件大小和 APK 格式，再打开系统安装界面；未授权未知来源时可直接跳转授权页。
- **Windows**：下载便携版 zip 并在资源管理器中定位，解压替换旧目录即可。
- **发布流程**：Release 增加 `sha256sums.txt`，Windows zip 与 APK 都会被校验。
- 仓库已改为公开，更新检查可直接使用 GitHub Releases API。

## 说明

- Windows 版解压运行 `rankumi.exe`；Android 版为 release APK（debug 签名）。
- 项目使用 GPL-3.0 的 prism_ui；源码见本仓库，分发请遵守 GPL-3.0。
- 更新检查需要能访问 GitHub；国内网络会走系统代理。
