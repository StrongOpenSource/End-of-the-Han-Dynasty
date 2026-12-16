#!/usr/bin/env python3
"""Generate the tower-defense curve-check spec directly from the game's content JSON.

Reads content/levels.json (defaults + stage), content/enemies.json and content/currencies.json
so the curve check always describes the waves the game actually spawns (StageModule in
scripts/modules/stage_module.gd mirrors this algorithm).

Run: python tools/gen_wave_spec.py
The generated tools/td_spec.json is a self-contained snapshot that can be fed to any external
curve-check or simulation script.
"""
from __future__ import annotations

import copy
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTENT = ROOT / "content"

# Reference "tower" abstraction used by the curve check (not a game unit): one 强弓 level
# costs 55 gold; the abstract tower stands in for the whole wall defence. kill_zone is the
# number of pixels between the archer range edge and the wall block line.
REF_TOWER_COST = 55
REF_TOWER_DPS = 30.0
KILL_ZONE = 232.0
EFFICIENCY = 0.55
MAX_SPEC_WAVES = 30


def load_json(name: str):
    return json.loads((CONTENT / name).read_text(encoding="utf-8"))


def deep_merge(base: dict, patch: dict) -> dict:
    for k, v in patch.items():
        if isinstance(v, dict) and isinstance(base.get(k), dict):
            deep_merge(base[k], v)
        else:
            base[k] = copy.deepcopy(v)
    return base


def load_content():
    levels = load_json("levels.json")
    stage_id = levels.get("default_stage", "")
    stages = levels.get("stages", [])
    stage = next((s for s in stages if s.get("id") == stage_id), stages[0] if stages else {})
    merged = deep_merge(copy.deepcopy(levels.get("defaults", {})), stage)
    enemies = {e["id"]: e for e in load_json("enemies.json")}
    currencies = load_json("currencies.json")
    primary = next((c for c in currencies if c.get("primary")), currencies[0] if currencies else {})
    return merged, enemies, primary


def wave_is_boss(stage: dict, wave: int) -> bool:
    every = max(0, int(stage.get("boss_every", 10)))
    return every > 0 and wave > 0 and wave % every == 0


def boss_for_wave(stage: dict, wave: int) -> str:
    if not wave_is_boss(stage, wave):
        return ""
    bosses = stage.get("bosses", [])
    if not bosses:
        return ""
    every = max(0, int(stage.get("boss_every", 10)))
    index = (int(wave / float(every)) - 1) % len(bosses)
    return str(bosses[index])


def wave_composition(stage: dict, wave: int) -> list[tuple[str, int]]:
    """Return [(type_id, count)] — identical to StageModule.wave_composition."""
    is_boss = wave_is_boss(stage, wave)
    if is_boss:
        bwc = stage.get("boss_wave_count", {"base": 8, "per_wave": 0.5})
        total = int(float(bwc.get("base", 8.0)) + float(bwc.get("per_wave", 0.5)) * wave)
    else:
        nwc = stage.get("normal_wave_count", {"base": 7, "per_wave": 1.1})
        total = int(float(nwc.get("base", 7.0)) + float(nwc.get("per_wave", 1.1)) * wave)
        total = min(total, max(1, int(stage.get("wave_enemy_cap", 36))))
    total = max(total, 1)

    pool = [p for p in stage.get("pool", []) if isinstance(p, dict)]
    active = [p for p in pool if wave >= int(p.get("unlock", 1))]
    if not active:
        return []
    weight_sum = sum(max(float(p.get("weight", 1.0)), 0.0) for p in active)

    counts: dict[str, int] = {}
    used = 0
    for p in active:
        tid = str(p.get("type", ""))
        w = max(float(p.get("weight", 1.0)), 0.0)
        c = int(math.floor(total * w / max(weight_sum, 0.0001)))
        counts[tid] = counts.get(tid, 0) + c
        used += c
    first_tid = str(active[0].get("type", ""))
    counts[first_tid] = counts.get(first_tid, 0) + (total - used)
    # A newly introduced type always shows up at least once on its unlock wave.
    for p in pool:
        tid = str(p.get("type", ""))
        unlock = int(p.get("unlock", 1))
        if wave == unlock and counts.get(tid, 0) == 0:
            counts[first_tid] = counts.get(first_tid, 1) - 1
            counts[tid] = 1

    result = []
    for p in pool:
        tid = str(p.get("type", ""))
        c = counts.get(tid, 0)
        if c > 0:
            result.append((tid, c))
    if is_boss:
        bid = boss_for_wave(stage, wave)
        if bid:
            result.append((bid, 1))
    return result


def build_wave(stage: dict, enemies: dict, wave: int) -> dict:
    scaling = stage.get("scaling", {})
    hp_growth = float(scaling.get("hp", 1.168))
    bounty_growth = float(scaling.get("bounty", 1.10))
    hm = hp_growth ** (wave - 1)
    bm = bounty_growth ** (wave - 1)
    groups = []
    for tid, count in wave_composition(stage, wave):
        e = enemies[tid]
        groups.append({
            "hp": round(float(e["hp"]) * hm, 2),
            "count": count,
            "speed": float(e["speed"]),
            "spacing": float(e.get("spacing", 0.9)),
            "bounty": round(float(e["bounty"]) * bm, 2),
            "armor": float(e.get("armor", 0.0)),
        })
    cb = stage.get("clear_bonus", {})
    clear_bonus = int(round(float(cb.get("base", 25.0)) + float(cb.get("per_wave", 8.0)) * wave))
    return {"groups": groups, "clear_bonus": clear_bonus}


def main() -> None:
    stage, enemies, primary = load_content()
    wave_count = min(MAX_SPEC_WAVES, int(stage.get("waves", 30)))
    waves = [build_wave(stage, enemies, w) for w in range(1, wave_count + 1)]
    spec = {
        "start_gold": int(primary.get("start", 200)),
        "tower": {"cost": REF_TOWER_COST, "dps": REF_TOWER_DPS},
        "kill_zone": KILL_ZONE,
        "efficiency": EFFICIENCY,
        "waves": waves,
    }
    out = Path(__file__).with_name("td_spec.json")
    out.write_text(json.dumps(spec, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"wrote {out} ({len(waves)} waves, stage={stage.get('id', '?')})")


if __name__ == "__main__":
    main()
