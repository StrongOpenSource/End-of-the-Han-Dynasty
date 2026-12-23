class_name HeroUnit
extends Node2D
## 关羽 — 出阵武将：站在城墙外阵前、自动索敌迎敌。Purely visual; main.gd owns HP/combat/movement.

const FONT_BODY: Font = preload("res://assets/fonts/HanmoHand.ttf")
const FONT_SERIF: Font = preload("res://assets/fonts/HanmoHand.ttf")

var max_hp: float = 300.0
var hp: float = 300.0
var down: bool = false
var down_left: float = 0.0
var swing_timer: float = 0.0
var hit_flash: float = 0.0
var drum_aura: bool = false
var moving: bool = false
var walk_time: float = 0.0
var visuals: VisualLibrary = null
var visual_id: String = "guan_yu"
var _time: float = 0.0


## Optional sprite override for the main hero (content/visuals.json record matching main_hero.visual).
func configure_visuals(lib: VisualLibrary, vid: String) -> void:
	visuals = lib
	visual_id = vid
	if visuals != null and visuals.has_sprite(visual_id):
		texture_filter = visuals.filter_of(visual_id)
	queue_redraw()


func _ready() -> void:
	queue_redraw()


func set_hp(current: float, maximum: float) -> void:
	hp = current
	max_hp = maximum
	queue_redraw()


func trigger_swing() -> void:
	swing_timer = 0.24
	queue_redraw()


func flash_hit() -> void:
	hit_flash = 0.1


func set_down(is_down: bool, seconds: float = 0.0) -> void:
	down = is_down
	down_left = seconds
	queue_redraw()


func tick_visual(dt: float) -> void:
	_time += dt
	if moving and not down:
		walk_time += dt
	if swing_timer > 0.0:
		swing_timer = maxf(0.0, swing_timer - dt)
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - dt)
		modulate = Color(1.6, 1.0, 0.95) if hit_flash > 0.0 else Color.WHITE
	elif modulate != Color.WHITE:
		modulate = Color.WHITE
	if down:
		down_left = maxf(0.0, down_left - dt)
	queue_redraw()


func _draw() -> void:
	var s: float = 1.28
	var bob: float = 0.0
	if not down:
		bob = absf(sin(walk_time * 9.0)) * 2.4 if moving else sin(_time * 3.0) * 1.2
	# shadow
	_ellipse(Vector2(0, 2), 24.0 * s, 6.0 * s, Color(0, 0, 0, 0.36))
	if drum_aura and not down:
		var pulse: float = 0.5 + 0.5 * sin(_time * 6.0)
		draw_arc(Vector2(0, -2), 32.0 + pulse * 4.0, 0.0, TAU, 28, Color(0.95, 0.35, 0.25, 0.55), 3.0)
		draw_circle(Vector2(0, -2), 30.0, Color(0.95, 0.35, 0.25, 0.08))
	if visuals != null and visuals.has_sprite(visual_id):
		var anim: String = "idle"
		if down:
			anim = "down"
		elif swing_timer > 0.0:
			anim = "attack"
		elif moving:
			anim = "walk"
		var frame: Dictionary = visuals.frame_for(visual_id, anim, _time)
		if not frame.is_empty():
			draw_set_transform(Vector2(0.0, bob), 0.0, Vector2.ONE)
			draw_texture_rect_region(frame["texture"], VisualLibrary.dest_rect(frame, Vector2.ZERO, 1.0), frame["region"])
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_draw_overhead(s)
			return
	draw_set_transform(Vector2(0.0, bob), 0.0, Vector2.ONE)
	if down:
		_draw_down_pose(s)
	else:
		_draw_standing(s)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_overhead(s)


func _draw_standing(s: float) -> void:
	# legs & boots (stride when marching out to meet the enemy)
	var stride: float = sin(walk_time * 11.0) * 6.0 * s if moving else 0.0
	draw_line(Vector2(-7 * s, -20 * s), Vector2(-8 * s - stride * 0.5, 0), Color("#24302b"), 7.0 * s)
	draw_line(Vector2(7 * s, -20 * s), Vector2(8 * s + stride * 0.5, 0), Color("#24302b"), 7.0 * s)
	draw_line(Vector2(-12 * s - stride * 0.5, -1), Vector2(-3 * s - stride * 0.5, -1), Color("#1a1512"), 5.0 * s)
	draw_line(Vector2(4 * s + stride * 0.5, -1), Vector2(13 * s + stride * 0.5, -1), Color("#1a1512"), 5.0 * s)
	# flowing green cape behind
	draw_colored_polygon(PackedVector2Array([
		Vector2(-8 * s, -58 * s), Vector2(-30 * s, -34 * s), Vector2(-24 * s, -8 * s), Vector2(-4 * s, -22 * s),
	]), Color("#1f5a3f"))
	# robe
	draw_colored_polygon(PackedVector2Array([
		Vector2(-15 * s, -58 * s), Vector2(15 * s, -58 * s),
		Vector2(20 * s, -16 * s), Vector2(-20 * s, -16 * s),
	]), Color("#2f7a52"))
	draw_line(Vector2(-18 * s, -34 * s), Vector2(18 * s, -34 * s), Color("#d9b061"), 3.5 * s)
	draw_line(Vector2(2 * s, -58 * s), Vector2(8 * s, -34 * s), Color("#d9b061"), 2.5 * s)
	# shoulder armor
	draw_circle(Vector2(-15 * s, -54 * s), 8.0 * s, Color("#c9a24b"))
	draw_circle(Vector2(15 * s, -54 * s), 8.0 * s, Color("#c9a24b"))
	draw_circle(Vector2(15 * s, -54 * s), 4.5 * s, Color("#8a6c2e"))
	# head: red face, long beard, green scarf
	draw_circle(Vector2(2 * s, -72 * s), 11.5 * s, Color("#b5453a"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-9 * s, -80 * s), Vector2(0, -92 * s), Vector2(12 * s, -82 * s), Vector2(12 * s, -78 * s), Vector2(-9 * s, -76 * s),
	]), Color("#2f7a52"))
	draw_line(Vector2(-8 * s, -78 * s), Vector2(12 * s, -80 * s), Color("#d9b061"), 2.5 * s)
	# eyes + brows
	draw_line(Vector2(1 * s, -75 * s), Vector2(6 * s, -76 * s), Color("#1c1210"), 2.0 * s)
	draw_line(Vector2(9 * s, -76 * s), Vector2(13 * s, -74 * s), Color("#1c1210"), 2.0 * s)
	# long beard
	draw_colored_polygon(PackedVector2Array([
		Vector2(-2 * s, -66 * s), Vector2(9 * s, -66 * s), Vector2(7 * s, -40 * s), Vector2(2 * s, -30 * s), Vector2(-3 * s, -44 * s),
	]), Color("#17130f"))
	# guandao (Green Dragon Crescent Blade)
	var grip := Vector2(16 * s, -44 * s)
	var ang: float = -1.25
	if swing_timer > 0.0:
		var p: float = 1.0 - swing_timer / 0.24
		var e: float = 1.0 - pow(1.0 - p, 2.0)
		ang = lerpf(-1.7, 0.35, e)
	var tip: Vector2 = grip + Vector2(cos(ang), sin(ang)) * 58.0 * s
	draw_line(Vector2(12 * s, -50 * s), grip, Color("#c9a24b"), 7.0 * s)
	draw_line(grip, tip, Color("#5b3f28"), 5.0 * s)
	# blade: crescent along the pole end
	var dir: Vector2 = Vector2(cos(ang), sin(ang))
	var nrm: Vector2 = Vector2(-dir.y, dir.x)
	var blade := PackedVector2Array([
		tip - dir * 4.0 * s + nrm * 4.0 * s,
		tip + dir * 10.0 * s + nrm * 16.0 * s,
		tip + dir * 26.0 * s + nrm * 4.0 * s,
		tip + dir * 14.0 * s - nrm * 2.0 * s,
		tip - dir * 4.0 * s - nrm * 2.0 * s,
	])
	draw_colored_polygon(blade, Color("#dfe7ea"))
	draw_line(tip + dir * 2.0 * s, tip + dir * 20.0 * s, Color("#9fb2b8"), 2.0 * s)
	# slash arc during swing
	if swing_timer > 0.0:
		var p2: float = 1.0 - swing_timer / 0.24
		var arc_a: float = lerpf(-1.2, 0.55, p2)
		var alpha: float = sin(p2 * PI)
		draw_arc(grip, 74.0 * s, arc_a - 0.7, arc_a, 12, Color(0.95, 1.0, 0.85, 0.75 * alpha), 7.0)
		draw_arc(grip, 62.0 * s, arc_a - 0.5, arc_a, 10, Color(0.95, 1.0, 0.85, 0.35 * alpha), 4.0)


func _draw_down_pose(s: float) -> void:
	# kneeling, weapon planted in the ground
	draw_line(Vector2(-6 * s, -14 * s), Vector2(-14 * s, 0), Color("#24302b"), 7.0 * s)
	draw_line(Vector2(6 * s, -14 * s), Vector2(16 * s, -1), Color("#24302b"), 7.0 * s)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-14 * s, -44 * s), Vector2(12 * s, -46 * s),
		Vector2(20 * s, -12 * s), Vector2(-16 * s, -10 * s),
	]), Color("#2f7a52"))
	draw_circle(Vector2(-2 * s, -54 * s), 11.0 * s, Color("#b5453a"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-12 * s, -62 * s), Vector2(-2 * s, -72 * s), Vector2(9 * s, -62 * s),
	]), Color("#2f7a52"))
	draw_line(Vector2(20 * s, -40 * s), Vector2(30 * s, -6 * s), Color("#5b3f28"), 5.0 * s)


func _draw_overhead(s: float) -> void:
	var top: float = -104.0 * s
	var hero_name: String = ContentDB.shared().main_hero_name
	# 出阵武将 tag (distinguishes the field general from 守城武将 on the wall)
	draw_string_outline(FONT_BODY, Vector2(-60, top - 17.0), "出阵武将", HORIZONTAL_ALIGNMENT_CENTER, 120, 12, 3, Color(0.05, 0.04, 0.05, 0.9))
	draw_string(FONT_BODY, Vector2(-60, top - 17.0), "出阵武将", HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color("#e6c98a"))
	# name
	draw_string_outline(FONT_SERIF, Vector2(-60, top), hero_name, HORIZONTAL_ALIGNMENT_CENTER, 120, 17, 4, Color(0.05, 0.04, 0.05, 0.9))
	draw_string(FONT_SERIF, Vector2(-60, top), hero_name, HORIZONTAL_ALIGNMENT_CENTER, 120, 17, Color("#f0cf7a"))
	# hp bar
	var w: float = 74.0
	var h: float = 7.0
	var by: float = top + 8.0
	draw_rect(Rect2(-w * 0.5 - 1.0, by - 1.0, w + 2.0, h + 2.0), Color(0.05, 0.04, 0.05, 0.8))
	var ratio: float = clampf(hp / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0
	draw_rect(Rect2(-w * 0.5, by, w * ratio, h), Color("#63c27a") if not down else Color("#7d7468"))
	if down:
		draw_string_outline(FONT_BODY, Vector2(-80, by + 30.0), "负伤 %.1fs" % down_left, HORIZONTAL_ALIGNMENT_CENTER, 160, 15, 4, Color(0.05, 0.04, 0.05, 0.9))
		draw_string(FONT_BODY, Vector2(-80, by + 30.0), "负伤 %.1fs" % down_left, HORIZONTAL_ALIGNMENT_CENTER, 160, 15, Color("#f2c27a"))


func _ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	var segments: int = 18
	for i in segments:
		var a: float = float(i) / float(segments) * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)
