class_name SpriteArt
extends RefCounted
## Shared helpers for the pre-rendered KayKit art (see tools/build_kaykit.py).

const SCENE_DIR := "res://assets/sprites/scene/"
const PORTRAIT_DIR := "res://assets/sprites/portraits/"
## Sheets used when a content record names a visual that has no sprite (e.g. a new mod character).
const FALLBACK_HERO := "hero_default"
const FALLBACK_ENEMY := "huangjin"
const FALLBACK_BOSS := "hua_xiong"


## Kept alive for the whole run: a texture loaded inside _draw() and then released renders white.
static var _scene_cache: Dictionary = {}


static func scene(name: String) -> Texture2D:
	if not _scene_cache.has(name):
		_scene_cache[name] = load(SCENE_DIR + name + ".png") as Texture2D
	return _scene_cache[name]


## Card portrait for a visual id, or null when none was rendered.
static func portrait(visual_id: String) -> Texture2D:
	var path: String = PORTRAIT_DIR + visual_id + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Draws one animation frame with its anchor on `origin`. Returns false when nothing was drawn.
static func draw_frame(canvas: CanvasItem, visuals: VisualLibrary, vid: String, anim: String, time: float,
		origin: Vector2 = Vector2.ZERO, scale: float = 1.0, tint: Color = Color.WHITE) -> bool:
	if visuals == null:
		return false
	var frame: Dictionary = visuals.frame_for(vid, anim, time)
	if frame.is_empty():
		return false
	canvas.draw_texture_rect_region(frame["texture"], VisualLibrary.dest_rect(frame, origin, scale), frame["region"], tint)
	return true


## Time offset that plays a whole non-looping action across `duration` seconds.
static func stretched_time(visuals: VisualLibrary, vid: String, anim: String, progress: float) -> float:
	return clampf(progress, 0.0, 0.999) * visuals.anim_duration(vid, anim) if visuals != null else 0.0


static func ellipse(canvas: CanvasItem, center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 18:
		var a: float = float(i) / 18.0 * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	canvas.draw_colored_polygon(pts, color)
