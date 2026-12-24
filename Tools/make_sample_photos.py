#!/usr/bin/env python3
"""Draws 36 varied sample photos for the CI simulator library.

Every image is a real PNG file with a camera-like aspect ratio (4:3, 3:2, 16:9,
2:3, 4:5 or 1:1) so PhotoKit and Vision treat them as normal photos. None of
the ratios match the app's screenshot heuristic (9:16, 3:4 or 9:19.5), which
keeps them eligible for every build in the simulator.
"""
import math
import os
import random
import struct
import zlib

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".ci-samples")


def clamp(value):
    return max(0.0, min(255.0, value))


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def shade(color, amount):
    return (color[0] * amount, color[1] * amount, color[2] * amount)


def write_png(path, width, height, pixel):
    rows = bytearray()
    for y in range(height):
        rows.append(0)
        v = y / (height - 1)
        for x in range(width):
            r, g, b = pixel(x / (width - 1), v)
            rows.extend((int(clamp(r)), int(clamp(g)), int(clamp(b))))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    # Minimal EXIF TIFF block (camera make and model) so the sample PNGs carry real
    # camera metadata and are treated like camera photos by the album rules.
    make = b"Apple\x00"
    model = b"iPhone 15 Pro\x00"
    ifd_size = 2 + 2 * 12 + 4
    data_start = 8 + ifd_size
    make_offset = data_start
    model_offset = make_offset + len(make)
    tiff = struct.pack("<2sHI", b"II", 42, 8)
    tiff += struct.pack("<H", 2)
    tiff += struct.pack("<HHII", 0x010F, 2, len(make), make_offset)
    tiff += struct.pack("<HHII", 0x0110, 2, len(model), model_offset)
    tiff += struct.pack("<I", 0)
    tiff += make + model

    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"eXIf", tiff) + chunk(b"IDAT", zlib.compress(bytes(rows), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as handle:
        handle.write(png)


# --- Scene factories -------------------------------------------------------


def gradient_hills(top, bottom, sun, sun_pos, hills, accent, sun_size=0.42):
    def pixel(u, v):
        c = mix(top, bottom, v)
        d = math.hypot(u - sun_pos[0], v - sun_pos[1])
        c = mix(c, sun, 0.6 * max(0.0, 1.0 - d / sun_size) ** 2)
        for offset, strength, colour in hills:
            ridge = 0.64 + offset + 0.075 * math.sin(u * 5.2 + offset * 9.0) + 0.03 * math.sin(u * 13.0)
            if v > ridge:
                c = mix(c, colour, strength)
        c = mix(c, accent, max(0.0, 1.0 - abs(v - 0.62) / 0.16) * 0.14)
        return c
    return pixel


def beach_scene(sky_top, sky_bottom, sea, sand, sun):
    def pixel(u, v):
        if v < 0.46:
            c = mix(sky_top, sky_bottom, v / 0.46)
            d = math.hypot((u - 0.7) * 0.9, (v - 0.16) * 1.3)
            c = mix(c, sun, 0.7 * max(0.0, 1.0 - d / 0.28) ** 2)
        elif v < 0.70:
            t = (v - 0.46) / 0.24
            c = mix(sea, shade(sea, 1.25), 0.5 + 0.5 * math.sin(u * 46.0 + t * 9.0))
            c = mix(c, (255, 255, 255), 0.22 * max(0.0, math.sin(u * 70.0 + t * 22.0)) ** 3)
        else:
            t = (v - 0.70) / 0.30
            c = mix(sand, shade(sand, 0.82), t)
            c = mix(c, shade(sea, 1.1), max(0.0, 1.0 - abs(v - 0.72) / 0.035) * 0.75)
        return c
    return pixel


def city_scene(sky_top, sky_bottom, building, lit, seed, sun=None):
    rng = random.Random(seed)
    columns = 26
    heights = [rng.uniform(0.16, 0.5) for _ in range(columns)]
    lit_map = [rng.random() for _ in range(columns * 40)]

    def pixel(u, v):
        c = mix(sky_top, sky_bottom, v)
        if sun is not None:
            d = math.hypot((u - sun[0]) * 0.8, (v - sun[1]) * 1.4)
            c = mix(c, sun[2], 0.55 * max(0.0, 1.0 - d / 0.3) ** 2)
        col = min(columns - 1, int(u * columns))
        top = 1.0 - heights[col]
        if v > top:
            tone = 0.86 + 0.14 * ((col * 37) % 7) / 6.0
            c = shade(building, tone)
            row = int((v - top) * 26.0)
            window = (int(u * columns * 3) % 3 == 1) and (row % 2 == 0)
            if window and lit_map[(col * 13 + row * 7) % len(lit_map)] > 0.42:
                c = mix(c, lit, 0.85)
        return c
    return pixel


def stripes(colors, angle, width):
    def pixel(u, v):
        value = (u * math.cos(angle) + v * math.sin(angle)) / width
        index = int(math.floor(value)) % len(colors)
        frac = value - math.floor(value)
        a = colors[index]
        b = colors[(index + 1) % len(colors)]
        return mix(a, b, frac)
    return pixel


def checker(a, b, cells):
    def pixel(u, v):
        return a if (int(u * cells) + int(v * cells)) % 2 == 0 else b
    return pixel


def bokeh_scene(background, colors, seed, count=26):
    rng = random.Random(seed)
    dots = [(rng.random(), rng.random(), rng.uniform(0.04, 0.14), rng.choice(colors), rng.uniform(0.35, 0.8)) for _ in range(count)]

    def pixel(u, v):
        c = background
        for du, dv, size, colour, alpha in dots:
            d = math.hypot(u - du, (v - dv) * 1.2)
            if d < size:
                c = mix(c, colour, alpha * (1.0 - d / size) ** 1.4)
        return c
    return pixel


def waves(colors, frequency=9.0, bands=5.0):
    def pixel(u, v):
        value = (v + 0.08 * math.sin(u * frequency) + 0.05 * math.sin(u * 23.0)) * bands
        value = max(0.0, min(0.999, value))
        index = int(value)
        frac = value - index
        return mix(colors[index % len(colors)], colors[(index + 1) % len(colors)], frac)
    return pixel


def radial(inner, outer, center=(0.5, 0.45), rings=0.0, ring_color=None):
    def pixel(u, v):
        d = min(1.0, math.hypot(u - center[0], (v - center[1]) * 1.25))
        c = mix(inner, outer, d)
        if rings > 0 and ring_color is not None:
            c = mix(c, ring_color, 0.35 * max(0.0, math.sin(d * rings * math.pi)) ** 4)
        return c
    return pixel


def forest_scene(sky, ground, trees, trunk):
    rng = random.Random(7)
    tree_list = [(rng.uniform(0.02, 0.98), rng.uniform(0.26, 0.44), rng.uniform(0.16, 0.3), rng.choice(trees)) for _ in range(18)]

    def pixel(u, v):
        c = mix(sky[0], sky[1], v)
        if v > 0.78:
            c = mix(ground, shade(ground, 0.7), (v - 0.78) / 0.22)
        for tx, tw, th, colour in tree_list:
            if abs(u - tx) < tw * (1.0 - (v - 0.3) / th * 0.0) and 0.30 < v < 0.30 + th:
                taper = (v - 0.30) / th
                if abs(u - tx) < tw * (1.0 - taper) * 0.95:
                    c = shade(colour, 0.85 + 0.3 * taper)
                elif abs(u - tx) < 0.012 and v > 0.3 + th * 0.7:
                    c = trunk
        return c
    return pixel


def plate_scene(table, plate, foods, seed=3):
    rng = random.Random(seed)
    items = [(rng.uniform(0.38, 0.62), rng.uniform(0.38, 0.62), rng.uniform(0.045, 0.09), rng.choice(foods)) for _ in range(9)]

    def pixel(u, v):
        c = table
        grain = 0.06 * math.sin(u * 90.0 + math.sin(v * 12.0) * 3.0)
        c = shade(c, 1.0 + grain)
        d = math.hypot((u - 0.5) * 1.0, (v - 0.48) * 1.2)
        if d < 0.36:
            c = mix(plate, shade(plate, 0.82), max(0.0, (d - 0.27) / 0.09))
            if d < 0.27:
                c = plate
        for fu, fv, size, colour in items:
            dd = math.hypot((u - fu) * 1.0, (v - fv) * 1.2)
            if dd < size:
                c = mix(colour, shade(colour, 0.7), dd / size)
        return c
    return pixel


def confetti_scene(background, colors, seed, count=60):
    rng = random.Random(seed)
    pieces = [(rng.random(), rng.random(), rng.choice(colors), rng.uniform(-0.6, 0.6)) for _ in range(count)]

    def pixel(u, v):
        c = mix(background[0], background[1], v)
        for pu, pv, colour, tilt in pieces:
            du = u - pu
            dv = v - pv
            if abs(du) < 0.022 and abs(dv + du * tilt) < 0.012:
                c = colour
        return c
    return pixel


def night_scene(top, bottom, lights, seed=11):
    rng = random.Random(seed)
    stars = [(rng.random(), rng.random() * 0.62, rng.uniform(0.002, 0.006)) for _ in range(70)]

    def pixel(u, v):
        c = mix(top, bottom, v)
        for su, sv, size in stars:
            if abs(u - su) < size and abs(v - sv) < size * 1.8:
                c = mix(c, (255, 250, 230), 0.9)
        if v > 0.62:
            col = min(23, int(u * 24))
            height = 0.16 + 0.1 * math.sin(col * 1.7 + 0.4)
            if v > 1.0 - height:
                c = (12, 14, 26)
                if int(v * 90) % 4 == 0 and int(u * 48) % 3 == 0:
                    c = mix((12, 14, 26), rng.choice(lights), 0.85)
        return c
    return pixel


# --- The 36 photos ---------------------------------------------------------


def scenes():
    warm = (0xFF, 0xC1, 0x8A)
    result = [
        # 4:3 landscape
        ("sample_01.png", 800, 600, gradient_hills((0xFF, 0x9A, 0x6B), (0x6A, 0x3D, 0xC8), (0xFF, 0xE0, 0x9E), (0.68, 0.34), [(0.0, 0.9, (0x3B, 0x1F, 0x6B)), (-0.12, 0.85, (0x1C, 0x12, 0x3F))], warm)),
        ("sample_02.png", 800, 600, beach_scene((0x6F, 0xD5, 0xFF), (0xBF, 0xE9, 0xFF), (0x0E, 0x6C, 0xC9), (0xF2, 0xD9, 0xA8), (0xFF, 0xF2, 0xC4))),
        ("sample_03.png", 800, 600, city_scene((0x2B, 0x1B, 0x5E), (0xC4, 0x3F, 0x83), (0x18, 0x12, 0x36), (0xFF, 0xE0, 0x8A), 3, sun=(0.74, 0.3, (0xFF, 0xD9, 0x7A)))),
        ("sample_04.png", 800, 600, stripes([(0xFF, 0x6B, 0x5A), (0xFF, 0xC1, 0x8A), (0x6B, 0x3B, 0xE8), (0x1A, 0xA6, 0xA0)], 0.6, 0.14)),
        ("sample_05.png", 800, 600, checker((0xF7, 0xE2, 0xC8), (0xC8, 0x3A, 0x16), 9)),
        ("sample_06.png", 800, 600, plate_scene((0x8A, 0x5A, 0x3C), (0xF6, 0xF0, 0xE6), [(0xD9, 0x4A, 0x2E), (0xE8, 0xB3, 0x3D), (0x5C, 0x9A, 0x3D), (0xF2, 0xE2, 0xB0)])),
        ("sample_07.png", 800, 600, gradient_hills((0x9F, 0xE8, 0xC8), (0x1D, 0x8F, 0x7A), (0xF7, 0xFF, 0xC9), (0.3, 0.2), [(0.0, 0.9, (0x12, 0x5C, 0x55)), (-0.12, 0.9, (0x09, 0x35, 0x3B))], (0xDA, 0xFF, 0xE9))),
        ("sample_08.png", 800, 600, forest_scene(((0xBF, 0xE8, 0xFF), (0xF3, 0xFB, 0xE8)), (0x3E, 0x7A, 0x36), [(0x1F, 0x6B, 0x45), (0x2E, 0x8B, 0x57), (0x14, 0x54, 0x3A)], (0x4A, 0x2F, 0x1E))),
        ("sample_09.png", 800, 600, waves([(0x06, 0x2D, 0x5A), (0x0E, 0x6C, 0xC9), (0x4F, 0xB8, 0xE8), (0xFF, 0xE7, 0xC7)], 11.0, 6.0)),
        # 3:4-ish portrait replaced by 2:3 portrait
        ("sample_10.png", 700, 1050, gradient_hills((0xFF, 0xB3, 0x5C), (0xE6, 0x3B, 0x64), (0xFF, 0xF0, 0xC2), (0.5, 0.28), [(0.02, 0.88, (0x6D, 0x1E, 0x55)), (-0.1, 0.86, (0x32, 0x0E, 0x3D))], (0xFF, 0xD6, 0xA8))),
        ("sample_11.png", 700, 1050, beach_scene((0x22, 0x2B, 0x6B), (0xF2, 0x8D, 0x62), (0x13, 0x4E, 0x7A), (0xE8, 0xC8, 0x9A), (0xFF, 0xE1, 0x9A))),
        ("sample_12.png", 700, 1050, city_scene((0x4F, 0xB8, 0xE8), (0xDF, 0xF1, 0xFA), (0x3D, 0x4B, 0x6B), (0xFF, 0xE8, 0xA8), 8)),
        ("sample_13.png", 700, 1050, radial((0xFF, 0xE2, 0xB8), (0x6B, 0x3B, 0xE8), (0.5, 0.42), 7.0, (0xFF, 0x8A, 0x6B))),
        ("sample_14.png", 700, 1050, confetti_scene(((0xFF, 0xF3, 0xE0), (0xFF, 0xD3, 0xB0)), [(0xC8, 0x3A, 0x16), (0x6B, 0x3B, 0xE8), (0x1A, 0xA6, 0xA0), (0xFF, 0xC1, 0x8A)], 5)),
        # 16:9 landscape
        ("sample_15.png", 960, 540, gradient_hills((0x2B, 0x1B, 0x5E), (0xC4, 0x3F, 0x83), (0xFF, 0xD9, 0x7A), (0.74, 0.3), [(0.01, 0.9, (0x16, 0x10, 0x3F)), (-0.14, 0.86, (0x08, 0x07, 0x1F))], (0xFF, 0x9A, 0xBD))),
        ("sample_16.png", 960, 540, waves([(0xF6, 0xE8, 0xDA), (0xE8, 0xB3, 0x8A), (0x6D, 0x9C, 0x99), (0x2D, 0x4A, 0x5E), (0xF6, 0xE8, 0xDA)], 6.0, 7.0)),
        ("sample_17.png", 960, 540, forest_scene(((0xFF, 0xE7, 0xC7), (0xFF, 0xF6, 0xE8)), (0x6B, 0x8F, 0x4E), [(0x33, 0x6B, 0x3A), (0x4B, 0x8A, 0x4E), (0x25, 0x52, 0x2E)], (0x5A, 0x3A, 0x22))),
        ("sample_18.png", 960, 540, stripes([(0x0D, 0x1B, 0x4A), (0xFF, 0x6B, 0x5A), (0xFF, 0xD1, 0x66), (0x1A, 0xA6, 0xA0), (0x0D, 0x1B, 0x4A)], 1.1, 0.2)),
        ("sample_19.png", 960, 540, city_scene((0xFF, 0xB3, 0x5C), (0xFF, 0xE9, 0xC9), (0x7A, 0x3B, 0x2E), (0xFF, 0xF3, 0xC4), 12, sun=(0.2, 0.58, (0xFF, 0xF1, 0xB8)))),
        ("sample_20.png", 960, 540, radial((0x0B, 0x7A, 0x5C), (0x04, 0x2B, 0x33), (0.35, 0.5), 9.0, (0x9F, 0xE8, 0xC8))),
        # square
        ("sample_21.png", 800, 800, bokeh_scene((0x0D, 0x09, 0x2E), [(0xFF, 0x8A, 0x6B), (0xFF, 0xD1, 0x66), (0x6B, 0x3B, 0xE8), (0x4F, 0xB8, 0xE8)], 2)),
        ("sample_22.png", 800, 800, checker((0x1A, 0xA6, 0xA0), (0xF7, 0xFF, 0xE0), 12)),
        ("sample_23.png", 800, 800, plate_scene((0xF3, 0xD9, 0xB8), (0xFF, 0xFF, 0xFF), [(0xFF, 0x8A, 0x5B), (0x8E, 0x9B, 0x78), (0xD4, 0x3D, 0x6B), (0xFF, 0xD1, 0x66)], 9)),
        ("sample_24.png", 800, 800, night_scene((0x06, 0x0A, 0x24), (0x3B, 0x1F, 0x6B), [(0x7D, 0xE8, 0xFF), (0xFF, 0x8A, 0xBD), (0xFF, 0xD1, 0x66)])),
        ("sample_25.png", 800, 800, gradient_hills((0xFF, 0xE7, 0xC7), (0xF2, 0x8D, 0x62), (0xFF, 0xFB, 0xEA), (0.32, 0.38), [(0.05, 0.9, (0xA7, 0x4C, 0x55)), (-0.12, 0.86, (0x63, 0x27, 0x4C))], (0xFF, 0xF3, 0xDA))),
        ("sample_26.png", 800, 800, confetti_scene(((0x1A, 0x12, 0x3D), (0x6B, 0x3B, 0xE8)), [(0xFF, 0xD1, 0x66), (0xFF, 0x8A, 0x6B), (0x9F, 0xE8, 0xC8), (0xFF, 0xFF, 0xFF)], 14)),
        # 4:5 portrait
        ("sample_27.png", 800, 1000, gradient_hills((0x6F, 0xD5, 0xFF), (0x0E, 0x6C, 0xC9), (0xFF, 0xF2, 0xC4), (0.24, 0.32), [(0.0, 0.92, (0x0B, 0x4C, 0x8A)), (-0.14, 0.82, (0x06, 0x2D, 0x5A))], (0xC9, 0xF1, 0xFF))),
        ("sample_28.png", 800, 1000, bokeh_scene((0x2B, 0x18, 0x12), [(0xFF, 0xC1, 0x8A), (0xFF, 0xE0, 0xB0), (0xE8, 0x55, 0x8A)], 21, 34)),
        ("sample_29.png", 800, 1000, forest_scene(((0x1D, 0x3B, 0x5E), (0x6B, 0x8F, 0xA8)), (0x24, 0x3B, 0x2E), [(0x14, 0x3A, 0x33), (0x1F, 0x52, 0x3F), (0x0E, 0x2B, 0x28)], (0x2B, 0x1F, 0x18))),
        ("sample_30.png", 800, 1000, waves([(0xFF, 0xE2, 0xD5), (0xFF, 0xB3, 0x8A), (0xE8, 0x55, 0x8A), (0x6B, 0x3B, 0xE8), (0x2B, 0x1B, 0x5E)], 8.0, 5.0)),
        ("sample_31.png", 800, 1000, city_scene((0x8E, 0xC8, 0xFF), (0xE8, 0xF4, 0xFF), (0x4A, 0x55, 0x7A), (0xFF, 0xE8, 0xA8), 17, sun=(0.78, 0.14, (0xFF, 0xF6, 0xD8)))),
        ("sample_32.png", 800, 1000, radial((0xFF, 0xF3, 0xDF), (0x8E, 0x9B, 0x78), (0.5, 0.5), 5.0, (0xFF, 0xD1, 0x66))),
        # 3:2 landscape
        ("sample_33.png", 900, 600, beach_scene((0x4F, 0xB8, 0xE8), (0xE8, 0xF6, 0xFF), (0x0B, 0x7A, 0x9C), (0xFF, 0xE2, 0xB8), (0xFF, 0xF6, 0xD8))),
        ("sample_34.png", 900, 600, night_scene((0x0D, 0x09, 0x1E), (0x9F, 0x2E, 0x78), [(0x7D, 0xE8, 0xFF), (0xFF, 0xC1, 0x8A), (0xFF, 0xFF, 0xFF)], 31)),
        ("sample_35.png", 900, 600, checker((0xFF, 0x8A, 0x5B), (0xFF, 0xF0, 0xC2), 7)),
        ("sample_36.png", 900, 600, stripes([(0x2D, 0x3A, 0x8C), (0x40, 0x57, 0xD8), (0x1A, 0xA6, 0xA0), (0xB8, 0xEB, 0xFF)], 0.25, 0.11)),
    ]
    return result


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    # Clear old samples so the library never keeps duplicate leftovers.
    for name in os.listdir(OUT_DIR):
        if name.startswith("sample_") and name.endswith(".png"):
            os.remove(os.path.join(OUT_DIR, name))
    for name, width, height, pixel in scenes():
        write_png(os.path.join(OUT_DIR, name), width, height, pixel)
        print("Wrote", os.path.join(OUT_DIR, name))


if __name__ == "__main__":
    main()
