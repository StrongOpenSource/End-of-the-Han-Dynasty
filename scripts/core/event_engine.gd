class_name EventEngine
extends RefCounted
## Data-driven event rules: trigger + conditions + actions.
##
## Rules live in content/events.json (and mods). main.gd emits gameplay triggers such as
## wave_start / boss_killed / wall_damaged; rules may be one-shot ("once": true, persisted in
## RunState.fired_events), throttled ("cooldown": seconds) or periodic ("trigger": "interval").
## Conditions support wave ranges, flags, currency, wall HP ratio, kills, run time, upgrade /
## hero levels, payload fields and weighted chance. Actions are declarative ops executed by
## ActionRunner (grant currency, show notice, banners, heal, spawn, set flag, fire event...).

const KNOWN_TRIGGERS: Array[String] = [
	"game_start", "wave_start", "wave_cleared", "enemy_killed", "boss_killed",
	"hero_down", "hero_revived", "skill_cast", "upgrade_bought", "hero_bought",
	"wall_damaged", "early_call", "game_over", "currency_changed", "flag_set", "interval",
]
const KNOWN_CONDITIONS: Array[String] = [
	"wave", "flag", "currency", "wall_ratio", "kills", "run_time",
	"upgrade_level", "hero_level", "chance", "payload", "stage",
]
const MAX_DEPTH := 4

var db: ContentDB = null
var state: RunState = null
var rng := RandomNumberGenerator.new()
var _handler: Callable
var _cooldowns: Dictionary = {}
var _interval: Dictionary = {}
var _depth: int = 0


func _init(content_db: ContentDB, action_handler: Callable) -> void:
	db = content_db
	_handler = action_handler
	rng.randomize()


func bind(new_state: RunState) -> void:
	state = new_state
	_cooldowns.clear()
	_interval.clear()
	_depth = 0
	for id in db.event_order:
		var ev: Dictionary = db.event_def(id)
		if String(ev.get("trigger", "")) == "interval":
			_interval[id] = maxf(0.1, float(ev.get("every", 30.0)))


## Fires every rule listening to `trigger` whose conditions pass. Returns how many rules fired.
func emit(trigger: String, payload: Dictionary = {}) -> int:
	if state == null:
		return 0
	var fired: int = 0
	for id in db.event_order:
		var ev: Dictionary = db.event_def(id)
		if not bool(ev.get("enabled", true)):
			continue
		if String(ev.get("trigger", "")) != trigger:
			continue
		if _try_fire(id, ev, payload):
			fired += 1
	return fired


## Directly fires one rule by id (used by the fire_event action).
func fire(id: String, payload: Dictionary = {}) -> bool:
	if state == null:
		return false
	var ev: Dictionary = db.event_def(id)
	if ev.is_empty() or not bool(ev.get("enabled", true)):
		return false
	return _try_fire(id, ev, payload)


## Advances cooldowns and periodic ("interval") rules by simulation time.
func tick(dt: float) -> void:
	if state == null:
		return
	for id in _cooldowns.keys():
		if float(_cooldowns[id]) > 0.0:
			_cooldowns[id] = maxf(0.0, float(_cooldowns[id]) - dt)
	for id in _interval.keys():
		_interval[id] = float(_interval[id]) - dt
		if float(_interval[id]) <= 0.0:
			var ev: Dictionary = db.event_def(id)
			if ev.is_empty() or not bool(ev.get("enabled", true)):
				continue
			_interval[id] = maxf(0.1, float(ev.get("every", 30.0)))
			_try_fire(id, ev, {"interval": true})


func cooldown_left(id: String) -> float:
	return float(_cooldowns.get(id, 0.0))


func _try_fire(id: String, ev: Dictionary, payload: Dictionary) -> bool:
	if bool(ev.get("once", false)) and state.fired_events.has(id):
		return false
	if float(_cooldowns.get(id, 0.0)) > 0.0:
		return false
	if not check_conditions(ev.get("conditions", []), payload):
		return false
	if _depth >= MAX_DEPTH:
		return false
	if bool(ev.get("once", false)):
		state.fired_events[id] = true
	var cd: float = float(ev.get("cooldown", 0.0))
	if cd > 0.0:
		_cooldowns[id] = cd
	var ctx: Dictionary = {"event_id": id, "trigger": String(ev.get("trigger", "")), "payload": payload}
	for k in payload.keys():
		ctx[k] = payload[k]
	_depth += 1
	if _handler.is_valid():
		_handler.call(ev.get("actions", []), ctx)
	_depth -= 1
	return true


# =====================================================================
# Conditions
# =====================================================================

func check_conditions(conds: Variant, payload: Dictionary = {}) -> bool:
	if conds == null:
		return true
	if conds is Dictionary:
		return _check_one(conds as Dictionary, payload)
	if not (conds is Array):
		return true
	for raw in (conds as Array):
		if raw is Dictionary and not _check_one(raw as Dictionary, payload):
			return false
	return true


func _check_one(c: Dictionary, payload: Dictionary) -> bool:
	var ok: bool = _eval_condition(c, payload)
	if bool(c.get("negate", false)):
		ok = not ok
	return ok


func _eval_condition(c: Dictionary, payload: Dictionary) -> bool:
	if state == null:
		return false
	match String(c.get("type", "")):
		"wave":
			var w: int = int(payload.get("wave", state.wave))
			return _cmp(float(w), c)
		"flag":
			var key: String = String(c.get("key", ""))
			var expected: Variant = c.get("value", true)
			var cur: Variant = state.flags.get(key, false)
			if expected is bool:
				return bool(cur) == bool(expected)
			return str(cur) == str(expected)
		"currency":
			var cid: String = String(c.get("id", db.primary_currency_id))
			return _cmp(float(state.balance(cid)), c)
		"wall_ratio":
			var ratio: float = state.castle_hp / maxf(state.wall_max_hp(), 0.001)
			if c.has("below") and ratio >= float(c["below"]):
				return false
			if c.has("above") and ratio <= float(c["above"]):
				return false
			return _cmp(ratio, c)
		"kills":
			return _cmp(float(state.kills), c)
		"run_time":
			return _cmp(state.run_time, c)
		"upgrade_level":
			return _cmp(float(state.upgrade_level(String(c.get("id", "")))), c)
		"hero_level":
			var hid: String = String(c.get("id", ""))
			var lv: float = 0.0
			if hid == "" or hid == "main":
				lv = float(state.upgrade_level("hero"))
			else:
				lv = float(state.hero_level_of(hid))
			return _cmp(lv, c)
		"chance":
			return rng.randf() < float(c.get("p", 0.0))
		"payload":
			return _eval_payload(c, payload)
		"stage":
			return String(state.stage_id) == String(c.get("id", c.get("eq", "")))
	return false


func _eval_payload(c: Dictionary, payload: Dictionary) -> bool:
	var key: String = String(c.get("key", ""))
	var pv: Variant = payload.get(key, null)
	if c.has("eq"):
		var ev: Variant = c["eq"]
		if ev is bool:
			return _truthy(pv) == bool(ev)
		if ev is String or pv is String:
			return str(pv) == str(ev)
		if pv == null:
			return false
		return absf(float(pv) - float(ev)) < 0.0001
	if c.has("ne"):
		return not _eval_payload({"key": key, "eq": c["ne"]}, payload)
	if c.has("in"):
		var allowed: Variant = c["in"]
		if allowed is Array:
			return (allowed as Array).has(pv)
		return false
	if c.has("truthy"):
		return _truthy(pv) == bool(c["truthy"])
	return pv != null


## Null-safe boolean coercion (GDScript's bool(null) raises an error).
func _truthy(v: Variant) -> bool:
	if v == null:
		return false
	if v is bool:
		return v
	if v is int or v is float:
		return float(v) != 0.0
	if v is String:
		return String(v) != ""
	return true


func _cmp(actual: float, c: Dictionary) -> bool:
	if c.has("eq") and absf(actual - float(c["eq"])) > 0.0001:
		return false
	if c.has("ne") and absf(actual - float(c["ne"])) <= 0.0001:
		return false
	if c.has("gte") and actual < float(c["gte"]) - 0.0001:
		return false
	if c.has("gt") and actual <= float(c["gt"]) + 0.0001:
		return false
	if c.has("lte") and actual > float(c["lte"]) + 0.0001:
		return false
	if c.has("lt") and actual >= float(c["lt"]) - 0.0001:
		return false
	return true
