class_name CastleView
extends Node2D
## Draws the fortress wall, battlements, banner, torches, wall archers and recruited wall heroes.

const FONT_BODY: Font = preload("res://assets/fonts/HanmoHand.ttf")
const FONT_SERIF: Font = preload("res://assets/fonts/HanmoHand.ttf")


class SpriteCanvas extends Node2D:
	## One wall hero's sprite frame; a child node so each sprite can pick its own texture_filter.
	var texture: Texture2D = null
	var region: Rect2 = Rect2()
	var dest: Rect2 = Rect2()

	func _draw() -> void:
		if texture != null:
			SpriteArt.ellipse(self, Vector2(0, -1), 17.0, 4.0, Color(0, 0, 0, 0.3))
			draw_texture_rect_region(texture, dest, region)


class PainterLayer extends Node2D:
	## Draws hero name tags above the sprite children (children render after the parent's _draw).
	var painter: Callable

	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)


const ARCHER_SHOT := 0.36
const ARCHER_SCALE := 0.86
const HERO_CAST := 0.6
## Fits a hero inside one tower slot frame.
const HERO_SCALE := 0.86
const SLOT_SIZE := Vector2(72, 70)

var _wall_tex: Texture2D = SpriteArt.scene("castle")
var _merlon_tex: Texture2D = SpriteArt.scene("castle_front")
## hero_id -> seconds left of the ability animation.
var _casting: Dictionary = {}
## hero_id -> 0..1 ability readiness, fed by main.gd for the bar above each slot.
var hero_charge: Dictionary = {}
var archer_fire: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
## hero_id -> level for every recruited hero (0 / missing = not recruited).
var wall_heroes: Dictionary = {}
## Slot index -> hero_id ("" = vacant slot). Mirrors RunState.garrison.
var garrison: Array = []
var hit_flash: float = 0.0
var hp_ratio: float = 1.0
var drum_active: bool = false
var _time: float = 0.0
var db: ContentDB = null
var visuals: VisualLibrary = null
var _hero_sprites: Node2D = null
var _label_layer: PainterLayer = null


func _ready() -> void:
	if db == null:
		db = ContentDB.shared()
	if visuals == null:
		visuals = VisualLibrary.new(db)
	_hero_sprites = Node2D.new()
	_hero_sprites.name = "HeroSprites"
	add_child(_hero_sprites)
	_label_layer = PainterLayer.new()
	_label_layer.name = "HeroLabels"
	_label_layer.painter = Callable(self, "_paint_hero_labels")
	add_child(_label_layer)
	_sync_archer_fire()
	queue_redraw()


func _sync_archer_fire() -> void:
	var n: int = maxi(1, db.archer_count)
	if archer_fire.size() != n:
		var old: Array[float] = archer_fire.duplicate()
		archer_fire.resize(n)
		for i in n:
			archer_fire[i] = old[i] if i < old.size() else 0.0


func set_wall_hero(hero_id: String, level: int) -> void:
	wall_heroes[hero_id] = level
	queue_redraw()


## Replaces the slot -> hero assignment drawn on the wall (array of hero ids / "").
func set_garrison(slots: Array) -> void:
	garrison = slots.duplicate()
	queue_redraw()


func clear_heroes() -> void:
	wall_heroes.clear()
	garrison.clear()
	queue_redraw()


func trigger_archer(index: int) -> void:
	if index >= 0 and index < archer_fire.size():
		archer_fire[index] = ARCHER_SHOT
		queue_redraw()


## Plays the attack animation of a garrisoned hero (called when their ability fires).
func trigger_hero(hero_id: String) -> void:
	_casting[hero_id] = HERO_CAST


func flash_hit() -> void:
	hit_flash = 0.22
	queue_redraw()


func set_hp_ratio(ratio: float) -> void:
	hp_ratio = clampf(ratio, 0.0, 1.0)
	queue_redraw()


func set_drum(active: bool) -> void:
	drum_active = active


func archer_bow_pos(index: int) -> Vector2:
	if db == null or db.archer_spots.is_empty():
		return Vector2(46.0, 206.0)
	var spot: Vector2 = db.archer_spots[clampi(index, 0, db.archer_spots.size() - 1)]
	return spot + Vector2(12.0, -30.0)


func wall_hero_pos_at(slot: int) -> Vector2:
	if db == null or db.wall_hero_spots.is_empty():
		return Vector2(160.0, 300.0)
	var idx: int = clampi(slot, 0, db.wall_hero_spots.size() - 1)
	var spot: Vector2 = db.wall_hero_spots[idx]
	return spot + Vector2(0.0, -34.0)


func wall_hero_pos(hero_id: String) -> Vector2:
	if db == null:
		return Vector2(160.0, 300.0)
	var slot: int = garrison.find(hero_id)
	if slot >= 0 and slot < db.wall_hero_spots.size():
		return wall_hero_pos_at(slot)
	# Not garrisoned (or legacy callers): fall back to the hero's order index.
	var idx: int = db.hero_order.find(hero_id)
	if idx < 0 or idx >= db.wall_hero_spots.size():
		return Vector2(160.0, 300.0)
	return wall_hero_pos_at(idx)


## Returns the garrison slot under a viewport point, or -1 when none was clicked.
func slot_at(pos: Vector2) -> int:
	if db == null:
		return -1
	for i in mini(db.wall_hero_spots.size(), garrison.size()):
		var spot: Vector2 = db.wall_hero_spots[i]
		# Generous hit box: feet at spot, head about 70px above, a little horizontal slack.
		if pos.x >= spot.x - 37.0 and pos.x <= spot.x + 37.0 and pos.y >= spot.y - 70.0 and pos.y <= spot.y + 5.0:
			return i
	return -1


## Returns the hero standing in the slot under a point ("" when vacant / none).
func hero_at_point(pos: Vector2) -> String:
	var slot: int = slot_at(pos)
	if slot < 0:
		return ""
	return String(garrison[slot])


func _process(delta: float) -> void:
	_time += delta
	if db != null and archer_fire.size() != maxi(1, db.archer_count):
		_sync_archer_fire()
	for i in archer_fire.size():
		if archer_fire[i] > 0.0:
			archer_fire[i] = maxf(0.0, archer_fire[i] - delta)
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - delta)
	for id in _casting.keys():
		_casting[id] = float(_casting[id]) - delta
		if float(_casting[id]) <= 0.0:
			_casting.erase(id)
	_sync_hero_sprites()
	if _label_layer != null:
		_label_layer.queue_redraw()
	queue_redraw()


func _hero_visual_id(hero_id: String) -> String:
	return String(db.hero_def(hero_id).get("visual", hero_id))


## Mod sprites keep their authored size; built-in sheets are fitted to the galleries.
func _hero_scale(vid: String) -> float:
	return HERO_SCALE if String(db.visual_def(vid).get("texture", "")).begins_with("res://assets/sprites/units/") else 1.0


## The sheet used for a hero: their own visual, or the generic fallback figure.
func _sheet_of(hero_id: String) -> String:
	var vid: String = _hero_visual_id(hero_id)
	return vid if visuals.has_sprite(vid) else SpriteArt.FALLBACK_HERO


## Heroes without their own art are tinted with their "look.robe" / accent colour.
func _tint_of(hero_id: String) -> Color:
	if visuals.has_sprite(_hero_visual_id(hero_id)):
		return Color.WHITE
	var d: Dictionary = db.hero_def(hero_id)
	var look: Variant = d.get("look", null)
	var hex: String = String((look as Dictionary).get("robe", "")) if look is Dictionary else ""
	if hex == "":
		hex = String(d.get("accent", "#f0cf7a"))
	return db.color_of(hex, Palette.GOLD).lerp(Color.WHITE, 0.45)


## Keeps one SpriteCanvas child per garrisoned hero.
func _sync_hero_sprites() -> void:
	if db == null or visuals == null or _hero_sprites == null:
		return
	var wanted: Dictionary = {}
	var n: int = mini(garrison.size(), db.wall_hero_spots.size())
	for i in n:
		var id: String = String(garrison[i])
		if id == "" or int(wall_heroes.get(id, 0)) <= 0:
			continue
		wanted[id] = db.wall_hero_spots[i]
	for child in _hero_sprites.get_children():
		if not wanted.has(String(child.name)):
			_hero_sprites.remove_child(child)
			child.queue_free()
	for id in wanted.keys():
		var vid: String = _sheet_of(String(id))
		var spr: SpriteCanvas = _hero_sprites.get_node_or_null(NodePath(String(id))) as SpriteCanvas
		if spr == null:
			spr = SpriteCanvas.new()
			spr.name = String(id)
			_hero_sprites.add_child(spr)
		var anim: String = "idle"
		var t: float = _time + float(String(id).hash() % 100) * 0.07
		if _casting.has(id):
			anim = "attack"
			t = SpriteArt.stretched_time(visuals, vid, anim, 1.0 - float(_casting[id]) / HERO_CAST)
		var frame: Dictionary = visuals.frame_for(vid, anim, t)
		if frame.is_empty():
			continue
		spr.position = wanted[id]
		spr.texture_filter = visuals.filter_of(vid)
		spr.self_modulate = _tint_of(String(id))
		spr.texture = frame["texture"]
		spr.region = frame["region"]
		spr.dest = VisualLibrary.dest_rect(frame, Vector2.ZERO, _hero_scale(vid))
		spr.queue_redraw()


func _draw() -> void:
	_blit(_wall_tex, Vector2(0, 90))
	_draw_flags()
	_draw_archers()
	_blit(_merlon_tex, Vector2(0, 130))
	_draw_slot_frames()
	_draw_cracks()
	if hit_flash > 0.0:
		draw_rect(Rect2(244, 150, 276, 424), Color(0.95, 0.25, 0.18, 0.28 * (hit_flash / 0.22)))


func _blit(tex: Texture2D, pos: Vector2) -> void:
	if tex != null:
		draw_texture_rect(tex, Rect2(pos, tex.get_size() * 0.5), false)


## Fluttering Han pennant above the archer platform.
func _draw_flags() -> void:
	draw_line(Vector2(506, 170), Vector2(506, 104), Color("#74462b"), 4.0)
	var wave: float = sin(_time * 3.2) * 4.0
	draw_colored_polygon(PackedVector2Array([
		Vector2(508, 104), Vector2(532, 107 + wave), Vector2(554, 104 - wave * 0.5),
		Vector2(552, 128 - wave * 0.5), Vector2(530, 131 + wave), Vector2(508, 128),
	]), Color("#e8503f"))
	draw_string(FONT_SERIF, Vector2(514, 124), "汉", HORIZONTAL_ALIGNMENT_CENTER, 34, 20, Color("#ffe9a8"))


func _draw_archers() -> void:
	if db == null or visuals == null:
		return
	var n: int = mini(db.archer_count, db.archer_spots.size())
	for i in n:
		var fire: float = archer_fire[i] if i < archer_fire.size() else 0.0
		var anim: String = "idle"
		var t: float = _time + float(i) * 0.37
		if fire > 0.0:
			anim = "attack"
			t = SpriteArt.stretched_time(visuals, "archer", anim, 1.0 - fire / ARCHER_SHOT)
		SpriteArt.draw_frame(self, visuals, "archer", anim, t, db.archer_spots[i], ARCHER_SCALE)


## One framed post per garrison slot: empty ones show a "+", filled ones the ability charge bar.
func _draw_slot_frames() -> void:
	if db == null:
		return
	var n: int = mini(garrison.size(), db.wall_hero_spots.size())
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(10)
	box.set_border_width_all(3)
	box.border_color = Color(0.16, 0.12, 0.17, 0.75)
	for i in n:
		var spot: Vector2 = db.wall_hero_spots[i]
		var id: String = String(garrison[i])
		var rect := Rect2(spot + Vector2(-SLOT_SIZE.x * 0.5, -SLOT_SIZE.y + 2.0), SLOT_SIZE)
		box.bg_color = Color(1.0, 0.96, 0.85, 0.2 if id == "" else 0.36)
		draw_style_box(box, rect)
		if id == "":
			var c := Color(1.0, 0.97, 0.88, 0.75)
			var mid: Vector2 = rect.get_center()
			draw_line(mid + Vector2(-9, 0), mid + Vector2(9, 0), c, 3.0)
			draw_line(mid + Vector2(0, -9), mid + Vector2(0, 9), c, 3.0)
		elif int(wall_heroes.get(id, 0)) > 0:
			var bar := Rect2(rect.position + Vector2(6, -3), Vector2(SLOT_SIZE.x - 12, 6))
			draw_rect(bar.grow(1.5), Color(0.1, 0.08, 0.14, 0.9))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(hero_charge.get(id, 1.0)), bar.size.y)), Color("#5cc8ff"))


## Name tags for every garrisoned wall hero, painted above the sprite children.
func _paint_hero_labels(canvas: CanvasItem) -> void:
	if db == null:
		return
	var n: int = mini(garrison.size(), db.wall_hero_spots.size())
	for i in n:
		var id: String = String(garrison[i])
		if id == "" or int(wall_heroes.get(id, 0)) <= 0:
			continue
		var d: Dictionary = db.hero_def(id)
		var accent: Color = db.color_of(String(d.get("accent", "#f0cf7a")), Palette.GOLD)
		var pos: Vector2 = db.wall_hero_spots[i] + Vector2(-30.0, 3.0)
		var nm: String = String(d.get("name", id))
		canvas.draw_string_outline(FONT_BODY, pos, nm, HORIZONTAL_ALIGNMENT_CENTER, 60, 13, 5, Color(0.12, 0.08, 0.12, 0.95))
		canvas.draw_string(FONT_BODY, pos, nm, HORIZONTAL_ALIGNMENT_CENTER, 60, 13, accent.lightened(0.45))


func _draw_cracks() -> void:
	if hp_ratio > 0.7:
		return
	var ink := Color(0.05, 0.04, 0.06, 0.85)
	draw_polyline(PackedVector2Array([Vector2(280, 190), Vector2(292, 226), Vector2(282, 252), Vector2(298, 286), Vector2(290, 316)]), ink, 3.0)
	if hp_ratio <= 0.45:
		draw_polyline(PackedVector2Array([Vector2(486, 300), Vector2(470, 334), Vector2(482, 366), Vector2(464, 404)]), ink, 3.0)
	if hp_ratio <= 0.25:
		draw_polyline(PackedVector2Array([Vector2(390, 400), Vector2(376, 434), Vector2(396, 466), Vector2(378, 500), Vector2(392, 540)]), ink, 3.5)
