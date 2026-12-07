#!/usr/bin/env python3
"""Generate crisp macOS AppIcon.iconset PNG files with pure Python (no external deps)."""

import math
import os
import struct
import sys
import zlib


def make_png_bytes(width: int, height: int, rgba_rows: list[bytes]) -> bytes:
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = b"".join(b"\x00" + row for row in rgba_rows)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(raw, level=9)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


def write_png(path: str, width: int, height: int, rgba_rows: list[bytes]) -> None:
    with open(path, "wb") as f:
        f.write(make_png_bytes(width, height, rgba_rows))


def clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def sd_rounded_box(px: float, py: float, bx: float, by: float, r: float) -> float:
    qx = abs(px) - bx + r
    qy = abs(py) - by + r
    ox = max(qx, 0.0)
    oy = max(qy, 0.0)
    return math.hypot(ox, oy) + min(max(qx, qy), 0.0) - r


def sd_segment(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
    pax, pay = px - ax, py - ay
    bax, bay = bx - ax, by - ay
    denom = bax * bax + bay * bay
    h = clamp((pax * bax + pay * bay) / denom) if denom > 1e-9 else 0.0
    return math.hypot(pax - bax * h, pay - bay * h)


def point_in_poly(px: float, py: float, pts: list[tuple[float, float]]) -> bool:
    inside = False
    n = len(pts)
    j = n - 1
    for i in range(n):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if ((yi > py) != (yj > py)) and (px < (xj - xi) * (py - yi) / ((yj - yi) + 1e-12) + xi):
            inside = not inside
        j = i
    return inside


def sd_poly(px: float, py: float, pts: list[tuple[float, float]]) -> float:
    d = 1e9
    n = len(pts)
    for i in range(n):
        ax, ay = pts[i]
        bx, by = pts[(i + 1) % n]
        d = min(d, sd_segment(px, py, ax, ay, bx, by))
    return -d if point_in_poly(px, py, pts) else d


def wave_y(x: float) -> float:
    # Smooth power-gadget telemetry waveform in normalized [-0.5, 0.5] coords
    return (
        0.10
        - 0.14 * math.exp(-((x + 0.14) ** 2) / 0.008)
        - 0.22 * math.exp(-((x - 0.05) ** 2) / 0.006)
        - 0.12 * math.exp(-((x - 0.22) ** 2) / 0.010)
        + 0.02 * math.sin(x * 16.0)
    )


BOLT = [
    (0.03, -0.30),
    (-0.14, 0.02),
    (-0.01, 0.02),
    (-0.06, 0.28),
    (0.16, -0.04),
    (0.02, -0.04),
]


def render_icon(size: int) -> list[bytes]:
    rows: list[bytes] = []
    aa = 1.6 / size
    wave_pts = [(-0.36 + 0.72 * i / 36.0, wave_y(-0.36 + 0.72 * i / 36.0)) for i in range(37)]

    for py_i in range(size):
        row = bytearray(size * 4)
        ny = (py_i + 0.5) / size - 0.5
        for px_i in range(size):
            nx = (px_i + 0.5) / size - 0.5

            # Rounded macOS icon squircle base
            d_box = sd_rounded_box(nx, ny, 0.43, 0.43, 0.11)
            alpha_box = clamp(0.5 - d_box / aa)
            if alpha_box <= 0.001:
                continue

            # Rich deep navy-slate background gradient
            grad = clamp(ny + 0.5)
            r = lerp(16, 10, grad)
            g = lerp(28, 17, grad)
            b = lerp(48, 32, grad)

            # Subtle inner border highlight
            border_alpha = clamp(1.0 - abs(d_box + 0.012) / (0.009 + aa)) * 0.35
            r = lerp(r, 90, border_alpha)
            g = lerp(g, 195, border_alpha)
            b = lerp(b, 255, border_alpha)

            # Subtle telemetry grid lines inside card
            if abs(nx) < 0.36 and abs(ny) < 0.34:
                gx = abs(((nx + 0.36) % 0.18) - 0.09)
                gy = abs(((ny + 0.34) % 0.17) - 0.085)
                if min(gx, gy) < 0.004:
                    r = lerp(r, 56, 0.22)
                    g = lerp(g, 120, 0.22)
                    b = lerp(b, 170, 0.22)

            # Cyan waveform line + glow
            d_wave = 1e9
            for k in range(len(wave_pts) - 1):
                ax, ay = wave_pts[k]
                bx, by = wave_pts[k + 1]
                d_wave = min(d_wave, sd_segment(nx, ny, ax, ay, bx, by))

            glow = math.exp(-d_wave * 24.0) * 0.45
            r = lerp(r, 38, glow)
            g = lerp(g, 210, glow)
            b = lerp(b, 255, glow)

            line_a = clamp(0.5 - (d_wave - 0.014) / aa)
            if line_a > 0:
                t_col = clamp((nx + 0.36) / 0.72)
                wr = lerp(45, 255, t_col)
                wg = lerp(212, 176, t_col)
                wb = lerp(255, 58, t_col)
                r = lerp(r, wr, line_a)
                g = lerp(g, wg, line_a)
                b = lerp(b, wb, line_a)

            # Amber-gold lightning bolt emblem
            d_bolt = sd_poly(nx, ny, BOLT)
            bolt_glow = math.exp(-max(d_bolt, 0.0) * 28.0) * 0.38
            r = lerp(r, 255, bolt_glow)
            g = lerp(g, 175, bolt_glow)
            b = lerp(b, 45, bolt_glow)

            bolt_a = clamp(0.5 - d_bolt / aa)
            if bolt_a > 0:
                bt = clamp((ny + 0.30) / 0.58)
                br = lerp(255, 255, bt)
                bg = lerp(224, 145, bt)
                bb = lerp(102, 32, bt)
                r = lerp(r, br, bolt_a)
                g = lerp(g, bg, bolt_a)
                b = lerp(b, bb, bolt_a)

            idx = px_i * 4
            row[idx] = int(clamp(r / 255.0) * 255)
            row[idx + 1] = int(clamp(g / 255.0) * 255)
            row[idx + 2] = int(clamp(b / 255.0) * 255)
            row[idx + 3] = int(alpha_box * 255)

        rows.append(bytes(row))
    return rows


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(1)
    out_path = sys.argv[1]
    if out_path.endswith(".icns"):
        os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
        icns_specs = [
            (b"icp4", 16),
            (b"ic11", 32),
            (b"icp5", 32),
            (b"ic12", 64),
            (b"icp6", 64),
            (b"ic07", 128),
            (b"ic13", 256),
            (b"ic08", 256),
            (b"ic14", 512),
            (b"ic09", 512),
            (b"ic10", 1024),
        ]
        png_cache: dict[int, bytes] = {}
        chunks: list[bytes] = []
        for tag, sz in icns_specs:
            if sz not in png_cache:
                png_cache[sz] = make_png_bytes(sz, sz, render_icon(sz))
            data = png_cache[sz]
            chunks.append(tag + struct.pack(">I", 8 + len(data)) + data)
        body = b"".join(chunks)
        with open(out_path, "wb") as f:
            f.write(b"icns" + struct.pack(">I", 8 + len(body)) + body)
        return

    out_dir = out_path
    os.makedirs(out_dir, exist_ok=True)
    specs = [
        ("icon_16x16.png", 16),
        ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32),
        ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128),
        ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256),
        ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512),
        ("icon_512x512@2x.png", 1024),
    ]
    cache: dict[int, list[bytes]] = {}
    for name, sz in specs:
        if sz not in cache:
            cache[sz] = render_icon(sz)
        write_png(os.path.join(out_dir, name), sz, sz, cache[sz])


if __name__ == "__main__":
    main()
