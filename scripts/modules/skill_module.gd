class_name SkillModule
extends RefCounted
## Active stratagems (计策) defined in content/skills.json.
## Each skill owns its cooldown, unlock rule, optional cost and declarative action list.

var db: ContentDB
var currencies: CurrencyModule


func _init(content_db: ContentDB, currency_module: CurrencyModule) -> void:
	db = content_db
	currencies = currency_module


func order() -> Array[String]:
	return db.skill_order


func has(id: String) -> bool:
	return db.skills.has(id)


func def(id: String) -> Dictionary:
	return db.skill_def(id)


func name_of(id: String) -> String:
	return String(db.skill_def(id).get("name", id))


func cooldown(id: String) -> float:
	return float(db.skill_def(id).get("cooldown", 1.0))


func accent(id: String) -> Color:
	return db.color_of(String(db.skill_def(id).get("accent", "#f0cf7a")), Palette.GOLD)


func is_unlocked(state: RunState, id: String) -> bool:
	if not db.skills.has(id):
		return false
	return db.unlock_ok(db.skill_def(id).get("unlock", {}), state)


func unlock_label(id: String) -> String:
	return db.unlock_label(db.skill_def(id).get("unlock", {}))


func unlock_wave(id: String) -> int:
	var u: Variant = db.skill_def(id).get("unlock", {})
	if u is Dictionary:
		return int((u as Dictionary).get("wave", 0))
	return 0


## Per-currency cost dictionary ({} when the skill is free).
func cost(state: RunState, id: String) -> Dictionary:
	return currencies.normalize(db.skill_def(id).get("cost", {}))


func can_afford(state: RunState, id: String) -> bool:
	return currencies.can_afford(state, cost(state, id))


func actions(id: String) -> Array:
	var acts: Variant = db.skill_def(id).get("actions", [])
	if acts is Array:
		return acts as Array
	return []


func keys_of(id: String) -> Array[String]:
	var out: Array[String] = []
	var d: Dictionary = db.skill_def(id)
	for field in ["key", "alt_key"]:
		var s: String = String(d.get(field, ""))
		if s != "":
			out.append(s)
	return out


## Returns the skill id whose key or alt_key matches the given key name ("" if none).
func id_for_key(key_name: String) -> String:
	var k: String = key_name.to_upper()
	for id in db.skill_order:
		for s in keys_of(id):
			if s.to_upper() == k:
				return id
	return ""
