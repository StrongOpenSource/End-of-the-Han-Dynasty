class_name EffectsLayer
extends Node2D
## Lightweight pooled visual effects: floating numbers, sparks, rings, streaks, fire zones,
## falling boulders, wave banners. Updated with simulation time so speed-up and pause stay in sync.

const FONT_BODY: Font = preload("res://assets/fonts/HanmoHand.ttf")
const FONT_SERIF: Font = preload("res://assets/fonts/HanmoHand.ttf")

var _time: float = 0.0
var _texts: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _streaks: Array[Dictionary] = []
var _fire_zones: Array[Dictionary] = []
var _banners: Array[Dictionary] = []
var _boulders: Array[Dictionary] = []


func _process(delta: float) -> void:
	# Visual-only layer keeps running while paused so torches/embers still feel alive;
	# gameplay calls update_fx(dt) with simulation time for combat effects.
	pass


func update_fx(dt: float) -> void:
	_time += dt
	for t in _texts:
		t["life"] = float(t["life"]) - dt
		t["pos"] = (t["pos"] as Vector2) + (t["vel"] as Vector2) * dt
		t["vel"] = (t["vel"] as Vector2) + Vector2(0.0, float(t["gravity"]) * dt)
	_texts = _texts.filter(func(t: Dictionary) -> bool: return float(t["life"]) > 0.0)
	for p in _particles:
		p["life"] = float(p["life"]) - dt
		p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * dt
		p["vel"] = (p["vel"] as Vector2) + Vector2(0.0, float(p["gravity"]) * dt)
	_particles = _particles.filter(func(p: Dictionary) -> bool: return float(p["life"]) > 0.0)
	for r in _rings:
		r["life"] = float(r["life"]) - dt
	_rings = _rings.filter(func(r: Dictionary) -> bool: return float(r["life"]) > 0.0)
	for s in _streaks:
		s["life"] = float(s["life"]) - dt
	_streaks = _streaks.filter(func(s: Dictionary) -> bool: return float(s["life"]) > 0.0)
	for f in _fire_zones:
		f["life"] = float(f["life"]) - dt
	_fire_zones = _fire_zones.filter(func(f: Dictionary) -> bool: return float(f["life"]) > 0.0)
	for b in _banners:
		b["life"] = float(b["life"]) - dt
	_banners = _banners.filter(func(b: Dictionary) -> bool: return float(b["life"]) > 0.0)
	for bm in _boulders:
		bm["t"] = float(bm["t"]) + dt / float(bm["duration"])
		if float(bm["t"]) >= 1.0 and not bool(bm["impacted"]):
			bm["impacted"] = true
			var pos: Vector2 = bm["target"]
			var rad: float = float(bm["radius"])
			add_ring(pos, rad * 0.3, rad * 1.25, Color(0.95, 0.8, 0.55, 0.8), 0.3, 5.0)
			add_burst(pos, Color("#c9b08a"), 12, 190.0, 0.45, 4.0, 240.0, "smoke")
	_boulders = _boulders.filter(func(bm: Dictionary) -> bool: return float(bm["t"]) < 1.35)
	queue_redraw()


# --- Spawners ---

func add_text(pos: Vector2, text: String, color: Color = Color("#fff2d0"), size: int = 16, life: float = 0.8, vy: float = -46.0, gravity: float = 30.0, serif: bool = false) -> void:
	if _texts.size() > 90:
		_texts.pop_front()
	_texts.append({
		"pos": pos, "text": text, "color": color, "size": size,
		"life": life, "max_life": life, "vel": Vector2(0.0, vy), "gravity": gravity, "serif": serif,
	})


func add_burst(pos: Vector2, color: Color, count: int = 8, speed: float = 150.0, life: float = 0.5, size: float = 3.2, gravity: float = 160.0, kind: String = "spark") -> void:
	for i in count:
		var ang: float = randf() * TAU
		var spd: float = speed * (0.45 + randf() * 0.75)
		_particles.append({
			"pos": pos + Vector2(randf_range(-4.0, 4.0), randf_range(-6.0, 4.0)),
			"vel": Vector2(cos(ang), sin(ang) * 0.7) * spd + Vector2(0.0, -speed * 0.25),
			"life": life * (0.6 + randf() * 0.6), "max_life": life, "color": color,
			"size": size * (0.6 + randf() * 0.8), "gravity": gravity, "kind": kind,
		})


func add_coin_burst(pos: Vector2, amount: int) -> void:
	for i in mini(6, 2 + amount / 8):
		var ang: float = -PI * 0.5 + randf_range(-0.9, 0.9)
		var spd: float = randf_range(90.0, 190.0)
		_particles.append({
			"pos": pos + Vector2(randf_range(-8.0, 8.0), -10.0),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"life": 0.55, "max_life": 0.55, "color": Color("#f5cf63"),
			"size": 4.2, "gravity": 420.0, "kind": "coin",
		})
	add_text(pos + Vector2(0, -34), "+%d" % amount, Color("#f5cf63"), 15, 0.7, -52.0)


func add_ring(pos: Vector2, r0: float, r1: float, color: Color, life: float = 0.35, width: float = 4.0) -> void:
	_rings.append({"pos": pos, "r0": r0, "r1": r1, "color": color, "life": life, "max_life": life, "width": width})


func add_streak(from: Vector2, to: Vector2, color: Color, width: float = 4.0, life: float = 0.18) -> void:
	_streaks.append({"from": from, "to": to, "color": color, "width": width, "life": life, "max_life": life})


func add_banner(text: String, sub: String = "", color: Color = Palette.GOLD, life: float = 2.0) -> void:
	# Newest banner replaces the previous one so rapid events (e.g. several recruits in a row)
	# never stack their titles on top of each other.
	_banners.clear()
	_banners.append({"text": text, "sub": sub, "color": color, "life": life, "max_life": life})


func add_boulder(target: Vector2, radius: float, delay: float = 0.0) -> void:
	_boulders.append({
		"target": target, "radius": radius, "t": -delay / 0.4, "duration": 0.4, "impacted": false,
	})


func add_fire_zone(pos: Vector2, radius: float, duration: float) -> void:
	_fire_zones.append({"pos": pos, "radius": radius, "life": duration, "max_life": duration})


func clear_all() -> void:
	_texts.clear()
	_particles.clear()
	_rings.clear()
	_streaks.clear()
	_fire_zones.clear()
	_banners.clear()
	_boulders.clear()
	queue_redraw()


# --- Drawing ---

func _draw() -> void:
	_draw_fire_zones()
	_draw_rings()
	_draw_streaks()
	_draw_particles()
	_draw_boulders()
	_draw_texts()
	_draw_banners()


func _draw_fire_zones() -> void:
	for f in _fire_zones:
		var pos: Vector2 = f["pos"]
		var radius: float = float(f["radius"])
		var life: float = float(f["life"])
		var max_life: float = float(f["max_life"])
		var fade: float = clampf(life / 0.6, 0.0, 1.0)
		draw_circle(pos, radius, Color(1.0, 0.35, 0.12, 0.16 * fade))
		draw_circle(pos + Vector2(0, 8), radius * 0.75, Color(1.0, 0.5, 0.15, 0.14 * fade))
		for i in 14:
			var ang: float = float(i) * TAU / 14.0 + _time * 0.6
			var dist: float = radius * (0.25 + 0.65 * fmod(float(i) * 0.37, 1.0))
			var base: Vector2 = pos + Vector2(cos(ang) * dist, sin(ang) * dist * 0.45 + 6.0)
			var h: float = (26.0 + 18.0 * sin(_time * 12.0 + float(i) * 1.7)) * fade
			var w: float = 9.0 + 4.0 * sin(_time * 9.0 + float(i))
			draw_colored_polygon(PackedVector2Array([
				base + Vector2(-w, 0), base + Vector2(0, -h), base + Vector2(w, 0),
			]), Color(1.0, 0.55 + 0.1 * sin(float(i)), 0.18, 0.55 * fade))
			draw_colored_polygon(PackedVector2Array([
				base + Vector2(-w * 0.45, 0), base + Vector2(0, -h * 0.62), base + Vector2(w * 0.45, 0),
			]), Color(1.0, 0.86, 0.45, 0.7 * fade))


func _draw_rings() -> void:
	for r in _rings:
		var k: float = 1.0 - float(r["life"]) / float(r["max_life"])
		var radius: float = lerpf(float(r["r0"]), float(r["r1"]), k)
		var col: Color = r["color"]
		col.a *= (1.0 - k)
		draw_arc(r["pos"], radius, 0.0, TAU, 36, col, float(r["width"]) * (1.0 - k * 0.6))


func _draw_streaks() -> void:
	for s in _streaks:
		var k: float = float(s["life"]) / float(s["max_life"])
		var col: Color = s["color"]
		var from: Vector2 = s["from"]
		var to: Vector2 = s["to"]
		var w: float = float(s["width"]) * k
		draw_line(from, to, Color(col.r, col.g, col.b, col.a * 0.45), w * 2.0)
		draw_line(from, to, Color(1.0, 1.0, 1.0, col.a * k * 0.8), maxf(w * 0.4, 1.0))
		draw_circle(to, w * 1.1, Color(col.r, col.g, col.b, col.a * 0.7 * k))


func _draw_particles() -> void:
	for p in _particles:
		var k: float = clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var pos: Vector2 = p["pos"]
		var col: Color = p["color"]
		var size: float = float(p["size"])
		var kind: String = String(p["kind"])
		col.a *= k
		if kind == "coin":
			draw_circle(pos, size, col)
			draw_circle(pos + Vector2(-size * 0.3, -size * 0.3), size * 0.35, Color(1.0, 0.97, 0.8, k))
		elif kind == "smoke":
			draw_circle(pos, size * (1.6 - k * 0.6), Color(col.r, col.g, col.b, col.a * 0.5))
		else:
			draw_circle(pos, size * k + 0.6, col)


func _draw_boulders() -> void:
	for bm in _boulders:
		var t: float = clampf(float(bm["t"]), 0.0, 1.0)
		var target: Vector2 = bm["target"]
		var radius: float = float(bm["radius"])
		var start: Vector2 = target + Vector2(-140.0, -560.0)
		var e: float = t * t
		var pos: Vector2 = start.lerp(target, e)
		# ground shadow
		draw_set_transform(target + Vector2(0, 4), 0.0, Vector2(1.0, 0.32))
		draw_circle(Vector2.ZERO, radius * (0.5 + 0.6 * t), Color(0, 0, 0, 0.32 * t))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if t < 1.0:
			draw_circle(pos, radius, Color("#6f6659"))
			draw_circle(pos + Vector2(-radius * 0.25, -radius * 0.25), radius * 0.62, Color("#8a7f6d"))
			draw_arc(pos, radius, 0.0, TAU, 16, Color("#3d372f"), 2.5)
			draw_line(pos + Vector2(radius * 0.2, -radius * 0.4), pos + Vector2(radius * 0.55, radius * 0.25), Color("#3d372f"), 2.0)


func _draw_texts() -> void:
	for t in _texts:
		var k: float = clampf(float(t["life"]) / float(t["max_life"]), 0.0, 1.0)
		var col: Color = t["color"]
		var alpha: float = clampf(k * 2.2, 0.0, 1.0)
		var pos: Vector2 = t["pos"]
		var text: String = String(t["text"])
		var size: int = int(t["size"])
		var font: Font = FONT_SERIF if bool(t["serif"]) else FONT_BODY
		var w: float = 220.0
		draw_string_outline(font, pos + Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, size, 4, Color(0.05, 0.04, 0.05, 0.85 * alpha))
		draw_string(font, pos + Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, size, Color(col.r, col.g, col.b, alpha))


func _draw_banners() -> void:
	for b in _banners:
		var life: float = float(b["life"])
		var max_life: float = float(b["max_life"])
		var age: float = max_life - life
		var alpha: float = clampf(age / 0.2, 0.0, 1.0) * clampf(life / 0.45, 0.0, 1.0)
		var col: Color = b["color"]
		var text: String = String(b["text"])
		var sub: String = String(b["sub"])
		var center := Vector2(ContentDB.shared().view_w * 0.5, 168.0)
		# soft ink wash backdrop
		_ellipse(center + Vector2(0, -6), 318.0, 56.0, Color(0.05, 0.04, 0.07, 0.55 * alpha))
		draw_line(center + Vector2(-200, 52), center + Vector2(200, 52), Color(col.r, col.g, col.b, 0.55 * alpha), 2.0)
		draw_string_outline(FONT_SERIF, center + Vector2(-400, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 800, 52, 8, Color(0.04, 0.03, 0.05, 0.9 * alpha))
		draw_string(FONT_SERIF, center + Vector2(-400, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 800, 52, Color(col.r, col.g, col.b, alpha))
		if sub != "":
			draw_string_outline(FONT_BODY, center + Vector2(-400, 34), sub, HORIZONTAL_ALIGNMENT_CENTER, 800, 19, 4, Color(0.04, 0.03, 0.05, 0.85 * alpha))
			draw_string(FONT_BODY, center + Vector2(-400, 34), sub, HORIZONTAL_ALIGNMENT_CENTER, 800, 19, Color(0.94, 0.88, 0.76, alpha))


func _ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	var segments: int = 20
	for i in segments:
		var a: float = float(i) / float(segments) * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)
