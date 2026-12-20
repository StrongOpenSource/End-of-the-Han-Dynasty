class_name DefeatModule
extends RefCounted
## Defeat and retry rules. A fallen wall no longer discards the run: progress (currencies,
## upgrades, heroes) is kept and the player resumes from the failed wave. When the failed
## wave is a boss wave, the previous normal wave is also offered as a farming option.

var db: ContentDB
var stages: StageModule


func _init(content_db: ContentDB, stage_module: StageModule) -> void:
	db = content_db
	stages = stage_module


## Describes what the defeat screen may offer for a failed wave.
## Returns {"wave": int, "is_boss": bool, "retry_wave": int, "farm_wave": int}.
## farm_wave is 0 when the failed wave is not a boss wave or no earlier normal wave exists.
func plan(stage_id: String, failed_wave: int) -> Dictionary:
	var wave: int = maxi(1, failed_wave)
	var is_boss: bool = stages.wave_is_boss(stage_id, wave)
	var farm_wave: int = 0
	if is_boss:
		farm_wave = previous_normal_wave(stage_id, wave)
	return {
		"wave": wave,
		"is_boss": is_boss,
		"retry_wave": wave,
		"farm_wave": farm_wave,
	}


## Nearest earlier wave that is not a boss wave; 0 when none exists.
func previous_normal_wave(stage_id: String, wave: int) -> int:
	var w: int = wave - 1
	while w >= 1:
		if not stages.wave_is_boss(stage_id, w):
			return w
		w -= 1
	return 0


## Puts the run into a retry-ready state: the target wave and a fully restored wall.
## Currencies, upgrades and recruited heroes are intentionally left untouched.
func prepare_retry(state: RunState, wave: int) -> void:
	if state == null:
		return
	state.wave = maxi(1, wave)
	state.castle_hp = state.wall_max_hp()
