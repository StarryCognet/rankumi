#!/usr/bin/env bash
# 日常开发入口：默认启动 Windows 调试 + 热重载。
#
#   bash tool/dev.sh             # Windows
#   bash tool/dev.sh <device>    # 例如 emulator-5554 / android
#   bash tool/dev.sh attach      # 附加到已运行的 debug 程序
#
# 启动后：
#   r = 热重载（保留页面状态，改 widget/build 用）
#   R = 热重启（改 main/initState/全局单例用）
#   q = 退出
set -euo pipefail
cd "$(dirname "$0")/.."

unset CL
export PUB_CACHE="${PUB_CACHE:-E:/pub-cache}"
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-E:/gradle-home}"
export TMP="${TMP:-E:/tmp}"
export TEMP="${TEMP:-E:/tmp}"

# flutter run 默认会再跑 pub get 并重建插件链接，导致无开发者模式时失败；
# 这里显式 pub get 后补 junction，再用 --no-pub 启动。
flutter pub get
python tool/windows_plugin_junctions.py

TARGET="${1:-windows}"
echo "设备: $TARGET"
echo "热重载 r / 热重启 R / 退出 q"
if [ "$TARGET" = "attach" ]; then
  exec flutter attach -d windows
else
  exec flutter run -d "$TARGET" --debug --no-pub
fi
