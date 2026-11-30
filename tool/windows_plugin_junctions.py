"""在未开启 Windows 开发者模式时，用目录联接代替插件符号链接。

Flutter 构建 Windows 前会要求
`windows/flutter/ephemeral/.plugin_symlinks/` 下存在指向 pub-cache 的链接。
目录联接（junction）不需要管理员权限或开发者模式。

每次 `flutter clean`、`flutter pub get` 或删除 ephemeral 目录后运行一次：

    python tool/windows_plugin_junctions.py

如果之后开启了开发者模式，就不再需要这个脚本。
"""

import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEPS = os.path.join(ROOT, ".flutter-plugins-dependencies")
SYMLINKS = os.path.join(
    ROOT, "windows", "flutter", "ephemeral", ".plugin_symlinks"
)


def main() -> None:
    if not os.path.exists(DEPS):
        sys.exit("没有找到 .flutter-plugins-dependencies，先运行 flutter pub get")

    with open(DEPS, encoding="utf-8") as file:
        dependencies = json.load(file)

    os.makedirs(SYMLINKS, exist_ok=True)
    plugins = dependencies.get("plugins", {}).get("windows", [])
    if not plugins:
        print("没有 Windows 插件，无需处理")
        return

    for plugin in plugins:
        name = plugin["name"]
        target = plugin["path"].rstrip("\\/")
        destination = os.path.join(SYMLINKS, name)
        if os.path.exists(destination):
            print(f"skip  {name}")
            continue
        result = subprocess.run(
            [
                "powershell",
                "-NoProfile",
                "-Command",
                f'New-Item -ItemType Junction -Path "{destination}" '
                f'-Target "{target}" | Out-Null',
            ],
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            sys.exit(f"创建 {name} 失败：{result.stderr.strip()}")
        print(f"link  {name}")

    print("插件目录联接已就绪，可以 flutter build windows")


if __name__ == "__main__":
    main()
