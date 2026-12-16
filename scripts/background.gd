class_name BackgroundView
extends Node2D
## Dusk battlefield backdrop: burning horizon, layered ink mountains, drifting smoke, embers.

var _time: float = 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _view_w() -> float:
	return ContentDB.shared().view_w


func _archer_range_x() -> float:
	return ContentDB.shared().archer_range_x


func _draw() -> void:
	_draw_sky()
	_draw_sun()
	_draw_mountains()
	_draw_far_fires()
	_draw_clouds()
	_draw_ground()
	_draw_range_line()
	_draw_embers()


func _draw_sky() -> void:
	_band(0.0, 110.0, Color("#0d1322"), Color("#1f1e36"))
	_band(110.0, 230.0, Color("#1f1e36"), Color("#452b40"))
	_band(230.0, 340.0, Color("#452b40"), Color("#8a3f39"))
	_band(340.0, 430.0, Color("#8a3f39"), Color("#c96a3f"))
	_band(430.0, 480.0, Color("#c96a3f"), Color("#e09055"))


func _band(y0: float, y1: float, top: Color, bottom: Color) -> void:
	draw_polygon(
		PackedVector2Array([Vector2(0, y0), Vector2(_view_w(), y0), Vector2(_view_w(), y1), Vector2(0, y1)]),
		PackedColorArray([top, top, bottom, bottom])
	)


func _draw_sun() -> void:
	var center := Vector2(905.0, 305.0)
	draw_circle(center, 150.0, Color(0.95, 0.55, 0.3, 0.06))
	draw_circle(center, 110.0, Color(0.98, 0.62, 0.34, 0.10))
	draw_circle(center, 82.0, Color(0.98, 0.72, 0.42, 0.22))
	draw_circle(center, 62.0, Color("#f4b066"))
	draw_circle(center + Vector2(-12, -8), 50.0, Color("#f9c77f"))
	# thin cloud bands cutting the sun
	draw_rect(Rect2(760, 318, 300, 6), Color(0.3, 0.18, 0.22, 0.55))
	draw_rect(Rect2(800, 336, 230, 4), Color(0.3, 0.18, 0.22, 0.45))
	draw_rect(Rect2(720, 280, 170, 3), Color(0.3, 0.18, 0.22, 0.35))


func _draw_mountains() -> void:
	_ridge(402.0, 96.0, 0.0062, 0.0031, Color("#3a2b3d"), 0.0)
	_ridge(438.0, 82.0, 0.0085, 0.0042, Color("#2a2032"), 1.7)
	_ridge(468.0, 54.0, 0.011, 0.006, Color("#1a1524"), 3.1)


func _ridge(base_y: float, amp: float, f1: float, f2: float, color: Color, phase: float) -> void:
	var pts := PackedVector2Array()
	pts.append(Vector2(0, 560))
	var x: float = 0.0
	while x <= _view_w():
		var h: float = sin(x * f1 + phase) * 0.55 + sin(x * f2 + phase * 2.3) * 0.3 + sin(x * f1 * 2.7 + phase) * 0.15
		pts.append(Vector2(x, base_y - absf(h) * amp - 10.0))
		x += 16.0
	pts.append(Vector2(_view_w(), 560))
	draw_colored_polygon(pts, color)


func _draw_far_fires() -> void:
	# burning villages along the horizon: glow + rising smoke
	var fires: Array = [[360.0, 1.0], [610.0, 0.75], [1105.0, 0.9], [1240.0, 0.65]]
	for item in fires:
		var fx: float = float(item[0])
		var k: float = float(item[1])
		var fy: float = 462.0
		draw_circle(Vector2(fx, fy), 46.0 * k, Color(1.0, 0.45, 0.18, 0.10))
		draw_circle(Vector2(fx, fy), 22.0 * k, Color(1.0, 0.6, 0.25, 0.35))
		draw_colored_polygon(PackedVector2Array([
			Vector2(fx - 8.0 * k, fy), Vector2(fx, fy - 20.0 * k), Vector2(fx + 8.0 * k, fy),
		]), Color(1.0, 0.68, 0.3, 0.75))
		for j in 5:
			var t: float = fmod(_time * 0.12 + float(j) * 0.2 + fx * 0.001, 1.0)
			var sx: float = fx + sin(t * 5.0 + float(j)) * 16.0 * k - t * 30.0
			var sy: float = fy - 20.0 - t * 170.0
			var sr: float = (10.0 + t * 30.0) * k
			draw_circle(Vector2(sx, sy), sr, Color(0.22, 0.18, 0.22, 0.16 * (1.0 - t)))


func _draw_clouds() -> void:
	for i in 5:
		var speed: float = 5.0 + float(i) * 1.4
		var x: float = fmod(float(i) * 310.0 + _time * speed, 1500.0) - 110.0
		var y: float = 120.0 + float(i) * 42.0
		var w: float = 150.0 + float(i % 3) * 60.0
		_ellipse(Vector2(x, y), w, 12.0 + float(i % 2) * 5.0, Color(0.1, 0.08, 0.14, 0.30))
		_ellipse(Vector2(x + 40.0, y + 7.0), w * 0.7, 9.0, Color(0.1, 0.08, 0.14, 0.22))
		_ellipse(Vector2(x - 50.0, y + 10.0), w * 0.5, 7.0, Color(0.45, 0.25, 0.26, 0.14))


func _draw_ground() -> void:
	draw_rect(Rect2(0, 474, _view_w(), 100), Color("#231a1b"))
	draw_rect(Rect2(0, 474, _view_w(), 10), Color("#3a2624"))
	# dirt road where enemies march
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, 506), Vector2(_view_w(), 498), Vector2(_view_w(), 540), Vector2(0, 544),
	]), Color("#2e2220"))
	draw_line(Vector2(0, 506), Vector2(_view_w(), 498), Color(0.55, 0.38, 0.3, 0.35), 2.0)
	# scattered strokes: stones and dry grass
	for i in 26:
		var x: float = fmod(float(i) * 137.0 + 43.0, _view_w())
		var y: float = 486.0 + float((i * 53) % 58)
		if i % 3 == 0:
			_ellipse(Vector2(x, y), 6.0 + float(i % 4) * 2.0, 2.4, Color(0.08, 0.06, 0.07, 0.6))
		else:
			draw_line(Vector2(x, y), Vector2(x + 5.0, y - 7.0), Color(0.35, 0.28, 0.2, 0.5), 1.6)
			draw_line(Vector2(x + 3.0, y), Vector2(x + 8.0, y - 6.0), Color(0.35, 0.28, 0.2, 0.4), 1.4)


func _draw_range_line() -> void:
	# Faint marker showing where the wall archers can first reach the enemy column.
	var x: float = _archer_range_x()
	var col := Color(0.94, 0.81, 0.48, 0.30)
	var y: float = 496.0
	while y < 544.0:
		draw_line(Vector2(x, y), Vector2(x, minf(y + 6.0, 544.0)), col, 2.0)
		y += 11.0
	# little pennant on top so the line reads as an intentional boundary
	draw_line(Vector2(x, 496.0), Vector2(x, 470.0), Color(0.94, 0.81, 0.48, 0.45), 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(x, 470.0), Vector2(x - 22.0, 477.0), Vector2(x, 484.0),
	]), Color(0.94, 0.81, 0.48, 0.40))


func _draw_embers() -> void:
	for i in 28:
		var seed_x: float = fmod(float(i) * 197.0 + 31.0, _view_w())
		var t: float = fmod(_time * (0.035 + float(i % 5) * 0.008) + float(i) * 0.13, 1.0)
		var y: float = 545.0 - t * 430.0
		var x: float = seed_x + sin(t * 9.0 + float(i)) * 24.0
		var alpha: float = (0.55 - 0.4 * t) * (0.5 + 0.5 * sin(_time * 3.0 + float(i) * 1.7))
		draw_circle(Vector2(x, y), 1.6 + float(i % 3) * 0.7, Color(1.0, 0.62, 0.28, maxf(alpha, 0.0)))


func _ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	var segments: int = 16
	for i in segments:
		var a: float = float(i) / float(segments) * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)
