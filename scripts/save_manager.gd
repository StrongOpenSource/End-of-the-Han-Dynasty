class_name SaveManager
extends RefCounted
## Versioned, crash-safe save file for 汉末守城录.
## File shape: {"version": 2, "best_wave": int, "run": {RunState dict} | null}
## Version 1 saves (single "gold" field, integer total_earned) are migrated on load.

const SAVE_VERSION := 2
const DEFAULT_PATH := "user://save.json"


static func default_data() -> Dictionary:
	return {"version": SAVE_VERSION, "best_wave": 0, "run": null}


static func make_data(state: RunState, best_wave: int) -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"best_wave": maxi(0, best_wave),
		"run": state.to_dict() if state != null else null,
	}


## Crash-safe write: write a temp file, rotate the previous save to .bak, then rename.
static func save_atomic(path: String, data: Dictionary) -> Error:
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	var ok: bool = f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if not ok:
		return ERR_FILE_CANT_WRITE
	if FileAccess.file_exists(path):
		var bak: String = path + ".bak"
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		var err: Error = DirAccess.rename_absolute(path, bak)
		if err != OK:
			return err
	return DirAccess.rename_absolute(tmp, path)


## Loads the newest valid save, falling back to the .bak copy when the primary is corrupt.
## Returns {} when nothing loadable exists. Refuses saves from a newer version.
static func load_save(path: String = DEFAULT_PATH) -> Dictionary:
	for candidate in [path, path + ".bak"]:
		var p: String = String(candidate)
		if not FileAccess.file_exists(p):
			continue
		var text: String = FileAccess.get_file_as_string(p)
		var json := JSON.new()
		if json.parse(text) != OK:
			continue
		var raw: Variant = json.data
		if not (raw is Dictionary):
			continue
		var migrated: Dictionary = _migrate(raw as Dictionary)
		if migrated.is_empty():
			continue
		if not _validate(migrated):
			continue
		return migrated
	return {}


static func _migrate(raw: Dictionary) -> Dictionary:
	if not raw.has("version"):
		return {}
	var version: int = int(raw.get("version", 0))
	if version < 1 or version > SAVE_VERSION:
		return {}
	var data: Dictionary = raw.duplicate(true)
	if version == 1:
		data = _migrate_v1_to_v2(data)
		data["version"] = 2
	return data


static func _migrate_v1_to_v2(data: Dictionary) -> Dictionary:
	var run: Variant = data.get("run")
	if run is Dictionary:
		var rd: Dictionary = run as Dictionary
		if not rd.has("currencies"):
			rd["currencies"] = {"gold": maxi(0, int(rd.get("gold", 0)))}
		rd.erase("gold")
		if rd.has("total_earned") and not (rd["total_earned"] is Dictionary):
			rd["total_earned"] = {"gold": maxi(0, int(rd.get("total_earned", 0)))}
		if not rd.has("flags"):
			rd["flags"] = {}
		if not rd.has("fired_events"):
			rd["fired_events"] = {}
		if not rd.has("seen_notices"):
			rd["seen_notices"] = {}
		if not rd.has("run_time"):
			rd["run_time"] = 0.0
	return data


static func _validate(data: Dictionary) -> bool:
	if int(data.get("version", 0)) != SAVE_VERSION:
		return false
	if not data.has("best_wave") or not data.has("run"):
		return false
	var best: int = int(data.get("best_wave", 0))
	if best < 0:
		return false
	var run: Variant = data.get("run")
	if run == null:
		return true
	if not (run is Dictionary):
		return false
	var rd: Dictionary = run as Dictionary
	if not rd.has("wave") or not rd.has("castle_hp"):
		return false
	if not rd.has("currencies") or not (rd["currencies"] is Dictionary):
		return false
	if int(rd.get("wave", 0)) < 1:
		return false
	return true
