class_name RelicModule
extends RefCounted
## 宝物 (content/relics.json): after each boss wave the player picks one of three permanent
## bonuses. A relic's "effects" use the same declarative format as upgrade effects and stack
## per copy owned. The pending offer lives in RunState so quitting mid-choice loses nothing.

const OFFER_SIZE := 3

var db: ContentDB


func _init(content_db: ContentDB) -> void:
	db = content_db


func def(id: String) -> Dictionary:
	return db.relic_def(id)


func stacks(state: RunState, id: String) -> int:
	return int(state.relics.get(id, 0))


func available(state: RunState) -> Array[String]:
	var out: Array[String] = []
	for id in db.relic_order:
		var cap: int = int(db.relic_def(id).get("max_stacks", 1))
		if cap <= 0 or stacks(state, id) < cap:
			out.append(id)
	return out


## Fills state.relic_offer for a cleared boss wave (once per wave). Returns true when offered.
func make_offer(state: RunState, wave: int, rng: RandomNumberGenerator) -> bool:
	var flag: String = "relic_wave_%d" % wave
	if state.flags.has(flag):
		return false
	var pool: Array[String] = available(state)
	if pool.is_empty():
		return false
	state.flags[flag] = true
	state.relic_offer.clear()
	while state.relic_offer.size() < OFFER_SIZE and not pool.is_empty():
		state.relic_offer.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return true


## Takes one of the offered relics. Wall HP gained by the relic is repaired immediately.
func choose(state: RunState, id: String) -> bool:
	if not state.relic_offer.has(id):
		return false
	var old_max: float = state.wall_max_hp()
	state.relics[id] = stacks(state, id) + 1
	state.castle_hp = minf(state.wall_max_hp(), state.castle_hp + maxf(0.0, state.wall_max_hp() - old_max))
	state.relic_offer.clear()
	return true
