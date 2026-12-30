extends SceneTree
## Renders KayKit (Kay Lousberg, CC0) characters into raw 2D animation frames and portraits.
## tools/build_kaykit.py crops / outlines / packs them into assets/sprites/.
##
## Run (needs a display, e.g. xvfb-run):
##   godot --rendering-driver opengl3 --path . -s tools/render_kaykit.gd -- --out=/abs/dir [--only=a,b]

const Props := preload("res://tools/kaykit/props.gd")
const Units := preload("res://tools/kaykit/units.gd")
const SRC := "res://tools/kaykit_src/Character-Pack-Adventures"

const PPU := 62.0            ## render pixels per world unit at size 1.0 (displayed at half size)
const VIEW := Vector2(5.8, 5.0)  ## world window of one raw frame
const FOOT := Vector2(2.9, 4.3)  ## where the feet (world origin) land inside that window
const FRAMES := 8
const PITCH := 12.0

var _vp: SubViewport
var _cam: Camera3D
var _out := ""
var _only: PackedStringArray = []
var _tex_cache: Dictionary = {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",")
	if _out == "":
		push_error("missing --out=DIR")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_setup()
	var units: Dictionary = Units.all()
	for id in units.keys():
		if _only.is_empty() or _only.has(id):
			await _render_unit(id, units[id])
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
	env.ambient_light_energy = 0.72
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, -28, 0)
	key.light_energy = 0.95
	key.light_color = Color(1.0, 0.95, 0.86)
	_vp.add_child(key)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_vp.add_child(_cam)
	_cam.current = true


func _aim(size_px: Vector2i, center: Vector3, height: float) -> void:
	_vp.size = size_px
	_cam.size = height
	var dir := Vector3(0, sin(deg_to_rad(PITCH)), cos(deg_to_rad(PITCH)))
	_cam.look_at_from_position(center + dir * 30.0, center, Vector3.UP)


func _capture() -> Image:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	return _vp.get_texture().get_image()


func _load_model(base: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var path := ProjectSettings.globalize_path("%s/Characters/gltf/%s.glb" % [SRC, base])
	if doc.append_from_file(path, st) != OK:
		push_error("cannot load " + path + " — run tools/fetch_kaykit.py first")
		quit(1)
	return doc.generate_scene(st)


## Atlas swatch recolouring: every KayKit character atlas is a grid of 8 x 4 gradient cells.
func _tinted(source: Texture2D, cells: Dictionary) -> Texture2D:
	var key := str(source.get_rid().get_id()) + JSON.stringify(cells)
	if _tex_cache.has(key):
		return _tex_cache[key]
	var img: Image = source.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var cw := img.get_width() / 8
	var ch := img.get_height() / 4
	for cell in cells.keys():
		var parts: PackedStringArray = String(cell).split(",")
		var x0 := int(parts[0]) * cw
		var y0 := int(parts[1]) * ch
		var target := Color(String(cells[cell]))
		var mid: float = img.get_pixel(x0 + cw / 2, y0 + ch / 2).get_luminance()
		for y in range(y0, y0 + ch):
			# Keep the original top-to-bottom gradient, expressed relative to the swatch centre.
			var k: float = clampf(1.0 + (img.get_pixel(x0 + cw / 2, y).get_luminance() - mid) * 1.1, 0.6, 1.35)
			var c := Color(target.r * k, target.g * k, target.b * k, 1.0).clamp()
			img.fill_rect(Rect2i(x0, y, cw, 1), c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


func _part_of(name: String) -> String:
	if name.contains("Cape"):
		return "cape"
	if name.contains("Hat") or name.contains("Helmet"):
		return "hat"
	if name.contains("_Head"):
		return "head"
	if name.contains("_Body"):
		return "body"
	if name.contains("_Arm"):
		return "arms"
	if name.contains("_Leg"):
		return "legs"
	return ""


func build(spec: Dictionary) -> Dictionary:
	var model := _load_model(String(spec["base"]))
	var holder := Node3D.new()
	holder.add_child(model)
	_vp.add_child(holder)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var show: Array = spec.get("show", [])
	var tint: Dictionary = spec.get("tint", {})
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var part := _part_of(mi.name)
		var accessory := part == "" or part == "cape" or part == "hat"
		if accessory and not show.has(String(mi.name)):
			mi.visible = false
			continue
		if tint.has(part):
			var src: BaseMaterial3D = mi.get_active_material(0)
			var m: BaseMaterial3D = src.duplicate()
			m.albedo_texture = _tinted(src.albedo_texture, tint[part])
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, m)
	for slot: Array in [["head", "head"], ["right", "handslot.r"], ["left", "handslot.l"]]:
		if not spec.has(slot[0]):
			continue
		var attach := BoneAttachment3D.new()
		skeleton.add_child(attach)
		var bone := skeleton.find_bone(slot[1])
		if bone < 0:
			bone = skeleton.find_bone(String(slot[1]).replace(".", "_"))
		attach.bone_idx = bone
		for entry: Array in spec[slot[0]]:
			var args: Array = [attach]
			args.append_array(entry.slice(1))
			Callable(Props, String(entry[0])).callv(args)
	var wide := float(spec.get("wide", 1.0))
	holder.scale = Vector3(wide, 1.0, wide)
	return {"holder": holder, "player": model.find_children("*", "AnimationPlayer", true, false)[0]}


func _pose(player: AnimationPlayer, anim: String, t: float) -> void:
	player.play(anim)
	player.seek(t, true)
	player.pause()


func _render_unit(id: String, spec: Dictionary) -> void:
	var built := build(spec)
	var holder: Node3D = built["holder"]
	var player: AnimationPlayer = built["player"]
	# Bosses are upscaled in game; capping the render scale keeps sheets within mobile texture limits.
	var size := minf(float(spec.get("size", 1.0)), 1.4)
	var facing := -1.0 if String(spec.get("face", "right")) == "left" else 1.0
	var anims := {"idle": "Idle", "walk": "Walking_A", "attack": "1H_Melee_Attack_Chop", "down": "Death_A"}
	anims.merge(spec.get("anims", {}), true)
	var ppu := PPU * size
	var px := Vector2i((VIEW * ppu).round())
	# The camera looks slightly down, so the window centre is measured along the view's up axis.
	var up := Vector3(0, cos(deg_to_rad(PITCH)), -sin(deg_to_rad(PITCH)))
	var center := Vector3(VIEW.x * 0.5 - FOOT.x, 0, 0) + up * (FOOT.y - VIEW.y * 0.5)
	_aim(px, center, VIEW.y)
	var lengths := {}
	for key in anims.keys():
		var name := String(anims[key])
		if not player.has_animation(name):
			push_error("%s: missing animation %s" % [id, name])
			continue
		var length: float = player.get_animation(name).length
		lengths[key] = length
		holder.rotation_degrees = Vector3(0, facing * (60.0 if key != "idle" else 42.0), 0)
		for i in FRAMES:
			# "down" ends on the final pose; looping clips skip the duplicate last frame.
			var frac := float(i) / float(FRAMES - 1) if key == "down" else float(i) / float(FRAMES)
			_pose(player, name, frac * length)
			(await _capture()).save_png("%s/%s_%s_%d.png" % [_out, id, key, i])
	# Head-and-shoulders portrait for the recruit cards.
	holder.rotation_degrees = Vector3(0, facing * 24.0, 0)
	_pose(player, "Idle", 0.0)
	_aim(Vector2i(192, 192), Vector3(0, 1.82, 0), 1.9)
	(await _capture()).save_png("%s/%s_portrait.png" % [_out, id])
	var meta := FileAccess.open("%s/%s.json" % [_out, id], FileAccess.WRITE)
	meta.store_string(JSON.stringify({"size": size, "ppu": ppu, "lengths": lengths,
		"foot": [FOOT.x * ppu, FOOT.y * ppu]}))
	meta.close()
	holder.queue_free()
	await process_frame
	print("rendered ", id)
