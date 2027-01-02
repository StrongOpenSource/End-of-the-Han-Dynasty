extends SceneTree
## Drives the real UI with synthesized mouse clicks to prove buttons are reachable,
## not covered by other controls, and wired to the right game actions.
## Run: godot --headless --path . --script res://tests/test_ui_input.gd

const SAVE_FILE := "user://save.json"
const SAVE_BACKUP := "user://save.json.uitest"
const MODS_STATE := "user://mods.json"
const MODS_BACKUP := "user://mods.json.uitest"

var _pass: int = 0
var _fail: int = 0
var _main: Node = null


func _ok(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		print("FAIL: " + label)


func _eq(a: Variant, b: Variant, label: String) -> void:
	if a == b:
		_pass += 1
	else:
		_fail += 1
		print("FAIL: %s (got %s, expected %s)" % [label, str(a), str(b)])


func _initialize() -> void:
	_backup_save()
	_backup_mods()
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	await process_frame
	await process_frame
	var hud: GameHUD = _main.hud

	# --- Title screen: click "新的征程" ---
	_eq(_main.game_state, "title", "title at boot")
	await _click_control(hud._title_new)
	_eq(_main.game_state, "playing", "click 新的征程 starts game")
	await _click_control(hud._title_new)
	_eq(_main.state.wave, 1, "second click on hidden title button does nothing harmful")

	# --- Upgrade card click ---
	_main.state.gold = 500
	hud.refresh_all()
	var card_btn: Button = hud._upgrade_cards["archer_dmg"]["button"]
	var dmg_cost: int = int(_main.upgrades.cost(_main.state, "archer_dmg")["gold"])
	await _click_control(card_btn)
	_eq(_main.state.upgrade_level("archer_dmg"), 1, "click upgrade card buys upgrade")
	_eq(_main.state.gold, 500 - dmg_cost, "gold deducted by click")

	# --- Switch to hero tab, click hero card ---
	await _click_control(hud._tab_heroes)
	_eq(hud._tab, 1, "招贤 opens the roster by click")
	_ok(hud._roster_overlay.visible, "roster popup covers the camp")
	var hero_btn: Button = hud._hero_cards["zhang_fei"]["button"]
	_ok(hero_btn.visible, "hero cards visible in the roster")
	_main.state.gold = 1000
	hud.refresh_all()
	await _click_control(hero_btn)
	_eq(_main.state.hero_level_of("zhang_fei"), 1, "click hero card recruits hero")
	_ok(_main.castle.wall_heroes.has("zhang_fei"), "wall hero appears after click recruit")
	# Deploy button toggles a recruited hero between the wall and the reserve.
	_eq(_main.castle_mod.slot_of(_main.state, "zhang_fei"), 0, "recruited hero auto-deploys to slot 0")
	var deploy_btn: Button = hud._hero_cards["zhang_fei"]["deploy"]
	_ok(deploy_btn != null and deploy_btn.visible, "deploy button visible for a recruited hero")
	_eq(deploy_btn.text, "撤下", "deployed hero shows 撤下")
	await _click_control(deploy_btn)
	_eq(_main.castle_mod.slot_of(_main.state, "zhang_fei"), -1, "click 撤下 moves hero to reserve")
	_eq(deploy_btn.text, "登城", "reserve hero shows 登城")
	_eq(String(_main.castle.garrison[0]), "", "wall slot emptied on view")
	await _click_control(deploy_btn)
	_eq(_main.castle_mod.slot_of(_main.state, "zhang_fei"), 0, "click 登城 returns hero to the wall")
	_eq(deploy_btn.text, "撤下", "button flips back to 撤下")
	_eq(String(_main.castle.garrison[0]), "zhang_fei", "wall view shows the redeployed hero")
	# An unrecruited hero has no deploy button.
	_ok(not (hud._hero_cards["zhao_yun"]["deploy"] as Button).visible, "unrecruited hero hides the deploy button")
	await _click_control(hud._tab_upgrades)
	_eq(hud._tab, 0, "返回营地 closes the roster")

	# --- Skill button click with enemies on the field ---
	for i in 4:
		_main._spawn_enemy("huangjin")
	hud.refresh_all()
	var fire_btn: Button = hud._skill_buttons["fire"]
	await _click_control(fire_btn)
	_ok(float(_main.skill_cooldowns["fire"]) > 0.0, "click 火攻 triggers skill")
	_ok(_main.fire_zones.size() > 0, "fire zone after click")

	# --- Speed / mute / pause / next-wave buttons ---
	await _click_control(hud._speed_button)
	_eq(_main.speed_scale, 2.0, "click speed -> 2x")
	await _click_control(hud._speed_button)
	_eq(_main.speed_scale, 3.0, "click speed -> 3x")
	await _click_control(hud._speed_button)
	_eq(_main.speed_scale, 1.0, "click speed -> 1x")
	await _click_control(hud._mute_button)
	_ok(_main.audio.muted, "click mute button mutes")
	await _click_control(hud._mute_button)
	_ok(not _main.audio.muted, "click mute button unmutes")
	# 战斗 from the camp, with auto battle on so the early start pays a bounty.
	for e in _main.enemies.duplicate():
		e.queue_free()
	_main.enemies.clear()
	_main.auto_battle = false
	await _click_control(hud._auto_battle_button)
	_ok(_main.auto_battle, "click toggles auto battle")
	_main.wave_phase = "prep"
	_main.prep_timer = 3.0
	hud.refresh_all()
	var gold_before: int = _main.state.gold
	await _click_control(hud._next_wave_button)
	_ok(_main.wave_phase != "prep", "click 战斗 starts wave immediately")
	_ok(_main.state.gold > gold_before, "early call grants bonus gold")

	# --- Pause overlay buttons ---
	await _click_control(hud._pause_button)
	_eq(_main.game_state, "paused", "click pause pauses")
	await _click_control(hud._pause_mute)
	_ok(_main.audio.muted, "pause overlay mute toggles")
	await _click_control(hud._pause_mute)
	_ok(not _main.audio.muted, "pause overlay mute toggles back")
	await _click_control(hud._pause_resume)
	_eq(_main.game_state, "playing", "click 继续守城 resumes")
	# Pause -> restart.
	await _click_control(hud._pause_button)
	var pause_restart: Button = _find_button(hud._pause_overlay, "重新开始")
	_ok(pause_restart != null, "pause overlay has 重新开始")
	if pause_restart != null:
		await _click_control(pause_restart)
	_eq(_main.game_state, "playing", "restart from pause resumes play")
	_eq(_main.state.wave, 1, "restart from pause resets wave")
	_eq(_main.state.upgrade_level("archer_dmg"), 0, "restart from pause resets upgrades")

	# --- Game over overlay buttons ---
	_main.state.wave = 4
	_main._damage_castle(999999.0)
	_eq(_main.game_state, "game_over", "game over reached")
	await process_frame
	await _click_control(hud._gameover_retry)
	_eq(_main.game_state, "playing", "click retry resumes play")
	_eq(_main.state.wave, 4, "retry resumes failed wave")
	# Boss defeat: farm button returns to the previous normal wave.
	_main.state.wave = 10
	_main._damage_castle(999999.0)
	_eq(_main.game_state, "game_over", "boss game over reached")
	await process_frame
	_ok(hud._gameover_farm.visible, "boss game over shows farm button")
	await _click_control(hud._gameover_farm)
	_eq(_main.game_state, "playing", "click farm resumes play")
	_eq(_main.state.wave, 9, "farm returns to previous normal wave")
	# Pause -> return to title, then click 新的征程 again.
	await _click_control(hud._pause_button)
	var pause_title: Button = _find_button(hud._pause_overlay, "返回标题")
	_ok(pause_title != null, "pause overlay has 返回标题")
	if pause_title != null:
		await _click_control(pause_title)
	_eq(_main.game_state, "title", "return to title from pause")
	await _click_control(hud._title_new)
	_eq(_main.game_state, "playing", "start again from title after returning")

	# --- Keyboard shortcuts with real key events ---
	await _press_key(KEY_SPACE)
	_eq(_main.game_state, "paused", "SPACE pauses")
	await _press_key(KEY_SPACE)
	_eq(_main.game_state, "playing", "SPACE resumes")
	await _press_key(KEY_F)
	_eq(_main.speed_scale, 2.0, "F cycles speed")
	# Skills need targets on the field; unlock all four at wave 8 and reset cooldowns between presses.
	_main.state.wave = 8
	for i in 4:
		_main._spawn_enemy("huangjin")
	_reset_cooldowns()
	await _press_key(KEY_1)
	_ok(float(_main.skill_cooldowns["fire"]) > 0.0, "key 1 triggers fire")
	_reset_cooldowns()
	await _press_key(KEY_Q)
	_ok(float(_main.skill_cooldowns["fire"]) > 0.0, "key Q triggers fire too")
	await _press_key(KEY_W)
	_ok(float(_main.skill_cooldowns["rock"]) > 0.0, "key W triggers rock")
	_ensure_enemies()
	await _press_key(KEY_E)
	_ok(float(_main.skill_cooldowns["arrow_rain"]) > 0.0, "key E triggers arrow rain")
	_ensure_enemies()
	await _press_key(KEY_R)
	_ok(float(_main.skill_cooldowns["drum"]) > 0.0, "key R triggers drum")
	# A second press while cooling down must not reset the timer.
	var cd_before: float = float(_main.skill_cooldowns["drum"])
	await _press_key(KEY_R)
	_ok(float(_main.skill_cooldowns["drum"]) <= cd_before, "cooling-down skill ignores key press")

	# --- Mod manager overlay: open from title, toggle the example mod, close ---
	await _click_control(hud._pause_button)
	var pause_title2: Button = _find_button(hud._pause_overlay, "返回标题")
	if pause_title2 != null:
		await _click_control(pause_title2)
	_eq(_main.game_state, "title", "back at title for mod panel test")
	await _click_control(hud._title_mods)
	_ok(hud._mods_overlay.visible, "click 模组管理 opens mod overlay")
	_ok(hud._mod_toggle_buttons.has("example_mod"), "mod list has example_mod row")
	var toggle_btn: Button = hud._mod_toggle_buttons.get("example_mod", null)
	_ok(toggle_btn != null, "example_mod toggle button exists")
	if toggle_btn != null:
		_ok(toggle_btn.text == "启用", "example_mod starts disabled")
		await _click_control(toggle_btn)
		_ok(_main.heroes.has("taishi_ci"), "clicking 启用 loads example_mod content")
		_ok(hud._hero_cards.has("taishi_ci"), "hud rebuilds hero cards after mod toggle")
		_ok(hud._currency_labels.has("merit"), "hud rebuilds currency labels after mod toggle")
		_ok(hud._mod_toggle_buttons.has("example_mod") and (hud._mod_toggle_buttons["example_mod"] as Button).text == "停用", "toggle button flips to 停用")
		var toggle_btn2: Button = hud._mod_toggle_buttons["example_mod"]
		await _click_control(toggle_btn2)
		_ok(not _main.heroes.has("taishi_ci"), "clicking 停用 removes example_mod content")
		_ok(not hud._hero_cards.has("taishi_ci"), "hud removes mod hero card")
	await _click_control(hud._mods_close)
	_ok(not hud._mods_overlay.visible, "click 返回 closes mod overlay")
	# Title notices board reflects the 3 base notices.
	_eq(_main.notices.title_notices().size(), 3, "3 title notices after closing mod panel")
	await _click_control(hud._title_new)
	_eq(_main.game_state, "playing", "can still start game after mod panel")

	_main.queue_free()
	await process_frame
	_restore_save()
	_restore_mods()
	print("RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ---------------------------------------------------------------------

func _backup_save() -> void:
	for suffix in ["", ".bak"]:
		var p: String = SAVE_FILE + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_BACKUP + suffix))
			DirAccess.rename_absolute(ProjectSettings.globalize_path(p), ProjectSettings.globalize_path(SAVE_BACKUP + suffix))


func _restore_save() -> void:
	for suffix in ["", ".bak"]:
		var p: String = SAVE_FILE + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		if FileAccess.file_exists(SAVE_BACKUP + suffix):
			DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_BACKUP + suffix), ProjectSettings.globalize_path(p))


func _backup_mods() -> void:
	if FileAccess.file_exists(MODS_STATE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MODS_BACKUP))
		DirAccess.rename_absolute(ProjectSettings.globalize_path(MODS_STATE), ProjectSettings.globalize_path(MODS_BACKUP))


func _restore_mods() -> void:
	if FileAccess.file_exists(MODS_STATE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MODS_STATE))
	if FileAccess.file_exists(MODS_BACKUP):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(MODS_BACKUP), ProjectSettings.globalize_path(MODS_STATE))


func _click_control(control: Control) -> void:
	if control == null:
		_ok(false, "control to click is null")
		return
	# Let containers settle so the control's global rect is final, then hover until the
	# viewport agrees the pointer is over the intended control before pressing.
	for _i in 3:
		await process_frame
	# Control rects are in viewport coordinates; Input.parse_input_event expects window
	# coordinates, so apply the root viewport's stretch transform (headless windows are 64x64).
	var pos: Vector2 = root.get_final_transform() * control.get_global_rect().get_center()
	var hovered: bool = false
	for attempt in 20:
		var motion := InputEventMouseMotion.new()
		motion.position = pos
		motion.global_position = pos
		Input.parse_input_event(motion)
		await process_frame
		await process_frame
		if root.gui_get_hovered_control() == control:
			hovered = true
			break
	if not hovered:
		# The very first pointer move after window creation can be dropped before the OS grants focus;
		# the click itself is still verified by the caller's assertion.
		print("NOTE: hover not confirmed before click at %s (hovered=%s)" % [str(pos), str(root.gui_get_hovered_control())])
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(down)
	await process_frame
	await process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	Input.parse_input_event(up)
	await process_frame
	await process_frame


func _ensure_enemies() -> void:
	var alive: int = 0
	for e in _main.enemies:
		if e.alive:
			alive += 1
	while alive < 3:
		_main._spawn_enemy("huangjin")
		alive += 1


func _reset_cooldowns() -> void:
	for id in _main.skills.order():
		_main.skill_cooldowns[id] = 0.0


func _press_key(keycode: int) -> void:
	var down := InputEventKey.new()
	down.keycode = keycode
	down.physical_keycode = keycode
	down.pressed = true
	Input.parse_input_event(down)
	await process_frame
	var up := InputEventKey.new()
	up.keycode = keycode
	up.physical_keycode = keycode
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame
	await process_frame


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node as Button
	for child in node.get_children():
		var found: Button = _find_button(child, text)
		if found != null:
			return found
	return null
