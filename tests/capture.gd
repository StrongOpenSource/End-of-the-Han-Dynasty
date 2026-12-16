extends SceneTree
## Visual capture harness: renders the real game (non-headless) and saves PNG screenshots
## for title, mid-battle, boss wave, pause, game-over and mod manager states.
## Run: godot --path . --script res://tests/capture.gd

const OUT_DIR := "res://tests/screenshots"
const MODS_STATE := "user://mods.json"

var _main: Node = null
var _mods_backup: String = ""
var _had_mods_state: bool = false


func _initialize() -> void:
	_backup_mods()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	await process_frame
	await process_frame

	await _shot("01_title")

	# Title notice board + mod manager overlay.
	_main.hud._show_mods()
	await process_frame
	await process_frame
	await _shot("08_mods_panel")
	_main.hud._hide_mods()

	# Early battle: wave 3 with some enemies, hero fighting.
	_main.debug_start(2024, false, false)
	_main.state.wave = 3
	_main._start_wave(3)
	_advance(9.0)
	await _shot("02_battle_wave3")

	# Recruit a couple of heroes and buy upgrades, then mid battle with skills.
	_main.state.gold = 4000
	_main._on_upgrade_pressed("archer_dmg")
	_main._on_upgrade_pressed("archer_dmg")
	_main._on_upgrade_pressed("archer_speed")
	_main._on_upgrade_pressed("pierce")
	_main._on_hero_pressed("zhang_fei")
	_main._on_hero_pressed("zhao_yun")
	_main._on_hero_pressed("zhuge_liang")
	_main.state.wave = 9
	_main._start_wave(9)
	_advance(7.5)
	_main.use_skill("fire")
	_main.use_skill("arrow_rain")
	_main.use_skill("drum")
	_advance(0.9)
	await _shot("03_battle_skills")

	# Boss wave 10 (Zhang Jiao) with everything active.
	_main.debug_start(99, true, false)
	_main._debug_auto_buy = true
	_main.state.wave = 10
	_main._start_wave(10)
	_advance(14.0)
	await _shot("04_boss_wave10")

	# Prep phase with the early-call button and the hero recruitment tab.
	_main.start_new_game()
	_main.state.gold = 2600
	_main.hud._switch_tab(1)
	_main.hud.refresh_all()
	await process_frame
	await process_frame
	await _shot("07_prep_heroes")

	# Pause overlay.
	_main.pause_game()
	await process_frame
	await process_frame
	await _shot("05_pause")
	_main.resume_game()

	# Game over overlay.
	_main._damage_castle(999999.0)
	await process_frame
	await process_frame
	await _shot("06_game_over")

	# --- Example mod enabled: title board + battle with 军功 and 太史慈 ---
	_main.return_to_title()
	ModLoader.set_enabled("example_mod", true)
	_main.reload_content()
	await process_frame
	await process_frame
	await _shot("09_title_mod_enabled")

	_main.start_new_game()
	_main.state.wave = 10
	_main.state.gold = 1800
	_main.state.currencies["merit"] = 5
	_main._on_hero_pressed("taishi_ci")
	_main._on_hero_pressed("zhang_fei")
	_main._on_hero_pressed("zhao_yun")
	_main._spawn_enemy("zhang_jiao")
	_main._start_wave(10)
	_advance(6.0)
	_main.hud._switch_tab(1)
	_main.hud.refresh_all()
	await process_frame
	await process_frame
	await _shot("10_mod_battle")

	_main.return_to_title()
	ModLoader.set_enabled("example_mod", false)
	_main.reload_content()

	_main.queue_free()
	await process_frame
	_restore_mods()
	print("CAPTURE_DONE")
	quit(0)


func _backup_mods() -> void:
	if FileAccess.file_exists(MODS_STATE):
		_had_mods_state = true
		_mods_backup = FileAccess.get_file_as_string(MODS_STATE)


func _restore_mods() -> void:
	if _had_mods_state:
		var f: FileAccess = FileAccess.open(MODS_STATE, FileAccess.WRITE)
		f.store_string(_mods_backup)
		f.close()
	elif FileAccess.file_exists(MODS_STATE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MODS_STATE))


func _advance(seconds: float) -> void:
	var dt: float = 0.05
	var t: float = 0.0
	while t < seconds and _main.game_state == "playing":
		_main._step(dt)
		_main.fx.update_fx(dt)
		_main._update_shake()
		t += dt
	# Let the renderer draw the settled state.
	await process_frame
	await process_frame


func _shot(shot_name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = ProjectSettings.globalize_path(OUT_DIR + "/" + shot_name + ".png")
	var err: Error = img.save_png(path)
	print("SHOT %s -> %s (%dx%d) err=%d" % [shot_name, path, img.get_width(), img.get_height(), err])
