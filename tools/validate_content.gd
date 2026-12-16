extends SceneTree
## Headless content validation used by the admin backend (tools/admin/server.py).
## Loads the real ContentDB (base content + enabled mods) and prints one JSON line:
##   VALIDATE_JSON:{"errors": [...], "warnings": [...], "packs": [...], "reports": [...], "counts": {...}}
## Run: godot --headless --path . --script res://tools/validate_content.gd


func _initialize() -> void:
	var db := ContentDB.new()
	db.load_default()
	var errs: Array = []
	errs.assign(db.errors)
	var warns: Array = []
	warns.assign(db.warnings)
	var counts: Dictionary = {
		"currencies": db.currency_order.size(),
		"upgrades": db.upgrade_order.size(),
		"heroes": db.hero_order.size(),
		"enemies": db.enemy_order.size(),
		"skills": db.skill_order.size(),
		"notices": db.notice_order.size(),
		"events": db.event_order.size(),
		"visuals": db.visual_order.size(),
		"stages": db.stage_order.size(),
	}
	var payload: Dictionary = {
		"errors": errs,
		"warnings": warns,
		"packs": db.loaded_packs,
		"reports": db.mod_reports,
		"counts": counts,
	}
	print("VALIDATE_JSON:" + JSON.stringify(payload))
	quit(0)
