#!/usr/bin/env python3
"""汉末.起源 · 本地内容管理后台（标准库 only，无第三方依赖）。

用法:
    python tools/admin/server.py            # 启动并自动打开浏览器（默认 http://127.0.0.1:8765）
    python tools/admin/server.py --port 9000 --no-open

功能:
    - 基础内容包 content/*.json 的增删查改（货币/强化/武将/敌人/计策/关卡/公告/事件/配置）
    - 模组管理：新建 / 编辑 / 启用停用（写入 user://mods.json）/ 复制 / 删除；模组内容的 新增 / 覆盖 / 删除 记录
    - 合并预览：模拟 ContentDB 的叠加与依赖顺序，展示最终生效内容与来源
    - 校验：内置 Python 校验（即时）+ 调用 Godot 无头脚本做真实 ContentDB 校验
    - 字段参考：从 GDScript 源码解析 KNOWN_OPS / KNOWN_TRIGGERS / KNOWN_CONDITIONS 与音效名
"""
from __future__ import annotations

import argparse
import copy
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.parse
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8", errors="replace")
sys.stderr.reconfigure(encoding="utf-8", errors="replace")

ROOT = Path(__file__).resolve().parents[2]
CONTENT_DIR = ROOT / "content"
BUILTIN_MODS_DIR = ROOT / "mods"
WEB_DIR = Path(__file__).resolve().parent / "web"
VALIDATE_SCRIPT = "res://tools/validate_content.gd"

TABLE_FILES = ["currencies", "upgrades", "heroes", "enemies", "skills", "notices", "events", "visuals"]
ALL_FILES = ["pack", "config"] + TABLE_FILES + ["levels"]
ARRAY_FILES = set(TABLE_FILES)
OBJECT_FILES = {"pack", "config", "levels"}
MOD_ID_RE = re.compile(r"^[a-z0-9_]{2,40}$")


# =====================================================================
# Paths & helpers
# =====================================================================

def read_json(path: Path):
    """Returns (value, error_message)."""
    if not path.exists():
        return None, None
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        return None, f"读取失败: {exc}"
    if not text.strip():
        return None, "文件为空"
    try:
        return json.loads(text), None
    except json.JSONDecodeError as exc:
        return None, f"JSON 解析失败（第 {exc.lineno} 行第 {exc.colno} 列）: {exc.msg}"


def write_json(path: Path, value) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(value, ensure_ascii=False, indent=2) + "\n"
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(text, encoding="utf-8")
    tmp.replace(path)


def project_name() -> str:
    text = (ROOT / "project.godot").read_text(encoding="utf-8", errors="replace")
    m = re.search(r'config/name="([^"]*)"', text)
    return m.group(1) if m else "End-of-the-Han-Dynasty"


def user_data_dir() -> Path:
    name = project_name()
    system = platform.system()
    if system == "Windows":
        base = os.environ.get("APPDATA") or str(Path.home() / "AppData" / "Roaming")
        return Path(base) / "Godot" / "app_userdata" / name
    if system == "Darwin":
        return Path.home() / "Library" / "Application Support" / "Godot" / "app_userdata" / name
    base = os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local" / "share")
    return Path(base) / "godot" / "app_userdata" / name


def user_mods_dir() -> Path:
    return user_data_dir() / "mods"


def mods_state_path() -> Path:
    return user_data_dir() / "mods.json"


def find_godot() -> str | None:
    """查找 Godot：优先 GODOT_BIN 环境变量，其次 PATH 中的 godot 可执行文件。"""
    env = os.environ.get("GODOT_BIN")
    if env and Path(env).exists():
        return env
    for name in ("godot", "godot4", "godot4.8", "Godot_v4.8-stable_win64_console"):
        found = shutil.which(name)
        if found:
            return found
    return None


def deep_merge(base: dict, patch: dict) -> dict:
    for k, v in patch.items():
        if isinstance(v, dict) and isinstance(base.get(k), dict):
            deep_merge(base[k], v)
        else:
            base[k] = copy.deepcopy(v)
    return base


def load_state() -> dict:
    value, err = read_json(mods_state_path())
    return value if isinstance(value, dict) else {}


def save_state(state: dict) -> None:
    write_json(mods_state_path(), state)


def parse_gd_array(path: Path, const_name: str) -> list[str]:
    if not path.exists():
        return []
    text = path.read_text(encoding="utf-8")
    m = re.search(rf"const\s+{const_name}\s*:\s*Array\[String\]\s*=\s*\[(.*?)\]", text, re.S)
    if not m:
        return []
    return re.findall(r'"([^"]+)"', m.group(1))


def audio_names() -> list[str]:
    path = ROOT / "tools" / "gen_assets.py"
    if not path.exists():
        return []
    return re.findall(r'write_wav\("([^"]+)"', path.read_text(encoding="utf-8"))


# =====================================================================
# Mod scanning / resolution (mirrors scripts/core/mod_loader.gd + content_db.gd)
# =====================================================================

def scan_mods() -> list[dict]:
    out: list[dict] = []
    index: dict[str, int] = {}
    for directory, source in ((BUILTIN_MODS_DIR, "builtin"), (user_mods_dir(), "user")):
        if not directory.is_dir():
            continue
        try:
            subs = sorted(p for p in directory.iterdir() if p.is_dir())
        except OSError:
            continue
        for sub in subs:
            manifest_path = sub / "mod.json"
            if not manifest_path.exists():
                continue
            parsed, err = read_json(manifest_path)
            entry = {"dir": str(sub), "source": source}
            if isinstance(parsed, dict):
                man = copy.deepcopy(parsed)
                if not str(man.get("id", "")):
                    man["id"] = sub.name
                entry["manifest"] = man
            else:
                entry["manifest"] = {"id": sub.name, "name": sub.name, "version": "?", "description": "mod.json 解析失败"}
                entry["manifest_error"] = err or "mod.json 不是有效的 JSON 对象"
            mid = str(entry["manifest"].get("id", sub.name))
            if mid in index:
                out[index[mid]] = entry
            else:
                index[mid] = len(out)
                out.append(entry)
    return out


def mod_enabled(manifest: dict, state: dict) -> bool:
    mid = str(manifest.get("id", ""))
    if mid in state:
        return bool(state[mid])
    return bool(manifest.get("enabled_by_default", True))


def resolve_mods(mods: list[dict], state: dict) -> tuple[list[dict], list[dict], list[str]]:
    """Returns (ordered_enabled_reports, all_reports, global_errors)."""
    errors: list[str] = []
    reports: list[dict] = []
    by_id: dict[str, dict] = {}
    for m in mods:
        man = m.get("manifest", {})
        mid = str(man.get("id", ""))
        if not mid:
            continue
        deps = [str(d) for d in man.get("dependencies", [])] if isinstance(man.get("dependencies", []), list) else []
        rep = {
            "id": mid,
            "name": str(man.get("name", mid)),
            "version": str(man.get("version", "?")),
            "author": str(man.get("author", "")),
            "description": str(man.get("description", "")),
            "source": str(m.get("source", "")),
            "dir": str(m.get("dir", "")),
            "priority": int(man.get("priority", 0) or 0),
            "dependencies": deps,
            "enabled": mod_enabled(man, state),
            "blocked": False,
            "errors": [],
        }
        if m.get("manifest_error"):
            rep["errors"] = [str(m["manifest_error"])]
            rep["blocked"] = True
        if mid in by_id:
            old = by_id[mid]
            if old in reports:
                reports.remove(old)
        by_id[mid] = rep
        reports.append(rep)

    def mod_error(rep: dict, message: str) -> None:
        rep["errors"].append(message)
        errors.append(f"[{rep['id']}] {message}")

    candidates = [r for r in reports if r["enabled"] and not r["blocked"]]
    candidates.sort(key=lambda r: -r["priority"])
    ordered: list[dict] = []
    visiting: set[str] = set()
    visited: set[str] = set()

    def visit(rep: dict) -> None:
        rid = rep["id"]
        if rid in visited or rep["blocked"]:
            return
        if rid in visiting:
            rep["blocked"] = True
            mod_error(rep, "模组依赖出现循环")
            return
        visiting.add(rid)
        for dep in rep["dependencies"]:
            if dep not in by_id:
                rep["blocked"] = True
                mod_error(rep, f"缺少依赖模组：{dep}")
                continue
            drep = by_id[dep]
            if not drep["enabled"]:
                rep["blocked"] = True
                mod_error(rep, f"依赖模组未启用：{dep}")
                continue
            visit(drep)
            if drep["blocked"]:
                rep["blocked"] = True
                mod_error(rep, f"依赖模组不可用：{dep}")
        visiting.discard(rid)
        visited.add(rid)
        if not rep["blocked"]:
            ordered.append(rep)

    for rep in candidates:
        visit(rep)
    final = [r for r in ordered if not r["blocked"] and r["enabled"]]
    return final, reports, errors


# =====================================================================
# Merge + validation (mirrors ContentDB)
# =====================================================================

def validate_actions(actions, tables: dict, currencies: dict, notices: dict, events: dict, primary: str) -> str:
    if not isinstance(actions, list):
        return "actions 应为数组"
    for raw in actions:
        if not isinstance(raw, dict):
            return "动作条目不是对象"
        op = str(raw.get("op", ""))
        if op not in KNOWN_OPS:
            return f"未知动作 op={op}"
        if op == "show_notice":
            nid = str(raw.get("id", ""))
            if nid not in notices:
                return f"show_notice 引用了不存在的公告 {nid}"
        elif op in ("grant_currency", "spend_currency"):
            cid = str(raw.get("currency", primary))
            if cid not in currencies:
                return f"{op} 引用了不存在的货币 {cid}"
        elif op == "buff":
            kind = str(raw.get("kind", ""))
            if kind not in ("arrow_rain", "drum"):
                return f"未知 buff kind={kind}"
        elif op == "fire_event":
            eid = str(raw.get("id", ""))
            if eid not in events:
                return f"fire_event 引用了不存在的事件 {eid}"
    return ""


def cost_valid(cost, currencies: dict) -> bool:
    if cost is None:
        return True
    if isinstance(cost, dict):
        return all(str(k) in currencies for k in cost.keys())
    return isinstance(cost, (int, float)) and not isinstance(cost, bool)


def _num_or_zero(v) -> float:
    try:
        return float(v)
    except (TypeError, ValueError):
        return 0.0


def _int_or_zero(v) -> int:
    try:
        return int(v)
    except (TypeError, ValueError):
        return 0


def visual_texture_exists(path: str) -> bool:
    """Checks res:// and user:// texture paths the same way the game's ContentDB does."""
    if path.startswith("res://"):
        return (ROOT / path[len("res://"):]).is_file()
    if path.startswith("user://"):
        return (user_data_dir() / path[len("user://"):]).is_file()
    return False


def _atlas_frame_map(raw_frames) -> dict:
    """Mirror of ContentDB.atlas_frame_map(): compact dict, TexturePacker Hash or Aseprite array."""
    out: dict = {}

    def pick_rect(d) -> tuple | None:
        if not isinstance(d, dict):
            return None
        src = d.get("frame") if isinstance(d.get("frame"), dict) else d
        if not all(k in src for k in ("x", "y", "w", "h")):
            return None
        x, y, w, h = _num_or_zero(src.get("x")), _num_or_zero(src.get("y")), _num_or_zero(src.get("w")), _num_or_zero(src.get("h"))
        if w <= 0 or h <= 0 or x < 0 or y < 0:
            return None
        return (x, y, w, h)

    if isinstance(raw_frames, dict):
        for fn, fd in raw_frames.items():
            r = pick_rect(fd)
            if r:
                out[str(fn)] = r
    elif isinstance(raw_frames, list):
        for item in raw_frames:
            if not isinstance(item, dict):
                continue
            nm = str(item.get("filename", item.get("name", "")))
            r = pick_rect(item)
            if nm and r:
                out[nm] = r
    return out


def validate_visual(dv: dict) -> str:
    """Python mirror of ContentDB._validate_visual()."""
    kind = str(dv.get("kind", "single"))
    if kind not in ("single", "sheet", "atlas"):
        return f"未知 kind={kind}"
    tex = str(dv.get("texture", ""))
    if not tex:
        return "缺少 texture"
    if not (tex.startswith("res://") or tex.startswith("user://")):
        return "texture 必须是 res:// 或 user:// 路径"
    if not visual_texture_exists(tex):
        return f"贴图文件不存在：{tex}"
    if kind == "sheet":
        fr = dv.get("frame")
        if not isinstance(fr, dict) or _num_or_zero(fr.get("w")) <= 0 or _num_or_zero(fr.get("h")) <= 0:
            return "sheet 需要 frame.w 与 frame.h（> 0）"
        anims = dv.get("anim")
        if not isinstance(anims, dict) or not anims:
            return "sheet 需要 anim（动画表）"
        for an, a in anims.items():
            if not isinstance(a, dict):
                return f"anim.{an} 应为对象"
            if _int_or_zero(a.get("row", 0)) < 0:
                return f"anim.{an}.row 不能为负"
            if _int_or_zero(a.get("frames", 0)) < 1:
                return f"anim.{an}.frames 必须 >= 1"
            if _num_or_zero(a.get("fps", 0)) <= 0:
                return f"anim.{an}.fps 必须 > 0"
    elif kind == "atlas":
        frames = dv.get("frames")
        if frames is None or (isinstance(frames, (dict, list)) and not frames) or not isinstance(frames, (dict, list)):
            return "atlas 需要 frames（帧区域表）"
        frame_map = _atlas_frame_map(frames)
        if not frame_map:
            return "atlas 的 frames 没有有效的帧区域（需要 x/y/w/h）"
        anims = dv.get("anim")
        if not isinstance(anims, dict) or not anims:
            return "atlas 需要 anim（动画表）"
        for an, a in anims.items():
            names = []
            fps = 8.0
            if isinstance(a, list):
                names = a
            elif isinstance(a, dict):
                if not isinstance(a.get("frames"), list):
                    return f"anim.{an}.frames 应为帧名数组"
                names = a["frames"]
                fps = _num_or_zero(a.get("fps", 8.0))
            else:
                return f"anim.{an} 格式无效"
            if not names:
                return f"anim.{an} 没有帧"
            if fps <= 0:
                return f"anim.{an}.fps 必须 > 0"
            for nm in names:
                if str(nm) not in frame_map:
                    return f"anim.{an} 引用了不存在的帧 {nm}"
    return ""


def merge_content(state: dict) -> dict:
    errors: list[str] = []
    warnings: list[str] = []
    packs: list[dict] = []
    tables: dict[str, dict[str, dict]] = {t: {} for t in TABLE_FILES}
    orders: dict[str, list[str]] = {t: [] for t in TABLE_FILES}
    owners: dict[str, str] = {}
    level_defaults: dict = {}
    stages: dict[str, dict] = {}
    stage_order: list[str] = []
    default_stage = ""
    config: dict = {}

    def apply_entries(table: str, entries: list, pack_id: str) -> None:
        for raw in entries:
            if not isinstance(raw, dict):
                warnings.append(f"[{pack_id}] {table} 存在非对象条目，已跳过")
                continue
            entry = copy.deepcopy(raw)
            rid = str(entry.get("id", ""))
            if not rid:
                warnings.append(f"[{pack_id}] {table} 条目缺少 id，已跳过")
                continue
            if entry.get("remove") is True:
                tables[table].pop(rid, None)
                if rid in orders[table]:
                    orders[table].remove(rid)
                owners.pop(f"{table}/{rid}", None)
                continue
            entry.pop("remove", None)
            if rid in tables[table]:
                deep_merge(tables[table][rid], entry)
            else:
                tables[table][rid] = entry
                orders[table].append(rid)
            owners[f"{table}/{rid}"] = pack_id

    def apply_levels(data: dict, pack_id: str) -> None:
        nonlocal default_stage
        if isinstance(data.get("defaults"), dict):
            deep_merge(level_defaults, copy.deepcopy(data["defaults"]))
        if "default_stage" in data:
            default_stage = str(data["default_stage"])
        raw_stages = data.get("stages", [])
        if not isinstance(raw_stages, list):
            errors.append(f"[{pack_id}] levels.json 的 stages 应为数组")
            return
        for raw in raw_stages:
            if not isinstance(raw, dict):
                continue
            st = copy.deepcopy(raw)
            sid = str(st.get("id", ""))
            if not sid:
                warnings.append(f"[{pack_id}] levels.stages 条目缺少 id，已跳过")
                continue
            if st.get("remove") is True:
                stages.pop(sid, None)
                if sid in stage_order:
                    stage_order.remove(sid)
                owners.pop(f"levels/{sid}", None)
                continue
            st.pop("remove", None)
            if sid in stages:
                deep_merge(stages[sid], st)
            else:
                stages[sid] = st
                stage_order.append(sid)
            owners[f"levels/{sid}"] = pack_id

    def load_dir(directory: Path, pack_id: str) -> None:
        if not directory.is_dir():
            if pack_id != base_id:
                errors.append(f"[{pack_id}] 缺少 content 目录：{directory}")
            return
        for table in TABLE_FILES:
            p = directory / f"{table}.json"
            if not p.exists():
                continue
            value, err = read_json(p)
            if err:
                errors.append(f"[{pack_id}] {table}.json 不是有效的 JSON（{err}）")
                continue
            if not isinstance(value, list):
                errors.append(f"[{pack_id}] {table}.json 顶层应为数组")
                continue
            apply_entries(table, value, pack_id)
        lp = directory / "levels.json"
        if lp.exists():
            value, err = read_json(lp)
            if isinstance(value, dict):
                apply_levels(value, pack_id)
            else:
                errors.append(f"[{pack_id}] levels.json 不是有效的 JSON 对象")
        cp = directory / "config.json"
        if cp.exists():
            value, err = read_json(cp)
            if isinstance(value, dict):
                deep_merge(config, copy.deepcopy(value))
            else:
                errors.append(f"[{pack_id}] config.json 不是有效的 JSON 对象")

    base_pack: dict = {"id": "base", "name": "base", "version": "0"}
    bp, berr = read_json(CONTENT_DIR / "pack.json")
    if isinstance(bp, dict):
        base_pack.update(bp)
    else:
        errors.append("[base] 缺少基础内容清单：content/pack.json")
    base_id = str(base_pack.get("id", "base"))
    load_dir(CONTENT_DIR, base_id)
    packs.append({"id": base_id, "name": base_pack.get("name", base_id), "version": base_pack.get("version", "0"), "kind": "base"})

    mods = scan_mods()
    ordered, reports, mod_errors = resolve_mods(mods, state)
    errors.extend(mod_errors)
    for rep in ordered:
        packs.append({"id": rep["id"], "name": rep["name"], "version": rep["version"], "kind": "mod"})
        load_dir(Path(rep["dir"]) / "content", rep["id"])

    # Materialize stages (defaults deep-merged into every stage).
    merged_stages: dict[str, dict] = {}
    for sid in stage_order:
        m = copy.deepcopy(level_defaults)
        deep_merge(m, copy.deepcopy(stages.get(sid, {})))
        merged_stages[sid] = m
    stage_order.sort(key=lambda s: int(merged_stages[s].get("order", 999) or 999))

    # --- Validation ---
    currencies = tables["currencies"]
    primary = next((cid for cid in orders["currencies"] if currencies.get(cid, {}).get("primary") is True), "")
    if not orders["currencies"]:
        errors.append("[currencies] 至少需要定义一种货币")
        primary = "gold"
    elif not primary:
        primary = orders["currencies"][0]

    def drop(table: str, rid: str, reason: str) -> None:
        owner = owners.get(f"{table}/{rid}", "")
        if owner and owner != base_id:
            errors.append(f"[{owner}] {table}/{rid}: {reason}，已移除")
        else:
            errors.append(f"[{table}] {rid}: {reason}，已移除")

    for cid in list(orders["currencies"]):
        if not str(currencies.get(cid, {}).get("name", "")):
            drop("currencies", cid, "缺少 name")

    for eid in list(orders["enemies"]):
        d = tables["enemies"].get(eid, {})
        missing = next((k for k in ("name", "hp", "speed", "bounty", "dmg", "wall_dmg", "radius", "scale") if k not in d), "")
        if missing:
            drop("enemies", eid, f"缺少字段 {missing}")

    base_stats = config.get("base_stats", {}) if isinstance(config.get("base_stats"), dict) else {}
    for uid in list(orders["upgrades"]):
        d = tables["upgrades"].get(uid, {})
        bad = ""
        if not str(d.get("name", "")):
            bad = "缺少 name"
        elif "base_cost" not in d or not cost_valid(d.get("base_cost"), currencies):
            bad = "base_cost 无效或引用了未定义货币"
        else:
            effs = d.get("effects", [])
            if not isinstance(effs, list) or not effs:
                bad = "effects 为空"
            else:
                for raw in effs:
                    if not isinstance(raw, dict):
                        bad = "effects 条目不是对象"
                        break
                    if str(raw.get("stat", "")) not in base_stats:
                        bad = f"effects 引用了未知属性 {raw.get('stat', '')}"
                        break
        if bad:
            drop("upgrades", uid, bad)

    notices = tables["notices"]
    for nid in list(orders["notices"]):
        d = notices.get(nid, {})
        placement = str(d.get("placement", "play"))
        bad = ""
        if placement == "title":
            if not str(d.get("title", "")) or not str(d.get("body", "")):
                bad = "标题公告需要 title 与 body"
        elif placement == "play":
            style = str(d.get("style", "toast"))
            if style not in ("toast", "banner"):
                bad = f"未知 style={style}"
            elif style == "toast" and not str(d.get("text", "")):
                bad = "toast 公告需要 text"
        else:
            bad = f"未知 placement={placement}"
        if bad:
            drop("notices", nid, bad)

    for hid in list(orders["heroes"]):
        d = tables["heroes"].get(hid, {})
        bad = ""
        if not str(d.get("name", "")):
            bad = "缺少 name"
        elif "recruit_cost" not in d or not cost_valid(d.get("recruit_cost"), currencies):
            bad = "recruit_cost 无效或引用了未定义货币"
        elif "upgrade_base" not in d or not cost_valid(d.get("upgrade_base"), currencies):
            bad = "upgrade_base 无效或引用了未定义货币"
        else:
            ab = d.get("ability")
            if not isinstance(ab, dict):
                bad = "缺少 ability"
            elif not isinstance(ab.get("actions"), list) or not ab.get("actions"):
                bad = "ability.actions 为空"
            else:
                bad = validate_actions(ab["actions"], tables, currencies, notices, tables["events"], primary)
        if bad:
            drop("heroes", hid, bad)

    for sid in list(orders["skills"]):
        d = tables["skills"].get(sid, {})
        bad = ""
        if not str(d.get("name", "")):
            bad = "缺少 name"
        elif float(d.get("cooldown", 0) or 0) <= 0:
            bad = "cooldown 必须大于 0"
        elif not cost_valid(d.get("cost", None), currencies):
            bad = "cost 引用了未定义货币"
        elif not isinstance(d.get("actions"), list) or not d.get("actions"):
            bad = "actions 为空"
        else:
            bad = validate_actions(d["actions"], tables, currencies, notices, tables["events"], primary)
        if bad:
            drop("skills", sid, bad)

    for eid in list(orders["events"]):
        d = tables["events"].get(eid, {})
        bad = ""
        trig = str(d.get("trigger", ""))
        if trig not in KNOWN_TRIGGERS:
            bad = f"未知 trigger={trig}"
        else:
            conds = d.get("conditions", [])
            if isinstance(conds, list):
                for raw in conds:
                    if not isinstance(raw, dict):
                        bad = "conditions 条目不是对象"
                        break
                    if str(raw.get("type", "")) not in KNOWN_CONDITIONS:
                        bad = f"未知条件 type={raw.get('type', '')}"
                        break
            elif not isinstance(conds, dict):
                bad = "conditions 应为数组或对象"
            if not bad:
                acts = d.get("actions")
                if not isinstance(acts, list) or not acts:
                    bad = "actions 为空"
                else:
                    bad = validate_actions(acts, tables, currencies, notices, tables["events"], primary)
        if bad:
            drop("events", eid, bad)

    for vid in list(orders["visuals"]):
        d = tables["visuals"].get(vid, {})
        bad = validate_visual(d)
        if bad:
            drop("visuals", vid, bad)

    if not stage_order:
        errors.append("[levels] 至少需要定义一个关卡")
    else:
        if default_stage not in merged_stages:
            if default_stage:
                errors.append(f"[levels] default_stage={default_stage} 不存在，改用 {stage_order[0]}")
            default_stage = stage_order[0]
        for sid in list(stage_order):
            st = merged_stages.get(sid, {})
            owner = owners.get(f"levels/{sid}", "")
            tag = f"[{owner}] levels/{sid}" if owner and owner != base_id else f"[levels] {sid}"
            bad = ""
            if int(st.get("waves", 0) or 0) < 1:
                bad = "waves 必须 >= 1"
            elif int(st.get("boss_every", 0) or 0) < 0:
                bad = "boss_every 不能为负"
            else:
                pool = st.get("pool", [])
                if not isinstance(pool, list):
                    bad = "pool 应为数组"
                else:
                    good_pool = []
                    for raw in pool:
                        if not isinstance(raw, dict):
                            continue
                        tid = str(raw.get("type", ""))
                        if tid not in tables["enemies"]:
                            errors.append(f"{tag}: 敌种 {tid} 未定义，已移除")
                            continue
                        good_pool.append(raw)
                    if not good_pool:
                        bad = "没有可用敌种"
                    else:
                        st["pool"] = good_pool
                if not bad:
                    bosses = st.get("bosses", [])
                    if not isinstance(bosses, list):
                        bad = "bosses 应为数组"
                    else:
                        good_bosses = []
                        for raw in bosses:
                            bid = str(raw)
                            if bid not in tables["enemies"] or tables["enemies"][bid].get("boss") is not True:
                                errors.append(f"{tag}: 首领 {bid} 未定义，已移除")
                                continue
                            good_bosses.append(bid)
                        st["bosses"] = good_bosses
            if bad:
                if owner and owner != base_id:
                    errors.append(f"[{owner}] levels/{sid}: {bad}，已移除")
                else:
                    errors.append(f"[levels] {sid}: {bad}，已移除")
                merged_stages.pop(sid, None)
                stage_order.remove(sid)

    return {
        "packs": packs,
        "reports": reports,
        "errors": errors,
        "warnings": warnings,
        "primary": primary,
        "tables": tables,
        "orders": orders,
        "owners": owners,
        "levels": {"defaults": level_defaults, "default_stage": default_stage, "stages": merged_stages, "stage_order": stage_order},
        "config": config,
        "base_pack": base_pack,
    }


def merged_for_api(state: dict) -> dict:
    m = merge_content(state)
    tables_out = {}
    for table in TABLE_FILES:
        rows = []
        for rid in m["orders"][table]:
            rows.append({
                "id": rid,
                "pack": m["owners"].get(f"{table}/{rid}", ""),
                "record": m["tables"][table].get(rid, {}),
            })
        tables_out[table] = rows
    stages = []
    for sid in m["levels"]["stage_order"]:
        stages.append({
            "id": sid,
            "pack": m["owners"].get(f"levels/{sid}", ""),
            "record": m["levels"]["stages"].get(sid, {}),
        })
    return {
        "packs": m["packs"],
        "reports": m["reports"],
        "errors": m["errors"],
        "warnings": m["warnings"],
        "primary": m["primary"],
        "tables": tables_out,
        "levels": {
            "defaults": m["levels"]["defaults"],
            "default_stage": m["levels"]["default_stage"],
            "stages": stages,
        },
        "config": m["config"],
        "base_pack": m["base_pack"],
    }


def base_tables() -> dict[str, dict]:
    """Raw base content tables keyed by id (no mods) for patch-kind detection."""
    out: dict[str, dict] = {t: {} for t in TABLE_FILES}
    for table in TABLE_FILES:
        value, _ = read_json(CONTENT_DIR / f"{table}.json")
        if isinstance(value, list):
            for raw in value:
                if isinstance(raw, dict) and raw.get("id"):
                    out[table][str(raw["id"])] = raw
    return out


def base_stage_ids() -> set[str]:
    value, _ = read_json(CONTENT_DIR / "levels.json")
    ids: set[str] = set()
    if isinstance(value, dict):
        for st in value.get("stages", []):
            if isinstance(st, dict) and st.get("id"):
                ids.add(str(st["id"]))
    return ids


def validation_summary(state: dict) -> dict:
    m = merge_content(state)
    return {
        "errors": m["errors"],
        "warnings": m["warnings"],
        "packs": m["packs"],
        "reports": m["reports"],
        "counts": {
            "currencies": len(m["orders"]["currencies"]),
            "upgrades": len(m["orders"]["upgrades"]),
            "heroes": len(m["orders"]["heroes"]),
            "enemies": len(m["orders"]["enemies"]),
            "skills": len(m["orders"]["skills"]),
            "notices": len(m["orders"]["notices"]),
            "events": len(m["orders"]["events"]),
            "visuals": len(m["orders"]["visuals"]),
            "stages": len(m["levels"]["stage_order"]),
        },
    }


def mod_dir_for(source: str, mid: str) -> Path | None:
    for m in scan_mods():
        man = m.get("manifest", {})
        if str(man.get("id", "")) == mid and str(m.get("source", "")) == source:
            return Path(m["dir"])
    return None


def mod_file_kinds(mod_dir: Path) -> tuple[dict, dict]:
    base = base_tables()
    kinds: dict[str, dict] = {}
    for table in TABLE_FILES:
        value, _ = read_json(mod_dir / "content" / f"{table}.json")
        kinds[table] = {}
        if isinstance(value, list):
            for raw in value:
                if isinstance(raw, dict) and raw.get("id"):
                    rid = str(raw["id"])
                    if raw.get("remove") is True:
                        kinds[table][rid] = "remove"
                    elif rid in base[table]:
                        kinds[table][rid] = "patch"
                    else:
                        kinds[table][rid] = "new"
    stage_kinds: dict[str, str] = {}
    lv, _ = read_json(mod_dir / "content" / "levels.json")
    if isinstance(lv, dict) and isinstance(lv.get("stages"), list):
        base_ids = base_stage_ids()
        for raw in lv["stages"]:
            if isinstance(raw, dict) and raw.get("id"):
                sid = str(raw["id"])
                if raw.get("remove") is True:
                    stage_kinds[sid] = "remove"
                elif sid in base_ids:
                    stage_kinds[sid] = "patch"
                else:
                    stage_kinds[sid] = "new"
    return kinds, stage_kinds


# =====================================================================
# Godot real validation
# =====================================================================

def run_godot_validation() -> dict:
    godot = find_godot()
    if not godot:
        return {"ok": False, "error": "未找到 Godot 可执行文件（请设置环境变量 GODOT_BIN 指向 Godot 4.8 可执行文件，或将其加入 PATH）"}
    try:
        proc = subprocess.run(
            [godot, "--headless", "--path", str(ROOT), "--script", VALIDATE_SCRIPT],
            capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=90,
        )
    except subprocess.TimeoutExpired:
        return {"ok": False, "error": "Godot 校验超时（90 秒）"}
    except OSError as exc:
        return {"ok": False, "error": f"无法启动 Godot：{exc}"}
    payload = None
    for line in (proc.stdout or "").splitlines():
        if line.startswith("VALIDATE_JSON:"):
            try:
                payload = json.loads(line[len("VALIDATE_JSON:"):])
            except json.JSONDecodeError as exc:
                return {"ok": False, "error": f"校验输出解析失败：{exc}", "raw": line[:500]}
    if payload is None:
        return {"ok": False, "error": "Godot 未返回校验结果", "stdout": (proc.stdout or "")[-1500:], "stderr": (proc.stderr or "")[-1500:]}
    payload["ok"] = True
    payload["godot"] = godot
    return payload


# =====================================================================
# HTTP handler
# =====================================================================

KNOWN_OPS: list[str] = []
KNOWN_TRIGGERS: list[str] = []
KNOWN_CONDITIONS: list[str] = []


class AdminHandler(BaseHTTPRequestHandler):
    server_version = "HanCastleAdmin/1.0"

    def log_message(self, fmt: str, *args) -> None:
        if "--verbose" in sys.argv:
            super().log_message(fmt, *args)

    # --- response helpers ---
    def _send(self, status: int, body: bytes, content_type: str) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionAbortedError):
            pass

    def _json(self, data, status: int = 200) -> None:
        self._send(status, json.dumps(data, ensure_ascii=False).encode("utf-8"), "application/json; charset=utf-8")

    def _error(self, status: int, message: str) -> None:
        self._json({"ok": False, "error": message}, status)

    def _body(self) -> bytes:
        length = int(self.headers.get("Content-Length", "0") or "0")
        if length > 8 * 1024 * 1024:
            raise ValueError("请求体过大")
        return self.rfile.read(length) if length > 0 else b""

    def _body_json(self):
        raw = self._body()
        if not raw:
            return None
        try:
            return json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise ValueError(f"请求 JSON 无效：{exc}") from exc

    # --- routing ---
    def do_GET(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        try:
            if path == "/" or path == "/index.html":
                return self._static("index.html", "text/html; charset=utf-8")
            if path in ("/app.js", "/style.css"):
                ctype = "application/javascript; charset=utf-8" if path.endswith(".js") else "text/css; charset=utf-8"
                return self._static(path.lstrip("/"), ctype)
            if path == "/api/overview":
                return self._api_overview()
            if path == "/api/content":
                return self._api_content()
            if path == "/api/merged":
                return self._json(merged_for_api(load_state()))
            if path == "/api/reference":
                return self._api_reference()
            if path.startswith("/api/mod/"):
                parts = [urllib.parse.unquote(p) for p in path[len("/api/mod/"):].split("/") if p]
                if len(parts) == 2:
                    return self._api_mod_detail(parts[0], parts[1])
            self._error(404, "未知接口：" + path)
        except ValueError as exc:
            self._error(400, str(exc))
        except Exception as exc:  # noqa: BLE001
            self._error(500, f"服务器错误：{exc}")

    def do_PUT(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        try:
            if path.startswith("/api/content/"):
                fname = urllib.parse.unquote(path[len("/api/content/"):])
                if fname not in ALL_FILES:
                    return self._error(404, "未知内容文件：" + fname)
                value = self._body_json()
                self._check_file_shape(fname, value)
                write_json(CONTENT_DIR / f"{fname}.json", value)
                return self._json({"ok": True, "saved": f"content/{fname}.json", "validation": validation_summary(load_state())})
            if path.startswith("/api/mod/"):
                parts = [urllib.parse.unquote(p) for p in path[len("/api/mod/"):].split("/") if p]
                if len(parts) != 3:
                    return self._error(404, "接口格式应为 /api/mod/<source>/<id>/<file>")
                source, mid, fname = parts
                mdir = mod_dir_for(source, mid)
                if mdir is None:
                    return self._error(404, f"模组不存在：{mid}")
                value = self._body_json()
                if fname == "manifest":
                    if not isinstance(value, dict):
                        raise ValueError("mod.json 应为对象")
                    if str(value.get("id", "")) != mid:
                        raise ValueError("manifest 的 id 不可修改（请用复制模组来新建）")
                    write_json(mdir / "mod.json", value)
                    return self._json({"ok": True, "saved": str(mdir / "mod.json"), "validation": validation_summary(load_state())})
                if fname not in ALL_FILES or fname in ("pack",):
                    return self._error(404, "模组不支持写入文件：" + fname)
                self._check_file_shape(fname, value)
                write_json(mdir / "content" / f"{fname}.json", value)
                return self._json({"ok": True, "saved": f"{mdir.name}/content/{fname}.json", "validation": validation_summary(load_state())})
            self._error(404, "未知接口：" + path)
        except ValueError as exc:
            self._error(400, str(exc))
        except Exception as exc:  # noqa: BLE001
            self._error(500, f"服务器错误：{exc}")

    def do_DELETE(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        try:
            if path.startswith("/api/mod/"):
                parts = [urllib.parse.unquote(p) for p in path[len("/api/mod/"):].split("/") if p]
                if len(parts) == 3:
                    source, mid, fname = parts
                    mdir = mod_dir_for(source, mid)
                    if mdir is None:
                        return self._error(404, f"模组不存在：{mid}")
                    if fname in ("levels", "config") or fname in TABLE_FILES:
                        target = mdir / "content" / f"{fname}.json"
                        if target.exists():
                            target.unlink()
                        return self._json({"ok": True, "validation": validation_summary(load_state())})
                    return self._error(400, "不支持删除该文件")
            self._error(404, "未知接口：" + path)
        except ValueError as exc:
            self._error(400, str(exc))
        except Exception as exc:  # noqa: BLE001
            self._error(500, f"服务器错误：{exc}")

    def do_POST(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        try:
            body = self._body_json() or {}
            if not isinstance(body, dict):
                raise ValueError("请求体应为 JSON 对象")
            if path == "/api/mods/create":
                return self._api_mod_create(body)
            if path == "/api/mods/toggle":
                return self._api_mod_toggle(body)
            if path == "/api/mods/delete":
                return self._api_mod_delete(body)
            if path == "/api/mods/duplicate":
                return self._api_mod_duplicate(body)
            if path == "/api/validate":
                return self._json(run_godot_validation())
            if path == "/api/mods/state":
                return self._json({"ok": True, "state": load_state()})
            self._error(404, "未知接口：" + path)
        except ValueError as exc:
            self._error(400, str(exc))
        except Exception as exc:  # noqa: BLE001
            self._error(500, f"服务器错误：{exc}")

    # --- handlers ---
    def _static(self, name: str, ctype: str) -> None:
        target = WEB_DIR / name
        if not target.exists():
            return self._error(404, f"缺少静态文件 {name}")
        self._send(200, target.read_bytes(), ctype)

    def _check_file_shape(self, fname: str, value) -> None:
        if fname in ARRAY_FILES and not isinstance(value, list):
            raise ValueError(f"{fname}.json 顶层应为数组")
        if fname in OBJECT_FILES and not isinstance(value, dict):
            raise ValueError(f"{fname}.json 顶层应为 JSON 对象")

    def _api_overview(self) -> None:
        state = load_state()
        mods = scan_mods()
        _, reports, _ = resolve_mods(mods, state)
        reports_by_key = {(r["source"], r["id"]): r for r in reports}
        mod_list = []
        for m in mods:
            man = m.get("manifest", {})
            mid = str(man.get("id", ""))
            src = str(m.get("source", ""))
            rep = reports_by_key.get((src, mid), {})
            mdir = Path(m["dir"])
            counts: dict[str, int] = {}
            for table in TABLE_FILES:
                value, _ = read_json(mdir / "content" / f"{table}.json")
                if isinstance(value, list):
                    counts[table] = len(value)
            lv, _ = read_json(mdir / "content" / "levels.json")
            if isinstance(lv, dict):
                counts["levels"] = len(lv.get("stages", []) if isinstance(lv.get("stages"), list) else [])
            mod_list.append({
                "id": mid,
                "source": src,
                "dir": str(mdir),
                "manifest": man,
                "manifest_error": m.get("manifest_error", ""),
                "enabled": bool(rep.get("enabled", False)),
                "blocked": bool(rep.get("blocked", False)),
                "errors": rep.get("errors", []),
                "record_counts": counts,
                "has_content": (mdir / "content").is_dir(),
            })
        base_counts = {}
        for table in TABLE_FILES:
            value, _ = read_json(CONTENT_DIR / f"{table}.json")
            base_counts[table] = len(value) if isinstance(value, list) else 0
        pack, _ = read_json(CONTENT_DIR / "pack.json")
        summary = validation_summary(state)
        godot = find_godot()
        self._json({
            "root": str(ROOT),
            "content_dir": str(CONTENT_DIR),
            "builtin_mods_dir": str(BUILTIN_MODS_DIR),
            "user_dir": str(user_data_dir()),
            "user_mods_dir": str(user_mods_dir()),
            "mods_state_path": str(mods_state_path()),
            "godot": {"path": godot, "found": bool(godot)},
            "base_pack": pack if isinstance(pack, dict) else {},
            "base_counts": base_counts,
            "mods": mod_list,
            "enabled_state": state,
            "validation": summary,
        })

    def _api_content(self) -> None:
        out: dict = {}
        errors: dict[str, str] = {}
        for fname in ALL_FILES:
            value, err = read_json(CONTENT_DIR / f"{fname}.json")
            if err:
                errors[fname] = err
            out[fname] = value
        self._json({"files": out, "errors": errors})

    def _api_mod_detail(self, source: str, mid: str) -> None:
        mdir = mod_dir_for(source, mid)
        if mdir is None:
            return self._error(404, f"模组不存在：{mid}")
        manifest, merr = read_json(mdir / "mod.json")
        files: dict = {}
        errors: dict[str, str] = {}
        for fname in ALL_FILES:
            if fname == "pack":
                continue
            value, err = read_json(mdir / "content" / f"{fname}.json")
            if err:
                errors[fname] = err
            files[fname] = value
        kinds, stage_kinds = mod_file_kinds(mdir)
        state = load_state()
        self._json({
            "id": mid,
            "source": source,
            "dir": str(mdir),
            "manifest": manifest if isinstance(manifest, dict) else {},
            "manifest_error": merr or "",
            "files": files,
            "errors": errors,
            "kinds": kinds,
            "stage_kinds": stage_kinds,
        })

    def _api_reference(self) -> None:
        base = base_tables()
        config, _ = read_json(CONTENT_DIR / "config.json")
        levels, _ = read_json(CONTENT_DIR / "levels.json")
        stages: list[dict] = []
        if isinstance(levels, dict):
            for st in levels.get("stages", []):
                if isinstance(st, dict) and st.get("id"):
                    stages.append({"id": str(st["id"]), "name": str(st.get("name", st["id"]))})
        self._json({
            "ops": KNOWN_OPS,
            "triggers": KNOWN_TRIGGERS,
            "conditions": KNOWN_CONDITIONS,
            "audio": audio_names(),
            "colors": ["accent", "gold", "red", "green", "white"],
            "positions": ["hero_front", "hero", "wall_hero", "wall", "center", "last_pos", "last_target", "first_target"],
            "currencies": [{"id": k, "name": v.get("name", k)} for k, v in base["currencies"].items()],
            "enemies": [{"id": k, "name": v.get("name", k), "boss": bool(v.get("boss", False))} for k, v in base["enemies"].items()],
            "notices": [{"id": k, "name": v.get("title") or v.get("text") or k, "placement": v.get("placement", "play")} for k, v in base["notices"].items()],
            "events": [{"id": k, "trigger": v.get("trigger", "")} for k, v in base["events"].items()],
            "upgrades": [{"id": k, "name": v.get("name", k)} for k, v in base["upgrades"].items()],
            "heroes": [{"id": k, "name": v.get("name", k)} for k, v in base["heroes"].items()],
            "skills": [{"id": k, "name": v.get("name", k)} for k, v in base["skills"].items()],
            "visuals": [{"id": k, "kind": v.get("kind", "single"), "texture": v.get("texture", "")} for k, v in base["visuals"].items()],
            "stats": list((config or {}).get("base_stats", {}).keys()) if isinstance(config, dict) else [],
            "stages": stages,
        })

    def _api_mod_create(self, body: dict) -> None:
        source = str(body.get("source", "builtin"))
        mid = str(body.get("id", "")).strip()
        if source not in ("builtin", "user"):
            raise ValueError("source 只能是 builtin 或 user")
        if not MOD_ID_RE.match(mid):
            raise ValueError("模组 id 只能用小写字母、数字、下划线，长度 2~40")
        parent = BUILTIN_MODS_DIR if source == "builtin" else user_mods_dir()
        if any(str(m.get("manifest", {}).get("id", "")) == mid for m in scan_mods()):
            raise ValueError(f"已存在 id 为 {mid} 的模组")
        mdir = parent / mid
        if mdir.exists():
            raise ValueError(f"目录已存在：{mdir}")
        manifest = {
            "id": mid,
            "name": str(body.get("name", mid)),
            "version": str(body.get("version", "1.0.0")),
            "author": str(body.get("author", "")),
            "description": str(body.get("description", "")),
            "priority": int(body.get("priority", 0) or 0),
            "enabled_by_default": bool(body.get("enabled_by_default", True)),
            "dependencies": [str(d) for d in body.get("dependencies", []) if str(d)],
        }
        (mdir / "content").mkdir(parents=True, exist_ok=True)
        write_json(mdir / "mod.json", manifest)
        self._json({"ok": True, "id": mid, "dir": str(mdir), "validation": validation_summary(load_state())})

    def _api_mod_toggle(self, body: dict) -> None:
        source = str(body.get("source", ""))
        mid = str(body.get("id", ""))
        enabled = bool(body.get("enabled", False))
        if mod_dir_for(source, mid) is None:
            raise ValueError(f"模组不存在：{mid}")
        state = load_state()
        state[mid] = enabled
        save_state(state)
        self._json({"ok": True, "state": state, "validation": validation_summary(state)})

    def _api_mod_delete(self, body: dict) -> None:
        source = str(body.get("source", ""))
        mid = str(body.get("id", ""))
        mdir = mod_dir_for(source, mid)
        if mdir is None:
            raise ValueError(f"模组不存在：{mid}")
        base_dir = (BUILTIN_MODS_DIR if source == "builtin" else user_mods_dir()).resolve()
        try:
            mdir.resolve().relative_to(base_dir)
        except ValueError:
            raise ValueError("模组目录不在允许的模组根目录内，拒绝删除") from None
        shutil.rmtree(mdir)
        state = load_state()
        if mid in state:
            state.pop(mid)
            save_state(state)
        self._json({"ok": True, "validation": validation_summary(load_state())})

    def _api_mod_duplicate(self, body: dict) -> None:
        source = str(body.get("source", ""))
        mid = str(body.get("id", ""))
        new_id = str(body.get("new_id", "")).strip()
        if not MOD_ID_RE.match(new_id):
            raise ValueError("新模组 id 只能用小写字母、数字、下划线，长度 2~40")
        if any(str(m.get("manifest", {}).get("id", "")) == new_id for m in scan_mods()):
            raise ValueError(f"已存在 id 为 {new_id} 的模组")
        mdir = mod_dir_for(source, mid)
        if mdir is None:
            raise ValueError(f"模组不存在：{mid}")
        target = mdir.parent / new_id
        if target.exists():
            raise ValueError(f"目录已存在：{target}")
        shutil.copytree(mdir, target)
        manifest, _ = read_json(target / "mod.json")
        if isinstance(manifest, dict):
            manifest["id"] = new_id
            manifest["name"] = str(body.get("new_name", manifest.get("name", new_id) + " 副本"))
            manifest["dependencies"] = [str(d) for d in manifest.get("dependencies", []) if str(d) != mid]
            write_json(target / "mod.json", manifest)
        self._json({"ok": True, "id": new_id, "dir": str(target), "validation": validation_summary(load_state())})


# =====================================================================
# Main
# =====================================================================

def main() -> None:
    parser = argparse.ArgumentParser(description="汉末.起源 · 本地内容管理后台")
    parser.add_argument("--port", type=int, default=8765, help="监听端口（默认 8765，被占用时自动顺延）")
    parser.add_argument("--no-open", action="store_true", help="不自动打开浏览器")
    parser.add_argument("--verbose", action="store_true", help="打印访问日志")
    args = parser.parse_args()

    global KNOWN_OPS, KNOWN_TRIGGERS, KNOWN_CONDITIONS
    KNOWN_OPS = parse_gd_array(ROOT / "scripts" / "core" / "action_runner.gd", "KNOWN_OPS")
    KNOWN_TRIGGERS = parse_gd_array(ROOT / "scripts" / "core" / "event_engine.gd", "KNOWN_TRIGGERS")
    KNOWN_CONDITIONS = parse_gd_array(ROOT / "scripts" / "core" / "event_engine.gd", "KNOWN_CONDITIONS")

    httpd = None
    port = args.port
    for _ in range(20):
        try:
            httpd = ThreadingHTTPServer(("127.0.0.1", port), AdminHandler)
            break
        except OSError:
            port += 1
    if httpd is None:
        print("无法绑定端口，请用 --port 指定其他端口。", file=sys.stderr)
        sys.exit(1)

    url = f"http://127.0.0.1:{port}/"
    print("=" * 56)
    print("  汉末.起源 · 内容管理后台")
    print("=" * 56)
    print(f"  项目目录 : {ROOT}")
    print(f"  基础内容 : {CONTENT_DIR}")
    print(f"  内置模组 : {BUILTIN_MODS_DIR}")
    print(f"  用户模组 : {user_mods_dir()}")
    godot = find_godot()
    print(f"  Godot    : {godot or '未找到（“Godot 实测校验”不可用）'}")
    print(f"  后台地址 : {url}")
    print("  按 Ctrl+C 关闭后台")
    print("=" * 56)

    if not args.no_open:
        threading.Timer(0.4, lambda: webbrowser.open(url)).start()
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\n后台已关闭。")
    finally:
        httpd.server_close()


if __name__ == "__main__":
    main()
