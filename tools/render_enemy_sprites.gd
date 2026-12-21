extends SceneTree
## Renders the Quaternius RPG Characters (CC0) into 2D animation frames for enemy sprites.
## Source glTF files live in tools/quaternius_rpg/ (not committed); frames are written to
## tools/quaternius_rpg/frames/ and stitched into assets/sprites/enemies/*.png by
## tools/build_enemy_sheets.py.
## Run: godot --path . --script res://tools/render_enemy_sprites.gd

const CHARS: Dictionary = {
	"cleric": {"file": "Cleric.gltf", "attack": "Staff_Attack"},
	"monk": {"file": "Monk.gltf", "attack": "Attack"},
	"ranger": {"file": "Ranger.gltf", "attack": "Bow_Shoot"},
	"rogue": {"file": "Rogue.gltf", "attack": "Dagger_Attack"},
	"warrior": {"file": "Warrior.gltf", "attack": "Sword_Attack"},
	"wizard": {"file": "Wizard.gltf", "attack": "Staff_Attack"},
}
const FRAME_W := 448
const FRAME_H := 448
const FRAMES := 8
const OUT_DIR := "res://tools/quaternius_rpg/frames"

var _vp: SubViewport
var _holder: Node3D
var _ap: AnimationPlayer


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_setup_viewport()
	var ok := true
	for key in CHARS.keys():
		if not await _render_character(String(key), CHARS[key]):
			ok = false
	print("RENDER_DONE ok=", ok)
	quit(0 if ok else 1)


func _setup_viewport() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(FRAME_W, FRAME_H)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.86, 0.92)
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38, -35, 0)
	key_light.light_energy = 1.35
	_vp.add_child(key_light)
	var fill_light := DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-20, 120, 0)
	fill_light.light_energy = 0.5
	_vp.add_child(fill_light)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 6.4
	cam.look_at_from_position(Vector3(3.5, 1.5, 0.0), Vector3(-0.5, 1.5, 0.0), Vector3.UP)
	_vp.add_child(cam)
	cam.current = true


func _render_character(key: String, info: Dictionary) -> bool:
	var path: String = "res://tools/quaternius_rpg/" + String(info["file"])
	var packed: PackedScene = load(path)
	if packed == null:
		print("FAILED load ", path)
		return false
	if _holder != null:
		_holder.queue_free()
		await process_frame
	_holder = Node3D.new()
	_holder.name = key
	_vp.add_child(_holder)
	var inst: Node3D = packed.instantiate()
	_holder.add_child(inst)
	_ap = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _ap == null:
		print("NO AnimationPlayer in ", key)
		return false
	_ap.speed_scale = 0.0
	var tracks: Dictionary = {
		"idle": "Idle",
		"walk": "Walk",
		"attack": String(info["attack"]),
		"down": "Death",
	}
	for anim_key in tracks.keys():
		var anim_name: String = String(tracks[anim_key])
		if not _ap.has_animation(anim_name):
			print("MISSING anim ", anim_name, " on ", key)
			return false
		var length: float = _ap.get_animation(anim_name).length
		for i in FRAMES:
			var t: float = float(i) / float(FRAMES) * length
			_ap.play(anim_name)
			_ap.seek(t, true)
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var img: Image = _vp.get_texture().get_image()
			var out_path: String = "%s/%s_%s_%d.png" % [OUT_DIR, key, anim_key, i]
			img.save_png(out_path)
		print("rendered ", key, " ", anim_key, " (", anim_name, ", ", snappedf(length, 0.01), "s)")
	return true
