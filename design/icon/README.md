# Rankumi 应用图标

当前方案：**C 番卡 · 抹茶**——两张叠压的封面卡，米绿底。

- 语义：一叠封面 = 收藏；错开叠压 = 收藏被摊开、排成谱。
- 底色：`#E9EFE3`
- 前卡：`#7BA575 → #5F8A5A`（苔绿）；后卡：`#BFD6B0 → #9DBF8D`（豆绿）
- 两卡之间 26px 的缝用底色描边形成；图形占画布约 62%，自适应前景再缩到 0.9，落在 Android 66dp 安全区内。
- 单色层（Android 13 主题图标）：两张卡统一为白色，中间那条缝转成镂空，系统染色后仍是「两张叠着的卡」。

## 文件

| 路径 | 用途 |
|---|---|
| `src/app-icon.html` | 矢量源。地址后接 `#<尺寸>,<mode>`，mode = `tile` / `square` / `fg` / `mono` |
| `out/rankumi-512.png`、`out/rankumi-1024.png` | 商店 / 文档用大图 |
| `out/rankumi-monochrome-432.png` | 单色层预览 |
| `android/app/src/main/res/mipmap-*/ic_launcher.png` | 传统图标（API 25 及以下，方形整块） |
| `android/app/src/main/res/mipmap-*/ic_launcher_foreground.png` | 自适应图标前景（108dp 画布） |
| `android/app/src/main/res/mipmap-*/ic_launcher_monochrome.png` | Android 13 主题图标单色层 |
| `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml` | 自适应图标声明 |
| `android/app/src/main/res/drawable/ic_launcher_background.xml` | 自适应图标背景（`#E9EFE3`） |
| `windows/runner/resources/app_icon.ico` | Windows 多尺寸图标（16–256） |

## 修改后重新生成

```bash
bash tool/build_app_icons.sh
```

依赖 Chrome（可用 `CHROME=/path/to/chrome` 覆盖）和 `python3`。脚本会重写上面所有 PNG 和 Windows ico，**不要手工改生成的 PNG**。

## 配色记录

`c-colors.html` 是这套形状的 8 套配色对照（墨夜珊瑚 / 奶油珊瑚 / 暖沙 / 雾蓝 / 抹茶 / 薰衣草 / 樱花 / 深海夜），`c-context.html` 是放进桌面的效果。最终选用抹茶：`#E9EFE3 / #7BA575 / #BFD6B0`。

## 历史稿

- `archive/v1-six-directions.*`：最早的深色几何六方向
- `archive/v2-color-matrix.*`：形状 × 六套配色矩阵
- `graphic.html` / `graphic2.html`：去掉文字后的简约图形探索（领奖台 / 奖章 / 档位条 / 谱页等）
