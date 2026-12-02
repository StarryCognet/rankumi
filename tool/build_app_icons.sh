#!/usr/bin/env bash
# 生成 Rankumi 的应用图标：Android 传统图标 + 自适应图标前景/单色层 + Windows .ico
# 依赖：Chrome（用于把 design/icon/src/app-icon.html 渲染成 PNG）、python3
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT_WIN="$(cygpath -m "$PWD" 2>/dev/null || printf '%s' "$PWD")"
SRC="file:///$ROOT_WIN/design/icon/src/app-icon.html"
OUT="$ROOT_WIN/design/icon/out"
RES="$ROOT_WIN/android/app/src/main/res"
CHROME="${CHROME:-/c/Program Files/Google/Chrome/Application/chrome.exe}"

mkdir -p "$OUT"

render() { # size mode dest
  local size="$1" mode="$2" dest="$3"
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars \
    --allow-file-access-from-files --default-background-color=00000000 \
    --force-device-scale-factor=1 --window-size="$size,$size" --virtual-time-budget=1500 \
    --screenshot="$dest" "$SRC#$size,$mode" >/dev/null 2>&1
}

# Android 传统图标（Android 7 及以下，整块方形）
for spec in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  d="${spec%%:*}"; s="${spec##*:}"
  mkdir -p "$RES/mipmap-$d"
  render "$s" square "$RES/mipmap-$d/ic_launcher.png"
done

# Android 自适应图标：前景 / 单色层（108dp 画布，图形留在安全区内）
for spec in mdpi:108 hdpi:162 xhdpi:216 xxhdpi:324 xxxhdpi:432; do
  d="${spec%%:*}"; s="${spec##*:}"
  mkdir -p "$RES/mipmap-$d"
  render "$s" fg   "$RES/mipmap-$d/ic_launcher_foreground.png"
  render "$s" mono "$RES/mipmap-$d/ic_launcher_monochrome.png"
done

# Windows .ico（多尺寸，圆角底板）
ICO_SRC="$OUT/ico"
mkdir -p "$ICO_SRC"
for s in 16 20 24 32 40 48 64 128 256; do
  render "$s" tile "$ICO_SRC/icon-$s.png"
done
python -I "$ROOT_WIN/tool/png_to_ico.py" "$ICO_SRC" "$ROOT_WIN/windows/runner/resources/app_icon.ico"

# 文档/商店用大图
render 512 tile "$OUT/rankumi-512.png"
render 1024 tile "$OUT/rankumi-1024.png"
render 432 mono "$OUT/rankumi-monochrome-432.png"

echo "done: android mipmaps + windows/runner/resources/app_icon.ico + $OUT/rankumi-*.png"
