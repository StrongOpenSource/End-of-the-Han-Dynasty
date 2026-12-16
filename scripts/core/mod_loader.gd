class_name ModLoader
extends RefCounted
## Discovers mod folders (res://mods and user://mods), reads their manifests and persists
## which mods the player has enabled in user://mods.json.
##
## A mod is a folder containing mod.json and an optional content/ directory whose JSON files
## follow the same schema as res://content/*.json.

const STATE_PATH := "user://mods.json"
const BUILTIN_DIR := "res://mods"
const USER_DIR := "user://mods"


## Returns [{dir, source, manifest, manifest_error?}] for every mod folder found.
## Later directories override earlier ones that share the same mod id (user:// wins over res://).
static func scan(dirs: Array[String] = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var index_by_id: Dictionary = {}
	var scan_dirs: Array[String] = dirs
	if scan_dirs.is_empty():
		scan_dirs = [BUILTIN_DIR, USER_DIR]
	for d in scan_dirs:
		var source: String = "user" if d.begins_with("user://") else "builtin"
		if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(d)):
			continue
		var da: DirAccess = DirAccess.open(d)
		if da == null:
			continue
		var subdirs: PackedStringArray = da.get_directories()
		for sub in subdirs:
			var dir_path: String = d.path_join(sub)
			var manifest_path: String = dir_path.path_join("mod.json")
			if not FileAccess.file_exists(manifest_path):
				continue
			var parsed: Variant = _read_json(manifest_path)
			var entry: Dictionary = {"dir": dir_path, "source": source}
			if parsed is Dictionary:
				var man: Dictionary = (parsed as Dictionary).duplicate(true)
				if String(man.get("id", "")) == "":
					man["id"] = sub
				entry["manifest"] = man
			else:
				entry["manifest"] = {"id": sub, "name": sub, "version": "?", "description": "mod.json 解析失败"}
				entry["manifest_error"] = "mod.json 不是有效的 JSON 对象"
			var id: String = String((entry["manifest"] as Dictionary).get("id", sub))
			if index_by_id.has(id):
				out[int(index_by_id[id])] = entry
			else:
				index_by_id[id] = out.size()
				out.append(entry)
	return out


static func load_state() -> Dictionary:
	var parsed: Variant = _read_json(STATE_PATH)
	if parsed is Dictionary:
		return (parsed as Dictionary).duplicate(true)
	return {}


static func save_state(state: Dictionary) -> Error:
	var f: FileAccess = FileAccess.open(STATE_PATH, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	var ok: bool = f.store_string(JSON.stringify(state, "\t"))
	f.close()
	return OK if ok else ERR_FILE_CANT_WRITE


static func is_enabled(manifest: Dictionary, state: Dictionary) -> bool:
	var id: String = String(manifest.get("id", ""))
	if state.has(id):
		return bool(state[id])
	return bool(manifest.get("enabled_by_default", true))


static func set_enabled(id: String, enabled: bool) -> Error:
	var state: Dictionary = load_state()
	state[id] = enabled
	return save_state(state)


static func reset_state() -> void:
	if FileAccess.file_exists(STATE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(STATE_PATH))


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text: String = FileAccess.get_file_as_string(path)
	if text.strip_edges().is_empty():
		return null
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data
