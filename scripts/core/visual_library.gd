class_name VisualLibrary
extends RefCounted
## Resolves content/visuals.json records into drawable sprite definitions.
##
## Records are keyed by "id" (the value used in a hero / enemy record's "visual" field) and are
## merged across the base pack and mods by ContentDB, exactly like every other table.
##
## Supported kinds:
##   single : {"kind": "single", "texture": "res://assets/sprites/foo.png"}
##   sheet  : {"kind": "sheet", "texture": "res://...", "frame": {"w": 32, "h": 44},
##             "anim": {"idle": {"row": 0, "frames": 2, "fps": 2.5},
##                      "walk": {"row": 0, "frames": 4, "fps": 8},
##                      "attack": {"row": 1, "frames": 2, "fps": 8}}}
##   atlas  : {"kind": "atlas", "texture": "res://...",
##             "frames": {"idle_0": {"x": 0, "y": 0, "w": 32, "h": 44}, ...},
##             "anim": {"idle": {"frames": ["idle_0", "idle_1"], "fps": 4}}}
##
## Common optional fields:
##   anchor : [x, y] normalised point of the frame placed on the node origin (default [0.5, 1.0] = feet)
##   offset : [x, y] extra pixel offset applied to the anchor point (default [0, 0])
##   scale  : number or [sx, sy] (default 1)
##   filter : "linear" (default), "mipmap" (downscaled renders) or "nearest" (pixel art)
##
## Nodes ask `has_sprite(visual_id)` and then `frame_for(visual_id, anim, time)`; when a visual has
## no sprite record (or the texture is missing) the existing procedural `_draw()` vector art is used
## unchanged. Animation names understood by the game: "idle", "walk", "attack", "down" — missing
## names fall back (attack -> walk -> idle, walk -> idle, down -> idle). "down" is non-looping: it
## clamps to its last frame. `anim_duration()` reports an animation's playback length in seconds.

const KINDS: Array[String] = ["single", "sheet", "atlas"]
const ANIM_FALLBACK: Dictionary = {
	"attack": ["attack", "walk", "idle"],
	"walk": ["walk", "idle"],
	"idle": ["idle", "walk", "attack"],
	"down": ["down", "idle"],
}

var db: ContentDB = null
var _cache: Dictionary = {}


func _init(content_db: ContentDB = null) -> void:
	db = content_db if content_db != null else ContentDB.shared()


## Drops all resolved definitions (call after the ContentDB is reloaded).
func invalidate() -> void:
	_cache.clear()


func has_sprite(visual_id: String) -> bool:
	return not _resolve(visual_id).is_empty()


func filter_of(visual_id: String) -> int:
	var def: Dictionary = _resolve(visual_id)
	if def.is_empty():
		return CanvasItem.TEXTURE_FILTER_LINEAR
	match String(def.get("filter", "linear")):
		"nearest":
			return CanvasItem.TEXTURE_FILTER_NEAREST
		"mipmap":
			return CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_:
			return CanvasItem.TEXTURE_FILTER_LINEAR


func anim_names(visual_id: String) -> Array:
	var def: Dictionary = _resolve(visual_id)
	if def.is_empty():
		return []
	return (def["anims"] as Dictionary).keys()


## Playback length in seconds of an explicitly defined animation (0 when the visual has no such
## animation or no usable frames). Used by sprite-driven actors to time attack / death states.
func anim_duration(visual_id: String, anim: String) -> float:
	var def: Dictionary = _resolve(visual_id)
	if def.is_empty():
		return 0.0
	var anims: Dictionary = def["anims"]
	if not anims.has(anim):
		return 0.0
	var a: Dictionary = anims[anim]
	var regs: Array = a["regions"]
	var fps: float = float(a.get("fps", 1.0))
	if regs.is_empty() or fps <= 0.0:
		return 0.0
	return float(regs.size()) / fps


## Picks the frame to draw for `anim` at `time` (seconds, looping).
## Returns {} when the visual has no usable sprite definition.
func frame_for(visual_id: String, anim: String, time: float) -> Dictionary:
	var def: Dictionary = _resolve(visual_id)
	if def.is_empty():
		return {}
	var anims: Dictionary = def["anims"]
	var chosen: String = ""
	var chain: Array = ANIM_FALLBACK.get(anim, [anim, "idle"])
	for cand in chain:
		if anims.has(String(cand)):
			chosen = String(cand)
			break
	if chosen == "":
		chosen = String(anims.keys()[0])
	var a: Dictionary = anims[chosen]
	var regs: Array = a["regions"]
	var fps: float = float(a.get("fps", 1.0))
	var idx: int = 0
	if regs.size() > 1 and fps > 0.0:
		var raw_idx: int = int(floor(time * fps))
		if anim == "down":
			# Death animations hold their final frame instead of looping back to the start.
			idx = clampi(raw_idx, 0, regs.size() - 1)
		else:
			idx = raw_idx % regs.size()
			if idx < 0:
				idx += regs.size()
	var region: Rect2 = regs[idx]
	return {
		"texture": def["texture"],
		"region": region,
		"anim": chosen,
		"frame": idx,
		"frame_size": region.size,
		"anchor": def["anchor"],
		"offset": def["offset"],
		"scale": def["scale"],
		"filter": def["filter"],
	}


## Destination rectangle (local canvas coordinates) for a frame returned by frame_for():
## the frame's anchor point lands on `origin`, scaled by the visual's scale and `body_scale`.
static func dest_rect(frame: Dictionary, origin: Vector2, body_scale: float = 1.0) -> Rect2:
	var fsize: Vector2 = frame["frame_size"]
	var sc: Vector2 = (frame["scale"] as Vector2) * body_scale
	var size: Vector2 = fsize * sc
	var anchor: Vector2 = frame["anchor"]
	var off: Vector2 = (frame["offset"] as Vector2) * body_scale
	var top_left: Vector2 = origin + off - Vector2(anchor.x * size.x, anchor.y * size.y)
	return Rect2(top_left, size)


# =====================================================================
# Resolution & loading
# =====================================================================

func _resolve(visual_id: String) -> Dictionary:
	if _cache.has(visual_id):
		return _cache[visual_id]
	var out: Dictionary = {}
	var raw: Dictionary = db.visual_def(visual_id) if db != null else {}
	if not raw.is_empty():
		var kind: String = String(raw.get("kind", "single"))
		var tex: Texture2D = _load_texture(String(raw.get("texture", "")))
		if tex != null and KINDS.has(kind):
			var anims: Dictionary = {}
			match kind:
				"single":
					anims["idle"] = {"fps": 1.0, "regions": [Rect2(Vector2.ZERO, tex.get_size())]}
				"sheet":
					anims = _sheet_anims(raw)
				"atlas":
					anims = _atlas_anims(raw)
			if not anims.is_empty():
				out = {
					"id": visual_id,
					"kind": kind,
					"texture": tex,
					"filter": String(raw.get("filter", "linear")),
					"anchor": _vec2(raw.get("anchor", null), Vector2(0.5, 1.0)),
					"offset": _vec2(raw.get("offset", null), Vector2.ZERO),
					"scale": _scale(raw.get("scale", 1.0)),
					"anims": anims,
				}
	_cache[visual_id] = out
	return out


func _sheet_anims(raw: Dictionary) -> Dictionary:
	var anims: Dictionary = {}
	var fr: Variant = raw.get("frame", {})
	if not (fr is Dictionary):
		return anims
	var fw: float = float((fr as Dictionary).get("w", 0.0))
	var fh: float = float((fr as Dictionary).get("h", 0.0))
	if fw <= 0.0 or fh <= 0.0:
		return anims
	var raw_anims: Variant = raw.get("anim", {})
	if not (raw_anims is Dictionary):
		return anims
	for an in (raw_anims as Dictionary).keys():
		var ad: Variant = (raw_anims as Dictionary)[an]
		if not (ad is Dictionary):
			continue
		var row: int = int((ad as Dictionary).get("row", 0))
		var count: int = int((ad as Dictionary).get("frames", 0))
		var fps: float = float((ad as Dictionary).get("fps", 8.0))
		var col0: int = int((ad as Dictionary).get("col", 0))
		if row < 0 or col0 < 0 or count <= 0 or fps <= 0.0:
			continue
		var regs: Array = []
		for i in count:
			regs.append(Rect2(float(col0 + i) * fw, float(row) * fh, fw, fh))
		anims[String(an)] = {"fps": fps, "regions": regs}
	return anims


func _atlas_anims(raw: Dictionary) -> Dictionary:
	var anims: Dictionary = {}
	var frame_map: Dictionary = ContentDB.atlas_frame_map(raw.get("frames", {}))
	var raw_anims: Variant = raw.get("anim", {})
	if not (raw_anims is Dictionary):
		return anims
	for an in (raw_anims as Dictionary).keys():
		var a: Variant = (raw_anims as Dictionary)[an]
		var names: Array = []
		var fps: float = 8.0
		if a is Array:
			names = a as Array
		elif a is Dictionary:
			var ad: Dictionary = a as Dictionary
			if ad.get("frames", null) is Array:
				names = ad["frames"] as Array
			fps = float(ad.get("fps", 8.0))
		var regs: Array = []
		for nm in names:
			var key: String = String(nm)
			if frame_map.has(key):
				regs.append(frame_map[key])
		if not regs.is_empty() and fps > 0.0:
			anims[String(an)] = {"fps": fps, "regions": regs}
	return anims


## Loads an imported Texture2D when available; otherwise reads the raw image file (PNG / WebP /
## JPG / SVG …) so sprites shipped inside user:// mods work without the editor import step.
func _load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			return res
	if FileAccess.file_exists(path):
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():
			return null
		var img := Image.new()
		var lower: String = path.to_lower()
		var err: int = ERR_FILE_UNRECOGNIZED
		if lower.ends_with(".png"):
			err = img.load_png_from_buffer(bytes)
		elif lower.ends_with(".webp"):
			err = img.load_webp_from_buffer(bytes)
		elif lower.ends_with(".jpg") or lower.ends_with(".jpeg"):
			err = img.load_jpg_from_buffer(bytes)
		elif lower.ends_with(".svg"):
			err = img.load_svg_from_buffer(bytes)
		else:
			err = img.load(ProjectSettings.globalize_path(path))
		if err == OK and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


static func _vec2(v: Variant, fallback: Vector2) -> Vector2:
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	if v is Dictionary and (v as Dictionary).has("x") and (v as Dictionary).has("y"):
		return Vector2(float(v["x"]), float(v["y"]))
	return fallback


static func _scale(v: Variant) -> Vector2:
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	if v is int or v is float:
		var f: float = float(v)
		return Vector2(f, f)
	return Vector2.ONE
