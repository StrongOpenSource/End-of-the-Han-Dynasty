class_name TitleCast
extends Node2D
## Title screen line-up: the Han generals facing the Yellow Turbans along the foreground road.

## [visual id, x, scale]; defenders stand left, attackers right.
const CAST: Array = [
	["liu_bei", 80.0, 1.15], ["zhang_fei", 180.0, 1.15], ["guan_yu", 300.0, 1.4], ["zhao_yun", 420.0, 1.15],
	["zhuge_liang", 515.0, 1.15],
	["huangjin", 770.0, 1.1], ["liukou", 850.0, 1.05], ["lishi", 935.0, 1.35], ["daoshi", 1020.0, 1.1],
	["zhang_jiao", 1100.0, 1.55], ["lv_bu", 1205.0, 1.6],
]
const BASE_Y := 704.0

var visuals: VisualLibrary = null
var _time: float = 0.0


func _process(delta: float) -> void:
	if visible:
		_time += delta
		queue_redraw()


func _draw() -> void:
	if visuals == null:
		return
	draw_rect(Rect2(0, 668, maxf(1280.0, get_viewport_rect().size.x), 60), Color("#c99c64"))
	for i in CAST.size():
		var entry: Array = CAST[i]
		var vid: String = entry[0]
		var scale_factor: float = entry[2]
		var pos := Vector2(float(entry[1]), BASE_Y)
		SpriteArt.ellipse(self, pos, 20.0 * scale_factor, 6.0 * scale_factor, Color(0, 0, 0, 0.3))
		SpriteArt.draw_frame(self, visuals, vid, "idle", _time + float(i) * 0.31, pos, scale_factor)
