class_name BackgroundView
extends Node2D
## Battlefield backdrop: painted sky, drifting KayKit clouds, mountains, village and war camp.
## The sky turns to dusk while a boss wave is under way.

var _time: float = 0.0
var _dusk: float = 0.0
var _dusk_target: float = 0.0
var _far: Texture2D = SpriteArt.scene("far")
var _woods: Texture2D = SpriteArt.scene("woods")
var _land: Texture2D = SpriteArt.scene("land")
var _clouds: Array[Texture2D] = [SpriteArt.scene("cloud_a"), SpriteArt.scene("cloud_b")]


func _process(delta: float) -> void:
	_time += delta
	_dusk = move_toward(_dusk, _dusk_target, delta * 0.8)
	queue_redraw()


func set_dusk(active: bool) -> void:
	_dusk_target = 1.0 if active else 0.0


func _view_w() -> float:
	return maxf(ContentDB.shared().view_w, get_viewport_rect().size.x)


func _draw() -> void:
	_band(0.0, 260.0, _mix("#5aaee8", "#3c3566"), _mix("#9bd4f4", "#8c4f7c"))
	_band(260.0, 500.0, _mix("#9bd4f4", "#8c4f7c"), _mix("#fdf0cf", "#f59a5c"))
	_draw_sun()
	_draw_clouds()
	var shade: Color = Color.WHITE.lerp(Color(0.96, 0.7, 0.68), _dusk)
	draw_rect(Rect2(0, 500, _view_w(), 110), Color("#6f9c42") * shade)
	_blit(_far, Vector2(0, 280), shade)
	# Fill below the rendered strip so tall windows never show the clear colour.
	draw_rect(Rect2(0, 610, _view_w(), 500), Color("#6f9c42") * shade)
	_blit(_woods, Vector2(0, 340), shade)
	_blit(_land, Vector2(0, 500), shade)
	_draw_range_line()


func _mix(day: String, dusk: String) -> Color:
	return Color(day).lerp(Color(dusk), _dusk)


func _band(y0: float, y1: float, top: Color, bottom: Color) -> void:
	draw_polygon(
		PackedVector2Array([Vector2(0, y0), Vector2(_view_w(), y0), Vector2(_view_w(), y1), Vector2(0, y1)]),
		PackedColorArray([top, top, bottom, bottom])
	)


## Scenery is rendered at 2x for crisp HiDPI output.
func _blit(tex: Texture2D, pos: Vector2, tint: Color = Color.WHITE) -> void:
	if tex != null:
		draw_texture_rect(tex, Rect2(pos, tex.get_size() * 0.5), false, tint)


func _draw_sun() -> void:
	var center := Vector2(1010.0, 190.0 + 160.0 * _dusk)
	var core: Color = _mix("#fff4bf", "#ffcf7a")
	draw_circle(center, 74.0, Color(core, 0.18))
	draw_circle(center, 56.0, Color(core, 0.3))
	draw_circle(center, 40.0, core)


func _draw_clouds() -> void:
	var tint: Color = Color.WHITE.lerp(Color(1.0, 0.72, 0.68), _dusk)
	for i in 4:
		var tex: Texture2D = _clouds[i % 2]
		var scale: float = 0.62 + 0.16 * float(i % 3)
		var span: float = _view_w() + 320.0
		var x: float = fmod(float(i) * 390.0 + 120.0 + _time * (4.0 + float(i)), span) - 220.0
		var y: float = 96.0 + float((i * 67) % 130)
		if tex != null:
			draw_texture_rect(tex, Rect2(Vector2(x, y), tex.get_size() * 0.5 * scale), false, Color(tint, 0.92))


func _draw_range_line() -> void:
	# Marker showing where the wall archers can first reach the enemy column.
	var x: float = ContentDB.shared().archer_range_x
	var ground: float = ContentDB.shared().ground_y
	var col := Color(1.0, 0.97, 0.86, 0.75)
	var y: float = ground - 14.0
	while y < ground + 40.0:
		draw_line(Vector2(x, y), Vector2(x, minf(y + 6.0, ground + 40.0)), col, 3.0)
		y += 11.0
	draw_line(Vector2(x, ground - 14.0), Vector2(x, ground - 50.0), Color("#74462b"), 4.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(x, ground - 50.0), Vector2(x + 24.0, ground - 43.0), Vector2(x, ground - 35.0),
	]), Color("#e8503f"))
