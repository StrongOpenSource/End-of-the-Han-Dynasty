class_name CastleModule
extends RefCounted
## 主城将位管理：把已招募的武将安排到城墙上预设的将位（slot）上。
##
## state.garrison 是一个与 ContentDB.wall_hero_spots 等长的数组：下标即将位编号，
## 值为武将 id，空字符串表示该将位空缺。已招募但不在 garrison 中的武将属于「后备」。
## 上阵武将的 aura（被动光环）由本模块汇总后交给战斗运行时使用。

const ROLE_LABELS: Dictionary = {
	"attack": "攻击",
	"buff": "增益",
	"summon": "召唤",
	"support": "辅助",
}

var db: ContentDB


func _init(content_db: ContentDB) -> void:
	db = content_db


# =====================================================================
# Slots
# =====================================================================

func slot_count() -> int:
	return db.wall_hero_spots.size() if db != null else 0


func slot_pos(slot: int) -> Vector2:
	if db == null or slot < 0 or slot >= db.wall_hero_spots.size():
		return Vector2.ZERO
	return db.wall_hero_spots[slot]


## Normalises state.garrison to slot_count entries and clears invalid / duplicate entries.
func sync(state: RunState) -> void:
	if state == null or db == null:
		return
	var n: int = slot_count()
	var out: Array = []
	var seen: Dictionary = {}
	for i in n:
		var hid: String = ""
		if i < state.garrison.size():
			var raw: Variant = state.garrison[i]
			if raw is String:
				hid = String(raw)
		if hid != "":
			if not db.heroes.has(hid) or state.hero_level_of(hid) <= 0 or seen.has(hid):
				hid = ""
			else:
				seen[hid] = true
		out.append(hid)
	state.garrison = out


func hero_at(state: RunState, slot: int) -> String:
	sync(state)
	if slot < 0 or slot >= state.garrison.size():
		return ""
	return String(state.garrison[slot])


func slot_of(state: RunState, hero_id: String) -> int:
	sync(state)
	return state.garrison.find(hero_id)


func is_garrisoned(state: RunState, hero_id: String) -> bool:
	return slot_of(state, hero_id) >= 0


func garrisoned_ids(state: RunState) -> Array[String]:
	sync(state)
	var out: Array[String] = []
	for raw in state.garrison:
		var hid: String = String(raw)
		if hid != "":
			out.append(hid)
	return out


## Recruited heroes that are currently resting off the wall.
func reserve_ids(state: RunState) -> Array[String]:
	sync(state)
	var out: Array[String] = []
	for id in db.hero_order:
		if state.hero_level_of(id) > 0 and not state.garrison.has(id):
			out.append(id)
	return out


func first_empty_slot(state: RunState) -> int:
	sync(state)
	for i in state.garrison.size():
		if String(state.garrison[i]) == "":
			return i
	return -1


## Places hero_id at slot (-1 = first empty). If the slot is occupied the occupant moves to the
## hero's previous slot, or becomes a reserve when the hero had no slot.
func assign(state: RunState, hero_id: String, slot: int = -1) -> bool:
	if state == null or db == null or not db.heroes.has(hero_id):
		return false
	if state.hero_level_of(hero_id) <= 0:
		return false
	sync(state)
	var n: int = state.garrison.size()
	if n <= 0:
		return false
	var current: int = state.garrison.find(hero_id)
	var target: int = slot
	if target < 0:
		# Already on the wall: nothing to move.
		if current >= 0:
			return true
		target = first_empty_slot(state)
	if target < 0 or target >= n:
		return false
	if current == target:
		return true
	var occupant: String = String(state.garrison[target])
	if current >= 0:
		state.garrison[current] = occupant
	state.garrison[target] = hero_id
	return true


func unassign(state: RunState, hero_id: String) -> bool:
	sync(state)
	var idx: int = state.garrison.find(hero_id)
	if idx < 0:
		return false
	state.garrison[idx] = ""
	return true


func swap(state: RunState, slot_a: int, slot_b: int) -> bool:
	sync(state)
	if slot_a < 0 or slot_b < 0 or slot_a == slot_b:
		return false
	if slot_a >= state.garrison.size() or slot_b >= state.garrison.size():
		return false
	var a: Variant = state.garrison[slot_a]
	state.garrison[slot_a] = state.garrison[slot_b]
	state.garrison[slot_b] = a
	return true


## Fills empty slots with recruited heroes that are not on the wall yet (in hero_order).
func auto_garrison(state: RunState) -> void:
	if state == null or db == null:
		return
	sync(state)
	for id in db.hero_order:
		if state.hero_level_of(id) <= 0 or state.garrison.has(id):
			continue
		var slot: int = first_empty_slot(state)
		if slot < 0:
			break
		state.garrison[slot] = id


# =====================================================================
# Roles + passive auras
# =====================================================================

func role_of(hero_id: String) -> String:
	if db == null:
		return "attack"
	return String(db.hero_def(hero_id).get("role", "attack"))


func role_label(hero_id: String) -> String:
	return String(ROLE_LABELS.get(role_of(hero_id), "攻击"))


## Sums the passive auras of garrisoned heroes.
## Returns {stat: {"add": float, "mul": float, "min": float, "max": float}}.
func aura_stats(state: RunState) -> Dictionary:
	var out: Dictionary = {}
	if state == null or db == null:
		return out
	sync(state)
	for raw in state.garrison:
		var hid: String = String(raw)
		if hid == "" or not db.heroes.has(hid):
			continue
		var extra: float = float(maxi(1, state.hero_level_of(hid)) - 1)
		var aura: Variant = db.hero_def(hid).get("aura", null)
		if not (aura is Array):
			continue
		for item in (aura as Array):
			if not (item is Dictionary):
				continue
			var a: Dictionary = item as Dictionary
			var stat: String = String(a.get("stat", ""))
			if stat == "":
				continue
			var agg: Dictionary = out.get(stat, {"add": 0.0, "mul": 1.0, "min": -INF, "max": INF})
			var add_v: float = float(a.get("add", 0.0)) + float(a.get("add_per_level", 0.0)) * extra
			var mul_v: float = float(a.get("mul", 1.0)) + float(a.get("mul_per_level", 0.0)) * extra
			agg["add"] = float(agg["add"]) + add_v
			agg["mul"] = float(agg["mul"]) * mul_v
			if a.has("min"):
				agg["min"] = maxf(float(agg["min"]), float(a["min"]))
			if a.has("max"):
				agg["max"] = minf(float(agg["max"]), float(a["max"]))
			out[stat] = agg
	return out


## Applies the garrison's auras to a base stat value: (base + add) * mul, clamped to min/max.
func aura_value(state: RunState, stat_name: String, base_value: float) -> float:
	var auras: Dictionary = aura_stats(state)
	if not auras.has(stat_name):
		return base_value
	var agg: Dictionary = auras[stat_name]
	var v: float = (base_value + float(agg["add"])) * float(agg["mul"])
	return clampf(v, float(agg["min"]), float(agg["max"]))
