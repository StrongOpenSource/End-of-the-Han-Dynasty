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
			draw_texture_rect_region(texture, dest, region)


class PainterLayer extends Node2D:
	## Draws hero name tags above the sprite children (children render after the parent's _draw).
	var painter: Callable

	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)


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
		archer_fire[index] = 0.16
		queue_redraw()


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
		if pos.x >= spot.x - 19.0 and pos.x <= spot.x + 19.0 and pos.y >= spot.y - 76.0 and pos.y <= spot.y + 10.0:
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
	_sync_hero_sprites()
	if _label_layer != null:
		_label_layer.queue_redraw()
	queue_redraw()


func _hero_visual_id(hero_id: String) -> String:
	return String(db.hero_def(hero_id).get("visual", hero_id))


func _uses_sprite(hero_id: String) -> bool:
	return db != null and visuals != null and visuals.has_sprite(_hero_visual_id(hero_id))


## Keeps one SpriteCanvas child per garrisoned hero whose visual resolves to a sprite.
func _sync_hero_sprites() -> void:
	if db == null or visuals == null or _hero_sprites == null:
		return
	var wanted: Dictionary = {}
	var n: int = mini(garrison.size(), db.wall_hero_spots.size())
	for i in n:
		var id: String = String(garrison[i])
		if id == "" or int(wall_heroes.get(id, 0)) <= 0:
			continue
		var vid: String = _hero_visual_id(id)
		if not visuals.has_sprite(vid):
			continue
		wanted[id] = {"visual": vid, "pos": db.wall_hero_spots[i]}
	for child in _hero_sprites.get_children():
		if not wanted.has(String(child.name)):
			_hero_sprites.remove_child(child)
			child.queue_free()
	for id in wanted.keys():
		var w: Dictionary = wanted[id]
		var vid2: String = String(w["visual"])
		var spr: SpriteCanvas = _hero_sprites.get_node_or_null(NodePath(String(id))) as SpriteCanvas
		if spr == null:
			spr = SpriteCanvas.new()
			spr.name = String(id)
			_hero_sprites.add_child(spr)
		var frame: Dictionary = visuals.frame_for(vid2, "idle", _time)
		if frame.is_empty():
			continue
		spr.position = w["pos"]
		spr.texture_filter = visuals.filter_of(vid2)
		spr.texture = frame["texture"]
		spr.region = frame["region"]
		spr.dest = VisualLibrary.dest_rect(frame, Vector2.ZERO, 1.0)
		spr.queue_redraw()


func _draw() -> void:
	_draw_wall()
	_draw_banner_and_torches()
	_draw_archers()
	_draw_merlons()
	_draw_scaffold()
	_draw_slot_markers()
	_draw_wall_heroes()
	_draw_cracks()
	if hit_flash > 0.0:
		draw_rect(Rect2(0, 200, 334, 360), Color(0.95, 0.25, 0.18, 0.28 * (hit_flash / 0.22)))
		draw_rect(Rect2(0, 200, 334, 360), Color(1.0, 0.6, 0.4, 0.35 * (hit_flash / 0.22)), false, 3.0)


func _draw_wall() -> void:
	# main wall body
	draw_rect(Rect2(0, 236, 332, 330), Color("#3a3741"))
	draw_rect(Rect2(0, 236, 332, 26), Color("#55515e"))
	# subtle vertical gradient band
	draw_rect(Rect2(0, 262, 332, 70), Color(0.1, 0.09, 0.12, 0.25))
	# stone courses
	for row in 11:
		var y: float = 268.0 + float(row) * 26.0
		draw_line(Vector2(0, y), Vector2(332, y), Color(0.08, 0.07, 0.1, 0.55), 1.5)
		var offset: float = 0.0 if row % 2 == 0 else 24.0
		var x: float = offset
		while x < 332.0:
			draw_line(Vector2(x, y), Vector2(x, y + 26.0), Color(0.08, 0.07, 0.1, 0.4), 1.2)
			x += 48.0
	# right buttress
	draw_rect(Rect2(316, 206, 18, 360), Color("#464350"))
	draw_rect(Rect2(316, 206, 18, 6), Color("#666270"))
	# front lip of walkway
	draw_rect(Rect2(0, 236, 332, 8), Color("#6b6675"))
	draw_rect(Rect2(0, 244, 332, 5), Color(0.05, 0.04, 0.07, 0.35))
	# arched gate
	var gx: float = 118.0
	draw_rect(Rect2(gx, 438, 96, 128), Color("#2a1d15"))
	draw_rect(Rect2(gx, 438, 96, 128), Color("#6b4a2f"), false, 4.0)
	draw_circle(Vector2(gx + 48, 438), 48.0, Color("#2a1d15"))
	draw_arc(Vector2(gx + 48, 438), 48.0, PI, TAU, 20, Color("#6b4a2f"), 4.0)
	for i in 4:
		var px: float = gx + 8.0 + float(i) * 22.0
		draw_line(Vector2(px, 440), Vector2(px, 562), Color("#1a120d"), 2.0)
	for i in 3:
		for j in 3:
			draw_circle(Vector2(gx + 18.0 + float(i) * 30.0, 462.0 + float(j) * 34.0), 2.6, Color("#8f7a5a"))


func _draw_banner_and_torches() -> void:
	# pole + red Han banner
	draw_line(Vector2(306, 190), Vector2(306, 470), Color("#5b3f28"), 5.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(304, 204), Vector2(332, 204), Vector2(332, 342), Vector2(318, 328), Vector2(304, 342),
	]), Color("#9e2f2a"))
	draw_polyline(PackedVector2Array([
		Vector2(304, 204), Vector2(332, 204), Vector2(332, 342), Vector2(318, 328), Vector2(304, 342), Vector2(304, 204),
	]), Color("#e0b04a"), 2.0)
	draw_string(FONT_SERIF, Vector2(302, 276), "汉", HORIZONTAL_ALIGNMENT_CENTER, 32, 25, Color("#f0cf7a"))
	# torches on the wall face
	for tx in [24.0, 282.0]:
		draw_rect(Rect2(tx - 4.0, 300.0, 8.0, 26.0), Color("#3b2a1c"))
		draw_rect(Rect2(tx - 9.0, 294.0, 18.0, 8.0), Color("#6b4a2f"))
		var flick: float = 0.5 + 0.5 * sin(_time * 11.0 + tx)
		var glow := Color(1.0, 0.62, 0.25, 0.10 + 0.05 * flick)
		draw_circle(Vector2(tx, 286.0), 34.0 + flick * 4.0, glow)
		draw_circle(Vector2(tx, 286.0), 20.0, Color(1.0, 0.55, 0.2, 0.12))
		draw_colored_polygon(PackedVector2Array([
			Vector2(tx, 270.0 - flick * 5.0), Vector2(tx + 7.0, 286.0), Vector2(tx, 296.0), Vector2(tx - 7.0, 286.0),
		]), Color("#ff9a3c"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(tx, 278.0 - flick * 3.0), Vector2(tx + 3.5, 288.0), Vector2(tx, 294.0), Vector2(tx - 3.5, 288.0),
		]), Color("#ffe08a"))


func _draw_merlons() -> void:
	var spans: Array = [
		[6.0, 26.0], [46.0, 66.0], [86.0, 106.0], [126.0, 146.0],
		[166.0, 186.0], [206.0, 226.0], [246.0, 266.0], [286.0, 314.0],
	]
	for span in spans:
		var x0: float = float(span[0])
		var x1: float = float(span[1])
		draw_rect(Rect2(x0, 206, x1 - x0, 34), Color("#4c4956"))
		draw_rect(Rect2(x0, 206, x1 - x0, 5), Color("#6b6675"))
		draw_rect(Rect2(x0, 206, x1 - x0, 34), Color(0.05, 0.04, 0.07, 0.5), false, 1.5)


func _draw_archers() -> void:
	if db == null:
		return
	var n: int = mini(db.archer_count, db.archer_spots.size())
	for i in n:
		var pos: Vector2 = db.archer_spots[i]
		_draw_archer(i, pos, 0.84)


func _draw_archer(index: int, pos: Vector2, s: float) -> void:
	var fire: float = archer_fire[index] if index < archer_fire.size() else 0.0
	var pull: float = 0.0
	if fire > 0.0:
		pull = sin((fire / 0.16) * PI)
	var breathe: float = sin(_time * 2.0 + float(index)) * 0.8
	draw_set_transform(pos + Vector2(0.0, breathe), 0.0, Vector2(s, s))
	# shadow on walkway
	_ellipse(Vector2(0, 0), 15.0, 4.0, Color(0, 0, 0, 0.3))
	# legs
	draw_line(Vector2(-4, -18), Vector2(-5, 0), Color("#2b2422"), 5.0)
	draw_line(Vector2(4, -18), Vector2(5, 0), Color("#2b2422"), 5.0)
	# tunic (Han archer: slate blue with leather vest)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-10, -44), Vector2(10, -44), Vector2(12, -16), Vector2(-12, -16),
	]), Color("#4c5a6b"))
	draw_rect(Rect2(-11, -36, 22, 13), Color("#6b4a2f"))
	draw_line(Vector2(-11, -27), Vector2(11, -27), Color("#c9a24b"), 2.0)
	# head with headband
	draw_circle(Vector2(0, -53), 8.5, Color("#e3b98f"))
	draw_rect(Rect2(-9, -60, 18, 5.0), Color("#9e2f2a"))
	draw_line(Vector2(7, -58), Vector2(16, -50 + pull * 2.0), Color("#9e2f2a"), 2.5)
	draw_circle(Vector2(3.5, -53), 1.2, Color("#231a18"))
	# bow arm & bow (facing right)
	var hand := Vector2(17.0 + pull * 2.0, -33.0)
	draw_line(Vector2(6, -40), hand, Color("#4c5a6b").lightened(0.15), 4.5)
	draw_arc(Vector2(21.0, -33.0), 17.0, -1.15, 1.15, 12, Color("#8a6a45"), 3.0)
	var top: Vector2 = Vector2(21.0, -33.0) + Vector2(cos(-1.15), sin(-1.15)) * 17.0
	var bottom: Vector2 = Vector2(21.0, -33.0) + Vector2(cos(1.15), sin(1.15)) * 17.0
	var string_mid: Vector2 = Vector2(8.0 - pull * 6.0, -33.0)
	draw_polyline(PackedVector2Array([top, string_mid, bottom]), Color("#e6dfcf"), 1.6)
	if fire > 0.0:
		draw_line(string_mid, Vector2(44, -33), Color("#fff2c4"), 2.2)
		draw_circle(Vector2(24, -33), 6.0 + pull * 4.0, Color(1.0, 0.85, 0.4, 0.35 * (1.0 - fire / 0.16)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_scaffold() -> void:
	# Two wooden galleries along the wall face: an upper row above the gate arch and a lower
	# row split either side of the gate. Slot coordinates come from content/config.json.
	_draw_ledge(Rect2(22, 342, 282, 11), [40.0, 96.0, 152.0, 208.0, 264.0], 386.0)
	_draw_ledge(Rect2(24, 448, 94, 11), [36.0, 86.0], 482.0)
	_draw_ledge(Rect2(214, 448, 106, 11), [226.0, 276.0], 482.0)


func _draw_ledge(rect: Rect2, brackets: Array, brace_y: float) -> void:
	draw_rect(rect, Color("#6b4a2f"))
	draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 4), Color("#8a6240"))
	draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y - 3.0, rect.size.x, 3), Color(0.1, 0.07, 0.05, 0.5))
	for raw in brackets:
		var bx: float = float(raw)
		draw_line(Vector2(bx, rect.position.y + rect.size.y), Vector2(bx + 20.0, brace_y), Color("#4c3320"), 4.0)
		draw_line(Vector2(bx + 20.0, rect.position.y + rect.size.y), Vector2(bx + 20.0, brace_y), Color("#4c3320"), 3.0)


## Faint "empty post" markers so the player can see how many slots are still open.
func _draw_slot_markers() -> void:
	if db == null:
		return
	var n: int = mini(garrison.size(), db.wall_hero_spots.size())
	for i in n:
		if String(garrison[i]) != "":
			continue
		var spot: Vector2 = db.wall_hero_spots[i]
		var c: Color = Color(0.96, 0.86, 0.64, 0.2)
		draw_arc(spot + Vector2(0.0, -26.0), 13.0, 0.0, TAU, 16, c, 1.6)
		draw_line(spot + Vector2(-4.0, -26.0), spot + Vector2(4.0, -26.0), c, 1.6)
		draw_line(spot + Vector2(0.0, -30.0), spot + Vector2(0.0, -22.0), c, 1.6)


func _draw_wall_heroes() -> void:
	if db == null:
		return
	var n: int = mini(garrison.size(), db.wall_hero_spots.size())
	for i in n:
		var id: String = String(garrison[i])
		if id == "":
			continue
		var lvl: int = int(wall_heroes.get(id, 0))
		if lvl <= 0:
			continue
		if _uses_sprite(id):
			continue
		var pos: Vector2 = db.wall_hero_spots[i]
		_draw_wall_hero(id, pos, 0.92)


## Name + level tags for every garrisoned wall hero, painted above the sprite children.
func _paint_hero_labels(canvas: CanvasItem) -> void:
	if db == null:
		return
	var n: int = mini(garrison.size(), db.wall_hero_spots.size())
	for i in n:
		var id: String = String(garrison[i])
		if id == "":
			continue
		var lvl: int = int(wall_heroes.get(id, 0))
		if lvl <= 0:
			continue
		var pos: Vector2 = db.wall_hero_spots[i]
		var d: Dictionary = db.hero_def(id)
		var accent: Color = db.color_of(String(d.get("accent", "#f0cf7a")), Palette.GOLD)
		var nm: String = String(d.get("name", id))
		# Sprite heroes are taller than the vector figures, so their tag floats a little higher.
		# Name-only tag: 15 slots sit close together, so the level line is left to the HUD cards.
		var tag_y: float = -100.0 if _uses_sprite(id) else -80.0
		canvas.draw_set_transform(pos, 0.0, Vector2(0.96, 0.96))
		canvas.draw_string_outline(FONT_BODY, Vector2(-40, tag_y), nm, HORIZONTAL_ALIGNMENT_CENTER, 80, 13, 3, Color(0.04, 0.03, 0.05, 0.95))
		canvas.draw_string(FONT_BODY, Vector2(-40, tag_y), nm, HORIZONTAL_ALIGNMENT_CENTER, 80, 13, accent.lightened(0.25))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_wall_hero(id: String, pos: Vector2, s: float) -> void:
	var d: Dictionary = db.hero_def(id)
	var accent: Color = db.color_of(String(d.get("accent", "#f0cf7a")), Palette.GOLD)
	draw_set_transform(pos, 0.0, Vector2(s, s))
	_ellipse(Vector2(0, 0), 15.0, 4.0, Color(0, 0, 0, 0.3))
	# legs
	draw_line(Vector2(-4, -18), Vector2(-5, 0), Color("#241f22"), 5.0)
	draw_line(Vector2(4, -18), Vector2(5, 0), Color("#241f22"), 5.0)
	# "visual" picks a hand-drawn figure; heroes with a "look" block get the data-driven figure
	# (robe / hat / beard / weapon); unknown visuals fall back to the generic accent figure.
	var visual: String = String(d.get("visual", id))
	var look: Variant = d.get("look", null)
	match visual:
		"zhang_fei":
			_draw_zhang_fei(accent)
		"zhao_yun":
			_draw_zhao_yun(accent)
		"huang_zhong":
			_draw_huang_zhong(accent)
		"zhuge_liang":
			_draw_zhuge_liang(accent)
		"hua_tuo":
			_draw_hua_tuo(accent)
		_:
			if look is Dictionary:
				_draw_look_hero(accent, String(d.get("glyph", "")), look as Dictionary)
			else:
				_draw_generic_hero(accent, String(d.get("glyph", "")))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Data-driven wall hero: content/heroes.json "look" = {robe, trim, cape, hat, beard, weapon, weapon_color}.
func _draw_look_hero(accent: Color, glyph: String, look: Dictionary) -> void:
	var robe: Color = Color.from_string(String(look.get("robe", "")), accent.darkened(0.45))
	var trim: Color = Color.from_string(String(look.get("trim", "")), accent.lightened(0.12))
	var weapon_color: Color = Color.from_string(String(look.get("weapon_color", "")), Color("#eef3f7"))
	var cape_hex: String = String(look.get("cape", ""))
	if cape_hex != "":
		var cape: Color = Color.from_string(cape_hex, robe.darkened(0.25))
		draw_colored_polygon(PackedVector2Array([
			Vector2(-8, -44), Vector2(-21, -32), Vector2(-17, -10), Vector2(-4, -18),
		]), cape)
	# robe + sash
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11, -44), Vector2(11, -44), Vector2(14, -16), Vector2(-14, -16),
	]), robe)
	draw_line(Vector2(-13, -28), Vector2(13, -28), trim, 3.0)
	draw_line(Vector2(2, -44), Vector2(7, -28), trim, 2.0)
	# shoulder guards
	draw_circle(Vector2(-11, -42), 4.6, trim.darkened(0.2))
	draw_circle(Vector2(11, -42), 4.6, trim.darkened(0.2))
	# head
	draw_circle(Vector2(0, -52), 8.5, Color("#e3b98f"))
	# eyes
	draw_circle(Vector2(-3.0, -52), 1.1, Color("#231a18"))
	draw_circle(Vector2(3.0, -52), 1.1, Color("#231a18"))
	_draw_hero_hat(String(look.get("hat", "band")), robe, trim, accent)
	_draw_hero_beard(String(look.get("beard", "none")))
	if glyph != "":
		draw_string(FONT_SERIF, Vector2(-8, -20), glyph, HORIZONTAL_ALIGNMENT_CENTER, 16, 13, accent.lightened(0.5))
	_draw_hero_weapon(String(look.get("weapon", "spear")), weapon_color, accent)


func _draw_hero_hat(hat: String, robe: Color, trim: Color, accent: Color) -> void:
	match hat:
		"helmet":
			draw_arc(Vector2(0, -54), 9.5, PI, TAU, 12, Color("#8f8777"), 4.0)
			draw_line(Vector2(0, -64), Vector2(0, -71), accent, 3.0)
			draw_circle(Vector2(0, -72), 2.4, accent.lightened(0.2))
		"taoist":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-8, -59), Vector2(-7, -73), Vector2(7, -73), Vector2(8, -59),
			]), robe.darkened(0.2))
			draw_line(Vector2(-7, -68), Vector2(7, -68), trim, 2.0)
			draw_line(Vector2(0, -73), Vector2(0, -79), trim, 2.0)
		"bun":
			draw_circle(Vector2(0, -62), 5.0, Color("#241d20"))
			draw_line(Vector2(-7, -63), Vector2(7, -63), trim, 2.0)
			draw_circle(Vector2(0, -62), 2.0, accent.lightened(0.3))
		"twin_bun":
			draw_circle(Vector2(-7, -60), 4.2, Color("#241d20"))
			draw_circle(Vector2(7, -60), 4.2, Color("#241d20"))
			draw_circle(Vector2(-7, -60), 1.7, accent.lightened(0.3))
			draw_circle(Vector2(7, -60), 1.7, accent.lightened(0.3))
			draw_line(Vector2(-8, -56), Vector2(8, -56), trim, 2.0)
		"lord":
			draw_rect(Rect2(-10, -63, 20, 6), Color("#2a2430"))
			draw_rect(Rect2(-10, -63, 20, 2), trim)
			for i in 3:
				var bx: float = -7.0 + float(i) * 7.0
				draw_line(Vector2(bx, -63), Vector2(bx, -68), trim, 1.8)
				draw_circle(Vector2(bx, -69), 1.5, trim.lightened(0.2))
		"scholar":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-10, -58), Vector2(-8, -70), Vector2(8, -70), Vector2(10, -58),
			]), robe.darkened(0.25))
			draw_line(Vector2(-8, -66), Vector2(8, -66), trim, 2.0)
			draw_line(Vector2(-8, -60), Vector2(8, -60), trim, 1.6)
		"crown":
			draw_rect(Rect2(-9, -62, 18, 5), Color("#2a2430"))
			draw_rect(Rect2(-9, -62, 18, 2), trim)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-8, -62), Vector2(-5, -70), Vector2(0, -63), Vector2(5, -70), Vector2(8, -62),
			]), trim)
		_:
			# band (headband with trailing tails)
			draw_rect(Rect2(-9, -60, 18, 5), accent.darkened(0.1))
			draw_line(Vector2(9, -57), Vector2(16, -48), accent, 2.5)
			draw_line(Vector2(8, -55), Vector2(14, -45), accent.darkened(0.15), 1.8)


func _draw_hero_beard(beard: String) -> void:
	match beard:
		"short":
			draw_line(Vector2(-2, -46), Vector2(-3, -39), Color("#241d20"), 2.6)
			draw_line(Vector2(2, -46), Vector2(2, -40), Color("#241d20"), 2.2)
		"long":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-6, -46), Vector2(6, -46), Vector2(4, -32), Vector2(0, -26), Vector2(-4, -32),
			]), Color("#1b1513"))
		"white":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-6, -46), Vector2(6, -46), Vector2(4, -31), Vector2(0, -25), Vector2(-4, -31),
			]), Color("#e6dfcf"))
		_:
			pass


func _draw_hero_weapon(weapon: String, wcol: Color, accent: Color) -> void:
	match weapon:
		"bow":
			draw_arc(Vector2(18, -36), 19.0, -1.2, 1.2, 12, Color("#7a5c3b"), 3.2)
			draw_line(Vector2(18, -55), Vector2(12, -36), Color("#e6dfcf"), 1.5)
			draw_line(Vector2(18, -17), Vector2(12, -36), Color("#e6dfcf"), 1.5)
		"blade":
			draw_line(Vector2(12, -40), Vector2(30, -68), Color("#6e5137"), 3.2)
			draw_colored_polygon(PackedVector2Array([
				Vector2(30, -68), Vector2(43, -74), Vector2(42, -58), Vector2(33, -56),
			]), wcol)
		"staff":
			draw_line(Vector2(15, -8), Vector2(21, -68), Color("#6e5137"), 3.0)
			draw_circle(Vector2(21, -72), 5.2, wcol)
			draw_circle(Vector2(21, -72), 2.2, Color(1, 1, 1, 0.75))
			draw_arc(Vector2(21, -72), 8.0, 0.0, TAU, 14, Color(accent.r, accent.g, accent.b, 0.55), 1.6)
		"fan":
			draw_colored_polygon(PackedVector2Array([
				Vector2(16, -34), Vector2(34, -50), Vector2(38, -40), Vector2(26, -26), Vector2(18, -26),
			]), wcol)
			draw_line(Vector2(16, -34), Vector2(26, -28), Color("#8a6a45"), 2.0)
		"sword":
			draw_line(Vector2(12, -34), Vector2(15, -42), Color("#6e5137"), 3.0)
			draw_line(Vector2(14, -40), Vector2(34, -62), wcol, 3.4)
			draw_line(Vector2(11, -39), Vector2(19, -45), Color("#d9b061"), 2.4)
		"scroll":
			draw_rect(Rect2(15, -40, 9, 18), wcol)
			draw_rect(Rect2(13, -42, 13, 3), Color("#8a6a45"))
			draw_rect(Rect2(13, -25, 13, 3), Color("#8a6a45"))
			draw_line(Vector2(18, -36), Vector2(18, -28), Color("#8a3a2a"), 1.6)
		"gourd":
			draw_circle(Vector2(20, -30), 6.0, wcol.darkened(0.3))
			draw_circle(Vector2(20, -38), 3.6, wcol.darkened(0.3))
			draw_line(Vector2(20, -42), Vector2(22, -47), Color("#5b3f28"), 2.0)
			draw_line(Vector2(19, -30), Vector2(21, -30), Color("#f0d9a8"), 1.6)
		_:
			# spear
			draw_line(Vector2(14, -38), Vector2(30, -70), Color("#6e5137"), 3.0)
			draw_colored_polygon(PackedVector2Array([
				Vector2(30, -70), Vector2(39, -68), Vector2(32, -59),
			]), wcol)
			draw_circle(Vector2(30, -66), 2.4, Color(accent.r, accent.g, accent.b, 0.85))


func _draw_generic_hero(accent: Color, glyph: String) -> void:
	# Mod-friendly fallback figure: accent-tinted tunic, headband, spear and a chest glyph.
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11, -44), Vector2(11, -44), Vector2(13, -16), Vector2(-13, -16),
	]), accent.darkened(0.45))
	draw_line(Vector2(-12, -28), Vector2(12, -28), accent.lightened(0.1), 3.0)
	draw_circle(Vector2(0, -52), 8.5, Color("#e3b98f"))
	draw_rect(Rect2(-9.5, -60, 19.0, 5.0), accent.darkened(0.1))
	draw_line(Vector2(9, -57), Vector2(16, -48), accent, 2.5)
	if glyph != "":
		draw_string(FONT_SERIF, Vector2(-8, -21), glyph, HORIZONTAL_ALIGNMENT_CENTER, 16, 14, accent.lightened(0.45))
	# spear
	draw_line(Vector2(14, -38), Vector2(31, -70), Color("#6e5137"), 3.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(31, -70), Vector2(40, -68), Vector2(33, -59),
	]), Color("#eef3f7"))
	draw_circle(Vector2(31, -66), 2.6, Color(accent.r, accent.g, accent.b, 0.85))


func _draw_zhang_fei(accent: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(-12, -44), Vector2(12, -44), Vector2(14, -16), Vector2(-14, -16),
	]), Color("#5a3a34"))
	draw_line(Vector2(-13, -28), Vector2(13, -28), accent, 3.0)
	draw_circle(Vector2(0, -52), 9.0, Color("#c98a6a"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11, -58), Vector2(0, -68), Vector2(11, -58),
	]), Color("#2a2224"))
	# bushy beard
	draw_colored_polygon(PackedVector2Array([
		Vector2(-8, -48), Vector2(8, -48), Vector2(6, -34), Vector2(0, -30), Vector2(-6, -34),
	]), Color("#1b1513"))
	# serpent spear
	draw_line(Vector2(14, -40), Vector2(34, -66), Color("#6e5137"), 3.5)
	draw_colored_polygon(PackedVector2Array([
		Vector2(34, -66), Vector2(44, -62), Vector2(40, -54), Vector2(33, -58),
	]), Color("#d7dde2"))


func _draw_zhao_yun(accent: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11, -44), Vector2(11, -44), Vector2(13, -16), Vector2(-13, -16),
	]), Color("#c9d2dc"))
	draw_line(Vector2(-12, -28), Vector2(12, -28), Color("#8fa2b8"), 3.0)
	draw_circle(Vector2(0, -52), 8.5, Color("#e3b98f"))
	draw_arc(Vector2(0, -54), 9.5, PI, TAU, 10, Color("#dfe6f0"), 4.0)
	draw_line(Vector2(0, -64), Vector2(0, -72), Color("#9e2f2a"), 3.0)
	# spear
	draw_line(Vector2(15, -38), Vector2(30, -72), Color("#6e5137"), 3.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(30, -72), Vector2(38, -70), Vector2(31, -62),
	]), Color("#eef3f7"))
	# small dragon-flame accent
	draw_circle(Vector2(30, -68), 3.0, Color(accent.r, accent.g, accent.b, 0.8))


func _draw_huang_zhong(accent: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11, -44), Vector2(11, -44), Vector2(13, -16), Vector2(-13, -16),
	]), Color("#7a6a3e"))
	draw_line(Vector2(-12, -28), Vector2(12, -28), accent, 3.0)
	draw_circle(Vector2(0, -52), 8.5, Color("#d9a97f"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-9, -58), Vector2(0, -66), Vector2(9, -58),
	]), Color("#5a4a2e"))
	# white beard
	draw_line(Vector2(-2, -46), Vector2(-4, -32), Color("#e6dfcf"), 4.0)
	# big bow
	draw_arc(Vector2(18, -36), 20.0, -1.2, 1.2, 14, Color("#7a5c3b"), 3.5)
	draw_line(Vector2(18, -56), Vector2(12, -36), Color("#e6dfcf"), 1.5)
	draw_line(Vector2(18, -16), Vector2(12, -36), Color("#e6dfcf"), 1.5)


func _draw_zhuge_liang(accent: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11, -44), Vector2(11, -44), Vector2(15, -16), Vector2(-15, -16),
	]), Color("#3d5a6e"))
	draw_line(Vector2(-13, -28), Vector2(13, -28), accent.lightened(0.1), 3.0)
	draw_circle(Vector2(0, -52), 8.5, Color("#e3b98f"))
	# scholar hat (纶巾)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-10, -58), Vector2(-8, -70), Vector2(8, -70), Vector2(10, -58),
	]), Color("#2b3a48"))
	draw_line(Vector2(-8, -66), Vector2(8, -66), accent, 2.0)
	# feather fan
	draw_colored_polygon(PackedVector2Array([
		Vector2(16, -34), Vector2(34, -50), Vector2(38, -40), Vector2(26, -26), Vector2(18, -26),
	]), Color("#e8e2d2"))
	draw_line(Vector2(16, -34), Vector2(26, -28), Color("#8a6a45"), 2.0)


func _draw_hua_tuo(accent: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11, -44), Vector2(11, -44), Vector2(15, -16), Vector2(-15, -16),
	]), Color("#3f6b52"))
	draw_line(Vector2(-13, -28), Vector2(13, -28), accent.lightened(0.15), 3.0)
	draw_circle(Vector2(0, -52), 8.5, Color("#e3b98f"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-9, -58), Vector2(0, -66), Vector2(9, -58),
	]), Color("#3f5c50"))
	draw_line(Vector2(-2, -46), Vector2(-4, -34), Color("#e6dfcf"), 4.0)
	# medicine gourd
	draw_circle(Vector2(20, -30), 6.0, Color("#b8873e"))
	draw_circle(Vector2(20, -38), 3.6, Color("#b8873e"))
	draw_line(Vector2(20, -42), Vector2(22, -47), Color("#5b3f28"), 2.0)
	draw_line(Vector2(19, -30), Vector2(21, -30), Color("#f0d9a8"), 1.6)


func _draw_cracks() -> void:
	if hp_ratio > 0.7:
		return
	var c1 := PackedVector2Array([
		Vector2(60, 276), Vector2(74, 312), Vector2(62, 336), Vector2(80, 372), Vector2(72, 402),
	])
	draw_polyline(c1, Color(0.05, 0.04, 0.06, 0.8), 2.4)
	if hp_ratio <= 0.45:
		var c2 := PackedVector2Array([
			Vector2(244, 286), Vector2(228, 320), Vector2(240, 352), Vector2(222, 390),
		])
		draw_polyline(c2, Color(0.05, 0.04, 0.06, 0.8), 2.4)
		draw_line(Vector2(74, 312), Vector2(96, 300), Color(0.05, 0.04, 0.06, 0.7), 2.0)
	if hp_ratio <= 0.25:
		var c3 := PackedVector2Array([
			Vector2(160, 262), Vector2(150, 292), Vector2(168, 318), Vector2(152, 348), Vector2(164, 380),
		])
		draw_polyline(c3, Color(0.05, 0.04, 0.06, 0.85), 2.6)
		draw_line(Vector2(228, 320), Vector2(204, 334), Color(0.05, 0.04, 0.06, 0.7), 2.0)


func _ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	var segments: int = 16
	for i in segments:
		var a: float = float(i) / float(segments) * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)
