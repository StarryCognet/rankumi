#!/usr/bin/env bash
# 构建并发布 Rankumi：Windows x64 zip + Android APK → GitHub Release。
#
# 用法：
#   bash tool/publish_release.sh
#   TAG=v0.2.0 NOTES_FILE=RELEASE_NOTES.md bash tool/publish_release.sh
#
# 每次更新前先把 pubspec.yaml 的 version 改掉（例如 0.2.0+2），
# 脚本会用 version 生成 vX.Y.Z 标签；同名 Release 已存在时覆盖上传资产。
set -euo pipefail
cd "$(dirname "$0")/.."

unset CL
export PUB_CACHE="${PUB_CACHE:-E:/pub-cache}"
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-E:/gradle-home}"
export TMP="${TMP:-E:/tmp}"
export TEMP="${TEMP:-E:/tmp}"

VERSION="$(sed -n 's/^version: *\([0-9][0-9.]*\).*/\1/p' pubspec.yaml | head -1)"
TAG="${TAG:-v$VERSION}"
if [ -z "$VERSION" ]; then
  echo "读不到 pubspec.yaml 的 version" >&2
  exit 1
fi

echo "==> Rankumi $TAG"
flutter pub get
python tool/windows_plugin_junctions.py

echo "==> 构建 Windows release"
flutter build windows --release

echo "==> 构建 Android release APK"
flutter build apk --release

WIN_DIR="build/windows/x64/runner/Release"
WIN_DIR_ABS="$(cd "$WIN_DIR" && pwd -W)"
WIN_ZIP="build/rankumi-$TAG-windows-x64.zip"
WIN_ZIP_ABS="$(cd build && pwd -W)/rankumi-$TAG-windows-x64.zip"
APK="build/app/outputs/flutter-apk/app-release.apk"

if [ ! -f "$APK" ]; then
  echo "找不到 $APK" >&2
  exit 1
fi

# 调试运行会在 build/flutter_assets 留下 kernel_blob.bin，release 构建有时会把它
# 一并复制到输出目录；Windows release 用的是 app.so，不需要这个 80MB+ 的调试产物。
rm -f "$WIN_DIR/data/flutter_assets/kernel_blob.bin"

echo "==> 打包 Windows 目录"
powershell -NoProfile -Command \
  "Compress-Archive -Path '$WIN_DIR_ABS/*' -DestinationPath '$WIN_ZIP_ABS' -Force"

echo "==> 生成 SHA-256 校验文件"
CHECKSUMS="build/sha256sums.txt"
WIN_HASH="$(sha256sum "$WIN_ZIP" | awk '{print $1}')"
APK_HASH="$(sha256sum "$APK" | awk '{print $1}')"
printf '%s  %s
%s  %s
'   "$WIN_HASH" "$(basename "$WIN_ZIP")"   "$APK_HASH" "$(basename "$APK")" > "$CHECKSUMS"

RELEASE_ARGS=(
  "$TAG"
  "$WIN_ZIP"
  "$APK"
  "$CHECKSUMS"
  --title "Rankumi · 番谱 $TAG"
)

if [ -n "${NOTES_FILE:-}" ] && [ -f "$NOTES_FILE" ]; then
  RELEASE_ARGS+=(--notes-file "$NOTES_FILE")
else
  RELEASE_ARGS+=(--generate-notes)
fi

if gh release view "$TAG" >/dev/null 2>&1; then
  echo "==> Release $TAG 已存在，覆盖上传资产"
  gh release upload "$TAG" "$WIN_ZIP" "$APK" "$CHECKSUMS" --clobber
else
  echo "==> 创建 Release $TAG"
  gh release create "${RELEASE_ARGS[@]}"
fi

gh release view "$TAG" --json url -q .url
