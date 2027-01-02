extends SceneTree
## Renders the battlefield scenery from KayKit packs (CC0) straight into assets/sprites/scene/.
## Everything is authored in screen pixels of the 1280x720 layout (1 world unit = 100 px, y down),
## then rendered at 2x. Layout numbers match content/config.json.
##
##   godot --rendering-driver opengl3 --path . -s tools/render_kaykit_scene.gd -- --out=res://assets/sprites/scene

const Props := preload("res://tools/kaykit/props.gd")
const SRC := "res://tools/kaykit_src"
const SS := 2.0
const DUNGEON := SRC + "/Dungeon-Remastered/Assets/gltf/"
const HEX := SRC + "/Medieval-Hexagon-Pack/Assets/gltf/"
const ADV := SRC + "/Character-Pack-Adventures/Assets/gltf/"

const STONE := "#9399b0"
const STONE_DARK := "#666b84"
const STONE_LIGHT := "#adb3c8"
const WOOD := "#a86a3c"
const WOOD_DARK := "#74462b"
const ROOF := "#d5493c"

var _vp: SubViewport
var _cam: Camera3D
var _stage: Node3D
var _out := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	_setup()
	await _layer("castle", Rect2(0, 90, 560, 520), _build_tower)
	await _layer("castle_front", Rect2(0, 130, 560, 60), _build_merlons)
	await _layer("far", Rect2(0, 230, 1920, 300), _build_far)
	await _layer("woods", Rect2(0, 300, 1920, 280), _build_woods)
	await _layer("land", Rect2(0, 500, 1920, 220), _build_land)
	await _layer("cloud_a", Rect2(0, 0, 280, 190), _build_cloud.bind("cloud_big"))
	await _layer("cloud_b", Rect2(0, 0, 200, 140), _build_cloud.bind("cloud_small"))
	await _layer("arrow", Rect2(0, 0, 56, 18), _build_arrow)
	await _layer("boulder", Rect2(0, 0, 96, 96), _build_boulder)
	await _render_town()
	await _render_icons()
	print("RENDER_DONE")
	quit(0)


func _setup() -> void:
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.85, 0.96)
	env.ambient_light_energy = 0.46
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-44, -32, 0)
	key.light_energy = 0.62
	key.light_color = Color(1.0, 0.93, 0.82)
	key.shadow_enabled = true
	key.shadow_opacity = 0.55
	key.directional_shadow_max_distance = 80.0
	_vp.add_child(key)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_cam)
	_cam.current = true


## rect is in screen pixels; the saved PNG covers exactly that rectangle at 2x.
func _layer(name: String, rect: Rect2, builder: Callable) -> void:
	_stage = Node3D.new()
	_vp.add_child(_stage)
	builder.call()
	_vp.size = Vector2i(rect.size * SS)
	_cam.size = rect.size.y / 100.0
	var c := Vector3(rect.get_center().x / 100.0, -rect.get_center().y / 100.0, 0)
	_cam.look_at_from_position(c + Vector3(0, 0, 40), c, Vector3.UP)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_png("%s/%s.png" % [_out, name])
	_stage.queue_free()
	await process_frame
	print("rendered ", name)


func _at(x: float, y: float, z: float = 0.0) -> Vector3:
	return Vector3(x / 100.0, -y / 100.0, z / 100.0)


func _box(x: float, y: float, w: float, h: float, hex: String, z: float = 0.0, depth: float = 20.0) -> void:
	Props.box(_stage, Vector3(w, h, depth) / 100.0, hex, _at(x + w * 0.5, y + h * 0.5, z))


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), st) != OK:
		push_error("cannot load " + path + " — run tools/fetch_kaykit.py first")
		quit(1)
	return doc.generate_scene(st)


func _bounds(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var p: Node = mi
		while p != node:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b: AABB = xf * mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


## Drops a model so that its footprint centre sits at (x, base_y) with the given pixel size.
## `by_width` sizes on width instead of height; `tilt` leans it towards the camera to show the top.
func _put(path: String, x: float, base_y: float, size_px: float, z: float = 0.0, yaw: float = 0.0, tilt: float = 14.0, by_width: bool = false) -> Node3D:
	var model := _load(path)
	var b := _bounds(model)
	var k: float = size_px / 100.0 / maxf(b.size.x if by_width else b.size.y, 0.001)
	var pivot := Node3D.new()
	_stage.add_child(pivot)
	pivot.add_child(model)
	model.position = -Vector3(b.get_center().x, b.position.y, b.get_center().z)
	pivot.scale = Vector3.ONE * k
	pivot.position = _at(x, base_y, z)
	pivot.rotation_degrees = Vector3(tilt, yaw, 0)
	return pivot


# --------------------------------------------------------------------- tower

## Five floors of three posts each: slot feet sit on the planks at y = 242 + 76n, x = 304 / 381 / 458.
func _build_tower() -> void:
	# stone keep behind the galleries
	for col in 2:
		for row in 3:
			var m := _load(DUNGEON + "wall.gltf.glb")
			_stage.add_child(m)
			var b := _bounds(m)
			m.scale = Vector3(1.18 / b.size.x, 1.34 / b.size.y, 0.4)
			m.position = _at(322.0 + 118.0 * col, 566.0 - 130.0 * row, -40)
	_box(262, 168, 238, 400, STONE_DARK, -70, 10)
	# timber corner posts
	for x in [262.0, 500.0]:
		Props.cyl(_stage, 0.11, 0.13, 4.05, WOOD, _at(x, 372, 6), Vector3.ZERO, 8)
		for y in [200.0, 318.0, 470.0]:
			Props.cyl(_stage, 0.14, 0.14, 0.07, "#4a4d5e", _at(x, y, 6), Vector3.ZERO, 8)
	# plank floors
	for i in 5:
		var y: float = 242.0 + 76.0 * i
		_box(256, y, 250, 9, WOOD, 20, 40)
		_box(256, y + 9, 250, 5, WOOD_DARK, 18, 34)
	# archer platform
	_box(246, 170, 270, 13, STONE_LIGHT, 8, 52)
	_box(252, 183, 258, 7, STONE_DARK, 4, 40)
	# foundation
	_box(244, 556, 274, 16, STONE, 24, 50)
	# palisade running down to the road, as a first line of stakes
	for i in 5:
		var x: float = 236.0 - 15.0 * i
		var y: float = 578.0 + 11.0 * i
		Props.cyl(_stage, 0.085, 0.095, 0.5, WOOD, _at(x, y - 25, 40 + 8 * i), Vector3(0, 0, 0), 7)
		Props.cyl(_stage, 0.0, 0.085, 0.16, "#f0cf9a", _at(x, y - 58, 40 + 8 * i), Vector3(0, 0, 0), 7)
	_put(DUNGEON + "barrel_small_stack.gltf.glb", 522, 572, 36, 30, 20)
	_put(HEX + "decoration/props/crate_A_big.gltf", 252, 576, 28, 40, 24)


func _build_merlons() -> void:
	for x in [248.0, 294.0, 340.0, 386.0, 432.0, 478.0]:
		_box(x, 158, 28, 16, STONE, 34, 24)
		_box(x - 2, 153, 32, 6, STONE_LIGHT, 36, 28)


# --------------------------------------------------------------------- camp buildings and UI icons

func _render_town() -> void:
	var list := {"farm": "building_windmill_blue", "pierce": "building_blacksmith_blue",
		"archer_speed": "building_archeryrange_blue", "hero": "building_barracks_blue"}
	for key in list.keys():
		var file: String = list[key]
		await _layer("town_" + key, Rect2(0, 0, 112, 100), func() -> void:
			_put(HEX + "buildings/blue/%s.gltf" % file, 56, 94, 88, 0, 30, 24))


## Square icons for the camp buttons.
func _render_icons() -> void:
	var size := Rect2(0, 0, 72, 72)
	await _layer("icon_castle", size, func() -> void: _put(HEX + "buildings/blue/building_tower_A_blue.gltf", 36, 69, 66, 0, 30, 18))
	await _layer("icon_bow", size, func() -> void: _icon_prop(func(n: Node3D) -> void: Props.bow(n), Vector3(0, 90, -35), 34, Vector2(36, 36)))
	await _layer("icon_chest", size, func() -> void: _put(DUNGEON + "chest_gold.glb", 36, 64, 52, 0, 25, 24))
	await _layer("icon_book", size, func() -> void: _put(ADV + "spellbook_open.gltf", 36, 58, 62, 0, 0, 55, true))
	await _layer("icon_notice", size, func() -> void: _put(HEX + "decoration/props/flag_red.gltf", 36, 68, 64, 0, 70, 10))
	await _layer("icon_swords", size, func() -> void:
		_icon_prop(func(n: Node3D) -> void: Props.broadsword(n), Vector3(0, 0, -45), 38, Vector2(20, 56))
		_icon_prop(func(n: Node3D) -> void: Props.broadsword(n), Vector3(0, 0, 45), 38, Vector2(52, 56)))
	await _layer("icon_shield", size, func() -> void: _put(ADV + "shield_badge_color.gltf", 36, 66, 60, 0, 0, 8))
	await _layer("icon_trophy", size, func() -> void:
		Props.cyl(_stage, 0.22, 0.12, 0.3, "#f2b83d", _at(36, 24), Vector3.ZERO, 12)
		for side in [-1.0, 1.0]:
			_box(36 + side * 22 - 4, 16, 8, 16, "#f2b83d", 0, 8)
		Props.cyl(_stage, 0.05, 0.05, 0.18, "#d9982a", _at(36, 47), Vector3.ZERO, 8)
		_box(20, 55, 32, 11, "#8a5a34", 0, 20))
	await _layer("icon_sound", size, func() -> void:
		_box(11, 27, 15, 18, "#e8e4d8", 0, 14)
		Props.cyl(_stage, 0.07, 0.27, 0.26, "#e8e4d8", _at(36, 36), Vector3(0, 0, 90), 12)
		for i in 2:
			_box(55 + 8 * i, 25 - 6 * i, 5, 22 + 12 * i, "#ffc94d", 0, 6))
	await _layer("icon_speed", size, func() -> void:
		for i in 2:
			Props.cyl(_stage, 0.0, 0.23, 0.28, "#ffc94d", _at(22 + 27 * i, 36), Vector3(0, 0, -90), 3))
	await _layer("icon_save", size, func() -> void:
		_box(12, 12, 48, 48, "#4f8fd8", 0, 10)
		_box(22, 13, 28, 17, "#dfe6ee", 10, 4)
		_box(39, 15, 7, 12, "#4a4d5e", 14, 3)
		_box(19, 38, 34, 22, "#f4efe0", 10, 4))
	await _layer("icon_wand", size, func() -> void:
		_icon_prop(func(n: Node3D) -> void: Props.talisman_staff(n, "#8cf0a0"), Vector3(0, 0, -40), 27, Vector2(30, 48)))


func _icon_prop(build: Callable, rot: Vector3, scale_px: float, pos: Vector2) -> void:
	var node := Node3D.new()
	_stage.add_child(node)
	build.call(node)
	node.rotation_degrees = rot
	node.scale = Vector3.ONE * (scale_px / 100.0)
	node.position = _at(pos.x, pos.y)


# --------------------------------------------------------------------- landscape

func _build_far() -> void:
	var mountains := ["mountain_A_grass_trees", "mountain_B_grass_trees", "mountain_C_grass_trees", "mountain_A_grass", "mountain_B_grass"]
	var xs := [200.0, 430.0, 620.0, 1010.0, 1210.0, 1420.0, 1640.0, 1860.0]
	var hs := [210.0, 250.0, 180.0, 200.0, 260.0, 190.0, 240.0, 180.0]
	for i in xs.size():
		_put(HEX + "decoration/nature/%s.gltf" % mountains[i % mountains.size()], xs[i], 505, hs[i], -900 - (i % 3) * 150, i * 60.0, 10)


func _build_land() -> void:
	# meadow edge, a wide road where the fighting happens, grass down to the bottom of the screen
	_box(-40, 512, 2000, 220, "#7aa84a", -130, 40)
	_box(-40, 524, 2000, 100, "#c99c64", -90, 40)
	_box(-40, 524, 2000, 4, "#b98c58", -68, 4)
	_box(-40, 621, 2000, 4, "#b98c58", -68, 4)
	_box(-40, 625, 2000, 120, "#6f9c42", -60, 40)
	for i in 110:
		var x: float = fmod(i * 137.0 + 43.0, 1900.0)
		var y: float = 534.0 + float((i * 53) % 84)
		Props.ball(_stage, 0.025 + 0.008 * (i % 3), "#b98c58", _at(x, y, -62), Vector3(1.8, 0.7, 1))
	var nature := HEX + "decoration/nature/"
	for i in 22:
		var x: float = fmod(i * 211.0 + 420.0, 1900.0)
		if x < 360:
			continue
		var rock := "rock_single_%s" % ["A", "B", "C", "D", "E"][i % 5]
		_put(nature + rock + ".gltf", x, 640 + (i % 3) * 22, 9 + (i % 4) * 4, -20, i * 33.0, 24)


func _build_woods() -> void:
	var nature := HEX + "decoration/nature/"
	# hills and woods behind the road
	var hills := ["hills_A_trees", "hills_B_trees", "hills_C_trees", "hill_single_A", "hill_single_B"]
	var xs := [340.0, 520.0, 800.0, 1090.0, 1330.0, 1560.0, 1800.0]
	for i in xs.size():
		_put(nature + "%s.gltf" % hills[i % hills.size()], xs[i], 494, 150 + (i % 3) * 40, -520, i * 60.0, 14, true)
	var trees := ["trees_A_large", "tree_single_A", "trees_B_medium", "tree_single_B", "trees_A_small"]
	for i in 17:
		var x: float = 370.0 + i * 94.0 + (i * 29) % 30
		if (x > 540 and x < 730) or (x > 1050 and x < 1300):
			continue
		var h := 28.0 + (i * 17) % 24
		_put(nature + "%s.gltf" % trees[i % trees.size()], x, 492 + (i % 3) * 3, h, -240 + (i % 3) * 20, i * 47.0, 14)
	_put(HEX + "buildings/blue/building_windmill_blue.gltf", 455, 494, 104, -260, 30, 16)
	_put(HEX + "buildings/blue/building_home_A_blue.gltf", 620, 494, 72, -210, 40, 18)
	_put(HEX + "buildings/blue/building_home_B_blue.gltf", 690, 494, 60, -220, -30, 18)
	# the rebel camp on the far right
	for p in [[1090.0, 40.0, 30.0], [1160.0, 32.0, -20.0], [1240.0, 46.0, 60.0]]:
		_put(HEX + "decoration/props/tent.gltf", p[0], 497, p[1], -180, p[2], 16)
	_put(HEX + "decoration/props/flag_yellow.gltf", 1135, 498, 56, -150, 0, 10)
	_put(HEX + "decoration/props/flag_yellow.gltf", 1225, 498, 66, -150, 0, 10)


func _build_cloud(name: String) -> void:
	var size := Vector2(280, 190) if name == "cloud_big" else Vector2(200, 140)
	_put(HEX + "decoration/nature/%s.gltf" % name, size.x * 0.5, size.y * 0.8, size.x * 0.86, 0, 0, 12, true)


func _build_arrow() -> void:
	var p := _put(ADV + "arrow.gltf", 28, 9, 52, 0, 0, 0, true)
	var model: Node3D = p.get_child(0)
	var b := _bounds(model)
	p.scale = Vector3.ONE * (0.52 / b.size[b.size.max_axis_index()])
	model.position = -b.get_center()
	# the source arrow runs along its longest axis; lay it flat pointing +X
	match b.size.max_axis_index():
		1: p.rotation_degrees = Vector3(0, 0, 90)
		2: p.rotation_degrees = Vector3(0, -90, 0)
		0: p.rotation_degrees = Vector3(0, 180, 0)


func _build_boulder() -> void:
	_put(HEX + "decoration/nature/rock_single_C.gltf", 48, 88, 80, 0, 20, 20, true)
