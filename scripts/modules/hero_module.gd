class_name HeroModule
extends RefCounted
## Wall heroes (张飞 / 赵云 / ...) defined in content/heroes.json.
## Each hero carries its own ability: {"cooldown", "requires_hit", "actions": [declarative ops]}.

var db: ContentDB
var currencies: CurrencyModule
## Optional garrison service: newly recruited heroes take the first free wall slot.
var castle: CastleModule = null


func _init(content_db: ContentDB, currency_module: CurrencyModule) -> void:
	db = content_db
	currencies = currency_module


func order() -> Array[String]:
	return db.hero_order


func has(id: String) -> bool:
	return db.heroes.has(id)


func def(id: String) -> Dictionary:
	return db.hero_def(id)


func level(state: RunState, id: String) -> int:
	return state.hero_level_of(id)


func is_recruited(state: RunState, id: String) -> bool:
	return state.hero_level_of(id) > 0


func max_level(id: String) -> int:
	return int(db.hero_def(id).get("max_level", 0))


func is_unlocked(state: RunState, id: String) -> bool:
	return db.unlock_ok(db.hero_def(id).get("unlock", {}), state)


func unlock_text(id: String) -> String:
	return db.unlock_label(db.hero_def(id).get("unlock", {}))


## Recruit cost at level 0, upgrade cost at level >= 1 (per-currency dictionary).
func cost(state: RunState, id: String) -> Dictionary:
	var d: Dictionary = db.hero_def(id)
	if d.is_empty():
		return {}
	var lvl: int = state.hero_level_of(id)
	var base: Dictionary
	var growth: float = 1.0
	var exponent: int = 0
	if lvl <= 0:
		base = currencies.normalize(d.get("recruit_cost", {}))
	else:
		base = currencies.normalize(d.get("upgrade_base", {}))
		growth = float(d.get("upgrade_growth", 1.0))
		exponent = lvl - 1
	var out: Dictionary = {}
	for cid in base.keys():
		out[String(cid)] = int(round(float(base[cid]) * pow(growth, float(exponent))))
	return out


func can_buy(state: RunState, id: String) -> bool:
	if not db.heroes.has(id):
		return false
	if not is_unlocked(state, id):
		return false
	var ml: int = max_level(id)
	if ml > 0 and state.hero_level_of(id) >= ml:
		return false
	return currencies.can_afford(state, cost(state, id))


## Attempts to recruit (level 0 -> 1) or upgrade. Returns {ok, recruited, level, cost}.
func buy(state: RunState, id: String) -> Dictionary:
	var paid: Dictionary = cost(state, id)
	if not can_buy(state, id):
		return {"ok": false, "recruited": false, "level": state.hero_level_of(id), "cost": paid}
	var was: int = state.hero_level_of(id)
	currencies.spend(state, paid, "hero:" + id)
	state.heroes[id] = was + 1
	if was == 0 and castle != null:
		castle.assign(state, id)
	return {"ok": true, "recruited": was == 0, "level": was + 1, "cost": paid}


func ability_def(id: String) -> Dictionary:
	var ab: Variant = db.hero_def(id).get("ability", {})
	if ab is Dictionary:
		return ab as Dictionary
	return {}


func cooldown(id: String) -> float:
	return float(ability_def(id).get("cooldown", 1.0))


func requires_hit(id: String) -> bool:
	return bool(ability_def(id).get("requires_hit", false))


func actions(id: String) -> Array:
	var acts: Variant = ability_def(id).get("actions", [])
	if acts is Array:
		return acts as Array
	return []


func unlocked_ids(state: RunState) -> Array[String]:
	var out: Array[String] = []
	for id in db.hero_order:
		if is_unlocked(state, id):
			out.append(id)
	return out
