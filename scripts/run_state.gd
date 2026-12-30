class_name RunState
extends RefCounted
## Pure data model for one run: stage, wave, currencies, upgrades, recruited heroes, flags,
## fired events and seen notices. No nodes, no engine objects; safe to serialize and test.

var db: ContentDB = null
var stage_id: String = ""
var wave: int = 1
var castle_hp: float = 0.0
var currencies: Dictionary = {}
var total_earned: Dictionary = {}
var upgrades: Dictionary = {}
var heroes: Dictionary = {}
## 主城将位：下标 = 将位编号，值 = 武将 id（空字符串表示空缺）。由 CastleModule 维护。
var garrison: Array = []
var kills: int = 0
## 宝物: id -> copies owned, plus the three-way choice still waiting for the player.
var relics: Dictionary = {}
var relic_offer: Array[String] = []
var flags: Dictionary = {}
var fired_events: Dictionary = {}
var seen_notices: Dictionary = {}
var run_time: float = 0.0

## Backward-compatible view of the primary currency (usually 铜钱).
var gold: int:
	get:
		return balance(_primary_id())
	set(value):
		currencies[_primary_id()] = maxi(0, value)


func _init(content_db: ContentDB = null) -> void:
	db = content_db if content_db != null else ContentDB.shared()
	stage_id = db.default_stage_id
	for id in db.currency_order:
		var d: Dictionary = db.currency_def(id)
		currencies[id] = int(d.get("start", 0))
		total_earned[id] = 0
	for id in db.upgrade_order:
		upgrades[id] = 0
	for id in db.hero_order:
		heroes[id] = 0
	for _i in db.wall_hero_spots.size():
		garrison.append("")
	castle_hp = wall_max_hp()


func _primary_id() -> String:
	return db.primary_currency_id if db != null else "gold"


func balance(id: String) -> int:
	return int(currencies.get(id, 0))


# --- Derived combat stats (from config.base_stats + upgrade effects) ---

func stat(stat_name: String) -> float:
	if db == null:
		return 0.0
	return float(db.compute_stats(upgrades, relics).get(stat_name, 0.0))


func wall_max_hp() -> float:
	return stat("wall_max_hp")


func archer_damage() -> float:
	return stat("archer_damage")


func archer_interval() -> float:
	return stat("archer_interval")


func archer_crit_chance() -> float:
	return stat("archer_crit_chance")


func archer_crit_mult() -> float:
	return stat("archer_crit_mult")


func archer_pierce() -> float:
	return stat("archer_pierce")


func hero_level() -> int:
	return upgrade_level("hero")


func hero_max_hp() -> float:
	return stat("hero_max_hp")


func hero_damage() -> float:
	return stat("hero_damage")


func hero_interval() -> float:
	return stat("hero_interval")


func upgrade_level(id: String) -> int:
	return int(upgrades.get(id, 0))


func hero_level_of(id: String) -> int:
	return int(heroes.get(id, 0))


# --- Cost helpers (primary-currency compatible views; modules handle multi-currency) ---

func _scaled_cost(base_cost: Variant, growth: float, exponent: int) -> Dictionary:
	var out: Dictionary = {}
	var factor: float = pow(growth, float(maxi(exponent, 0)))
	if base_cost is Dictionary:
		for k in (base_cost as Dictionary).keys():
			out[String(k)] = int(round(float((base_cost as Dictionary)[k]) * factor))
	elif base_cost is int or base_cost is float:
		out[_primary_id()] = int(round(float(base_cost) * factor))
	return out


func upgrade_cost_dict(id: String) -> Dictionary:
	if db == null or not db.upgrades.has(id):
		return {}
	var d: Dictionary = db.upgrade_def(id)
	return _scaled_cost(d.get("base_cost", {}), float(d.get("growth", 1.0)), upgrade_level(id))


func hero_cost_dict(id: String) -> Dictionary:
	if db == null or not db.heroes.has(id):
		return {}
	var d: Dictionary = db.hero_def(id)
	var lvl: int = hero_level_of(id)
	if lvl <= 0:
		return _scaled_cost(d.get("recruit_cost", {}), 1.0, 0)
	return _scaled_cost(d.get("upgrade_base", {}), float(d.get("upgrade_growth", 1.0)), lvl - 1)


func upgrade_cost(id: String) -> int:
	return int(upgrade_cost_dict(id).get(_primary_id(), 0))


func hero_cost(id: String) -> int:
	return int(hero_cost_dict(id).get(_primary_id(), 0))


func can_buy_upgrade(id: String) -> bool:
	if db == null or not db.upgrades.has(id):
		return false
	return gold >= upgrade_cost(id)


func buy_upgrade(id: String) -> bool:
	if not can_buy_upgrade(id):
		return false
	var def: Dictionary = db.upgrade_def(id)
	var old_max: float = wall_max_hp()
	gold -= upgrade_cost(id)
	upgrades[id] = upgrade_level(id) + 1
	var hob: Variant = def.get("heal_on_buy", null)
	if hob is Dictionary:
		var hd: Dictionary = hob as Dictionary
		if String(hd.get("stat", "wall_max_hp")) == "wall_max_hp":
			var gained: float = maxf(0.0, wall_max_hp() - old_max)
			castle_hp = minf(wall_max_hp(), castle_hp + gained * float(hd.get("ratio", 1.0)))
	return true


func can_buy_hero(id: String) -> bool:
	if db == null or not db.heroes.has(id):
		return false
	return gold >= hero_cost(id)


func buy_hero(id: String) -> bool:
	if not can_buy_hero(id):
		return false
	gold -= hero_cost(id)
	heroes[id] = hero_level_of(id) + 1
	return true


func add_gold(amount: int) -> void:
	if amount <= 0:
		return
	var pid: String = _primary_id()
	currencies[pid] = balance(pid) + amount
	total_earned[pid] = int(total_earned.get(pid, 0)) + amount


func take_damage(amount: float) -> void:
	castle_hp = maxf(0.0, castle_hp - maxf(amount, 0.0))


func heal(amount: float) -> float:
	var before: float = castle_hp
	castle_hp = minf(wall_max_hp(), castle_hp + maxf(amount, 0.0))
	return castle_hp - before


# --- Serialization ---

func to_dict() -> Dictionary:
	return {
		"stage_id": stage_id,
		"wave": wave,
		"castle_hp": castle_hp,
		"currencies": currencies.duplicate(true),
		"total_earned": total_earned.duplicate(true),
		"upgrades": upgrades.duplicate(true),
		"heroes": heroes.duplicate(true),
		"garrison": garrison.duplicate(),
		"kills": kills,
		"relics": relics.duplicate(),
		"relic_offer": relic_offer.duplicate(),
		"flags": flags.duplicate(true),
		"fired_events": fired_events.duplicate(true),
		"seen_notices": seen_notices.duplicate(true),
		"run_time": run_time,
	}


static func from_dict(data: Dictionary, content_db: ContentDB = null) -> RunState:
	var rs := RunState.new(content_db)
	rs.stage_id = String(data.get("stage_id", rs.stage_id))
	if not rs.db.stages.has(rs.stage_id):
		rs.stage_id = rs.db.default_stage_id
	rs.wave = maxi(1, int(data.get("wave", 1)))
	rs.kills = maxi(0, int(data.get("kills", 0)))
	rs.run_time = maxf(0.0, float(data.get("run_time", 0.0)))

	var cur: Variant = data.get("currencies", null)
	if cur is Dictionary:
		for id in rs.db.currency_order:
			var v: int = maxi(0, int((cur as Dictionary).get(id, 0)))
			var cap: int = int(rs.db.currency_def(id).get("cap", 0))
			if cap > 0:
				v = mini(v, cap)
			rs.currencies[id] = v
	elif data.has("gold"):
		rs.currencies[rs._primary_id()] = maxi(0, int(data.get("gold", 0)))

	var te: Variant = data.get("total_earned", null)
	if te is Dictionary:
		for id in rs.db.currency_order:
			rs.total_earned[id] = maxi(0, int((te as Dictionary).get(id, 0)))
	elif te is int or te is float:
		rs.total_earned[rs._primary_id()] = maxi(0, int(te))

	var up: Variant = data.get("upgrades", {})
	if up is Dictionary:
		for id in rs.db.upgrade_order:
			rs.upgrades[id] = maxi(0, int((up as Dictionary).get(id, 0)))
	var hs: Variant = data.get("heroes", {})
	if hs is Dictionary:
		for id in rs.db.hero_order:
			rs.heroes[id] = maxi(0, int((hs as Dictionary).get(id, 0)))

	var rel: Variant = data.get("relics", {})
	if rel is Dictionary:
		for id in rs.db.relic_order:
			var n: int = maxi(0, int((rel as Dictionary).get(id, 0)))
			if n > 0:
				rs.relics[id] = n
	var offer: Variant = data.get("relic_offer", [])
	if offer is Array:
		for id in (offer as Array):
			if id is String and rs.db.relics.has(id):
				rs.relic_offer.append(id)

	# Garrison slots: explicit array in current saves; legacy saves place every recruited
	# hero on the first free slots so old runs keep their defenders on the wall.
	var n_slots: int = rs.db.wall_hero_spots.size()
	rs.garrison.clear()
	var gar: Variant = data.get("garrison", null)
	if gar is Array:
		var gar_arr: Array = gar as Array
		var seen: Dictionary = {}
		for i in n_slots:
			var hid: String = ""
			if i < gar_arr.size() and gar_arr[i] is String:
				hid = String(gar_arr[i])
			if hid != "" and (not rs.db.heroes.has(hid) or rs.hero_level_of(hid) <= 0 or seen.has(hid)):
				hid = ""
			if hid != "":
				seen[hid] = true
			rs.garrison.append(hid)
	else:
		for _i in n_slots:
			rs.garrison.append("")
		var cursor: int = 0
		for id in rs.db.hero_order:
			if rs.hero_level_of(id) > 0 and cursor < n_slots:
				rs.garrison[cursor] = id
				cursor += 1

	rs.flags = _sanitize_dict(data.get("flags", {}))
	rs.fired_events = _sanitize_dict(data.get("fired_events", {}))
	rs.seen_notices = _sanitize_dict(data.get("seen_notices", {}))

	var hp_value: float = float(data.get("castle_hp", rs.wall_max_hp()))
	rs.castle_hp = clampf(hp_value, 1.0, rs.wall_max_hp())
	return rs


static func _sanitize_dict(v: Variant) -> Dictionary:
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	return {}
