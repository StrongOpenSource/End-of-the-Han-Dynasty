#!/usr/bin/env python3
"""Build subset CJK fonts and synthesized SFX for 汉末.起源.

Fonts: CEF Fonts CJK (SIL OFL 1.1) subset to the characters used by the game and renamed
to "Hanmo Hand" as required for modified versions. Place the original font at
tools/font_sources/CEFFontsCJK-Regular.ttf (or set CEF_FONT_SRC) before running.
Source: https://github.com/Partyb0ssishere/cef-fonts-cjk
Audio: small procedural WAVs written with the Python standard library only.
"""
from __future__ import annotations

import math
import os
import random
import struct
import subprocess
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FONTS_DIR = ROOT / "assets" / "fonts"
AUDIO_DIR = ROOT / "assets" / "audio"
SUBSET_FAMILY = "Hanmo Hand"
SUBSET_STYLE = "Regular"
FONT_SOURCE_CANDIDATES = [
    Path(os.environ["CEF_FONT_SRC"]) if os.environ.get("CEF_FONT_SRC") else None,
    ROOT / "tools" / "font_sources" / "CEFFontsCJK-Regular.ttf",
    Path(r"C:/Windows/Fonts/CEFFontsCJK-Regular.ttf"),
]
FONT_OUTPUT = "HanmoHand.ttf"
EXTRA_CHARS = (
    "汉末.起源黄巾流寇飞贼力士西凉铁骑董卓盾卫太平妖道张角华雄吕布天公将军大贤良师猛将祸国太师"
    "苍天已死关羽张飞赵云黄忠诸葛亮华佗青龙偃月刀燕人怒吼龙胆百步穿杨火计青囊强弓连弩破甲城防主将"
    "铜钱城墙备战迎战速度暂停音效击杀波次下一波来敌首领来袭登城助战新的征程继续守城退出游戏暂歇"
    "重整旗鼓返回标题最高守至斩敌尚在冷却敌军未至稍候再用不足解锁此计策已击退赏金即将伏诛再战负伤"
    "一二三四五六七八九十百千万零第级秒分时点生命伤害间隔暴击穿透修缮上限即时招募升级未登"
    "孤城独守四起黄巾乱世群雄逐鹿铁血丹心守土安民"
    "模组管理启用停用内置用户版本军功太史慈连珠双箭乡勇来投犒赏军情急报要诀征途开启"
    "计策强弓连弩破甲城防主将增益箭雨战鼓齐鸣伏诛斩获"
    "，。！？、：；·「」（）《》—…％×→↑↓←↔"
)


def collect_text() -> str:
    chars = set(EXTRA_CHARS)
    patterns = [
        "scripts/*.gd", "scripts/core/*.gd", "scripts/modules/*.gd",
        "scenes/*.tscn", "content/*.json", "mods/**/*.json",
    ]
    for pattern in patterns:
        for p in ROOT.glob(pattern):
            if p.is_file():
                chars.update(p.read_text(encoding="utf-8"))
    ascii_chars = "".join(chr(c) for c in range(32, 127))
    chars.update(ascii_chars)
    return "".join(sorted(c for c in chars if c.isprintable() or c == "\n"))


def _rename_font(path: Path, family: str, style: str) -> None:
    """OFL requires modified versions to drop the original font name; give the subset its own."""
    from fontTools.ttLib import TTFont

    font = TTFont(str(path))
    full = f"{family} {style}" if style != "Regular" else family
    postscript = f"{family.replace(' ', '')}-{style}"
    values = {
        1: family, 2: style, 3: f"{family};{style};subset", 4: full, 6: postscript,
        16: family, 17: style,
    }
    for rec in font["name"].names:
        if rec.nameID in values:
            rec.string = values[rec.nameID]
    font.save(str(path))
    font.close()


def subset_fonts() -> None:
    FONTS_DIR.mkdir(parents=True, exist_ok=True)
    text = collect_text()
    src = next((p for p in FONT_SOURCE_CANDIDATES if p is not None and p.exists()), None)
    if src is None:
        print("CEF font source not found; keeping existing subset in assets/fonts/", file=sys.stderr)
        return
    text_file = ROOT / "tools" / ".font_chars.txt"
    text_file.write_text(text, encoding="utf-8")
    try:
        out = FONTS_DIR / FONT_OUTPUT
        cmd = [
            sys.executable, "-m", "fontTools.subset", str(src),
            f"--text-file={text_file}", f"--output-file={out}",
            "--layout-features=*", "--no-hinting", "--desubroutinize",
        ]
        subprocess.run(cmd, check=True, capture_output=True)
        _rename_font(out, SUBSET_FAMILY, SUBSET_STYLE)
        print(f"font: {out.name} {out.stat().st_size // 1024} KB ({len(text)} chars)")
    finally:
        text_file.unlink(missing_ok=True)


SR = 22050


def write_wav(name: str, samples: list[float], gain: float = 0.8) -> None:
    AUDIO_DIR.mkdir(parents=True, exist_ok=True)
    peak = max(1e-6, max(abs(s) for s in samples))
    scale = gain / peak
    frames = bytearray()
    for s in samples:
        v = max(-1.0, min(1.0, s * scale))
        frames += struct.pack("<h", int(v * 32000))
    with wave.open(str(AUDIO_DIR / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(bytes(frames))


def env(i: int, n: int, attack: float = 0.005, release: float = 1.0) -> float:
    t = i / SR
    dur = n / SR
    a = min(1.0, t / max(attack, 1e-4))
    r = max(0.0, min(1.0, (dur - t) / max(release * dur, 1e-4)))
    return a * r


def tone(freq: float, dur: float, kind: str = "sine", decay: float = 6.0, attack: float = 0.004) -> list[float]:
    n = int(SR * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        phase += 2 * math.pi * freq / SR
        if kind == "sine":
            v = math.sin(phase)
        elif kind == "tri":
            v = 2 / math.pi * math.asin(math.sin(phase))
        elif kind == "saw":
            v = 2 * ((phase / (2 * math.pi)) % 1.0) - 1
        else:
            v = math.sin(phase)
        e = math.exp(-decay * t) * env(i, n, attack, 0.15)
        out.append(v * e)
    return out


def sweep(f0: float, f1: float, dur: float, kind: str = "sine", decay: float = 5.0) -> list[float]:
    n = int(SR * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = f0 + (f1 - f0) * (t / dur)
        phase += 2 * math.pi * f / SR
        v = math.sin(phase) if kind == "sine" else (2 * ((phase / (2 * math.pi)) % 1.0) - 1)
        out.append(v * math.exp(-decay * t) * env(i, n, 0.004, 0.15))
    return out


def noise(dur: float, decay: float = 8.0, lowpass: float = 0.35, seed: int = 1, attack: float = 0.002) -> list[float]:
    rng = random.Random(seed)
    n = int(SR * dur)
    out = []
    y = 0.0
    for i in range(n):
        t = i / SR
        x = rng.uniform(-1, 1)
        y += lowpass * (x - y)
        out.append(y * math.exp(-decay * t) * env(i, n, attack, 0.2))
    return out


def mix(*tracks: tuple[list[float], float]) -> list[float]:
    length = max(len(tr) for tr, _ in tracks)
    out = [0.0] * length
    for tr, gain in tracks:
        for i, v in enumerate(tr):
            out[i] += v * gain
    return out


def seq(parts: list[tuple[list[float], float]], gap: float = 0.0) -> list[float]:
    out: list[float] = []
    for tr, _ in parts:
        out.extend(tr)
        if gap > 0:
            out.extend([0.0] * int(SR * gap))
    return out


def build_audio() -> None:
    # UI
    write_wav("click", sweep(880, 620, 0.06, "tri", 14.0), 0.55)
    write_wav("error", mix((tone(190, 0.16, "saw", 9.0), 0.6), (tone(140, 0.2, "saw", 7.0), 0.5)), 0.5)
    write_wav("buy", seq([(tone(523.25, 0.1, "tri", 5.0), 1), (tone(659.25, 0.1, "tri", 5.0), 1), (tone(783.99, 0.2, "tri", 4.0), 1)]), 0.55)
    write_wav("recruit", mix(
        (tone(146.8, 0.85, "sine", 3.0, 0.002), 0.8),
        (tone(220.0, 0.8, "sine", 3.5, 0.002), 0.5),
        (tone(293.7, 0.75, "sine", 4.0, 0.002), 0.35),
        (tone(440.0, 0.6, "sine", 5.0, 0.002), 0.2),
        (noise(0.12, 10.0, 0.5, 3), 0.4),
    ), 0.8)
    write_wav("coin", seq([(tone(1318.5, 0.08, "sine", 10.0), 1), (tone(1760.0, 0.16, "sine", 9.0), 1)]), 0.6)
    write_wav("heal", seq([(tone(659.25, 0.12, "sine", 4.0), 1), (tone(880.0, 0.12, "sine", 4.0), 1), (tone(1318.5, 0.35, "sine", 4.0), 1)]), 0.5)
    # Combat
    write_wav("bow", mix((noise(0.09, 16.0, 0.55, 5), 0.9), (tone(196.0, 0.12, "tri", 12.0), 0.5)), 0.55)
    write_wav("hit", mix((noise(0.1, 18.0, 0.3, 7), 0.8), (tone(92.0, 0.14, "sine", 14.0), 0.8)), 0.65)
    write_wav("crit", mix((sweep(1250, 1900, 0.16, "sine", 9.0), 0.8), (noise(0.12, 12.0, 0.7, 9), 0.7)), 0.7)
    write_wav("die", mix((tone(72.0, 0.26, "sine", 9.0), 0.9), (noise(0.22, 9.0, 0.18, 11), 0.8)), 0.7)
    write_wav("wall_hit", mix((tone(58.0, 0.3, "saw", 6.0), 0.8), (noise(0.28, 6.5, 0.12, 13), 0.9)), 0.85)
    write_wav("spear", mix((noise(0.12, 14.0, 0.65, 15), 0.8), (sweep(900, 1600, 0.1, "sine", 10.0), 0.3)), 0.5)
    write_wav("snipe", mix((noise(0.2, 9.0, 0.7, 17), 0.7), (sweep(1700, 420, 0.24, "sine", 5.0), 0.7), (tone(130.0, 0.18, "tri", 9.0), 0.5)), 0.65)
    write_wav("shout", mix(
        (tone(118.0, 0.55, "saw", 3.2, 0.02), 0.8),
        (tone(176.0, 0.5, "saw", 4.0, 0.02), 0.5),
        (noise(0.5, 5.0, 0.25, 19), 0.8),
    ), 0.8)
    # Skills / horn / boss
    write_wav("horn", mix((tone(110.0, 0.75, "saw", 2.2, 0.05), 0.7), (tone(164.8, 0.7, "saw", 2.6, 0.05), 0.45), (tone(220.0, 0.6, "tri", 3.0, 0.05), 0.3)), 0.6)
    write_wav("boss", mix((tone(52.0, 1.0, "saw", 2.0, 0.04), 0.9), (tone(78.0, 0.9, "saw", 2.4, 0.04), 0.6), (noise(0.9, 2.6, 0.12, 21), 0.8)), 0.85)
    write_wav("fire", mix((noise(0.55, 3.4, 0.5, 23, 0.03), 0.9), (sweep(320, 90, 0.5, "saw", 3.0), 0.35)), 0.7)
    write_wav("rock", mix((noise(0.5, 4.5, 0.1, 25), 0.9), (tone(48.0, 0.5, "sine", 5.0), 0.9), (tone(96.0, 0.3, "saw", 9.0), 0.3)), 0.9)
    write_wav("drum", seq([(mix((tone(74.0, 0.3, "sine", 10.0), 1), (noise(0.1, 18.0, 0.2, 27), 0.5)), 1), (mix((tone(66.0, 0.36, "sine", 8.0), 1), (noise(0.1, 16.0, 0.2, 29), 0.5)), 1)]), 0.8)
    write_wav("gameover", mix(
        (seq([(tone(220.0, 0.32, "tri", 3.5), 1), (tone(164.8, 0.34, "tri", 3.5), 1), (tone(110.0, 0.7, "tri", 2.5), 1)]), 0.8),
        (tone(55.0, 1.2, "sine", 2.0), 0.5),
    ), 0.8)
    print(f"audio: {len(list(AUDIO_DIR.glob('*.wav')))} wav files")


if __name__ == "__main__":
    subset_fonts()
    build_audio()
