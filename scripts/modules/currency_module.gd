class_name CurrencyModule
extends RefCounted
## Currency service: balances, caps, costs, affordability, grants and formatting.
## Currencies are defined in content/currencies.json (a mod can add more, e.g. 军功).

var db: ContentDB


func _init(content_db: ContentDB) -> void:
	db = content_db


func primary_id() -> String:
	return db.primary_currency_id


func order() -> Array[String]:
	return db.currency_order


func def(id: String) -> Dictionary:
	return db.currency_def(id)


func has(id: String) -> bool:
	return db.currencies.has(id)


func name_of(id: String) -> String:
	return String(db.currency_def(id).get("name", id))


func glyph_of(id: String) -> String:
	return String(db.currency_def(id).get("glyph", ""))


func color_of(id: String) -> Color:
	return db.color_of(String(db.currency_def(id).get("color", "#f0cf7a")), Palette.GOLD)


func start_amount(id: String) -> int:
	return int(db.currency_def(id).get("start", 0))


func cap_of(id: String) -> int:
	return int(db.currency_def(id).get("cap", 0))


func balance(state: RunState, id: String) -> int:
	return state.balance(id)


## Normalizes a cost / reward spec into {currency_id: amount}.
## A plain number means "amount of the primary currency".
func normalize(cost: Variant) -> Dictionary:
	var out: Dictionary = {}
	if cost is Dictionary:
		for k in (cost as Dictionary).keys():
			var v: int = int(round(float((cost as Dictionary)[k])))
			if v > 0:
				out[String(k)] = v
	elif cost is int or cost is float:
		var v2: int = int(round(float(cost)))
		if v2 > 0:
			out[primary_id()] = v2
	return out


func can_afford(state: RunState, cost: Variant) -> bool:
	var need: Dictionary = normalize(cost)
	for cid in need.keys():
		if state.balance(String(cid)) < int(need[cid]):
			return false
	return true


func spend(state: RunState, cost: Variant, _reason: String = "") -> bool:
	var need: Dictionary = normalize(cost)
	if not can_afford(state, cost):
		return false
	for cid in need.keys():
		var key: String = String(cid)
		state.currencies[key] = state.balance(key) - int(need[cid])
	return true


## Adds up to `amount` of currency `id`, respecting the currency cap and tracking total_earned.
## Returns how much was actually added.
func grant(state: RunState, id: String, amount: int, _reason: String = "") -> int:
	if not db.currencies.has(id) or amount <= 0:
		return 0
	var cur: int = state.balance(id)
	var cap: int = cap_of(id)
	var target: int = cur + amount
	if cap > 0:
		target = mini(target, cap)
	var added: int = maxi(0, target - cur)
	if added <= 0:
		return 0
	state.currencies[id] = target
	state.total_earned[id] = int(state.total_earned.get(id, 0)) + added
	return added


func grant_all(state: RunState, rewards: Variant, reason: String = "") -> Dictionary:
	var out: Dictionary = {}
	var amounts: Dictionary = normalize(rewards)
	for cid in amounts.keys():
		var added: int = grant(state, String(cid), int(amounts[cid]), reason)
		if added > 0:
			out[String(cid)] = added
	return out


func format_amount(id: String, amount: int) -> String:
	return "%d %s" % [amount, name_of(id)]


func format_cost(cost: Variant) -> String:
	var amounts: Dictionary = normalize(cost)
	if amounts.is_empty():
		return "免费"
	var parts: Array[String] = []
	for cid in amounts.keys():
		parts.append(format_amount(String(cid), int(amounts[cid])))
	return " + ".join(parts)


func format_amounts(amounts: Variant) -> String:
	var norm: Dictionary = normalize(amounts)
	var parts: Array[String] = []
	for cid in norm.keys():
		parts.append("+%s" % format_amount(String(cid), int(norm[cid])))
	return " · ".join(parts)


func is_primary_only(cost: Variant) -> bool:
	var amounts: Dictionary = normalize(cost)
	for cid in amounts.keys():
		if String(cid) != primary_id():
			return false
	return true


func shortage_message(cost: Variant) -> String:
	var amounts: Dictionary = normalize(cost)
	if amounts.is_empty():
		return "资源不足"
	if is_primary_only(cost):
		if primary_id() == "gold":
			return "铜钱不足"
		return "%s不足" % name_of(primary_id())
	return "资源不足（需 %s）" % format_cost(cost)
