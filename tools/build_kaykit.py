"""Render the KayKit cast / scenery and pack it into game-ready sprites.

Steps: tools/render_kaykit.gd renders raw frames into a temp dir, then this script crops every
unit to the union of its frames, adds a soft outline, packs a 4-row (idle / walk / attack / down)
x 8-column sheet and regenerates content/visuals.json.

    python tools/fetch_kaykit.py        # once: downloads the CC0 source packs
    python tools/build_kaykit.py        # needs Godot 4.8 (GODOT_BIN) and Pillow
    python tools/build_kaykit.py --only=guan_yu,lv_bu
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
UNIT_DIR = ROOT / "assets" / "sprites" / "units"
PORTRAIT_DIR = ROOT / "assets" / "sprites" / "portraits"
VISUALS = ROOT / "content" / "visuals.json"
SCENE_DIR = ROOT / "assets" / "sprites" / "scene"
ANIMS = ["idle", "walk", "attack", "down"]
COLS = 8
OUTLINE = (38, 28, 44)
# Playback length in seconds of one full cycle.
CYCLE = {"idle": 1.6, "walk": 0.85, "attack": 0.6, "down": 0.9}


def godot_bin() -> str:
    env = os.environ.get("GODOT_BIN")
    if not env and (ROOT / ".env").exists():
        for line in (ROOT / ".env").read_text(encoding="utf-8").splitlines():
            if line.startswith("GODOT_BIN="):
                env = line.split("=", 1)[1].strip().strip('"')
    exe = env or shutil.which("godot")
    if not exe:
        sys.exit("Set GODOT_BIN to a Godot 4.8 executable.")
    return exe


def render(script: str, out: Path, extra: list[str]) -> None:
    cmd = [godot_bin(), "--rendering-driver", "opengl3", "--audio-driver", "Dummy",
           "--path", str(ROOT), "-s", script, "--", f"--out={out}", *extra]
    if sys.platform.startswith("linux") and not os.environ.get("DISPLAY"):
        cmd = ["xvfb-run", "-a", *cmd]
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0 or "RENDER_DONE" not in result.stdout:
        sys.exit(result.stdout + result.stderr)


def outline(im: Image.Image, width: int = 2) -> Image.Image:
    """Dark rim so the bright low-poly figures read against any background."""
    alpha = im.getchannel("A")
    grown = alpha.filter(ImageFilter.MaxFilter(width * 2 + 1))
    rim = Image.new("RGBA", im.size, (*OUTLINE, 0))
    rim.putalpha(grown.point(lambda a: int(a * 0.82)))
    rim.alpha_composite(im)
    return rim


def pack_unit(raw: Path, uid: str) -> dict:
    meta = json.loads((raw / f"{uid}.json").read_text())
    frames = {a: [Image.open(raw / f"{uid}_{a}_{i}.png").convert("RGBA") for i in range(COLS)] for a in ANIMS}
    boxes = [f.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox() for row in frames.values() for f in row]
    boxes = [b for b in boxes if b]
    pad = 4
    w0, h0 = frames["idle"][0].size
    left = max(0, min(b[0] for b in boxes) - pad)
    top = max(0, min(b[1] for b in boxes) - pad)
    right = min(w0, max(b[2] for b in boxes) + pad)
    bottom = min(h0, max(b[3] for b in boxes) + pad)
    cw, ch = right - left, bottom - top
    sheet = Image.new("RGBA", (cw * COLS, ch * len(ANIMS)))
    for row, anim in enumerate(ANIMS):
        for col, frame in enumerate(frames[anim]):
            sheet.paste(outline(frame.crop((left, top, right, bottom))), (col * cw, row * ch))
    # 8-bit palette: flat low-poly colours survive it and the web build stays small.
    sheet_path = UNIT_DIR / f"{uid}.png"
    sheet.quantize(256, method=Image.Quantize.FASTOCTREE).save(sheet_path, optimize=True)

    portrait = outline(Image.open(raw / f"{uid}_portrait.png").convert("RGBA"), 3)
    portrait.resize((96, 96), Image.LANCZOS).save(PORTRAIT_DIR / f"{uid}.png", optimize=True)

    foot_x, foot_y = meta["foot"]
    # main.gd multiplies sprites by the unit's body_scale; sheets are rendered at that size, so
    # divide it out again and halve (rendered at 2x for crisp HiDPI output).
    return {
        "id": uid,
        "kind": "sheet",
        "texture": "res://" + sheet_path.relative_to(ROOT).as_posix(),
        "frame": {"w": cw, "h": ch},
        "anim": {a: {"row": r, "frames": COLS, "fps": round(COLS / CYCLE[a], 2)} for r, a in enumerate(ANIMS)},
        "anchor": [round((foot_x - left) / cw, 4), round((foot_y - top) / ch, 4)],
        "scale": round(0.5 / meta["size"], 4),
        "filter": "mipmap",
    }


def build_scenery() -> None:
    SCENE_DIR.mkdir(parents=True, exist_ok=True)
    render("tools/render_kaykit_scene.gd", SCENE_DIR, [])
    # Aerial perspective: fade the distant mountains towards the horizon colour.
    far = Image.open(SCENE_DIR / "far.png").convert("RGBA")
    haze = Image.new("RGBA", far.size, (178, 214, 240, 255))
    hazed = Image.blend(far, haze, 0.42)
    hazed.putalpha(far.getchannel("A"))
    hazed.save(SCENE_DIR / "far.png", optimize=True)
    # The woods sit behind the fighting line: fade them a little so units stand out.
    woods = Image.open(SCENE_DIR / "woods.png").convert("RGBA")
    soft = Image.blend(woods, Image.new("RGBA", woods.size, (178, 214, 240, 255)), 0.38)
    soft.putalpha(woods.getchannel("A"))
    soft.save(SCENE_DIR / "woods.png", optimize=True)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--only", default="", help="comma separated unit ids")
    ap.add_argument("--raw", default="", help="reuse / keep raw frames in this directory")
    ap.add_argument("--skip-render", action="store_true")
    args = ap.parse_args()
    if not (ROOT / "tools" / "kaykit_src").is_dir():
        sys.exit("Missing tools/kaykit_src — run python tools/fetch_kaykit.py first.")
    raw = Path(args.raw).resolve() if args.raw else Path(tempfile.mkdtemp(prefix="kaykit_"))
    if not args.skip_render:
        render("tools/render_kaykit.gd", raw, [f"--only={args.only}"] if args.only else [])
    UNIT_DIR.mkdir(parents=True, exist_ok=True)
    PORTRAIT_DIR.mkdir(parents=True, exist_ok=True)
    records = {r["id"]: r for r in json.loads(VISUALS.read_text(encoding="utf-8"))} if args.only else {}
    for meta in sorted(raw.glob("*.json")):
        uid = meta.stem
        records[uid] = pack_unit(raw, uid)
        print("packed", uid, records[uid]["frame"])
    if not args.only:
        build_scenery()
    VISUALS.write_text(json.dumps(list(records.values()), indent=2) + "\n", encoding="utf-8")
    if not args.raw:
        shutil.rmtree(raw, ignore_errors=True)


if __name__ == "__main__":
    main()
