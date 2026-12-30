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
var _down_time: float = 0.0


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
	_down_time = _down_time + dt if down else 0.0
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
	SpriteArt.ellipse(self, Vector2(0, 0), 24.0 * s, 6.5 * s, Color(0, 0, 0, 0.34))
	if drum_aura and not down:
		var pulse: float = 0.5 + 0.5 * sin(_time * 6.0)
		draw_arc(Vector2(0, -2), 32.0 + pulse * 4.0, 0.0, TAU, 28, Color(0.95, 0.35, 0.25, 0.7), 3.0)
	if visuals != null:
		var vid: String = visual_id if visuals.has_sprite(visual_id) else SpriteArt.FALLBACK_HERO
		var anim: String = "idle"
		var t: float = _time
		if down:
			anim = "down"
			t = _down_time
		elif swing_timer > 0.0:
			anim = "attack"
			t = SpriteArt.stretched_time(visuals, vid, anim, 1.0 - swing_timer / 0.24)
		elif moving:
			anim = "walk"
			t = walk_time
		SpriteArt.draw_frame(self, visuals, vid, anim, t, Vector2.ZERO, s)
	_draw_overhead(s)


func _draw_overhead(s: float) -> void:
	var top: float = -90.0 * s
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
