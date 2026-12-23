class_name Minion
extends Node2D
## 出阵单位：由守城武将召唤的小兵，拥有独立的自动索敌与推进范围。
## 索敌与移动逻辑在 main.gd `_update_minions`（配合 DeployModule 计算）；
## 本节点保存自身属性并绘制所属武将配色的小兵。

const FONT_BODY: Font = preload("res://assets/fonts/HanmoHand.ttf")

var kind: String = "melee"  # melee / ranged
var display_name: String = ""
var glyph: String = ""
var color: Color = Color("#a8d88f")
var owner_id: String = ""
var max_hp: float = 100.0
var hp: float = 100.0
var damage: float = 10.0
var interval: float = 0.8
var speed: float = 160.0
var reach: float = 60.0
var pierce: float = 0.0
var body_scale: float = 0.8
var hold_offset: float = 48.0
var range_x: float = 660.0
## 出阵单位的驻守位（home_x）与最远推进线（max_x）：无目标时回到 home_x，
## 索敌时最多推进到 max_x，不会一路追到战场最右侧。
var home_x: float = 0.0
var max_x: float = 0.0
## 索敌范围：只响应 x <= home_x + engage_range 的敌人（远程单位同时受 range_x 限制）。
var engage_range: float = 260.0
var max_advance: float = 130.0
## 远程单位与目标保持的理想间距；近战单位停在目标左侧 reach + 14 处。
var preferred_gap: float = 90.0
var stop_gap: float = 74.0
## 同批召唤时的横向错位，避免多个小兵完全重叠。
var lane_offset: float = 0.0
var duration: float = 12.0
var life: float = 12.0
var attack_timer: float = 0.0
var attack_anim: float = 0.0
var walk_time: float = 0.0
var moving: bool = false
var alive: bool = true
var expiring: bool = false


func setup(spec: Dictionary, spawn_pos: Vector2) -> void:
	kind = String(spec.get("kind", "melee"))
	display_name = String(spec.get("name", "义兵"))
	glyph = String(spec.get("glyph", ""))
	color = Color.from_string(String(spec.get("color", "#a8d88f")), Color("#a8d88f"))
	owner_id = String(spec.get("owner_id", ""))
	max_hp = float(spec.get("hp", 100.0))
	hp = max_hp
	damage = float(spec.get("damage", 10.0))
	interval = maxf(0.1, float(spec.get("interval", 0.8)))
	speed = float(spec.get("speed", 160.0))
	reach = float(spec.get("reach", 60.0))
	pierce = float(spec.get("pierce", 0.0))
	body_scale = float(spec.get("scale", 0.8))
	hold_offset = float(spec.get("hold_offset", 48.0))
	range_x = float(spec.get("range_x", 660.0))
	home_x = float(spec.get("home_x", spawn_pos.x))
	max_advance = maxf(0.0, float(spec.get("max_advance", 130.0)))
	max_x = float(spec.get("max_x", home_x + max_advance))
	engage_range = maxf(20.0, float(spec.get("engage_range", 260.0)))
	preferred_gap = maxf(0.0, float(spec.get("preferred_gap", 90.0)))
	stop_gap = reach + 14.0
	duration = maxf(1.0, float(spec.get("duration", 12.0)))
	life = duration
	attack_timer = interval * 0.4
	position = spawn_pos
	queue_redraw()


## 索敌线：只响应 x <= acquire_x 的敌人；远程单位另受射击距离 range_x 限制。
func acquire_x() -> float:
	var ax: float = home_x + engage_range
	if kind == "ranged":
		return minf(ax, range_x)
	return ax


func start_attack() -> void:
	attack_anim = 0.22
	queue_redraw()


func tick_visual(dt: float, is_moving: bool) -> void:
	walk_time += dt
	moving = is_moving
	if attack_anim > 0.0:
		attack_anim = maxf(0.0, attack_anim - dt)
	# Fade out during the last second of the summon.
	if life < 1.0:
		modulate.a = clampf(life, 0.0, 1.0)
	queue_redraw()


func expire() -> void:
	if not alive:
		return
	alive = false
	expiring = true
	var tw: Tween = create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.25)
	tw.tween_callback(queue_free)


func _draw() -> void:
	var s: float = body_scale
	var lunge: float = 0.0
	if attack_anim > 0.0:
		lunge = -6.0 * sin(attack_anim / 0.22 * PI) * s
	var bob: float = sin(walk_time * 9.0) * 1.2 * s if moving else 0.0
	draw_set_transform(Vector2(lunge, bob), 0.0, Vector2(s, s))
	# shadow
	_ellipse(Vector2(0, 1), 14.0, 4.0, Color(0, 0, 0, 0.28))
	# legs
	var step: float = sin(walk_time * 11.0) * 3.0 if moving else 0.0
	draw_line(Vector2(-4, -16), Vector2(-5 + step, 0), Color("#262024"), 4.5)
	draw_line(Vector2(4, -16), Vector2(5 - step, 0), Color("#262024"), 4.5)
	# robe
	var robe: Color = color.darkened(0.38)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-10, -40), Vector2(10, -40), Vector2(12, -14), Vector2(-12, -14),
	]), robe)
	draw_line(Vector2(-11, -25), Vector2(11, -25), color.lightened(0.12), 2.5)
	# head + headband
	draw_circle(Vector2(0, -47), 7.5, Color("#e3b98f"))
	draw_rect(Rect2(-8, -54, 16, 4.5), color)
	draw_line(Vector2(8, -52), Vector2(14, -45), color, 2.0)
	if glyph != "":
		draw_string(FONT_BODY, Vector2(-8, -19), glyph, HORIZONTAL_ALIGNMENT_CENTER, 16, 12, color.lightened(0.5))
	if kind == "ranged":
		# small bow
		draw_arc(Vector2(16, -30), 13.0, -1.15, 1.15, 10, Color("#8a6a45"), 2.6)
		draw_line(Vector2(16, -43), Vector2(12, -30), Color("#e6dfcf"), 1.3)
		draw_line(Vector2(16, -17), Vector2(12, -30), Color("#e6dfcf"), 1.3)
	else:
		# short blade
		draw_line(Vector2(10, -32), Vector2(24, -52), Color("#6e5137"), 2.4)
		draw_colored_polygon(PackedVector2Array([
			Vector2(24, -52), Vector2(31, -50), Vector2(26, -42),
		]), Color("#eef3f7"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# remaining summon time bar under the feet
	var ratio: float = clampf(life / maxf(duration, 0.01), 0.0, 1.0)
	draw_rect(Rect2(-14, 4, 28, 2.5), Color(0.05, 0.04, 0.05, 0.55))
	draw_rect(Rect2(-14, 4, 28 * ratio, 2.5), Color(color.r, color.g, color.b, 0.85))


func _ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var segments: int = 16
	for i in segments:
		var a: float = float(i) / float(segments) * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)
