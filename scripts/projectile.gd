class_name Projectile
extends Node2D
## Homing arrow or arcing fire talisman. main.gd advances it and applies the payload on arrival.

var kind: String = "arrow"
var target: Enemy = null
var dest: Vector2 = Vector2.ZERO
var start: Vector2 = Vector2.ZERO
var speed: float = 1050.0
var duration: float = 0.45
var age: float = 0.0
var damage: float = 0.0
var pierce: float = 0.0
var crit: bool = false
## Damage source tag passed to main._damage_enemy ("archer" / "ability" / "minion").
var source: String = "archer"
var radius: float = 0.0
var burn_dps: float = 0.0
var burn_time: float = 0.0
## Impact payload for talismans (set by ActionRunner from content JSON).
var impact_text: String = "火计!"
var impact_color: Color = Color("#ffb066")
var impact_sound: String = "fire"
var done: bool = false
var lost: bool = false
var _last_dir: Vector2 = Vector2.RIGHT
var _spin: float = 0.0


func setup_arrow(from: Vector2, enemy: Enemy, dmg: float, pierce_amount: float, is_crit: bool, source_name: String = "archer") -> void:
	kind = "arrow"
	position = from
	start = from
	target = enemy
	damage = dmg
	pierce = pierce_amount
	crit = is_crit
	source = source_name
	speed = 1150.0 if not is_crit else 1350.0
	done = false
	lost = false
	queue_redraw()


func setup_talisman(from: Vector2, at: Vector2, dmg: float, burn: float, burn_seconds: float, radius_px: float) -> void:
	kind = "talisman"
	position = from
	start = from
	dest = at
	damage = dmg
	burn_dps = burn
	burn_time = burn_seconds
	radius = radius_px
	duration = 0.42
	age = 0.0
	impact_text = "火计!"
	impact_color = Color("#ffb066")
	impact_sound = "fire"
	done = false
	lost = false
	queue_redraw()


func advance(dt: float) -> void:
	if done:
		return
	if kind == "arrow":
		if target == null or not is_instance_valid(target) or not target.alive:
			lost = true
			done = true
			return
		var aim: Vector2 = target.position + Vector2(0.0, -32.0 * target.body_scale)
		var to: Vector2 = aim - position
		var dist: float = to.length()
		if dist <= 18.0:
			done = true
			return
		_last_dir = to / maxf(dist, 0.001)
		rotation = _last_dir.angle()
		var step: float = speed * dt
		if step >= dist:
			position = aim
			done = true
		else:
			position += _last_dir * step
	else:
		age += dt
		var t: float = clampf(age / duration, 0.0, 1.0)
		var e: float = 1.0 - pow(1.0 - t, 2.0)
		position = start.lerp(dest, e) + Vector2(0.0, -sin(t * PI) * 90.0)
		_spin += dt * 12.0
		rotation = _spin
		if t >= 1.0:
			done = true


func _draw() -> void:
	if kind == "arrow":
		# drawn pointing +X, node rotated along flight direction
		var col: Color = Color("#fff0b8") if crit else Color("#e8d9b8")
		draw_line(Vector2(-26, 0), Vector2(6, 0), Color("#8a6a45"), 2.6)
		draw_line(Vector2(-26, 0), Vector2(4, 0), col, 1.2)
		draw_colored_polygon(PackedVector2Array([
			Vector2(12, 0), Vector2(2, -4.0), Vector2(4, 0), Vector2(2, 4.0),
		]), Color("#f5f1e4") if not crit else Color("#ffe27a"))
		# fletching
		draw_colored_polygon(PackedVector2Array([
			Vector2(-26, 0), Vector2(-33, -5.0), Vector2(-20, -2.0),
		]), Color("#b8452f"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(-26, 0), Vector2(-33, 5.0), Vector2(-20, 2.0),
		]), Color("#d9b061"))
		if crit:
			draw_circle(Vector2(8, 0), 9.0, Color(1.0, 0.85, 0.4, 0.28))
	else:
		# yellow talisman with red glyph
		draw_rect(Rect2(-10, -15, 20, 30), Color("#f0d98a"))
		draw_rect(Rect2(-10, -15, 20, 30), Color("#9e2f2a"), false, 2.0)
		draw_line(Vector2(-4, -8), Vector2(4, -8), Color("#b02f2a"), 2.4)
		draw_line(Vector2(0, -8), Vector2(0, 8), Color("#b02f2a"), 2.4)
		draw_line(Vector2(-5, 2), Vector2(5, 2), Color("#b02f2a"), 2.0)
		draw_circle(Vector2(0, 0), 24.0, Color(1.0, 0.5, 0.2, 0.18))
