class_name Enemy
extends Node2D
## One enemy unit. Logic (movement, attacking, status ticks) is driven by main.gd;
## this node owns the stylised ink-wash drawing and short visual timers.

var type_id: String = "huangjin"
var visual: String = "huangjin"
var display_name: String = ""
var title_text: String = ""
var is_boss: bool = false

var max_hp: float = 1.0
var hp: float = 1.0
var speed: float = 40.0
var armor: float = 0.0
var bounty: int = 0
var dmg: float = 0.0
var atk_interval: float = 1.0
var atk_timer: float = 0.0
var wall_dmg: float = 0.0
var radius: float = 20.0
var body_scale: float = 1.0
var lane_offset: float = 0.0
var stop_x: float = 0.0
var progress: float = 0.0

var stun_timer: float = 0.0
var burn_time: float = 0.0
var burn_dps: float = 0.0
var burn_tick: float = 0.0
## Slow effect: speed_factor < 1 slows movement and attack rate while slow_timer > 0.
var slow_timer: float = 0.0
var slow_factor: float = 1.0
var heal_power: float = 0.0
var heal_interval: float = 0.0
var heal_timer: float = 0.0
var heal_range: float = 0.0

var alive: bool = true
var flash_timer: float = 0.0
var attack_anim: float = 0.0
var attack_time: float = 0.0
var attack_visual_left: float = 0.0
var attack_visual_duration: float = 0.0
var dying: bool = false
var death_time: float = 0.0
var death_duration: float = 0.0
var walk_time: float = 0.0
var moving: bool = true

var _turban: Color = Color("#d7a63a")
var _cloth: Color = Color("#6f5a45")
var _accent: Color = Color("#b8452f")
var _skin: Color = Color("#e3b98f")
var _visuals: VisualLibrary = null


func setup(stats: Dictionary, lane_offset_px: float, visuals: VisualLibrary = null) -> void:
	type_id = String(stats["type"])
	visual = String(stats.get("visual", type_id))
	_visuals = visuals
	if _visuals != null and _visuals.has_sprite(visual):
		texture_filter = _visuals.filter_of(visual)
		attack_visual_duration = _visuals.anim_duration(visual, "attack")
		death_duration = _visuals.anim_duration(visual, "down")
	display_name = String(stats["name"])
	is_boss = bool(stats["is_boss"])
	max_hp = float(stats["max_hp"])
	hp = max_hp
	speed = float(stats["speed"])
	armor = float(stats["armor"])
	bounty = int(stats["bounty"])
	dmg = float(stats["dmg"])
	atk_interval = float(stats["atk_interval"])
	wall_dmg = float(stats["wall_dmg"])
	radius = float(stats["radius"])
	body_scale = float(stats["scale"])
	heal_power = float(stats["heal_power"])
	heal_interval = float(stats["heal_interval"])
	heal_range = float(stats["heal_range"])
	heal_timer = heal_interval
	lane_offset = lane_offset_px
	atk_timer = atk_interval * 0.5
	walk_time = lane_offset_px * 0.13
	if stats.has("turban"):
		_turban = stats["turban"]
	if stats.has("cloth"):
		_cloth = stats["cloth"]
	if stats.has("accent"):
		_accent = stats["accent"]
	title_text = String(stats.get("title", "")) if is_boss else ""
	queue_redraw()


func hp_ratio() -> float:
	return clampf(hp / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0


func take_raw_damage(amount: float) -> void:
	if not alive or amount <= 0.0:
		return
	hp -= amount
	flash_timer = 0.09
	if hp <= 0.0:
		hp = 0.0
	queue_redraw()


func apply_stun(seconds: float) -> void:
	if not alive:
		return
	stun_timer = maxf(stun_timer, seconds)
	queue_redraw()


func apply_burn(dps: float, seconds: float) -> void:
	if not alive:
		return
	burn_dps = maxf(burn_dps, dps)
	burn_time = maxf(burn_time, seconds)
	queue_redraw()


## Applies (or refreshes) a slow: factor is the speed multiplier (0.5 = half speed).
func apply_slow(factor: float, seconds: float) -> void:
	if not alive or seconds <= 0.0:
		return
	var f: float = clampf(factor, 0.1, 1.0)
	if slow_timer <= 0.0:
		slow_factor = f
	else:
		slow_factor = minf(slow_factor, f)
	slow_timer = maxf(slow_timer, seconds)
	queue_redraw()


func slow_multiplier() -> float:
	return clampf(slow_factor, 0.1, 1.0) if slow_timer > 0.0 else 1.0


func heal(amount: float) -> void:
	if not alive:
		return
	hp = minf(max_hp, hp + amount)
	queue_redraw()


## Starts the short melee lunge plus the sprite attack animation (when the visual has one).
func start_attack() -> void:
	if not alive:
		return
	attack_anim = 0.25
	attack_time = 0.0
	attack_visual_left = attack_visual_duration
	queue_redraw()


func tick_visual(dt: float, is_moving: bool) -> void:
	walk_time += dt
	moving = is_moving
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - dt)
		modulate = Color(1.0 + 0.9 * (flash_timer / 0.09), 1.0 + 0.75 * (flash_timer / 0.09), 1.0 + 0.6 * (flash_timer / 0.09))
	elif modulate != Color.WHITE:
		modulate = Color.WHITE
	if attack_anim > 0.0:
		attack_anim = maxf(0.0, attack_anim - dt)
	if attack_visual_left > 0.0:
		attack_time += dt
		attack_visual_left = maxf(0.0, attack_visual_left - dt)
	if _uses_sprite():
		# Sprite actors must redraw every tick so idle / walk / attack frames advance.
		queue_redraw()
	elif stun_timer > 0.0 or burn_time > 0.0 or slow_timer > 0.0 or attack_anim > 0.0:
		queue_redraw()


func start_death() -> void:
	alive = false
	z_index = 1
	if _uses_sprite() and death_duration > 0.0:
		dying = true
		death_time = 0.0
		queue_redraw()
		var tw: Tween = create_tween()
		tw.tween_method(_set_death_time, 0.0, death_duration, death_duration)
		tw.tween_interval(0.25)
		tw.tween_property(self, "modulate:a", 0.0, 0.2)
		tw.tween_callback(queue_free)
		return
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(self, "modulate", Color(0.7, 0.55, 0.5, 0.0), 0.28)
	tw.tween_property(self, "scale", Vector2(1.15, 0.7), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "rotation", 0.35, 0.28)
	tw.chain().tween_callback(queue_free)


func _set_death_time(t: float) -> void:
	death_time = t
	queue_redraw()


func _uses_sprite() -> bool:
	return _visuals != null and _visuals.has_sprite(visual)


## Current sprite animation: down > attack > walk > idle.
func sprite_anim() -> String:
	if dying:
		return "down"
	if attack_visual_left > 0.0 or attack_anim > 0.0:
		return "attack"
	if moving and stun_timer <= 0.0:
		return "walk"
	return "idle"


func _sprite_time(anim: String) -> float:
	match anim:
		"down":
			return death_time
		"attack":
			return attack_time
		_:
			return walk_time


# =====================================================================
# Drawing
# =====================================================================

func _draw() -> void:
	var s: float = body_scale
	var bob: float = 0.0
	if moving and stun_timer <= 0.0:
		bob = sin(walk_time * 10.0) * 1.6 * s
	var lunge: float = 0.0
	if attack_anim > 0.0:
		lunge = -9.0 * sin(attack_anim / 0.25 * PI) * s
	# A visuals.json record with this id replaces the vector figure with a sprite (single / sheet / atlas).
	if _uses_sprite():
		_draw_sprite_visual(s, bob, lunge)
		if not dying:
			_draw_status(s)
			_draw_health_bar(s)
		return
	draw_set_transform(Vector2(0.0, bob), 0.0, Vector2.ONE)
	# "visual" chooses the hand-drawn figure; mod enemies can reuse any existing visual or omit
	# it to fall back to a footman tinted with their own turban / cloth / accent colours.
	match visual:
		"huangjin":
			_draw_footman(s, lunge)
		"liukou":
			_draw_liukou(s, lunge)
		"lishi":
			_draw_lishi(s, lunge)
		"tieqi":
			_draw_tieqi(s, lunge)
		"dunbing":
			_draw_dunbing(s, lunge)
		"daoshi":
			_draw_daoshi(s, lunge)
		"zhang_jiao":
			_draw_zhang_jiao(s, lunge)
		"hua_xiong":
			_draw_hua_xiong(s, lunge)
		"lv_bu":
			_draw_lv_bu(s, lunge)
		"dong_zhuo":
			_draw_dong_zhuo(s, lunge)
		"tiangong":
			_draw_tiangong(s, lunge)
		_:
			if is_boss:
				_draw_boss_aura(s, _accent)
			_draw_footman(s, lunge)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_status(s)
	_draw_health_bar(s)


func _draw_sprite_visual(s: float, bob: float, lunge: float) -> void:
	# Ground shadow under the sprite so the character does not look like it is floating.
	if not dying:
		_ellipse(Vector2(0, 2), 18.0 * s, 5.0 * s, Color(0, 0, 0, 0.32))
	var anim: String = sprite_anim()
	var frame: Dictionary = _visuals.frame_for(visual, anim, _sprite_time(anim))
	if frame.is_empty():
		return
	var offset := Vector2.ZERO if dying else Vector2(lunge, bob)
	draw_set_transform(offset, 0.0, Vector2.ONE)
	draw_texture_rect_region(frame["texture"], VisualLibrary.dest_rect(frame, Vector2.ZERO, s), frame["region"])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_footman(s: float, lunge: float) -> void:
	_ellipse(Vector2(0, 2), 20.0 * s, 5.5 * s, Color(0, 0, 0, 0.32))
	var step: float = sin(walk_time * 9.0) * 4.0 * s
	# legs
	draw_line(Vector2(-5 * s, -20 * s), Vector2(-6 * s + step, 0), Color("#2b2422"), 5.5 * s)
	draw_line(Vector2(5 * s, -20 * s), Vector2(6 * s - step, 0), Color("#2b2422"), 5.5 * s)
	# tunic
	var body := PackedVector2Array([
		Vector2(-12 * s, -46 * s), Vector2(12 * s, -46 * s),
		Vector2(15 * s, -16 * s), Vector2(-15 * s, -16 * s),
	])
	draw_colored_polygon(body, _cloth)
	draw_line(Vector2(-14 * s, -26 * s), Vector2(14 * s, -26 * s), _accent, 3.0 * s)
	# arm + spear
	var hand := Vector2(-14 * s + lunge, -34 * s)
	draw_line(Vector2(4 * s, -42 * s), hand, _cloth.lightened(0.12), 5.0 * s)
	draw_line(Vector2(22 * s, -50 * s + bob_spear()), hand + Vector2(-22 * s, -2 * s), Color("#8a6a45"), 3.0 * s)
	draw_colored_polygon(PackedVector2Array([
		hand + Vector2(-22 * s, -2 * s), hand + Vector2(-32 * s, -4 * s), hand + Vector2(-23 * s, 3 * s),
	]), Color("#cfd4d8"))
	# head + turban
	draw_circle(Vector2(0, -55 * s), 9.5 * s, _skin)
	draw_rect(Rect2(-10 * s, -63 * s, 20 * s, 6 * s), _turban)
	draw_circle(Vector2(0, -64 * s), 4.0 * s, _turban.darkened(0.12))
	# face
	draw_circle(Vector2(-3.5 * s, -55 * s), 1.2 * s, Color("#231a18"))
	draw_circle(Vector2(3.0 * s, -55 * s), 1.2 * s, Color("#231a18"))


func bob_spear() -> float:
	return 0.0


func _draw_liukou(s: float, lunge: float) -> void:
	_ellipse(Vector2(0, 2), 18.0 * s, 5.0 * s, Color(0, 0, 0, 0.3))
	var step: float = sin(walk_time * 15.0) * 6.0 * s
	draw_line(Vector2(-4 * s, -18 * s), Vector2(-10 * s + step, 0), Color("#1f1d22"), 5.0 * s)
	draw_line(Vector2(4 * s, -18 * s), Vector2(10 * s - step, 0), Color("#1f1d22"), 5.0 * s)
	# leaning torso
	var body := PackedVector2Array([
		Vector2(-9 * s, -42 * s), Vector2(12 * s, -42 * s),
		Vector2(16 * s, -14 * s), Vector2(-12 * s, -14 * s),
	])
	draw_colored_polygon(body, _cloth)
	draw_line(Vector2(-12 * s, -30 * s), Vector2(12 * s, -30 * s), _accent, 2.5 * s)
	# hood
	draw_circle(Vector2(-2 * s, -50 * s), 9.0 * s, _turban)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11 * s, -50 * s), Vector2(-2 * s, -62 * s), Vector2(7 * s, -50 * s),
	]), _turban.lightened(0.08))
	draw_circle(Vector2(-5 * s, -49 * s), 1.3 * s, Color("#f0d36a"))
	# twin daggers
	var hand := Vector2(-16 * s + lunge, -30 * s)
	draw_line(Vector2(0, -38 * s), hand, _cloth.lightened(0.15), 4.0 * s)
	draw_line(hand, hand + Vector2(-16 * s, -6 * s), Color("#d7dde2"), 2.6 * s)
	draw_line(hand + Vector2(2 * s, -4 * s), hand + Vector2(-8 * s, 10 * s), Color("#c2c9cf"), 2.2 * s)
	# speed streaks
	if moving:
		draw_line(Vector2(22 * s, -34 * s), Vector2(36 * s, -34 * s), Color(1, 1, 1, 0.18), 2.0)
		draw_line(Vector2(20 * s, -22 * s), Vector2(31 * s, -22 * s), Color(1, 1, 1, 0.12), 2.0)


func _draw_lishi(s: float, lunge: float) -> void:
	_ellipse(Vector2(0, 2), 28.0 * s, 7.0 * s, Color(0, 0, 0, 0.34))
	var step: float = sin(walk_time * 7.0) * 4.0 * s
	draw_line(Vector2(-9 * s, -22 * s), Vector2(-10 * s + step, 0), Color("#2b2422"), 8.0 * s)
	draw_line(Vector2(9 * s, -22 * s), Vector2(10 * s - step, 0), Color("#2b2422"), 8.0 * s)
	# massive torso
	var body := PackedVector2Array([
		Vector2(-20 * s, -52 * s), Vector2(20 * s, -52 * s),
		Vector2(24 * s, -18 * s), Vector2(-24 * s, -18 * s),
	])
	draw_colored_polygon(body, _cloth)
	draw_line(Vector2(-23 * s, -28 * s), Vector2(23 * s, -28 * s), _accent, 4.0 * s)
	# shoulder pads
	draw_circle(Vector2(-19 * s, -48 * s), 8.0 * s, _cloth.lightened(0.12))
	draw_circle(Vector2(19 * s, -48 * s), 8.0 * s, _cloth.lightened(0.12))
	# big club
	var grip := Vector2(-18 * s + lunge, -36 * s)
	draw_line(Vector2(-6 * s, -46 * s), grip, _cloth.lightened(0.1), 7.0 * s)
	draw_line(grip, Vector2(-44 * s, -64 * s), Color("#6e5137"), 5.0 * s)
	draw_circle(Vector2(-47 * s, -66 * s), 9.0 * s, Color("#5a4433"))
	draw_circle(Vector2(-50 * s, -68 * s), 3.0 * s, Color("#9b8a72"))
	# head
	draw_circle(Vector2(0, -61 * s), 11.0 * s, _skin)
	draw_rect(Rect2(-11 * s, -70 * s, 22 * s, 6.5 * s), _turban)
	draw_circle(Vector2(0, -72 * s), 4.0 * s, _turban.darkened(0.15))
	draw_circle(Vector2(-4 * s, -60 * s), 1.4 * s, Color("#231a18"))
	draw_circle(Vector2(3 * s, -60 * s), 1.4 * s, Color("#231a18"))
	draw_line(Vector2(-4 * s, -54 * s), Vector2(4 * s, -54 * s), Color("#3a2620"), 2.0 * s)


func _draw_tieqi(s: float, lunge: float) -> void:
	_ellipse(Vector2(0, 4), 36.0 * s, 7.0 * s, Color(0, 0, 0, 0.34))
	var gallop: float = sin(walk_time * 13.0) * 7.0 * s
	# horse legs
	var leg_col := Color("#33221f")
	draw_line(Vector2(-20 * s, -18 * s), Vector2(-22 * s + gallop, 2), leg_col, 5.0 * s)
	draw_line(Vector2(-10 * s, -18 * s), Vector2(-8 * s - gallop, 2), leg_col, 5.0 * s)
	draw_line(Vector2(14 * s, -18 * s), Vector2(16 * s - gallop, 2), leg_col, 5.0 * s)
	draw_line(Vector2(24 * s, -18 * s), Vector2(26 * s + gallop, 2), leg_col, 5.0 * s)
	# horse body + neck + head (facing left)
	_ellipse(Vector2(2 * s, -28 * s), 28.0 * s, 13.0 * s, Color("#5a3b31"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-18 * s, -34 * s), Vector2(-34 * s, -52 * s), Vector2(-42 * s, -48 * s),
		Vector2(-30 * s, -28 * s),
	]), Color("#5a3b31"))
	_ellipse(Vector2(-40 * s, -49 * s), 10.0 * s, 6.0 * s, Color("#4c3129"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-34 * s, -54 * s), Vector2(-32 * s, -63 * s), Vector2(-28 * s, -54 * s),
	]), Color("#3a2620"))
	draw_circle(Vector2(-42 * s, -50 * s), 1.3 * s, Color("#141010"))
	# mane
	draw_line(Vector2(-26 * s, -56 * s), Vector2(-12 * s, -40 * s), Color("#2c1c19"), 4.0 * s)
	# saddle blanket
	_ellipse(Vector2(0, -37 * s), 15.0 * s, 5.0 * s, _accent)
	# rider
	draw_line(Vector2(0, -40 * s), Vector2(-4 * s, -58 * s), _cloth, 10.0 * s)
	draw_circle(Vector2(-5 * s, -66 * s), 8.0 * s, _skin)
	draw_rect(Rect2(-14 * s, -73 * s, 18 * s, 5.0 * s), _turban)
	draw_circle(Vector2(-5 * s, -74 * s), 3.2 * s, _turban.darkened(0.1))
	# lance
	var tip := Vector2(-48 * s + lunge, -62 * s)
	draw_line(Vector2(18 * s, -54 * s), tip, Color("#8a6a45"), 3.0 * s)
	draw_colored_polygon(PackedVector2Array([
		tip, tip + Vector2(-12 * s, -3 * s), tip + Vector2(-1 * s, 4 * s),
	]), Color("#d7dde2"))


func _draw_dunbing(s: float, lunge: float) -> void:
	_draw_footman_body_only(s, lunge)
	# large shield in front (left)
	var sx: float = -36.0 * s + lunge * 0.4
	var rect := Rect2(sx, -58 * s, 24.0 * s, 48.0 * s)
	draw_rect(rect, Color("#6f6a5f"))
	draw_rect(rect, Color("#b3a88f"), false, 2.5 * s)
	draw_line(Vector2(sx + 12 * s, -58 * s), Vector2(sx + 12 * s, -10 * s), Color("#8c8474"), 2.0 * s)
	draw_circle(Vector2(sx + 12 * s, -36 * s), 5.5 * s, Color("#c9b37a"))
	draw_circle(Vector2(sx + 12 * s, -36 * s), 2.0 * s, Color("#6b5a35"))
	# helmet
	draw_arc(Vector2(0, -56 * s), 11.0 * s, PI, TAU, 14, Color("#8f8777"), 4.0 * s)
	draw_line(Vector2(0, -67 * s), Vector2(0, -74 * s), _accent, 3.0 * s)


func _draw_footman_body_only(s: float, lunge: float) -> void:
	_ellipse(Vector2(0, 2), 21.0 * s, 5.5 * s, Color(0, 0, 0, 0.32))
	var step: float = sin(walk_time * 8.0) * 3.5 * s
	draw_line(Vector2(-6 * s, -20 * s), Vector2(-7 * s + step, 0), Color("#2b2422"), 6.0 * s)
	draw_line(Vector2(6 * s, -20 * s), Vector2(7 * s - step, 0), Color("#2b2422"), 6.0 * s)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-14 * s, -48 * s), Vector2(14 * s, -48 * s),
		Vector2(16 * s, -17 * s), Vector2(-16 * s, -17 * s),
	]), _cloth)
	draw_line(Vector2(-15 * s, -28 * s), Vector2(15 * s, -28 * s), _accent, 3.0 * s)
	draw_line(Vector2(8 * s, -44 * s), Vector2(16 * s + lunge, -30 * s), _cloth.lightened(0.1), 5.0 * s)
	draw_circle(Vector2(0, -57 * s), 9.5 * s, _skin)
	draw_circle(Vector2(-3.5 * s, -57 * s), 1.2 * s, Color("#231a18"))
	draw_circle(Vector2(3.0 * s, -57 * s), 1.2 * s, Color("#231a18"))


func _draw_daoshi(s: float, lunge: float) -> void:
	_ellipse(Vector2(0, 2), 20.0 * s, 5.5 * s, Color(0, 0, 0, 0.3))
	# robe
	draw_colored_polygon(PackedVector2Array([
		Vector2(-10 * s, -48 * s), Vector2(10 * s, -48 * s),
		Vector2(18 * s, 0), Vector2(-18 * s, 0),
	]), _cloth)
	draw_line(Vector2(0, -46 * s), Vector2(0, 0), _turban, 2.5 * s)
	# sleeves + staff
	var hand := Vector2(-16 * s + lunge, -34 * s)
	draw_line(Vector2(-6 * s, -42 * s), hand, _cloth.lightened(0.12), 6.0 * s)
	draw_line(Vector2(-18 * s, -64 * s), Vector2(-20 * s, 0), Color("#7a5c3b"), 3.0 * s)
	draw_circle(Vector2(-19 * s, -68 * s), 6.0 * s, _accent)
	draw_line(Vector2(-19 * s, -68 * s), Vector2(-19 * s, -78 * s), Color("#7a5c3b"), 2.0 * s)
	# head, tall hat, beard
	draw_circle(Vector2(0, -56 * s), 8.5 * s, _skin)
	draw_rect(Rect2(-7 * s, -76 * s, 14 * s, 14 * s), _turban)
	draw_rect(Rect2(-10 * s, -78 * s, 20 * s, 4.0 * s), _turban.darkened(0.15))
	draw_line(Vector2(-3 * s, -50 * s), Vector2(-5 * s, -38 * s), Color("#d8d2c4"), 3.0 * s)
	draw_circle(Vector2(-3 * s, -56 * s), 1.2 * s, Color("#f0d36a"))


func _draw_boss_aura(s: float, color: Color) -> void:
	draw_circle(Vector2(0, -46 * s), 52.0 * s, Color(color.r, color.g, color.b, 0.10))
	draw_arc(Vector2(0, -46 * s), 52.0 * s, 0.0, TAU, 32, Color(color.r, color.g, color.b, 0.35), 2.0)


func _draw_zhang_jiao(s: float, lunge: float) -> void:
	_draw_boss_aura(s, _accent)
	_ellipse(Vector2(0, 3), 30.0 * s, 7.0 * s, Color(0, 0, 0, 0.36))
	# yellow robe
	draw_colored_polygon(PackedVector2Array([
		Vector2(-18 * s, -62 * s), Vector2(18 * s, -62 * s),
		Vector2(26 * s, 0), Vector2(-26 * s, 0),
	]), _cloth)
	draw_line(Vector2(-18 * s, -40 * s), Vector2(18 * s, -40 * s), _accent, 4.0 * s)
	draw_line(Vector2(0, -60 * s), Vector2(0, 0), _accent, 3.0 * s)
	# arms + staff with banner
	var hand := Vector2(-22 * s + lunge, -44 * s)
	draw_line(Vector2(-10 * s, -56 * s), hand, _cloth.lightened(0.15), 7.0 * s)
	draw_line(Vector2(-26 * s, -96 * s), Vector2(-28 * s, 0), Color("#7a5c3b"), 4.0 * s)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-26 * s, -94 * s), Vector2(-58 * s, -84 * s), Vector2(-44 * s, -72 * s), Vector2(-26 * s, -78 * s),
	]), Color("#e0b13e"))
	draw_circle(Vector2(-25 * s, -98 * s), 5.0 * s, _accent)
	# head + tall yellow turban + beard
	draw_circle(Vector2(0, -72 * s), 12.0 * s, _skin)
	draw_rect(Rect2(-12 * s, -88 * s, 24 * s, 9.0 * s), _turban)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-8 * s, -88 * s), Vector2(0, -104 * s), Vector2(8 * s, -88 * s),
	]), _turban.lightened(0.1))
	draw_line(Vector2(-4 * s, -64 * s), Vector2(-6 * s, -46 * s), Color("#e6dfcf"), 4.0 * s)
	draw_circle(Vector2(-4 * s, -72 * s), 1.6 * s, Color("#1a1414"))
	draw_circle(Vector2(4 * s, -72 * s), 1.6 * s, Color("#1a1414"))


func _draw_hua_xiong(s: float, lunge: float) -> void:
	_ellipse(Vector2(0, 3), 32.0 * s, 8.0 * s, Color(0, 0, 0, 0.36))
	var step: float = sin(walk_time * 7.0) * 5.0 * s
	draw_line(Vector2(-10 * s, -26 * s), Vector2(-12 * s + step, 0), Color("#1d1a1c"), 10.0 * s)
	draw_line(Vector2(10 * s, -26 * s), Vector2(12 * s - step, 0), Color("#1d1a1c"), 10.0 * s)
	# armored torso
	draw_colored_polygon(PackedVector2Array([
		Vector2(-24 * s, -62 * s), Vector2(24 * s, -62 * s),
		Vector2(28 * s, -22 * s), Vector2(-28 * s, -22 * s),
	]), _cloth)
	draw_line(Vector2(-25 * s, -42 * s), Vector2(25 * s, -42 * s), _accent, 5.0 * s)
	draw_circle(Vector2(-24 * s, -58 * s), 10.0 * s, _accent.darkened(0.25))
	draw_circle(Vector2(24 * s, -58 * s), 10.0 * s, _accent.darkened(0.25))
	# big blade
	var grip := Vector2(-22 * s + lunge, -46 * s)
	draw_line(Vector2(-8 * s, -56 * s), grip, _cloth.lightened(0.1), 8.0 * s)
	draw_line(grip, Vector2(-56 * s, -92 * s), Color("#6e5137"), 6.0 * s)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-56 * s, -92 * s), Vector2(-86 * s, -118 * s), Vector2(-74 * s, -84 * s), Vector2(-50 * s, -80 * s),
	]), Color("#c8ced4"))
	# horned helmet + head
	draw_circle(Vector2(0, -72 * s), 12.0 * s, _skin)
	draw_arc(Vector2(0, -74 * s), 14.0 * s, PI, TAU, 16, Color("#4a3a32"), 6.0 * s)
	draw_line(Vector2(-12 * s, -82 * s), Vector2(-24 * s, -96 * s), _accent, 4.0 * s)
	draw_line(Vector2(12 * s, -82 * s), Vector2(24 * s, -96 * s), _accent, 4.0 * s)
	draw_circle(Vector2(-5 * s, -72 * s), 1.8 * s, Color("#1a1414"))
	draw_circle(Vector2(4 * s, -72 * s), 1.8 * s, Color("#1a1414"))


func _draw_lv_bu(s: float, lunge: float) -> void:
	# flowing red cape
	draw_colored_polygon(PackedVector2Array([
		Vector2(10 * s, -66 * s), Vector2(48 * s, -40 * s), Vector2(42 * s, -6 * s), Vector2(18 * s, -22 * s),
	]), Color("#8f2f2a"))
	_ellipse(Vector2(0, 3), 30.0 * s, 7.5 * s, Color(0, 0, 0, 0.36))
	var step: float = sin(walk_time * 8.0) * 5.0 * s
	draw_line(Vector2(-9 * s, -26 * s), Vector2(-10 * s + step, 0), Color("#241f28"), 9.0 * s)
	draw_line(Vector2(9 * s, -26 * s), Vector2(10 * s - step, 0), Color("#241f28"), 9.0 * s)
	# gold-trimmed armor
	draw_colored_polygon(PackedVector2Array([
		Vector2(-21 * s, -62 * s), Vector2(21 * s, -62 * s),
		Vector2(25 * s, -22 * s), Vector2(-25 * s, -22 * s),
	]), _cloth)
	draw_line(Vector2(-22 * s, -46 * s), Vector2(22 * s, -46 * s), _accent, 5.0 * s)
	draw_line(Vector2(0, -60 * s), Vector2(0, -24 * s), _accent, 3.0 * s)
	draw_circle(Vector2(-22 * s, -58 * s), 9.0 * s, _accent)
	draw_circle(Vector2(22 * s, -58 * s), 9.0 * s, _accent)
	# halberd (方天画戟)
	var grip := Vector2(-20 * s + lunge, -46 * s)
	draw_line(Vector2(-6 * s, -58 * s), grip, _cloth.lightened(0.15), 8.0 * s)
	draw_line(Vector2(34 * s, -104 * s), grip, Color("#6e5137"), 6.0 * s)
	draw_line(grip, Vector2(-64 * s, -70 * s), Color("#6e5137"), 6.0 * s)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-64 * s, -70 * s), Vector2(-84 * s, -72 * s), Vector2(-66 * s, -64 * s),
	]), Color("#d7dde2"))
	draw_arc(Vector2(-70 * s, -80 * s), 13.0 * s, -1.2, 1.6, 12, Color("#d7dde2"), 4.0 * s)
	# head + pheasant feathers
	draw_circle(Vector2(0, -72 * s), 11.5 * s, _skin)
	draw_arc(Vector2(0, -74 * s), 13.0 * s, PI, TAU, 16, _accent, 5.0 * s)
	draw_line(Vector2(-6 * s, -86 * s), Vector2(-30 * s, -120 * s), Color("#d85c4a"), 3.5 * s)
	draw_line(Vector2(6 * s, -86 * s), Vector2(30 * s, -120 * s), Color("#d85c4a"), 3.5 * s)
	draw_circle(Vector2(-5 * s, -72 * s), 1.8 * s, Color("#1a1414"))
	draw_circle(Vector2(4 * s, -72 * s), 1.8 * s, Color("#1a1414"))


func _draw_dong_zhuo(s: float, lunge: float) -> void:
	_ellipse(Vector2(0, 3), 38.0 * s, 9.0 * s, Color(0, 0, 0, 0.38))
	var step: float = sin(walk_time * 5.0) * 4.0 * s
	draw_line(Vector2(-12 * s, -24 * s), Vector2(-14 * s + step, 0), Color("#1d1a1c"), 11.0 * s)
	draw_line(Vector2(12 * s, -24 * s), Vector2(14 * s - step, 0), Color("#1d1a1c"), 11.0 * s)
	# huge belly robe
	_ellipse(Vector2(0, -44 * s), 30.0 * s, 30.0 * s, _cloth)
	draw_arc(Vector2(0, -44 * s), 30.0 * s, PI * 0.15, PI * 0.85, 20, _accent, 4.0 * s)
	draw_line(Vector2(-20 * s, -58 * s), Vector2(20 * s, -58 * s), _accent, 4.0 * s)
	# axe
	var grip := Vector2(-30 * s + lunge, -48 * s)
	draw_line(Vector2(-16 * s, -58 * s), grip, _cloth.lightened(0.15), 9.0 * s)
	draw_line(grip, Vector2(-62 * s, -82 * s), Color("#6e5137"), 6.0 * s)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-62 * s, -82 * s), Vector2(-88 * s, -98 * s), Vector2(-92 * s, -72 * s), Vector2(-70 * s, -64 * s),
	]), Color("#c8ced4"))
	# head + crown + beard
	draw_circle(Vector2(0, -84 * s), 12.5 * s, _skin)
	draw_rect(Rect2(-13 * s, -100 * s, 26 * s, 8.0 * s), _accent)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-10 * s, -100 * s), Vector2(-6 * s, -112 * s), Vector2(0, -102 * s),
		Vector2(6 * s, -112 * s), Vector2(10 * s, -100 * s),
	]), _accent)
	draw_line(Vector2(-5 * s, -76 * s), Vector2(-7 * s, -58 * s), Color("#e6dfcf"), 5.0 * s)
	draw_circle(Vector2(-4 * s, -84 * s), 1.8 * s, Color("#1a1414"))
	draw_circle(Vector2(5 * s, -84 * s), 1.8 * s, Color("#1a1414"))


func _draw_tiangong(s: float, lunge: float) -> void:
	_draw_boss_aura(s, Color("#ffe08a"))
	_ellipse(Vector2(0, 3), 30.0 * s, 7.5 * s, Color(0, 0, 0, 0.36))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-18 * s, -64 * s), Vector2(18 * s, -64 * s),
		Vector2(28 * s, 0), Vector2(-28 * s, 0),
	]), _cloth)
	draw_line(Vector2(-20 * s, -42 * s), Vector2(20 * s, -42 * s), _accent, 5.0 * s)
	draw_line(Vector2(0, -62 * s), Vector2(0, 0), _accent, 3.0 * s)
	# halo ring
	draw_arc(Vector2(0, -76 * s), 30.0 * s, 0.0, TAU, 28, Color("#ffe08a"), 3.0 * s)
	# staff with sun disc
	var hand := Vector2(-24 * s + lunge, -46 * s)
	draw_line(Vector2(-10 * s, -58 * s), hand, _cloth.lightened(0.15), 7.0 * s)
	draw_line(Vector2(-30 * s, -102 * s), Vector2(-32 * s, 0), Color("#7a5c3b"), 4.0 * s)
	draw_circle(Vector2(-30 * s, -108 * s), 9.0 * s, Color("#f0c75e"))
	draw_arc(Vector2(-30 * s, -108 * s), 13.0 * s, 0.0, TAU, 20, Color("#ffe08a"), 2.5 * s)
	# head + yellow turban + white hair/beard
	draw_circle(Vector2(0, -76 * s), 12.0 * s, _skin)
	draw_rect(Rect2(-13 * s, -92 * s, 26 * s, 9.0 * s), _turban)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-9 * s, -92 * s), Vector2(0, -110 * s), Vector2(9 * s, -92 * s),
	]), _turban.lightened(0.1))
	draw_line(Vector2(-4 * s, -68 * s), Vector2(-6 * s, -44 * s), Color("#f0ead8"), 5.0 * s)
	draw_line(Vector2(6 * s, -68 * s), Vector2(8 * s, -48 * s), Color("#f0ead8"), 4.0 * s)
	draw_circle(Vector2(-4 * s, -76 * s), 1.7 * s, Color("#1a1414"))
	draw_circle(Vector2(4 * s, -76 * s), 1.7 * s, Color("#1a1414"))


func _draw_status(s: float) -> void:
	if stun_timer > 0.0:
		var top := Vector2(0, -84.0 * s - 14.0)
		for i in 3:
			var ang: float = float(i) * TAU / 3.0 + walk_time * 2.0
			draw_circle(top + Vector2(cos(ang), sin(ang) * 0.35) * 13.0, 3.2, Color("#ffe27a"))
			draw_circle(top + Vector2(cos(ang), sin(ang) * 0.35) * 13.0, 1.4, Color("#fff6c9"))
	if burn_time > 0.0:
		for i in 3:
			var fx: float = -14.0 + float(i) * 14.0
			var fy: float = -38.0 * s + sin(walk_time * 16.0 + float(i)) * 4.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(fx, fy - 12.0), Vector2(fx + 6.0, fy), Vector2(fx, fy + 5.0), Vector2(fx - 6.0, fy),
			]), Color(1.0, 0.55 + 0.15 * float(i), 0.2, 0.85))
	if slow_timer > 0.0:
		# Icy ring at the feet plus a small frost mark above the head.
		var pulse: float = 0.5 + 0.5 * sin(walk_time * 5.0)
		draw_arc(Vector2(0, -2), 20.0 * s + pulse * 3.0, 0.0, TAU, 24, Color(0.62, 0.86, 1.0, 0.55), 2.2)
		for i in 2:
			var sx: float = -8.0 + float(i) * 16.0
			draw_line(Vector2(sx - 4.0, -68.0 * s), Vector2(sx + 4.0, -68.0 * s), Color("#bfe6ff"), 1.8)
			draw_line(Vector2(sx, -72.0 * s), Vector2(sx, -64.0 * s), Color("#bfe6ff"), 1.8)


func _draw_health_bar(s: float) -> void:
	if is_boss:
		return  # bosses use the HUD boss bar
	if hp >= max_hp - 0.01:
		return
	var w: float = 38.0 * s
	var h: float = 5.0
	var top: float = -76.0 * s - 8.0
	draw_rect(Rect2(-w * 0.5 - 1.0, top - 1.0, w + 2.0, h + 2.0), Color(0.05, 0.04, 0.05, 0.75))
	draw_rect(Rect2(-w * 0.5, top, w * hp_ratio(), h), Color("#e2574c"))


func _ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	var segments: int = 18
	for i in segments:
		var a: float = float(i) / float(segments) * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)
