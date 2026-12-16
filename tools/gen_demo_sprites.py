#!/usr/bin/env python3
"""Generate the pixel-art sprite sheet used by the example mod (太史慈).

Pure Python standard library (zlib + struct) — no Pillow needed. The sheet is a 2x2 grid of
32x44 frames:
    row 0: idle   (2 frames: breathing bob + cape sway)
    row 1: attack (2 frames: spear thrust + motion streaks)

Output: mods/example_mod/sprites/taishi_ci.png
Run:    python tools/gen_demo_sprites.py
        python tools/gen_demo_sprites.py --preview preview.png   # optional 8x preview for inspection
"""
from __future__ import annotations

import argparse
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "mods" / "example_mod" / "sprites" / "taishi_ci.png"

FRAME_W = 32
FRAME_H = 44
COLS = 2
ROWS = 2

CLEAR = (0, 0, 0, 0)
OUTLINE = (35, 26, 24, 255)
SKIN = (227, 185, 143, 255)
SKIN_D = (196, 150, 112, 255)
ARMOR = (125, 58, 44, 255)
ARMOR_L = (160, 74, 54, 255)
ARMOR_D = (86, 38, 30, 255)
GOLD = (224, 176, 74, 255)
GOLD_L = (240, 207, 122, 255)
CAPE = (150, 42, 38, 255)
CAPE_D = (110, 30, 28, 255)
HELM = (74, 58, 44, 255)
HELM_L = (104, 84, 64, 255)
PLUME = (201, 79, 61, 255)
PLUME_L = (236, 120, 96, 255)
BOOT = (26, 21, 18, 255)
WOOD = (110, 81, 55, 255)
WOOD_L = (140, 106, 72, 255)
STEEL = (238, 243, 247, 255)
STEEL_D = (170, 190, 202, 255)
BEARD = (42, 30, 24, 255)


class Canvas:
    def __init__(self, w: int, h: int):
        self.w = w
        self.h = h
        self.px = [[CLEAR for _ in range(w)] for _ in range(h)]

    def put(self, x: int, y: int, c: tuple[int, int, int, int]) -> None:
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y][x] = c

    def rect(self, x0: int, y0: int, x1: int, y1: int, c: tuple[int, int, int, int]) -> None:
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, c)

    def hline(self, x0: int, x1: int, y: int, c: tuple[int, int, int, int]) -> None:
        self.rect(x0, y, x1, y, c)

    def vline(self, x: int, y0: int, y1: int, c: tuple[int, int, int, int]) -> None:
        self.rect(x, y0, x, y1, c)

    def blit(self, other: "Canvas", ox: int, oy: int) -> None:
        for y in range(other.h):
            for x in range(other.w):
                c = other.px[y][x]
                if c[3] > 0:
                    self.put(ox + x, oy + y, c)


def draw_general(body_dy: int, cape_sway: int, lean_dx: int = 0) -> Canvas:
    """Idle torso + head + legs, shifted by body_dy / lean_dx for breathing and lunging."""
    cv = Canvas(FRAME_W, FRAME_H)
    dx = lean_dx
    dy = body_dy

    # --- cape behind the body (left side), sways at the hem ---
    cv.rect(6, 20 + dy, 10, 33 + dy, CAPE)
    cv.rect(6, 20 + dy, 7, 33 + dy, CAPE_D)
    cv.rect(5, 30 + dy, 5, 35 + dy + cape_sway, CAPE_D)
    cv.rect(6, 33 + dy, 8, 35 + dy + cape_sway, CAPE)
    cv.put(9, 35 + dy + cape_sway, CAPE_D)

    # --- legs & boots (feet stay planted) ---
    cv.rect(12, 36, 15, 40, ARMOR_D)
    cv.rect(17, 36, 20, 40, ARMOR_D)
    cv.rect(11, 40, 15, 43, BOOT)
    cv.rect(17, 40, 21, 43, BOOT)
    cv.hline(18, 21, 41, ARMOR_D)
    cv.put(11, 40, ARMOR_D)
    cv.put(21, 43, OUTLINE)

    # --- tassets / skirt ---
    cv.rect(9 + dx, 31 + dy, 23 + dx, 36 + dy, ARMOR)
    cv.hline(9 + dx, 23 + dx, 36 + dy, GOLD)
    cv.vline(16 + dx, 31 + dy, 36 + dy, ARMOR_D)
    cv.vline(11 + dx, 33 + dy, 36 + dy, ARMOR_D)
    cv.vline(21 + dx, 33 + dy, 36 + dy, ARMOR_D)

    # --- torso ---
    cv.rect(10 + dx, 19 + dy, 22 + dx, 31 + dy, ARMOR)
    cv.rect(15 + dx, 20 + dy, 20 + dx, 27 + dy, ARMOR_L)
    cv.vline(15 + dx, 20 + dy, 29 + dy, GOLD)
    cv.vline(16 + dx, 20 + dy, 29 + dy, GOLD)
    cv.hline(10 + dx, 22 + dx, 30 + dy, GOLD)
    cv.hline(10 + dx, 22 + dx, 31 + dy, GOLD)
    cv.rect(15 + dx, 30 + dy, 17 + dx, 32 + dy, GOLD_L)
    cv.put(16 + dx, 31 + dy, ARMOR_D)

    # --- shoulder pads ---
    cv.rect(8 + dx, 18 + dy, 11 + dx, 21 + dy, GOLD)
    cv.rect(21 + dx, 18 + dy, 24 + dx, 21 + dy, GOLD)
    cv.hline(8 + dx, 10 + dx, 18 + dy, GOLD_L)
    cv.hline(22 + dx, 24 + dx, 18 + dy, GOLD_L)
    cv.put(8 + dx, 21 + dy, ARMOR_D)
    cv.put(24 + dx, 21 + dy, ARMOR_D)

    # --- collar + head ---
    cv.hline(13 + dx, 19 + dx, 18 + dy, GOLD_L)
    cv.rect(12 + dx, 10 + dy, 20 + dx, 17 + dy, SKIN)
    cv.rect(12 + dx, 10 + dy, 13 + dx, 14 + dy, SKIN_D)
    # eyes / brow / beard (facing right)
    cv.hline(16 + dx, 19 + dx, 12 + dy, BEARD)
    cv.put(17 + dx, 13 + dy, OUTLINE)
    cv.put(19 + dx, 13 + dy, OUTLINE)
    cv.put(20 + dx, 15 + dy, SKIN_D)
    cv.rect(15 + dx, 16 + dy, 19 + dx, 17 + dy, BEARD)
    cv.put(16 + dx, 18 + dy, BEARD)
    cv.put(18 + dx, 18 + dy, BEARD)

    # --- helmet with gold band and red plume ---
    cv.rect(11 + dx, 5 + dy, 20 + dx, 9 + dy, HELM)
    cv.hline(13 + dx, 18 + dx, 4 + dy, HELM)
    cv.hline(12 + dx, 15 + dx, 5 + dy, HELM_L)
    cv.hline(10 + dx, 21 + dx, 9 + dy, GOLD)
    cv.hline(10 + dx, 21 + dx, 10 + dy, GOLD_L)
    cv.put(10 + dx, 9 + dy, ARMOR_D)
    cv.put(21 + dx, 9 + dy, ARMOR_D)
    # cheek guards
    cv.vline(11 + dx, 10 + dy, 12 + dy, HELM)
    cv.vline(20 + dx, 10 + dy, 12 + dy, HELM)
    # plume
    cv.rect(14 + dx, 1 + dy, 18 + dx, 4 + dy, PLUME)
    cv.put(15 + dx, 1 + dy, PLUME_L)
    cv.put(16 + dx, 2 + dy, PLUME_L)
    cv.put(13 + dx, 2 + dy, CAPE_D)
    cv.put(19 + dx, 3 + dy, CAPE_D)
    return cv


def draw_spear_vertical(cv: Canvas, dy: int) -> None:
    """Idle spear held upright on the right side."""
    x = 26
    cv.vline(x, 5 + dy, 42, WOOD)
    cv.vline(x + 1, 5 + dy, 42, WOOD_L)
    cv.put(x, 42, WOOD)
    # blade
    cv.vline(x, 0 + dy, 1 + dy, STEEL_D)
    cv.rect(x - 1, 1 + dy, x + 2, 6 + dy, STEEL)
    cv.put(x - 1, 1 + dy, CLEAR)
    cv.put(x + 2, 1 + dy, CLEAR)
    cv.put(x, 0 + dy, STEEL)
    cv.vline(x + 1, 2 + dy, 5 + dy, STEEL_D)
    # tassel
    cv.put(x - 1, 7 + dy, PLUME)
    cv.put(x, 7 + dy, PLUME_L)
    cv.put(x + 1, 7 + dy, PLUME)
    cv.put(x - 1, 8 + dy, PLUME)
    cv.put(x + 1, 8 + dy, CAPE_D)
    # hand gripping the shaft
    cv.rect(23 + 2, 23 + dy, 25 + 2, 26 + dy, SKIN)
    cv.put(27, 24 + dy, GOLD)


def draw_spear_thrust(cv: Canvas, reach: int) -> None:
    """Attack pose: spear levelled horizontally, thrusting to the right."""
    y = 24
    # rear shaft + front shaft
    cv.hline(13, 17, y, WOOD)
    cv.hline(13, 17, y + 1, WOOD_L)
    cv.hline(18, 26 + reach, y, WOOD_L)
    cv.hline(18, 26 + reach, y + 1, WOOD)
    # blade
    bx = 27 + reach
    cv.rect(bx, y - 2, bx + 2, y + 3, STEEL)
    cv.hline(bx, bx + 3, y, STEEL)
    cv.hline(bx, bx + 3, y + 1, STEEL_D)
    cv.put(bx + 3, y, STEEL)
    cv.put(bx + 3, y + 1, STEEL_D)
    cv.put(bx - 1, y - 2, STEEL_D)
    cv.put(bx - 1, y + 3, STEEL_D)
    # tassel behind the blade
    cv.put(bx - 2, y - 2, PLUME)
    cv.put(bx - 2, y + 3, PLUME)
    cv.put(bx - 1, y - 1, PLUME_L)
    cv.put(bx - 1, y + 2, PLUME)
    # both hands on the shaft
    cv.rect(20, y - 1, 22, y + 2, SKIN)
    cv.rect(25, y - 1, 27, y + 2, GOLD)
    cv.put(26, y, GOLD_L)


def make_frame(kind: str) -> Canvas:
    if kind == "idle0":
        cv = draw_general(0, 0)
        draw_spear_vertical(cv, 0)
    elif kind == "idle1":
        cv = draw_general(1, 1)
        draw_spear_vertical(cv, 0)
        cv.hline(26, 27, 24, SKIN)
    elif kind == "attack0":
        cv = draw_general(0, 1, lean_dx=1)
        draw_spear_thrust(cv, 0)
    else:  # attack1
        cv = draw_general(0, 2, lean_dx=1)
        draw_spear_thrust(cv, 1)
        # motion streaks
        cv.put(30, 19, GOLD_L)
        cv.put(31, 20, STEEL)
        cv.put(31, 22, GOLD_L)
        cv.put(30, 27, GOLD_L)
        cv.put(31, 28, STEEL)
    return cv


def build_sheet() -> Canvas:
    sheet = Canvas(FRAME_W * COLS, FRAME_H * ROWS)
    frames = ["idle0", "idle1", "attack0", "attack1"]
    for idx, name in enumerate(frames):
        col = idx % COLS
        row = idx // COLS
        sheet.blit(make_frame(name), col * FRAME_W, row * FRAME_H)
    return sheet


def write_png(path: Path, pixels: list[list[tuple[int, int, int, int]]]) -> None:
    height = len(pixels)
    width = len(pixels[0])
    raw = b"".join(b"\x00" + bytes(channel for px in row for channel in px) for row in pixels)

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def write_preview(path: Path, pixels: list[list[tuple[int, int, int, int]]], scale: int = 8) -> None:
    height = len(pixels)
    width = len(pixels[0])
    bg = (36, 30, 26, 255)
    out: list[list[tuple[int, int, int, int]]] = []
    for y in range(height):
        row: list[tuple[int, int, int, int]] = []
        for x in range(width):
            r, g, b, a = pixels[y][x]
            if a == 0:
                c = bg if ((x // 4 + y // 4) % 2 == 0) else (46, 39, 33, 255)
            else:
                c = (r, g, b, 255)
            row.extend([c] * scale)
        for _ in range(scale):
            out.append(list(row))
    write_png(path, out)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", default="", help="optional path for an 8x upscaled preview PNG")
    args = parser.parse_args()
    sheet = build_sheet()
    write_png(OUT, sheet.px)
    print(f"wrote {OUT} ({sheet.w}x{sheet.h}, {COLS * ROWS} frames of {FRAME_W}x{FRAME_H})")
    if args.preview:
        write_preview(Path(args.preview), sheet.px)
        print(f"wrote preview {args.preview}")


if __name__ == "__main__":
    main()
