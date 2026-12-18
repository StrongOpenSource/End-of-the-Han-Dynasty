#!/usr/bin/env python3
"""Build the Godot Web export into build/web/.

Usage:
    python tools/build_web.py
    python tools/build_web.py --serve

Godot is located through the GODOT_BIN environment variable (or a local .env file),
then through common executable names on PATH.
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "build" / "web"
REQUIRED_FILES = ("index.html", "index.js", "index.wasm", "index.pck")


def load_dotenv() -> None:
    env_file = ROOT / ".env"
    if not env_file.exists():
        return
    for raw_line in env_file.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        if key and key not in os.environ:
            os.environ[key] = value


def find_godot() -> str | None:
    env = os.environ.get("GODOT_BIN")
    if env:
        candidate = Path(env)
        if candidate.exists():
            return str(candidate)
    for name in (
        "godot",
        "godot4",
        "godot4.8",
        "Godot_v4.8-stable_win64_console",
        "Godot_v4.8-stable_linux.x86_64",
    ):
        found = shutil.which(name)
        if found:
            return found
    return None


def run(cmd: list[str]) -> None:
    print("$ " + " ".join(cmd), flush=True)
    subprocess.run(cmd, cwd=str(ROOT), check=True)


def build(godot: str) -> None:
    if OUT_DIR.exists():
        shutil.rmtree(OUT_DIR)
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    run([godot, "--headless", "--path", str(ROOT), "--import"])
    run([
        godot,
        "--headless",
        "--path",
        str(ROOT),
        "--export-release",
        "Web",
        str(OUT_DIR / "index.html"),
    ])

    missing = [name for name in REQUIRED_FILES if not (OUT_DIR / name).is_file()]
    if missing:
        raise SystemExit("Web export incomplete, missing: " + ", ".join(missing))

    total = sum(p.stat().st_size for p in OUT_DIR.rglob("*") if p.is_file())
    print(f"Web build ready: {OUT_DIR} ({total / 1024 / 1024:.1f} MB)")


def main() -> int:
    parser = argparse.ArgumentParser(description="Build the Web demo into build/web/.")
    parser.add_argument("--serve", action="store_true", help="Start the local preview server after building.")
    parser.add_argument("--open", action="store_true", help="Open the preview in the default browser (implies --serve).")
    parser.add_argument("--port", type=int, default=8080, help="Preview server port (default: 8080).")
    parser.add_argument("--host", default="127.0.0.1", help="Preview server host (default: 127.0.0.1).")
    args = parser.parse_args()

    load_dotenv()
    godot = find_godot()
    if godot is None:
        print(
            "Godot 4.8 not found. Set GODOT_BIN to the Godot executable, "
            "for example in a local .env file:\n"
            "  GODOT_BIN=C:\\path\\to\\Godot_v4.8-stable_win64_console.exe",
            file=sys.stderr,
        )
        return 1

    build(godot)
    if args.serve or args.open:
        from serve_web import serve

        serve(args.host, args.port, OUT_DIR, open_browser=args.open)
    return 0


if __name__ == "__main__":
    sys.exit(main())
