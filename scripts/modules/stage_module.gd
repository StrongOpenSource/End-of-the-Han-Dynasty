class_name StageModule
extends RefCounted
## Stages and their wave rules, defined in content/levels.json (defaults are deep-merged
## into every stage at load time). The wave-composition algorithm mirrors tools/gen_wave_spec.py
## so the tower-defense curve check always describes what the game actually spawns.

var db: ContentDB
var enemies: EnemyModule


func _init(content_db: ContentDB, enemy_module: EnemyModule) -> void:
	db = content_db
	enemies = enemy_module


func order() -> Array[String]:
	return db.stage_order


func has(id: String) -> bool:
	return db.stages.has(id)


func default_stage_id() -> String:
	return db.default_stage_id


func def(stage_id: String = "") -> Dictionary:
	var sid: String = stage_id if stage_id != "" else db.default_stage_id
	return db.stage_def(sid)


func display_name(stage_id: String = "") -> String:
	return String(def(stage_id).get("name", stage_id))


func waves_total(stage_id: String = "") -> int:
	return maxi(1, int(def(stage_id).get("waves", 30)))


func is_endless(stage_id: String = "") -> bool:
	return bool(def(stage_id).get("endless", true))


func prep_first(stage_id: String = "") -> float:
	return float(def(stage_id).get("prep_first", 3.0))


func prep_time(stage_id: String = "") -> float:
	return float(def(stage_id).get("prep", 4.0))


func scaling(stage_id: String = "") -> Dictionary:
	var s: Variant = def(stage_id).get("scaling", {})
	if s is Dictionary:
		return s as Dictionary
	return {}


func boss_every(stage_id: String = "") -> int:
	return maxi(0, int(def(stage_id).get("boss_every", 10)))


func wave_is_boss(stage_id: String, wave: int) -> bool:
	var every: int = boss_every(stage_id)
	return every > 0 and wave > 0 and wave % every == 0


func boss_list(stage_id: String = "") -> Array:
	var raw: Variant = def(stage_id).get("bosses", [])
	if raw is Array:
		return raw as Array
	return []


func boss_for_wave(stage_id: String, wave: int) -> String:
	if not wave_is_boss(stage_id, wave):
		return ""
	var bosses: Array = boss_list(stage_id)
	if bosses.is_empty():
		return ""
	var every: int = boss_every(stage_id)
	var index: int = (int(wave / float(every)) - 1) % bosses.size()
	return String(bosses[index])


func clear_bonus_currency(stage_id: String = "") -> String:
	var cb: Variant = def(stage_id).get("clear_bonus", {})
	if cb is Dictionary:
		return String((cb as Dictionary).get("currency", db.primary_currency_id))
	return db.primary_currency_id


func wave_clear_bonus(stage_id: String, wave: int) -> int:
	var cb: Variant = def(stage_id).get("clear_bonus", {})
	if cb is Dictionary:
		var d: Dictionary = cb as Dictionary
		return int(round(float(d.get("base", 25.0)) + float(d.get("per_wave", 8.0)) * float(wave)))
	return 25 + 8 * wave


func hp_mult(stage_id: String, wave: int) -> float:
	return pow(float(scaling(stage_id).get("hp", 1.168)), float(wave - 1))


func bounty_mult(stage_id: String, wave: int) -> float:
	return pow(float(scaling(stage_id).get("bounty", 1.10)), float(wave - 1))


func dmg_mult(stage_id: String, wave: int) -> float:
	return pow(float(scaling(stage_id).get("dmg", 1.075)), float(wave - 1))


func wall_dmg_mult(stage_id: String, wave: int) -> float:
	return pow(float(scaling(stage_id).get("wall_dmg", 1.04)), float(wave - 1))


## Returns [{"type": String, "count": int}] for a wave (normal enemies in pool order, boss last).
func wave_composition(stage_id: String, wave: int) -> Array[Dictionary]:
	var st: Dictionary = def(stage_id)
	var is_boss_wave: bool = wave_is_boss(stage_id, wave)
	var total: int = 0
	if is_boss_wave:
		var bwc: Variant = st.get("boss_wave_count", {})
		if bwc is Dictionary:
			total = int(float((bwc as Dictionary).get("base", 8.0)) + float((bwc as Dictionary).get("per_wave", 0.5)) * float(wave))
		else:
			total = 8 + int(wave / 2.0)
	else:
		var nwc: Variant = st.get("normal_wave_count", {})
		if nwc is Dictionary:
			total = int(float((nwc as Dictionary).get("base", 7.0)) + float((nwc as Dictionary).get("per_wave", 1.1)) * float(wave))
		else:
			total = 7 + int(wave * 1.1)
		total = mini(total, maxi(1, int(st.get("wave_enemy_cap", 36))))
	total = maxi(total, 1)

	var pool: Array[Dictionary] = []
	var raw_pool: Variant = st.get("pool", [])
	if raw_pool is Array:
		for raw in (raw_pool as Array):
			if raw is Dictionary:
				pool.append(raw as Dictionary)
	var active: Array[Dictionary] = []
	var weight_sum: float = 0.0
	for entry in pool:
		if wave >= int(entry.get("unlock", 1)):
			active.append(entry)
			weight_sum += maxf(float(entry.get("weight", 1.0)), 0.0)
	if active.is_empty():
		return []

	var counts: Dictionary = {}
	var used: int = 0
	for entry in active:
		var tid: String = String(entry.get("type", ""))
		var w: float = maxf(float(entry.get("weight", 1.0)), 0.0)
		var c: int = int(floor(float(total) * w / maxf(weight_sum, 0.0001)))
		counts[tid] = int(counts.get(tid, 0)) + c
		used += c
	var first_tid: String = String(active[0].get("type", ""))
	counts[first_tid] = int(counts.get(first_tid, 0)) + (total - used)
	# A newly introduced type always shows up at least once on its unlock wave.
	for entry in pool:
		var tid2: String = String(entry.get("type", ""))
		var unlock2: int = int(entry.get("unlock", 1))
		if wave == unlock2 and int(counts.get(tid2, 0)) == 0:
			counts[first_tid] = int(counts.get(first_tid, 1)) - 1
			counts[tid2] = 1

	var result: Array[Dictionary] = []
	for entry in pool:
		var tid3: String = String(entry.get("type", ""))
		var c3: int = int(counts.get(tid3, 0))
		if c3 > 0:
			result.append({"type": tid3, "count": c3})
	if is_boss_wave:
		var bid: String = boss_for_wave(stage_id, wave)
		if bid != "":
			result.append({"type": bid, "count": 1})
	return result


func wave_preview_text(stage_id: String, wave: int) -> String:
	var parts: Array[String] = []
	for group in wave_composition(stage_id, wave):
		var tid: String = String(group["type"])
		var count: int = int(group["count"])
		var d: Dictionary = db.enemy_def(tid)
		var nm: String = String(d.get("name", tid))
		if bool(d.get("boss", false)):
			parts.append("【%s】" % nm)
		else:
			parts.append("%s×%d" % [nm, count])
	return " · ".join(parts)


func wave_total_enemies(stage_id: String, wave: int) -> int:
	var total: int = 0
	for group in wave_composition(stage_id, wave):
		total += int(group["count"])
	return total


## Ordered list of {"t": seconds from wave start, "type": String}.
func spawn_schedule(stage_id: String, wave: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var t: float = 0.0
	for group in wave_composition(stage_id, wave):
		var tid: String = String(group["type"])
		var count: int = int(group["count"])
		var d: Dictionary = db.enemy_def(tid)
		var spacing: float = float(d.get("spacing", 0.9))
		for _i in count:
			events.append({"t": t, "type": tid})
			t += spacing
	return events


func enemy_scaled_stats(stage_id: String, type_id: String, wave: int) -> Dictionary:
	return enemies.scaled_stats(type_id, wave, scaling(stage_id))
