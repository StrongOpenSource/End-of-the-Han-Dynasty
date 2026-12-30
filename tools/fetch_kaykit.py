"""Download the CC0 KayKit packs by Kay Lousberg used to render the game art.

Packs land in tools/kaykit_src/ (git-ignored; only needed to re-render sprites).
"""
from __future__ import annotations

import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEST = ROOT / "tools" / "kaykit_src"
BASE = "https://github.com/KayKit-Game-Assets/KayKit-{}-1.0"
PACKS = ["Character-Pack-Adventures", "Medieval-Hexagon-Pack", "Dungeon-Remastered"]


def main() -> None:
    DEST.mkdir(exist_ok=True)
    (DEST / ".gdignore").touch()
    for name in PACKS:
        target = DEST / name
        if target.exists():
            print("have", name)
            continue
        with tempfile.TemporaryDirectory() as tmp:
            subprocess.run(["git", "clone", "--depth", "1", BASE.format(name), tmp], check=True)
            addon = next((Path(tmp) / "addons").iterdir())
            shutil.copytree(addon, target)


if __name__ == "__main__":
    main()
