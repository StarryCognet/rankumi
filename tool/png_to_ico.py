#!/usr/bin/env python3
"""把一组 PNG 打包成 Windows .ico（每个尺寸作为 PNG 条目，Vista+ 支持）。

用法: python tool/png_to_ico.py <png_dir> <out.ico>
目录里的 png 文件名需形如 icon-256.png，尺寸取自文件名。
"""
import struct
import sys
from pathlib import Path


def png_size(data: bytes) -> tuple[int, int]:
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError("not a PNG")
    w, h = struct.unpack(">II", data[16:24])
    return w, h


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    src, out = Path(sys.argv[1]), Path(sys.argv[2])

    entries = []
    for path in sorted(src.glob("icon-*.png"), key=lambda p: int(p.stem.split("-")[1])):
        data = path.read_bytes()
        w, h = png_size(data)
        if w != h or w > 256:
            raise ValueError(f"{path.name}: expect square png <= 256, got {w}x{h}")
        entries.append((w, data))

    if not entries:
        raise SystemExit("no icon-*.png found")

    header = struct.pack("<HHH", 0, 1, len(entries))
    offset = 6 + 16 * len(entries)
    directory = b""
    payload = b""
    for size, data in entries:
        dim = 0 if size == 256 else size
        directory += struct.pack("<BBBBHHII", dim, dim, 0, 0, 1, 32, len(data), offset)
        payload += data
        offset += len(data)

    out.write_bytes(header + directory + payload)
    print(f"wrote {out} ({len(entries)} sizes, {out.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
