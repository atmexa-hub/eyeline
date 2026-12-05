#!/usr/bin/env python3
"""Draw Resources/AppIcon-1024.png. No third-party libraries."""

import struct
import zlib
from pathlib import Path

SIZE = 1024


def squircle(px: float, py: float) -> float:
    ax = abs(px)
    ay = abs(py)
    return ax ** 4.6 + ay ** 4.6


def sample(x: int, y: int) -> tuple[int, int, int, int]:
    # Four subpixels. Coordinates are centered, y grows downward.
    cover = 0.0
    glow = 0.0
    sheen = 0.0
    lens = 0.0
    line = 0.0
    for oy in (0.25, 0.75):
        for ox in (0.25, 0.75):
            u = ((x + ox) / SIZE) * 2 - 1
            v = ((y + oy) / SIZE) * 2 - 1
            # Keep a margin so the squircle sits inside the icon bounds.
            sx = u / 0.86
            sy = v / 0.86
            field = squircle(sx, sy)
            if field <= 1:
                cover += 1
                # Soft blue voice-beam glow near the bottom center.
                dx = u * 1.15
                dy = (v - 0.42) * 1.6
                glow = max(glow, max(0.0, 1 - (dx * dx + dy * dy) * 2.4))
                if sy < -0.15:
                    sheen = max(sheen, max(0.0, (-0.15 - sy) * 0.55))
                # Lens.
                lx = u
                ly = v + 0.18
                if lx * lx + ly * ly < 0.012:
                    lens = 1
                elif lx * lx + ly * ly < 0.018:
                    lens = max(lens, 0.5)
                # Three script lines under the lens.
                for index, center in enumerate((0.08, 0.20, 0.32)):
                    half = 0.34 - index * 0.07
                    if abs(u) < half and abs(v - center) < 0.018:
                        line = max(line, 0.95 - index * 0.22)
    if cover == 0:
        return (0, 0, 0, 0)
    alpha = cover / 4
    # Base near-black, plus glow and specular.
    red = 12 + int(70 * glow) + int(40 * sheen)
    green = 14 + int(90 * glow) + int(46 * sheen)
    blue = 20 + int(180 * glow) + int(70 * sheen)
    white = max(lens, line * 0.92)
    red = min(255, int(red * (1 - white) + 246 * white))
    green = min(255, int(green * (1 - white) + 248 * white))
    blue = min(255, int(blue * (1 - white) + 252 * white))
    return (red, green, blue, int(255 * alpha))


def write_png(path: Path, pixels: bytes) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    raw = b"".join(b"\x00" + pixels[y * SIZE * 4 : (y + 1) * SIZE * 4] for y in range(SIZE))
    ihdr = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def main() -> None:
    pixels = bytearray()
    for y in range(SIZE):
        for x in range(SIZE):
            pixels.extend(sample(x, y))
    destination = Path(__file__).resolve().parents[1] / "Resources" / "AppIcon-1024.png"
    destination.parent.mkdir(parents=True, exist_ok=True)
    write_png(destination, bytes(pixels))
    print(destination)


if __name__ == "__main__":
    main()
