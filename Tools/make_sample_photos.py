#!/usr/bin/env python3
"""Draws abstract sample photos for the CI simulator screenshot job."""
import math
import os
import struct
import zlib

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".ci-samples")


def clamp(v):
    return max(0.0, min(255.0, v))


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def write_png(path, width, height, pixel):
    rows = bytearray()
    for y in range(height):
        rows.append(0)
        for x in range(width):
            r, g, b = pixel(x / (width - 1), y / (height - 1))
            rows.extend((int(clamp(r)), int(clamp(g)), int(clamp(b))))
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(rows), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as handle:
        handle.write(png)


def make_scene(name, width, height, top, bottom, sun, sun_pos, hills, accent):
    def pixel(u, v):
        c = mix(top, bottom, v)
        d = math.hypot((u - sun_pos[0]) * (width / max(width, height)), (v - sun_pos[1]) * (height / max(width, height)))
        c = mix(c, sun, 0.55 * max(0.0, 1.0 - d / 0.46) ** 2)
        for offset, strength, colour in hills:
            ridge = 0.66 + offset + 0.075 * math.sin(u * 5.2 + offset * 9.0) + 0.03 * math.sin(u * 13.0)
            if v > ridge:
                c = mix(c, colour, strength)
        c = mix(c, accent, max(0.0, 1.0 - abs(v - 0.64) / 0.16) * 0.16)
        return c
    write_png(os.path.join(OUT_DIR, name), width, height, pixel)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    scenes = [
        ("sample_01.png", 900, 1200, (0xFF, 0x9A, 0x6B), (0x6A, 0x3D, 0xC8), (0xFF, 0xE0, 0x9E), (0.68, 0.34), [(0.0, 0.9, (0x3B, 0x1F, 0x6B)), (-0.12, 0.85, (0x1C, 0x12, 0x3F))], (0xFF, 0xC1, 0x8A)),
        ("sample_02.png", 1200, 900, (0x6F, 0xD5, 0xFF), (0x0E, 0x6C, 0xC9), (0xFF, 0xF2, 0xC4), (0.24, 0.32), [(0.0, 0.92, (0x0B, 0x4C, 0x8A)), (-0.14, 0.82, (0x06, 0x2D, 0x5A))], (0xC9, 0xF1, 0xFF)),
        ("sample_03.png", 900, 1200, (0xFF, 0xB3, 0x5C), (0xE6, 0x3B, 0x64), (0xFF, 0xF0, 0xC2), (0.5, 0.28), [(0.02, 0.88, (0x6D, 0x1E, 0x55)), (-0.1, 0.86, (0x32, 0x0E, 0x3D))], (0xFF, 0xD6, 0xA8)),
        ("sample_04.png", 900, 1200, (0x9F, 0xE8, 0xC8), (0x1D, 0x8F, 0x7A), (0xF7, 0xFF, 0xC9), (0.3, 0.2), [(0.0, 0.9, (0x12, 0x5C, 0x55)), (-0.12, 0.9, (0x09, 0x35, 0x3B))], (0xDA, 0xFF, 0xE9)),
        ("sample_05.png", 1200, 900, (0x2B, 0x1B, 0x5E), (0xC4, 0x3F, 0x83), (0xFF, 0xD9, 0x7A), (0.74, 0.3), [(0.01, 0.9, (0x16, 0x10, 0x3F)), (-0.14, 0.86, (0x08, 0x07, 0x1F))], (0xFF, 0x9A, 0xBD)),
        ("sample_06.png", 900, 1200, (0xFF, 0xE7, 0xC7), (0xF2, 0x8D, 0x62), (0xFF, 0xFB, 0xEA), (0.32, 0.38), [(0.05, 0.9, (0xA7, 0x4C, 0x55)), (-0.12, 0.86, (0x63, 0x27, 0x4C))], (0xFF, 0xF3, 0xDA)),
    ]
    for scene in scenes:
        make_scene(*scene)
        print("Wrote", os.path.join(OUT_DIR, scene[0]))


if __name__ == "__main__":
    main()
