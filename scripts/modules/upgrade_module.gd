class_name UpgradeModule
extends RefCounted
## Upgrade tracks (强弓 / 连弩 / 破甲 / 城防 / 主将 ...) defined in content/upgrades.json.
## Effects are declarative: {"stat": "...", "add_per_level": x, "mul_per_level": f, "cap": c}.

var db: ContentDB
var currencies: CurrencyModule


func _init(content_db: ContentDB, currency_module: CurrencyModule) -> void:
	db = content_db
	currencies = currency_module


func order() -> Array[String]:
	return db.upgrade_order


func has(id: String) -> bool:
	return db.upgrades.has(id)


func def(id: String) -> Dictionary:
	return db.upgrade_def(id)


func level(state: RunState, id: String) -> int:
	return state.upgrade_level(id)


func max_level(id: String) -> int:
	return int(db.upgrade_def(id).get("max_level", 0))


func is_unlocked(state: RunState, id: String) -> bool:
	return db.unlock_ok(db.upgrade_def(id).get("unlock", {}), state)


func unlock_text(id: String) -> String:
	return db.unlock_label(db.upgrade_def(id).get("unlock", {}))


func cost(state: RunState, id: String) -> Dictionary:
	var d: Dictionary = db.upgrade_def(id)
	if d.is_empty():
		return {}
	var lvl: int = state.upgrade_level(id)
	var growth: float = float(d.get("growth", 1.0))
	var base: Dictionary = currencies.normalize(d.get("base_cost", {}))
	var out: Dictionary = {}
	for cid in base.keys():
		out[String(cid)] = int(round(float(base[cid]) * pow(growth, float(lvl))))
	return out


func can_buy(state: RunState, id: String) -> bool:
	if not db.upgrades.has(id):
		return false
	if not is_unlocked(state, id):
		return false
	var ml: int = max_level(id)
	if ml > 0 and state.upgrade_level(id) >= ml:
		return false
	return currencies.can_afford(state, cost(state, id))


## Attempts to buy one level.
## Returns {ok, cost, level, wall_healed, hero_max_gained}.
func buy(state: RunState, id: String) -> Dictionary:
	var paid: Dictionary = cost(state, id)
	if not can_buy(state, id):
		return {"ok": false, "cost": paid, "level": state.upgrade_level(id), "wall_healed": 0.0, "hero_max_gained": 0.0}
	var d: Dictionary = db.upgrade_def(id)
	currencies.spend(state, paid, "upgrade:" + id)
	var old_max: float = state.wall_max_hp()
	var old_hero_max: float = state.hero_max_hp()
	state.upgrades[id] = state.upgrade_level(id) + 1
	var wall_healed: float = 0.0
	var hob: Variant = d.get("heal_on_buy", null)
	if hob is Dictionary:
		var hd: Dictionary = hob as Dictionary
		if String(hd.get("stat", "wall_max_hp")) == "wall_max_hp":
			var gained: float = maxf(0.0, state.wall_max_hp() - old_max)
			wall_healed = state.heal(gained * float(hd.get("ratio", 1.0)))
	var hero_max_gained: float = maxf(0.0, state.hero_max_hp() - old_hero_max)
	return {"ok": true, "cost": paid, "level": state.upgrade_level(id), "wall_healed": wall_healed, "hero_max_gained": hero_max_gained}


func stats(state: RunState) -> Dictionary:
	return db.compute_stats(state.upgrades, state.relics)
