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

echo "==> 静态分析"
flutter analyze --no-fatal-infos

echo "==> 单元测试"
flutter test --concurrency=1

echo "==> 构建 Windows release"
# 未开开发者模式时，pub get 之后必须先补插件 junction，再用 --no-pub 构建，
# 否则 flutter build 会重建插件目录并因为 symlink 失败。
python tool/windows_plugin_junctions.py
flutter build windows --release --no-pub

echo "==> 构建 Android release APK"
flutter build apk --release --no-pub

WIN_DIR="build/windows/x64/runner/Release"
WIN_DIR_ABS="$(cd "$WIN_DIR" && pwd -W)"
BUILD_ABS="$(cd build && pwd -W)"
APK_SRC="build/app/outputs/flutter-apk/app-release.apk"

if [ ! -f "$APK_SRC" ]; then
  echo "找不到 $APK_SRC" >&2
  exit 1
fi

# 调试运行会在 build/flutter_assets 留下 kernel_blob.bin，release 构建有时会把它
# 一并复制到输出目录；Windows release 用的是 app.so，不需要这个 80MB+ 的调试产物。
rm -f "$WIN_DIR/data/flutter_assets/kernel_blob.bin"

# ---------------------------------------------------------------- 统一命名
# Release 资产统一为 Rankumi-<tag>-<平台>-<形式>.<扩展名>：
#   Rankumi-v0.6.2-windows-x64-setup.exe      安装程序
#   Rankumi-v0.6.2-windows-x64-portable.zip   便携版（解压即用）
#   Rankumi-v0.6.2-android.apk                Android 安装包
#   Rankumi-v0.6.2-sha256sums.txt             校验文件
PORTABLE_ZIP="$BUILD_ABS/Rankumi-$TAG-windows-x64-portable.zip"
SETUP_EXE="$BUILD_ABS/Rankumi-$TAG-windows-x64-setup.exe"
APK_OUT="$BUILD_ABS/Rankumi-$TAG-android.apk"
CHECKSUMS="$BUILD_ABS/Rankumi-$TAG-sha256sums.txt"

echo "==> 打包 Windows 便携版"
rm -f "$PORTABLE_ZIP"
powershell -NoProfile -Command \
  "Compress-Archive -Path '$WIN_DIR_ABS/*' -DestinationPath '$PORTABLE_ZIP' -Force"

echo "==> 生成 Windows 安装程序"
ISCC_BIN="${ISCC:-E:/tools/InnoSetup6/ISCC.exe}"
if [ ! -f "$ISCC_BIN" ]; then
  echo "找不到 Inno Setup 编译器（ISCC.exe）。请安装 Inno Setup 6，或设置 ISCC 环境变量。" >&2
  exit 1
fi
python tool/png_to_ico.py design/icon/out/ico build/rankumi.ico
rm -f "$SETUP_EXE"
"$ISCC_BIN" //Qp //DMyAppVersion="$VERSION" \
  //DMySourceDir="$WIN_DIR_ABS" //DMyOutputDir="$BUILD_ABS" \
  //DMyIconFile="$BUILD_ABS/rankumi.ico" tool/rankumi.iss

if [ ! -f "$SETUP_EXE" ]; then
  echo "安装程序没有生成：$SETUP_EXE" >&2
  exit 1
fi

echo "==> 统一 Android 包名"
cp -f "$APK_SRC" "$APK_OUT"

echo "==> 生成 SHA-256 校验文件"
(
  cd build
  sha256sum "$(basename "$SETUP_EXE")" "$(basename "$PORTABLE_ZIP")" "$(basename "$APK_OUT")"
) > "$CHECKSUMS"

# 兼容旧客户端的资产名：v0.6.1 及更早版本按旧名字拼下载地址。
# 保留同内容别名，老用户才能自动升级到本版；下个大版本再移除。
LEGACY_ZIP="$BUILD_ABS/rankumi-$TAG-windows-x64.zip"
LEGACY_APK="$BUILD_ABS/app-release.apk"
cp -f "$PORTABLE_ZIP" "$LEGACY_ZIP"
cp -f "$APK_OUT" "$LEGACY_APK"

UPLOAD_FILES=(
  "$SETUP_EXE"
  "$PORTABLE_ZIP"
  "$APK_OUT"
  "$CHECKSUMS"
  "$LEGACY_ZIP"
  "$LEGACY_APK"
)

RELEASE_ARGS=(
  "$TAG"
  "${UPLOAD_FILES[@]}"
  --title "Rankumi · 番谱 $TAG"
)

if [ -n "${NOTES_FILE:-}" ] && [ -f "$NOTES_FILE" ]; then
  RELEASE_ARGS+=(--notes-file "$NOTES_FILE")
else
  RELEASE_ARGS+=(--generate-notes)
fi

if gh release view "$TAG" >/dev/null 2>&1; then
  echo "==> Release $TAG 已存在，覆盖上传资产"
  gh release upload "$TAG" "${UPLOAD_FILES[@]}" --clobber
else
  echo "==> 创建 Release $TAG"
  gh release create "${RELEASE_ARGS[@]}"
fi

gh release view "$TAG" --json url -q .url
