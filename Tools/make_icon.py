#!/usr/bin/env python3
"""Draws the Media Pics app icon, with no dependencies. Writes AppIcon1024*.png."""
import math
import os
import struct
import zlib

SIZE = 1024
ASSET_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                         "..", "MediaPics", "Assets.xcassets", "AppIcon.appiconset")


def smoothstep(edge0, edge1, x):
    if edge0 == edge1:
        return 0.0 if x < edge0 else 1.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def over(base, colour, alpha):
    return mix(base, colour, max(0.0, min(1.0, alpha)))


def rounded_box_mask(x, y, cx, cy, hw, hh, radius, angle_deg):
    angle = math.radians(angle_deg)
    ca, sa = math.cos(angle), math.sin(angle)
    dx, dy = x - cx, y - cy
    lx = dx * ca + dy * sa
    ly = -dx * sa + dy * ca
    qx = abs(lx) - (hw - radius)
    qy = abs(ly) - (hh - radius)
    dist = math.hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - radius
    return 1.0 - smoothstep(-1.2, 1.2, dist), lx, ly


def triangle_mask(lx, ly, ax, ay, bx, by, cx, cy):
    def edge(px, py, qx, qy):
        return (qx - px) * (ly - py) - (qy - py) * (lx - px)
    def line_dist(px, py, qx, qy):
        nx, ny = qy - py, -(qx - px)
        length = math.hypot(nx, ny) or 1.0
        return ((lx - px) * nx + (ly - py) * ny) / length
    e0, e1, e2 = edge(ax, ay, bx, by), edge(bx, by, cx, cy), edge(cx, cy, ax, ay)
    d0, d1, d2 = line_dist(ax, ay, bx, by), line_dist(bx, by, cx, cy), line_dist(cx, cy, ax, ay)
    inside = min(d0, d1, d2) if (e0 >= 0 and e1 >= 0 and e2 >= 0 or e0 <= 0 and e1 <= 0 and e2 <= 0) else -1.0
    return smoothstep(-1.4, 1.4, inside)


VARIANTS = [
    ("AppIcon1024.png", {
        "bg": [(0xFF, 0x7C, 0x5A), (0xEC, 0x41, 0x72), (0x64, 0x3B, 0xE8)],
        "glow": (0xFF, 0xD5, 0x9E), "glow_alpha": 0.30,
        "back": ((0xFF, 0xFF, 0xFF), 0.30, (0xFF, 0xFF, 0xFF), 0.55),
        "mid": ((0xFF, 0xFF, 0xFF), 0.42, (0xFF, 0xFF, 0xFF), 0.72),
        "front": ((0xFF, 0xFB, 0xF6), 0.97, (0xFF, 0xFF, 0xFF), 0.95),
        "play": [(0xFF, 0x6A, 0x45), (0x7A, 0x3C, 0xE8)],
        "shadow_alpha": 0.22, "vignette_alpha": 0.16,
    }),
    ("AppIcon1024-dark.png", {
        "bg": [(0x2B, 0x16, 0x48), (0x3D, 0x16, 0x4A), (0x13, 0x0B, 0x2A)],
        "glow": (0xFF, 0x7A, 0x59), "glow_alpha": 0.34,
        "back": ((0xFF, 0xFF, 0xFF), 0.14, (0xFF, 0xFF, 0xFF), 0.34),
        "mid": ((0xFF, 0xFF, 0xFF), 0.20, (0xFF, 0xFF, 0xFF), 0.46),
        "front": ((0x2A, 0x18, 0x3E), 0.92, (0xFF, 0xC9, 0xB5), 0.70),
        "play": [(0xFF, 0x9A, 0x6B), (0xA7, 0x7A, 0xFF)],
        "shadow_alpha": 0.38, "vignette_alpha": 0.28,
    }),
    ("AppIcon1024-tinted.png", {
        "bg": [(0x3C, 0x3C, 0x3C), (0x22, 0x22, 0x22), (0x0B, 0x0B, 0x0B)],
        "glow": (0xFF, 0xFF, 0xFF), "glow_alpha": 0.12,
        "back": ((0xFF, 0xFF, 0xFF), 0.18, (0xFF, 0xFF, 0xFF), 0.36),
        "mid": ((0xFF, 0xFF, 0xFF), 0.26, (0xFF, 0xFF, 0xFF), 0.48),
        "front": ((0xEC, 0xEC, 0xEC), 0.95, (0xFF, 0xFF, 0xFF), 0.90),
        "play": [(0x2A, 0x2A, 0x2A), (0x55, 0x55, 0x55)],
        "shadow_alpha": 0.30, "vignette_alpha": 0.22,
    }),
]

CARDS = [
    (486.0, 512.0, 186.0, 246.0, 54.0, -15.0, "back"),
    (544.0, 516.0, 194.0, 254.0, 56.0, 11.0, "mid"),
    (512.0, 512.0, 176.0, 228.0, 50.0, 0.0, "front"),
]


def background(x, y, palette):
    u = (x + y) / (2.0 * SIZE)
    if u < 0.5:
        colour = mix(palette["bg"][0], palette["bg"][1], u * 2.0)
    else:
        colour = mix(palette["bg"][1], palette["bg"][2], (u - 0.5) * 2.0)
    g1 = max(0.0, 1.0 - math.hypot((x - 220) / 620.0, (y - 120) / 620.0)) ** 2
    colour = over(colour, palette["glow"], palette["glow_alpha"] * g1)
    g2 = max(0.0, 1.0 - math.hypot((x - 900) / 700.0, (y - 960) / 700.0)) ** 2
    colour = over(colour, (0x1A, 0x0B, 0x3A), 0.20 * g2 * (0.3 + palette["vignette_alpha"]))
    return colour


def shade(x, y, palette):
    colour = background(x, y, palette)
    sd = math.hypot((x - 520) / 270.0, (y - 560) / 310.0)
    colour = over(colour, (0x14, 0x07, 0x2E), palette["shadow_alpha"] * max(0.0, 1.0 - sd) ** 2)
    for cx, cy, hw, hh, radius, angle, key in CARDS:
        cover, lx, ly = rounded_box_mask(x, y, cx, cy, hw, hh, radius, angle)
        fill_rgb, fill_alpha, rim_rgb, rim_alpha = palette[key]
        sheen = smoothstep(-hh, hh, -ly) * 0.22
        light_front = key != "front" or palette["bg"][0][0] > 0x80
        fill = mix(fill_rgb, (0xFF, 0xFF, 0xFF), sheen if light_front else 0.0)
        colour = over(colour, fill, fill_alpha * cover)
        edge, _, _ = rounded_box_mask(x, y, cx, cy, hw, hh, radius, angle)
        inner, _, _ = rounded_box_mask(x, y, cx, cy, hw - 7.0, hh - 7.0, max(1.0, radius - 7.0), angle)
        colour = over(colour, rim_rgb, rim_alpha * min(1.0, max(0.0, edge - inner) * 1.15))
        if key == "front":
            # A photo card: a sun and two mountains instead of the old play symbol.
            sun = math.hypot(lx - 52.0, ly + 86.0)
            sun_mask = 1.0 - smoothstep(24.0, 28.0, sun)
            colour = over(colour, palette["play"][0], sun_mask * 0.95)
            for tri in (triangle_mask(lx, ly, -136.0, 132.0, -48.0, 18.0, 44.0, 132.0),
                        triangle_mask(lx, ly, -18.0, 132.0, 58.0, 42.0, 136.0, 132.0)):
                if tri > 0.0:
                    t = max(0.0, min(1.0, (ly + 132.0) / 264.0))
                    colour = over(colour, mix(palette["play"][0], palette["play"][1], t), tri * 0.95)
    return tuple(int(round(max(0.0, min(255.0, channel)))) for channel in colour)


def render(palette):
    rows = []
    for y in range(SIZE):
        row = bytearray([1])
        previous = (0, 0, 0)
        for x in range(SIZE):
            pixel = shade(float(x) + 0.5, float(y) + 0.5, palette)
            row.extend(((pixel[0] - previous[0]) & 0xFF, (pixel[1] - previous[1]) & 0xFF, (pixel[2] - previous[2]) & 0xFF))
            previous = pixel
        rows.append(bytes(row))
    return b"".join(rows)


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)


def main():
    os.makedirs(ASSET_DIR, exist_ok=True)
    for filename, palette in VARIANTS:
        header = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0)
        png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(render(palette), 9)) + chunk(b"IEND", b"")
        path = os.path.join(ASSET_DIR, filename)
        with open(path, "wb") as handle:
            handle.write(png)
        print(f"Wrote {os.path.relpath(path)} ({len(png)} bytes)")


if __name__ == "__main__":
    main()
