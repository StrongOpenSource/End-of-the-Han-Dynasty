class_name ContentDB
extends RefCounted
## Central, data-driven content database for 汉末.起源.
##
## Loads the base content pack from res://content (JSON files) and then layers every enabled
## mod on top (res://mods and user://mods). Records are keyed by "id":
##   - a record with an existing id is deep-merged into the base record (patch / override)
##   - a record with a new id is appended to that table's order
##   - a record with {"remove": true} deletes the existing record
## Validation drops broken records and records an error instead of crashing the game.
##
## The game's runtime systems read everything from here (or from the service modules built on
## top of it) — adding a hero / skill / stage / event normally means editing JSON only.

const BASE_DIR := "res://content"
const BUILTIN_MODS_DIR := "res://mods"
const USER_MODS_DIR := "user://mods"
const PACK_FILE := "pack.json"
const TABLE_FILES: Array[String] = ["currencies", "upgrades", "heroes", "enemies", "skills", "notices", "events", "visuals", "relics"]
const VISUAL_KINDS: Array[String] = ["single", "sheet", "atlas"]

static var _shared: ContentDB = null

# --- Raw tables (id -> record) + display order ---
var config: Dictionary = {}
var currencies: Dictionary = {}
var currency_order: Array[String] = []
var upgrades: Dictionary = {}
var upgrade_order: Array[String] = []
var heroes: Dictionary = {}
var hero_order: Array[String] = []
var enemies: Dictionary = {}
var enemy_order: Array[String] = []
var boss_order: Array[String] = []
var skills: Dictionary = {}
var skill_order: Array[String] = []
var level_defaults: Dictionary = {}
var stages: Dictionary = {}
var stage_order: Array[String] = []
var default_stage_id: String = ""
var notices: Dictionary = {}
var notice_order: Array[String] = []
var events: Dictionary = {}
var event_order: Array[String] = []
var visuals: Dictionary = {}
var visual_order: Array[String] = []
var relics: Dictionary = {}
var relic_order: Array[String] = []

# --- Load diagnostics ---
var errors: Array[String] = []
var warnings: Array[String] = []
var loaded_packs: Array[Dictionary] = []
var mod_reports: Array[Dictionary] = []

# --- Typed mirrors of config.json (refreshed after every load) ---
var view_w: float = 1280.0
var view_h: float = 720.0
var hud_top_h: float = 64.0
var panel_top_y: float = 536.0
var ground_y: float = 516.0
var wall_x: float = 330.0
var wall_top_y: float = 236.0
var hero_x: float = 382.0
var spawn_x: float = 1340.0
var wall_block_offset: float = 24.0
var archer_count: int = 6
var archer_range_x: float = 660.0
var archer_spots: Array[Vector2] = []
var wall_hero_spots: Array[Vector2] = []
var main_hero: Dictionary = {}
var main_hero_name: String = "关羽"
var base_stats: Dictionary = {}
var early_call_base: int = 8
var early_call_per_second: int = 2
var primary_currency_id: String = "gold"

var _base_pack_id: String = "base"
var _owners: Dictionary = {}


# =====================================================================
# Singleton access
# =====================================================================

static func shared() -> ContentDB:
	if _shared == null:
		_shared = ContentDB.new()
		_shared.load_default()
	return _shared


## Re-reads the base pack and every enabled mod in place (the instance identity stays stable
## so views and modules holding a reference keep working).
func reload() -> void:
	load_default()


func load_default() -> void:
	var mods: Array[Dictionary] = ModLoader.scan()
	var state: Dictionary = ModLoader.load_state()
	load_content(BASE_DIR, mods, state)


# =====================================================================
# Loading
# =====================================================================

## Loads base_dir as the base pack, then every enabled mod in dependency order.
## `mods` comes from ModLoader.scan(); `enabled_state` maps mod id -> bool.
func load_content(base_dir: String, mods: Array[Dictionary], enabled_state: Dictionary) -> void:
	_reset()
	var base_manifest: Variant = _read_json(base_dir.path_join(PACK_FILE))
	if base_manifest is Dictionary:
		var bm: Dictionary = base_manifest as Dictionary
		_base_pack_id = String(bm.get("id", "base"))
		loaded_packs.append({
			"id": _base_pack_id, "name": String(bm.get("name", _base_pack_id)),
			"version": String(bm.get("version", "0")), "kind": "base", "path": base_dir,
		})
	else:
		errors.append("[base] 缺少基础内容清单：%s" % base_dir.path_join(PACK_FILE))
	_load_pack_dir(base_dir, _base_pack_id)

	var ordered_mods: Array[Dictionary] = _resolve_mods(mods, enabled_state)
	for rep in ordered_mods:
		var mdir: String = String(rep["dir"])
		var pack_id: String = String(rep["id"])
		loaded_packs.append({
			"id": pack_id, "name": String(rep["name"]), "version": String(rep["version"]),
			"kind": "mod", "path": mdir,
		})
		_load_pack_dir(mdir.path_join("content"), pack_id)

	_materialize_stages()
	_refresh_mirrors()
	_validate()
	_refresh_mirrors()
	_attach_mod_errors()


func _reset() -> void:
	config = {}
	currencies = {}
	currency_order.clear()
	upgrades = {}
	upgrade_order.clear()
	heroes = {}
	hero_order.clear()
	enemies = {}
	enemy_order.clear()
	boss_order.clear()
	skills = {}
	skill_order.clear()
	level_defaults = {}
	stages = {}
	stage_order.clear()
	default_stage_id = ""
	notices = {}
	notice_order.clear()
	events = {}
	event_order.clear()
	visuals = {}
	visual_order.clear()
	relics = {}
	relic_order.clear()
	errors.clear()
	warnings.clear()
	loaded_packs.clear()
	mod_reports.clear()
	_owners.clear()
	_base_pack_id = "base"
	primary_currency_id = "gold"


func _resolve_mods(mods: Array[Dictionary], enabled_state: Dictionary) -> Array[Dictionary]:
	var reports: Array[Dictionary] = []
	var by_id: Dictionary = {}
	for m in mods:
		var man: Dictionary = m.get("manifest", {})
		var id: String = String(man.get("id", ""))
		if id == "":
			continue
		var deps: Array[String] = []
		var raw_deps: Variant = man.get("dependencies", [])
		if raw_deps is Array:
			for d in raw_deps:
				deps.append(String(d))
		var rep: Dictionary = {
			"id": id,
			"name": String(man.get("name", id)),
			"version": String(man.get("version", "?")),
			"author": String(man.get("author", "")),
			"description": String(man.get("description", "")),
			"source": String(m.get("source", "")),
			"dir": String(m.get("dir", "")),
			"priority": int(man.get("priority", 0)),
			"dependencies": deps,
			"enabled": ModLoader.is_enabled(man, enabled_state),
			"blocked": false,
			"errors": [],
		}
		if m.has("manifest_error"):
			rep["errors"] = [String(m["manifest_error"])]
			rep["blocked"] = true
		if by_id.has(id):
			var old: Dictionary = by_id[id]
			var idx: int = reports.find(old)
			if idx >= 0:
				reports.remove_at(idx)
		by_id[id] = rep
		reports.append(rep)
	mod_reports = reports

	var candidates: Array[Dictionary] = []
	for rep in reports:
		if bool(rep["enabled"]) and not bool(rep["blocked"]):
			candidates.append(rep)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["priority"]) > int(b["priority"]))
	var ordered: Array[Dictionary] = []
	var visiting: Dictionary = {}
	var visited: Dictionary = {}
	for rep in candidates:
		_visit_mod(rep, by_id, visiting, visited, ordered)
	var final_list: Array[Dictionary] = []
	for rep in ordered:
		if bool(rep["blocked"]) or not bool(rep["enabled"]):
			continue
		final_list.append(rep)
	return final_list


func _visit_mod(rep: Dictionary, by_id: Dictionary, visiting: Dictionary, visited: Dictionary, ordered: Array[Dictionary]) -> void:
	var id: String = String(rep["id"])
	if visited.has(id) or bool(rep["blocked"]):
		return
	if visiting.has(id):
		rep["blocked"] = true
		_mod_error(rep, "模组依赖出现循环")
		return
	visiting[id] = true
	var deps: Array = rep["dependencies"]
	for dep in deps:
		var dep_id: String = String(dep)
		if not by_id.has(dep_id):
			rep["blocked"] = true
			_mod_error(rep, "缺少依赖模组：%s" % dep_id)
			continue
		var drep: Dictionary = by_id[dep_id]
		if not bool(drep["enabled"]):
			rep["blocked"] = true
			_mod_error(rep, "依赖模组未启用：%s" % dep_id)
			continue
		_visit_mod(drep, by_id, visiting, visited, ordered)
		if bool(drep["blocked"]):
			rep["blocked"] = true
			_mod_error(rep, "依赖模组不可用：%s" % dep_id)
	visiting.erase(id)
	visited[id] = true
	if not bool(rep["blocked"]):
		ordered.append(rep)


func _mod_error(rep: Dictionary, message: String) -> void:
	var id: String = String(rep["id"])
	var line: String = "[%s] %s" % [id, message]
	(rep["errors"] as Array).append(message)
	errors.append(line)


func _load_pack_dir(dir: String, pack_id: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		if pack_id != _base_pack_id:
			_err(pack_id, "缺少 content 目录：%s" % dir)
		return
	for table in TABLE_FILES:
		var path: String = dir.path_join(table + ".json")
		if not FileAccess.file_exists(path):
			continue
		var data: Variant = _read_json(path)
		if data == null:
			_err(pack_id, "%s.json 不是有效的 JSON" % table)
			continue
		if data is Array:
			_apply_entries(table, data as Array, pack_id)
		else:
			_err(pack_id, "%s.json 顶层应为数组" % table)
	var levels_path: String = dir.path_join("levels.json")
	if FileAccess.file_exists(levels_path):
		var ld: Variant = _read_json(levels_path)
		if ld is Dictionary:
			_apply_levels(ld as Dictionary, pack_id)
		else:
			_err(pack_id, "levels.json 不是有效的 JSON 对象")
	var cfg_path: String = dir.path_join("config.json")
	if FileAccess.file_exists(cfg_path):
		var cd: Variant = _read_json(cfg_path)
		if cd is Dictionary:
			_deep_merge(config, (cd as Dictionary).duplicate(true))
		else:
			_err(pack_id, "config.json 不是有效的 JSON 对象")


func _apply_entries(table: String, entries: Array, pack_id: String) -> void:
	for raw in entries:
		if not (raw is Dictionary):
			warnings.append("[%s] %s 存在非对象条目，已跳过" % [pack_id, table])
			continue
		var entry: Dictionary = (raw as Dictionary).duplicate(true)
		var id: String = String(entry.get("id", ""))
		if id == "":
			warnings.append("[%s] %s 条目缺少 id，已跳过" % [pack_id, table])
			continue
		if bool(entry.get("remove", false)):
			_remove_record(table, id)
			continue
		entry.erase("remove")
		var dict: Dictionary = _table_dict(table)
		var order: Array[String] = _table_order(table)
		if dict.has(id):
			_deep_merge(dict[id], entry)
		else:
			dict[id] = entry
			order.append(id)
		_owners["%s/%s" % [table, id]] = pack_id


func _apply_levels(data: Dictionary, pack_id: String) -> void:
	var raw_defaults: Variant = data.get("defaults", null)
	if raw_defaults is Dictionary:
		_deep_merge(level_defaults, (raw_defaults as Dictionary).duplicate(true))
	if data.has("default_stage"):
		default_stage_id = String(data["default_stage"])
	var raw_stages: Variant = data.get("stages", [])
	if not (raw_stages is Array):
		_err(pack_id, "levels.json 的 stages 应为数组")
		return
	for raw in raw_stages:
		if not (raw is Dictionary):
			continue
		var st: Dictionary = (raw as Dictionary).duplicate(true)
		var id: String = String(st.get("id", ""))
		if id == "":
			warnings.append("[%s] levels.stages 条目缺少 id，已跳过" % pack_id)
			continue
		if bool(st.get("remove", false)):
			stages.erase(id)
			stage_order.erase(id)
			continue
		st.erase("remove")
		if stages.has(id):
			_deep_merge(stages[id], st)
		else:
			stages[id] = st
			stage_order.append(id)
		_owners["levels/%s" % id] = pack_id


func _materialize_stages() -> void:
	for id in stage_order:
		var merged: Dictionary = level_defaults.duplicate(true)
		var raw: Variant = stages.get(id, {})
		if raw is Dictionary:
			_deep_merge(merged, (raw as Dictionary).duplicate(true))
		stages[id] = merged
	stage_order.sort_custom(func(a: String, b: String) -> bool: return int((stages[a] as Dictionary).get("order", 999)) < int((stages[b] as Dictionary).get("order", 999)))


func _table_dict(table: String) -> Dictionary:
	match table:
		"currencies": return currencies
		"upgrades": return upgrades
		"heroes": return heroes
		"enemies": return enemies
		"skills": return skills
		"notices": return notices
		"events": return events
		"visuals": return visuals
		"relics": return relics
	return {}


func _table_order(table: String) -> Array[String]:
	match table:
		"currencies": return currency_order
		"upgrades": return upgrade_order
		"heroes": return hero_order
		"enemies": return enemy_order
		"skills": return skill_order
		"notices": return notice_order
		"events": return event_order
		"visuals": return visual_order
		"relics": return relic_order
	return []


func _remove_record(table: String, id: String) -> void:
	var dict: Dictionary = _table_dict(table)
	if dict.has(id):
		dict.erase(id)
	var order: Array[String] = _table_order(table)
	order.erase(id)
	_owners.erase("%s/%s" % [table, id])


static func _deep_merge(base: Dictionary, patch: Dictionary) -> void:
	for k in patch.keys():
		var pv: Variant = patch[k]
		if pv is Dictionary and base.has(k) and base[k] is Dictionary:
			_deep_merge(base[k] as Dictionary, pv as Dictionary)
		else:
			base[k] = pv


# =====================================================================
# Validation
# =====================================================================

func _validate() -> void:
	# --- Currencies ---
	if currency_order.is_empty():
		errors.append("[currencies] 至少需要定义一种货币")
	else:
		var found_primary: bool = false
		for id in currency_order.duplicate():
			var d: Dictionary = currencies.get(id, {})
			if String(d.get("name", "")) == "":
				_drop("currencies", id, "缺少 name")
				continue
			if bool(d.get("primary", false)) and not found_primary:
				primary_currency_id = id
				found_primary = true
		if not found_primary:
			primary_currency_id = currency_order[0]

	# --- Enemies / bosses ---
	for id in enemy_order.duplicate():
		var d2: Dictionary = enemies.get(id, {})
		var bad2: String = ""
		for key in ["name", "hp", "speed", "bounty", "dmg", "wall_dmg", "radius", "scale"]:
			if not d2.has(key):
				bad2 = "缺少字段 %s" % key
				break
		if bad2 != "":
			_drop("enemies", id, bad2)
	boss_order.clear()
	for id in enemy_order:
		if bool((enemies[id] as Dictionary).get("boss", false)):
			boss_order.append(id)

	# --- Upgrades ---
	for id in upgrade_order.duplicate():
		var d3: Dictionary = upgrades.get(id, {})
		var bad3: String = ""
		if String(d3.get("name", "")) == "":
			bad3 = "缺少 name"
		elif not d3.has("base_cost") or not _cost_valid(d3.get("base_cost")):
			bad3 = "base_cost 无效或引用了未定义货币"
		else:
			var effs: Variant = d3.get("effects", [])
			if not (effs is Array) or (effs as Array).is_empty():
				bad3 = "effects 为空"
			else:
				for raw in (effs as Array):
					if not (raw is Dictionary):
						bad3 = "effects 条目不是对象"
						break
					var st_name: String = String((raw as Dictionary).get("stat", ""))
					if not base_stats.has(st_name):
						bad3 = "effects 引用了未知属性 %s" % st_name
						break
		if bad3 != "":
			_drop("upgrades", id, bad3)

	# --- Relics ---
	for id in relic_order.duplicate():
		var rd: Dictionary = relics.get(id, {})
		var bad_relic: String = ""
		var reffs: Variant = rd.get("effects", [])
		if String(rd.get("name", "")) == "":
			bad_relic = "缺少 name"
		elif not (reffs is Array) or (reffs as Array).is_empty():
			bad_relic = "effects 为空"
		else:
			for raw in (reffs as Array):
				if not (raw is Dictionary) or not base_stats.has(String((raw as Dictionary).get("stat", ""))):
					bad_relic = "effects 引用了未知属性"
					break
		if bad_relic != "":
			_drop("relics", id, bad_relic)

	# --- Notices ---
	for id in notice_order.duplicate():
		var d4: Dictionary = notices.get(id, {})
		var placement: String = String(d4.get("placement", "play"))
		var bad4: String = ""
		if placement == "title":
			if String(d4.get("title", "")) == "" or String(d4.get("body", "")) == "":
				bad4 = "标题公告需要 title 与 body"
		elif placement == "play":
			var style: String = String(d4.get("style", "toast"))
			if not ["toast", "banner"].has(style):
				bad4 = "未知 style=%s" % style
			elif style == "toast" and String(d4.get("text", "")) == "":
				bad4 = "toast 公告需要 text"
		else:
			bad4 = "未知 placement=%s" % placement
		if bad4 != "":
			_drop("notices", id, bad4)

	# --- Heroes ---
	for id in hero_order.duplicate():
		var d5: Dictionary = heroes.get(id, {})
		var bad5: String = ""
		if String(d5.get("name", "")) == "":
			bad5 = "缺少 name"
		elif not d5.has("recruit_cost") or not _cost_valid(d5.get("recruit_cost")):
			bad5 = "recruit_cost 无效或引用了未定义货币"
		elif not d5.has("upgrade_base") or not _cost_valid(d5.get("upgrade_base")):
			bad5 = "upgrade_base 无效或引用了未定义货币"
		else:
			var ab: Variant = d5.get("ability", null)
			if not (ab is Dictionary):
				bad5 = "缺少 ability"
			else:
				var abd: Dictionary = ab as Dictionary
				if bool(abd.get("passive", false)):
					var aura: Variant = d5.get("aura", null)
					if not (aura is Array) or (aura as Array).is_empty():
						bad5 = "被动武将缺少 aura"
					else:
						bad5 = _validate_aura(aura as Array)
				else:
					var acts: Variant = abd.get("actions", null)
					if not (acts is Array) or (acts as Array).is_empty():
						bad5 = "ability.actions 为空"
					else:
						bad5 = _validate_actions(acts as Array)
				if bad5 == "" and d5.has("aura"):
					var aura2: Variant = d5.get("aura", null)
					if not (aura2 is Array):
						bad5 = "aura 必须是数组"
					else:
						bad5 = _validate_aura(aura2 as Array)
		if bad5 != "":
			_drop("heroes", id, bad5)

	# --- Skills ---
	for id in skill_order.duplicate():
		var d6: Dictionary = skills.get(id, {})
		var bad6: String = ""
		if String(d6.get("name", "")) == "":
			bad6 = "缺少 name"
		elif float(d6.get("cooldown", 0.0)) <= 0.0:
			bad6 = "cooldown 必须大于 0"
		elif not _cost_valid(d6.get("cost", null)):
			bad6 = "cost 引用了未定义货币"
		else:
			var acts2: Variant = d6.get("actions", null)
			if not (acts2 is Array) or (acts2 as Array).is_empty():
				bad6 = "actions 为空"
			else:
				bad6 = _validate_actions(acts2 as Array)
		if bad6 != "":
			_drop("skills", id, bad6)

	# --- Events ---
	for id in event_order.duplicate():
		var d7: Dictionary = events.get(id, {})
		var bad7: String = ""
		var trig: String = String(d7.get("trigger", ""))
		if not EventEngine.KNOWN_TRIGGERS.has(trig):
			bad7 = "未知 trigger=%s" % trig
		else:
			var conds: Variant = d7.get("conditions", [])
			if conds is Array:
				for raw in (conds as Array):
					if not (raw is Dictionary):
						bad7 = "conditions 条目不是对象"
						break
					var ctype: String = String((raw as Dictionary).get("type", ""))
					if not EventEngine.KNOWN_CONDITIONS.has(ctype):
						bad7 = "未知条件 type=%s" % ctype
						break
			elif not (conds is Dictionary):
				bad7 = "conditions 应为数组或对象"
			if bad7 == "":
				var acts3: Variant = d7.get("actions", null)
				if not (acts3 is Array) or (acts3 as Array).is_empty():
					bad7 = "actions 为空"
				else:
					bad7 = _validate_actions(acts3 as Array)
		if bad7 != "":
			_drop("events", id, bad7)

	# --- Visuals (贴图定义；缺失或非法时丢弃，节点自动回退到程序化矢量绘制) ---
	for id in visual_order.duplicate():
		var dv: Dictionary = visuals.get(id, {})
		var badv: String = _validate_visual(dv)
		if badv != "":
			_drop("visuals", id, badv)

	# --- Levels ---
	if stage_order.is_empty():
		errors.append("[levels] 至少需要定义一个关卡")
	else:
		if not stages.has(default_stage_id):
			if default_stage_id != "":
				errors.append("[levels] default_stage=%s 不存在，改用 %s" % [default_stage_id, stage_order[0]])
			default_stage_id = stage_order[0]
		for id in stage_order.duplicate():
			var st: Dictionary = stages.get(id, {})
			var bad8: String = ""
			if int(st.get("waves", 0)) < 1:
				bad8 = "waves 必须 >= 1"
			elif int(st.get("boss_every", 0)) < 0:
				bad8 = "boss_every 不能为负"
			else:
				var pool: Variant = st.get("pool", [])
				if not (pool is Array):
					bad8 = "pool 应为数组"
				else:
					var good_pool: Array = []
					for raw in (pool as Array):
						if not (raw is Dictionary):
							continue
						var p: Dictionary = raw as Dictionary
						var tid: String = String(p.get("type", ""))
						if not enemies.has(tid):
							_level_err(id, "敌种 %s 未定义，已移除" % tid)
							continue
						good_pool.append(p)
					if good_pool.is_empty():
						bad8 = "没有可用敌种"
					else:
						st["pool"] = good_pool
				if bad8 == "":
					var bosses: Variant = st.get("bosses", [])
					if not (bosses is Array):
						bad8 = "bosses 应为数组"
					else:
						var good_bosses: Array = []
						for raw in (bosses as Array):
							var bid: String = String(raw)
							if not enemies.has(bid) or not bool((enemies[bid] as Dictionary).get("boss", false)):
								_level_err(id, "首领 %s 未定义，已移除" % bid)
								continue
							good_bosses.append(bid)
						st["bosses"] = good_bosses
			if bad8 != "":
				_drop_stage(id, bad8)


func _validate_visual(dv: Dictionary) -> String:
	var kind: String = String(dv.get("kind", "single"))
	if not VISUAL_KINDS.has(kind):
		return "未知 kind=%s" % kind
	var tex_path: String = String(dv.get("texture", ""))
	if tex_path == "":
		return "缺少 texture"
	if not (tex_path.begins_with("res://") or tex_path.begins_with("user://")):
		return "texture 必须是 res:// 或 user:// 路径"
	if not ResourceLoader.exists(tex_path) and not FileAccess.file_exists(tex_path):
		return "贴图文件不存在：%s" % tex_path
	match kind:
		"sheet":
			var fr: Variant = dv.get("frame", null)
			if not (fr is Dictionary) or float((fr as Dictionary).get("w", 0.0)) <= 0.0 or float((fr as Dictionary).get("h", 0.0)) <= 0.0:
				return "sheet 需要 frame.w 与 frame.h（> 0）"
			var anims: Variant = dv.get("anim", null)
			if not (anims is Dictionary) or (anims as Dictionary).is_empty():
				return "sheet 需要 anim（动画表）"
			for an in (anims as Dictionary).keys():
				var a: Variant = (anims as Dictionary)[an]
				if not (a is Dictionary):
					return "anim.%s 应为对象" % String(an)
				var ad: Dictionary = a as Dictionary
				if int(ad.get("row", 0)) < 0:
					return "anim.%s.row 不能为负" % String(an)
				if int(ad.get("frames", 0)) < 1:
					return "anim.%s.frames 必须 >= 1" % String(an)
				if float(ad.get("fps", 0.0)) <= 0.0:
					return "anim.%s.fps 必须 > 0" % String(an)
		"atlas":
			var frames: Variant = dv.get("frames", null)
			if frames == null or ((frames is Dictionary) and (frames as Dictionary).is_empty()) or ((frames is Array) and (frames as Array).is_empty()):
				return "atlas 需要 frames（帧区域表）"
			var frame_map: Dictionary = atlas_frame_map(frames)
			if frame_map.is_empty():
				return "atlas 的 frames 没有有效的帧区域（需要 x/y/w/h）"
			var anims2: Variant = dv.get("anim", null)
			if not (anims2 is Dictionary) or (anims2 as Dictionary).is_empty():
				return "atlas 需要 anim（动画表）"
			for an2 in (anims2 as Dictionary).keys():
				var a2: Variant = (anims2 as Dictionary)[an2]
				var names: Array = []
				var fps: float = 8.0
				if a2 is Array:
					names = a2 as Array
				elif a2 is Dictionary:
					var ad2: Dictionary = a2 as Dictionary
					if not (ad2.get("frames", null) is Array):
						return "anim.%s.frames 应为帧名数组" % String(an2)
					names = ad2["frames"] as Array
					fps = float(ad2.get("fps", 8.0))
				else:
					return "anim.%s 格式无效" % String(an2)
				if names.is_empty():
					return "anim.%s 没有帧" % String(an2)
				if fps <= 0.0:
					return "anim.%s.fps 必须 > 0" % String(an2)
				for nm in names:
					if not frame_map.has(String(nm)):
						return "anim.%s 引用了不存在的帧 %s" % [String(an2), String(nm)]
	return ""


## Normalises atlas frame tables from any of the accepted shapes:
##   {"idle_0": {"x": 0, "y": 0, "w": 32, "h": 44}}                      (compact)
##   {"idle_0": {"frame": {"x": 0, "y": 0, "w": 32, "h": 44}, ...}}      (TexturePacker JSON Hash)
##   [{"filename": "idle_0", "frame": {"x": 0, "y": 0, "w": 32, "h": 44}}] (Aseprite JSON array)
## Returns {frame_name: Rect2} for every valid entry.
static func atlas_frame_map(raw_frames: Variant) -> Dictionary:
	var out: Dictionary = {}
	if raw_frames is Dictionary:
		for fn in (raw_frames as Dictionary).keys():
			var fd: Variant = (raw_frames as Dictionary)[fn]
			if fd is Dictionary:
				var r: Variant = _frame_rect(fd as Dictionary)
				if r is Rect2:
					out[String(fn)] = r
	elif raw_frames is Array:
		for raw in (raw_frames as Array):
			if not (raw is Dictionary):
				continue
			var item: Dictionary = raw as Dictionary
			var nm: String = String(item.get("filename", item.get("name", "")))
			if nm == "":
				continue
			var r2: Variant = _frame_rect(item)
			if r2 is Rect2:
				out[nm] = r2
	return out


static func _frame_rect(d: Dictionary) -> Variant:
	var src: Dictionary = d
	if d.get("frame", null) is Dictionary:
		src = d["frame"] as Dictionary
	if not (src.has("x") and src.has("y") and src.has("w") and src.has("h")):
		return null
	var x: float = float(src.get("x", 0.0))
	var y: float = float(src.get("y", 0.0))
	var w: float = float(src.get("w", 0.0))
	var h: float = float(src.get("h", 0.0))
	if w <= 0.0 or h <= 0.0 or x < 0.0 or y < 0.0:
		return null
	return Rect2(x, y, w, h)


func _validate_actions(actions: Array) -> String:
	for raw in actions:
		if not (raw is Dictionary):
			return "动作条目不是对象"
		var a: Dictionary = raw as Dictionary
		var op: String = String(a.get("op", ""))
		if not ActionRunner.KNOWN_OPS.has(op):
			return "未知动作 op=%s" % op
		match op:
			"show_notice":
				var nid: String = String(a.get("id", ""))
				if not notices.has(nid):
					return "show_notice 引用了不存在的公告 %s" % nid
			"grant_currency", "spend_currency":
				var cid: String = String(a.get("currency", primary_currency_id))
				if not currencies.has(cid):
					return "%s 引用了不存在的货币 %s" % [op, cid]
			"buff":
				var kind: String = String(a.get("kind", ""))
				if not ["arrow_rain", "drum", "rally", "haste"].has(kind):
					return "未知 buff kind=%s" % kind
			"summon":
				var unit: Variant = a.get("unit", null)
				if not (unit is Dictionary) or String((unit as Dictionary).get("name", "")) == "":
					return "summon 缺少 unit 定义"
				if not ["melee", "ranged"].has(String((unit as Dictionary).get("kind", "melee"))):
					return "summon unit.kind 必须是 melee 或 ranged"
				for range_key in ["engage_range", "max_advance", "preferred_gap"]:
					if (unit as Dictionary).has(range_key) and not ((unit as Dictionary)[range_key] is float or (unit as Dictionary)[range_key] is int):
						return "summon unit.%s 必须是数字" % range_key
					if (unit as Dictionary).has(range_key) and float((unit as Dictionary)[range_key]) < 0.0:
						return "summon unit.%s 不能为负" % range_key
			"fire_event":
				var eid: String = String(a.get("id", ""))
				if not events.has(eid):
					return "fire_event 引用了不存在的事件 %s" % eid
	return ""


func _validate_aura(aura: Array) -> String:
	for raw in aura:
		if not (raw is Dictionary):
			return "aura 条目不是对象"
		var a: Dictionary = raw as Dictionary
		if String(a.get("stat", "")) == "":
			return "aura 条目缺少 stat"
		if not (a.has("add") or a.has("mul")):
			return "aura 条目缺少 add 或 mul"
	return ""


func _cost_valid(cost: Variant) -> bool:
	if cost == null:
		return true
	if cost is Dictionary:
		for k in (cost as Dictionary).keys():
			if not currencies.has(String(k)):
				return false
		return true
	if cost is int or cost is float:
		return true
	return false


func _drop(table: String, id: String, reason: String) -> void:
	var owner: String = String(_owners.get("%s/%s" % [table, id], ""))
	if owner != "" and owner != _base_pack_id:
		errors.append("[%s] %s/%s: %s，已移除" % [owner, table, id, reason])
	else:
		errors.append("[%s] %s: %s，已移除" % [table, id, reason])
	_remove_record(table, id)


func _drop_stage(id: String, reason: String) -> void:
	var owner: String = String(_owners.get("levels/%s" % id, ""))
	if owner != "" and owner != _base_pack_id:
		errors.append("[%s] levels/%s: %s，已移除" % [owner, id, reason])
	else:
		errors.append("[levels] %s: %s，已移除" % [id, reason])
	stages.erase(id)
	stage_order.erase(id)
	_owners.erase("levels/%s" % id)


## Error for a problem inside one stage definition; attributed to the mod that owns it.
func _level_err(id: String, message: String) -> void:
	var owner: String = String(_owners.get("levels/%s" % id, ""))
	if owner != "" and owner != _base_pack_id:
		errors.append("[%s] levels/%s: %s" % [owner, id, message])
	else:
		errors.append("[levels] %s: %s" % [id, message])


func _err(pack_id: String, message: String) -> void:
	errors.append("[%s] %s" % [pack_id, message])


func _attach_mod_errors() -> void:
	for rep in mod_reports:
		var pid: String = String(rep["id"])
		var tag: String = "[%s]" % pid
		for e in errors:
			if e.begins_with(tag) and not (rep["errors"] as Array).has(e.substr(tag.length() + 1)):
				(rep["errors"] as Array).append(e.substr(tag.length() + 1))


# =====================================================================
# Config mirrors
# =====================================================================

func _refresh_mirrors() -> void:
	view_w = _cfg_float("layout.view_w", 1280.0)
	view_h = _cfg_float("layout.view_h", 720.0)
	hud_top_h = _cfg_float("layout.hud_top_h", 64.0)
	panel_top_y = _cfg_float("layout.panel_top_y", 536.0)
	ground_y = _cfg_float("layout.ground_y", 516.0)
	wall_x = _cfg_float("layout.wall_x", 330.0)
	wall_top_y = _cfg_float("layout.wall_top_y", 236.0)
	hero_x = _cfg_float("layout.hero_x", 382.0)
	spawn_x = _cfg_float("layout.spawn_x", 1340.0)
	wall_block_offset = _cfg_float("wall.block_offset", 24.0)
	archer_count = maxi(1, int(round(_cfg_float("archers.count", 6.0))))
	archer_range_x = _cfg_float("archers.range_x", 660.0)
	early_call_base = int(round(_cfg_float("early_call.base", 8.0)))
	early_call_per_second = int(round(_cfg_float("early_call.per_second", 2.0)))

	main_hero = {
		"id": "guan_yu", "name": "关羽", "glyph": "关", "revive_time": 6.0,
		"cleave_targets": 3, "pierce": 0.25, "reach": 96.0, "block_offset": 46.0, "attack_from_x": 64.0,
		# 出阵武将自动索敌：move_speed 移速，max_advance 最远推进距离，engage_range 索敌范围。
		"move_speed": 115.0, "max_advance": 190.0, "engage_range": 280.0,
	}
	var raw_mh: Variant = config.get("main_hero", null)
	if raw_mh is Dictionary:
		_deep_merge(main_hero, (raw_mh as Dictionary).duplicate(true))
	main_hero_name = String(main_hero.get("name", "关羽"))

	base_stats = {}
	var raw_bs: Variant = config.get("base_stats", null)
	if raw_bs is Dictionary:
		base_stats = (raw_bs as Dictionary).duplicate(true)

	archer_spots.clear()
	var raw_spots: Variant = cfg("archers.spots", [])
	if raw_spots is Array:
		for s in (raw_spots as Array):
			if s is Array and (s as Array).size() >= 2:
				archer_spots.append(Vector2(float(s[0]), float(s[1])))
	if archer_spots.is_empty():
		for i in archer_count:
			archer_spots.append(Vector2(34.0 + 40.0 * float(i), wall_top_y))

	# Main castle garrison slots. Content/config.json lists them explicitly
	# (hero_slots.positions); when absent a two-gallery fallback keeps mods and tests working.
	wall_hero_spots.clear()
	var raw_slots: Variant = cfg("hero_slots.positions", [])
	if raw_slots is Array:
		for raw_slot in (raw_slots as Array):
			if raw_slot is Array and (raw_slot as Array).size() >= 2:
				wall_hero_spots.append(Vector2(float(raw_slot[0]), float(raw_slot[1])))
	if wall_hero_spots.is_empty():
		var count: int = maxi(1, int(round(_cfg_float("hero_slots.count", 15.0))))
		var top_n: int = mini(8, count)
		var bottom_n: int = count - top_n
		for i in top_n:
			var tx: float = 36.0 if top_n <= 1 else lerpf(36.0, 288.0, float(i) / float(top_n - 1))
			wall_hero_spots.append(Vector2(tx, 342.0))
		# Lower gallery splits around the gate arch (x 118..214).
		var left_n: int = bottom_n / 2
		var right_n: int = bottom_n - left_n
		for i in left_n:
			var lx: float = 38.0 if left_n <= 1 else lerpf(38.0, 106.0, float(i) / float(left_n - 1))
			wall_hero_spots.append(Vector2(lx, 448.0))
		for i in right_n:
			var rx: float = 226.0 if right_n <= 1 else lerpf(226.0, 301.0, float(i) / float(right_n - 1))
			wall_hero_spots.append(Vector2(rx, 448.0))


func cfg(path: String, default_value: Variant = null) -> Variant:
	var cur: Variant = config
	for part in path.split("."):
		if cur is Dictionary and (cur as Dictionary).has(part):
			cur = (cur as Dictionary)[part]
		else:
			return default_value
	return cur


func _cfg_float(path: String, default_value: float) -> float:
	return float(cfg(path, default_value))


# =====================================================================
# Queries
# =====================================================================

func currency_def(id: String) -> Dictionary:
	return currencies.get(id, {})


func upgrade_def(id: String) -> Dictionary:
	return upgrades.get(id, {})


func hero_def(id: String) -> Dictionary:
	return heroes.get(id, {})


func skill_def(id: String) -> Dictionary:
	return skills.get(id, {})


func enemy_def(id: String) -> Dictionary:
	return enemies.get(id, {})


func notice_def(id: String) -> Dictionary:
	return notices.get(id, {})


func event_def(id: String) -> Dictionary:
	return events.get(id, {})


func stage_def(id: String) -> Dictionary:
	return stages.get(id, {})


func visual_def(id: String) -> Dictionary:
	return visuals.get(id, {})


func default_stage() -> Dictionary:
	return stages.get(default_stage_id, {})


func is_boss(id: String) -> bool:
	return bool(enemy_def(id).get("boss", false))


## Unlock rules shared by upgrades / heroes / skills:
## {"wave": n, "flag": "key", "hero": "id"} — every listed requirement must be met.
func unlock_ok(unlock: Variant, state: RunState) -> bool:
	if not (unlock is Dictionary):
		return true
	var u: Dictionary = unlock as Dictionary
	if u.has("wave") and state.wave < int(u["wave"]):
		return false
	if u.has("flag") and not bool(state.flags.get(String(u["flag"]), false)):
		return false
	if u.has("hero") and state.hero_level_of(String(u["hero"])) <= 0:
		return false
	return true


func unlock_label(unlock: Variant) -> String:
	if not (unlock is Dictionary):
		return ""
	var u: Dictionary = unlock as Dictionary
	var parts: Array[String] = []
	if u.has("wave"):
		parts.append("第%d波解锁" % int(u["wave"]))
	if u.has("flag"):
		parts.append("需达成：%s" % String(u["flag"]))
	if u.has("hero"):
		parts.append("需先招募 %s" % String(u["hero"]))
	return " · ".join(parts)


func color_of(hex: String, fallback: Color = Color.WHITE) -> Color:
	return Color.from_string(hex, fallback)


func primary_currency() -> String:
	return primary_currency_id


## Computes derived combat stats from base_stats + upgrade levels.
## Effects: add_per_level, mul_per_level (compounding), set, min, cap.
## Base stats with every owned upgrade level, then every relic stack, applied on top.
func compute_stats(upgrade_state: Dictionary, relic_state: Dictionary = {}) -> Dictionary:
	var stats: Dictionary = base_stats.duplicate(true)
	for id in upgrade_order:
		_apply_effects(stats, upgrades.get(id, {}), int(upgrade_state.get(id, 0)))
	for id in relic_order:
		_apply_effects(stats, relics.get(id, {}), int(relic_state.get(id, 0)))
	return stats


static func _apply_effects(stats: Dictionary, def: Dictionary, lvl: int) -> void:
	var effects: Variant = def.get("effects", [])
	if lvl <= 0 or not (effects is Array):
		return
	for raw in (effects as Array):
		if not (raw is Dictionary):
			continue
		var eff: Dictionary = raw as Dictionary
		var stat: String = String(eff.get("stat", ""))
		if stat == "":
			continue
		var cur: float = float(stats.get(stat, 0.0))
		if eff.has("set"):
			cur = float(eff["set"])
		if eff.has("add_per_level"):
			cur += float(eff["add_per_level"]) * float(lvl)
		if eff.has("mul_per_level"):
			cur *= pow(float(eff["mul_per_level"]), float(lvl))
		if eff.has("min"):
			cur = maxf(cur, float(eff["min"]))
		if eff.has("cap"):
			cur = minf(cur, float(eff["cap"]))
		stats[stat] = cur


func relic_def(id: String) -> Dictionary:
	return relics.get(id, {})


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text: String = FileAccess.get_file_as_string(path)
	if text.strip_edges().is_empty():
		return null
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data
