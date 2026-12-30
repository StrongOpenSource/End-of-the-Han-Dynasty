class_name Enemy
extends Node2D
## One enemy unit. Logic (movement, attacking, status ticks) is driven by main.gd;
## this node owns the sprite animation and short visual timers.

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
	if _visuals != null and not _visuals.has_sprite(visual):
		# Unknown (mod) visual: borrow a stock figure and tint it with the enemy's accent colour.
		visual = SpriteArt.FALLBACK_BOSS if bool(stats["is_boss"]) else SpriteArt.FALLBACK_ENEMY
		if stats.has("accent"):
			self_modulate = (stats["accent"] as Color).lerp(Color.WHITE, 0.45)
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
	var lunge: float = 0.0
	if attack_anim > 0.0:
		lunge = -9.0 * sin(attack_anim / 0.25 * PI) * s
	if not dying:
		SpriteArt.ellipse(self, Vector2(0, 0), 19.0 * s, 5.5 * s, Color(0, 0, 0, 0.3))
		if is_boss:
			draw_arc(Vector2(0, -34.0 * s), 30.0 * s, 0.0, TAU, 32, Color(_accent, 0.35), 3.0)
	var anim: String = sprite_anim()
	SpriteArt.draw_frame(self, _visuals, visual, anim, _sprite_time(anim), Vector2.ZERO if dying else Vector2(lunge, 0.0), s)
	if not dying:
		_draw_status(s)
		_draw_health_bar(s)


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
	var top: float = -80.0 * s - 8.0
	draw_rect(Rect2(-w * 0.5 - 1.0, top - 1.0, w + 2.0, h + 2.0), Color(0.05, 0.04, 0.05, 0.75))
	draw_rect(Rect2(-w * 0.5, top, w * hp_ratio(), h), Color("#e2574c"))
