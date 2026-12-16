class_name EnemyModule
extends RefCounted
## Enemy archetypes defined in content/enemies.json (bosses carry "boss": true).
## Provides raw definitions, drawing colours and wave-scaled spawn stats.

var db: ContentDB


func _init(content_db: ContentDB) -> void:
	db = content_db


func order() -> Array[String]:
	return db.enemy_order


func boss_order() -> Array[String]:
	return db.boss_order


func has(id: String) -> bool:
	return db.enemies.has(id)


func def(id: String) -> Dictionary:
	return db.enemy_def(id)


func is_boss(id: String) -> bool:
	return db.is_boss(id)


func display_name(id: String) -> String:
	return String(db.enemy_def(id).get("name", id))


func visual_of(id: String) -> String:
	var d: Dictionary = db.enemy_def(id)
	return String(d.get("visual", id))


func colors_of(id: String) -> Dictionary:
	var d: Dictionary = db.enemy_def(id)
	return {
		"turban": db.color_of(String(d.get("turban", "#d7a63a")), Color("#d7a63a")),
		"cloth": db.color_of(String(d.get("cloth", "#6f5a45")), Color("#6f5a45")),
		"accent": db.color_of(String(d.get("accent", "#b8452f")), Color("#b8452f")),
	}


## Wave-scaled stats for spawning. `scaling` = {"hp": f, "bounty": f, "dmg": f, "wall_dmg": f}.
func scaled_stats(type_id: String, wave: int, scaling: Dictionary) -> Dictionary:
	var d: Dictionary = db.enemy_def(type_id)
	if d.is_empty():
		return {}
	var w: int = maxi(wave, 1)
	var hp_m: float = pow(float(scaling.get("hp", 1.0)), float(w - 1))
	var bounty_m: float = pow(float(scaling.get("bounty", 1.0)), float(w - 1))
	var dmg_m: float = pow(float(scaling.get("dmg", 1.0)), float(w - 1))
	var wall_m: float = pow(float(scaling.get("wall_dmg", 1.0)), float(w - 1))
	var cols: Dictionary = colors_of(type_id)
	return {
		"type": type_id,
		"name": String(d.get("name", type_id)),
		"title": String(d.get("title", "")),
		"visual": visual_of(type_id),
		"is_boss": is_boss(type_id),
		"max_hp": float(d.get("hp", 1.0)) * hp_m,
		"speed": float(d.get("speed", 40.0)),
		"armor": float(d.get("armor", 0.0)),
		"bounty": int(round(float(d.get("bounty", 0)) * bounty_m)),
		"dmg": float(d.get("dmg", 0.0)) * dmg_m,
		"atk_interval": float(d.get("atk_interval", 1.0)),
		"wall_dmg": float(d.get("wall_dmg", 0.0)) * wall_m,
		"radius": float(d.get("radius", 20.0)),
		"scale": float(d.get("scale", 1.0)),
		"spacing": float(d.get("spacing", 0.9)),
		"heal_power": float(d.get("heal_power", 0.0)),
		"heal_interval": float(d.get("heal_interval", 0.0)),
		"heal_range": float(d.get("heal_range", 0.0)),
		"turban": cols["turban"],
		"cloth": cols["cloth"],
		"accent": cols["accent"],
	}
