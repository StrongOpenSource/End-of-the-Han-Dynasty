class_name Minion
extends Node2D
## 出阵单位：由守城武将召唤的小兵，拥有独立的自动索敌与推进范围。
## 索敌与移动逻辑在 main.gd `_update_minions`（配合 DeployModule 计算）；
## 本节点保存自身属性并播放所属武将的小兵序列帧。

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
var visuals: VisualLibrary = null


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


## Sheet for this summon: the owner's own soldiers, else the generic melee / ranged figure.
func sheet_id() -> String:
	var own: String = "minion_" + owner_id
	return own if visuals != null and visuals.has_sprite(own) else "minion_" + ("ranged" if kind == "ranged" else "melee")


func _draw() -> void:
	var s: float = body_scale
	SpriteArt.ellipse(self, Vector2(0, 0), 17.0 * s, 4.5 * s, Color(0, 0, 0, 0.28))
	if visuals != null:
		var vid: String = sheet_id()
		var anim: String = "walk" if moving else "idle"
		var t: float = walk_time
		var lunge: float = 0.0
		if attack_anim > 0.0:
			anim = "attack"
			t = SpriteArt.stretched_time(visuals, vid, anim, 1.0 - attack_anim / 0.22)
			lunge = 4.0 * sin(attack_anim / 0.22 * PI) * s
		SpriteArt.draw_frame(self, visuals, vid, anim, t, Vector2(lunge, 0.0), s)
	# remaining summon time bar under the feet
	var ratio: float = clampf(life / maxf(duration, 0.01), 0.0, 1.0)
	draw_rect(Rect2(-14, 4, 28, 3.0), Color(0.05, 0.04, 0.05, 0.55))
	draw_rect(Rect2(-14, 4, 28 * ratio, 3.0), Color(color.r, color.g, color.b, 0.95))
