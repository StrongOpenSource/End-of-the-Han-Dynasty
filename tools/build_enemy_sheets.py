"""Stitch rendered Quaternius RPG Character frames into enemy sprite sheets.

Input : tools/quaternius_rpg/frames/<char>_<anim>_<i>.png (320x320, rendered by
        tools/render_enemy_sprites.gd)
Output: assets/sprites/enemies/<char>.png — 4 rows (idle / walk / attack / down) x 8 columns,
        each cell cropped to the shared world rectangle and scaled to 260x160 so every
        character keeps the same scale and foot baseline (extra room on the right for the
        fall-back death animation).
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageEnhance

ROOT = Path(__file__).resolve().parent.parent
FRAMES = ROOT / "tools" / "quaternius_rpg" / "frames"
OUT_DIR = ROOT / "assets" / "sprites" / "enemies"

CHARS = ["cleric", "monk", "ranger", "rogue", "warrior", "wizard"]
ANIMS = ["idle", "walk", "attack", "down"]
COLS = 8
# Shared crop in the 448x448 render: camera centre (-0.5, 1.5), ortho size 6.4 (70 px/m).
# World x [-3.0, 2.7], y [-0.35, 3.15]; feet centre sits at x=-0.6, y=0.
CROP = (49, 108, 448, 354)  # left, top, right, bottom -> 399 x 246
CELL_W = 260
CELL_H = 160
ANCHOR = [round(168.0 / 399.0, 3), round(221.0 / 246.0, 3)]

# Per-animation playback speed (frames per second): full cycle over 8 sampled frames.
ANIM_FPS = {
    "idle": 2.56,
    "walk": 6.4,
    "attack": {"cleric": 10.7, "monk": 9.6, "ranger": 12.7, "rogue": 10.7, "warrior": 9.6, "wizard": 10.7},
    "down": 6.84,
}


def _brighten(cell: Image.Image) -> Image.Image:
    """Lift the night-scene readability of the renders without touching the alpha channel."""
    r, g, b, a = cell.split()
    rgb = Image.merge("RGB", (r, g, b))
    rgb = ImageEnhance.Brightness(rgb).enhance(1.16)
    rgb = ImageEnhance.Color(rgb).enhance(1.18)
    rgb = ImageEnhance.Contrast(rgb).enhance(1.04)
    return Image.merge("RGBA", (*rgb.split(), a))


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for ch in CHARS:
        sheet = Image.new("RGBA", (CELL_W * COLS, CELL_H * len(ANIMS)), (0, 0, 0, 0))
        for row, anim in enumerate(ANIMS):
            for col in range(COLS):
                src = FRAMES / f"{ch}_{anim}_{col}.png"
                im = Image.open(src).convert("RGBA")
                cell = _brighten(im.crop(CROP)).resize((CELL_W, CELL_H), Image.LANCZOS)
                sheet.paste(cell, (col * CELL_W, row * CELL_H))
        out = OUT_DIR / f"{ch}.png"
        sheet.save(out, optimize=True)
        print(f"{out.relative_to(ROOT)}: {sheet.size[0]}x{sheet.size[1]} ({out.stat().st_size // 1024} KB)")
    print("ANCHOR", json.dumps(ANCHOR))


if __name__ == "__main__":
    main()
