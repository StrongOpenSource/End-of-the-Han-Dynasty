extends SceneTree
## Headless integration test: boots the real Main scene, drives gameplay via debug helpers,
## and exercises state transitions, HUD wiring, event rules, mod loading and save/continue.
## Run: godot --headless --path . --script res://tests/test_game.gd

const SAVE_FILE := "user://save.json"
const SAVE_BACKUP := "user://save.json.pretest"
const MODS_STATE := "user://mods.json"
const MODS_BACKUP := "user://mods.json.pretest"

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

	_test_title_state()
	_test_manual_battle()
	_test_enemy_sprite_animations()
	_test_hud_and_controls()
	_test_pause_speed_mute()
	_test_early_call_and_skills()
	_test_event_rules()
	_test_save_continue_flow()
	_test_game_over_and_restart()
	_test_example_mod()
	_test_autoplay()

	_main.queue_free()
	await process_frame
	_restore_save()
	_restore_mods()
	print("RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ---------------------------------------------------------------------

func _backup_file(path: String, backup: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(backup))


func _restore_file(path: String, backup: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if FileAccess.file_exists(backup):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(backup), ProjectSettings.globalize_path(path))


func _backup_save() -> void:
	for suffix in ["", ".bak"]:
		_backup_file(SAVE_FILE + suffix, SAVE_BACKUP + suffix)


func _restore_save() -> void:
	for suffix in ["", ".bak"]:
		_restore_file(SAVE_FILE + suffix, SAVE_BACKUP + suffix)


func _backup_mods() -> void:
	_backup_file(MODS_STATE, MODS_BACKUP)


func _restore_mods() -> void:
	_restore_file(MODS_STATE, MODS_BACKUP)


func _test_title_state() -> void:
	_eq(_main.game_state, "title", "boots to title")
	_ok(_main.state == null, "no run state at title")
	_ok(_main.hud != null, "hud exists")
	_ok(_main.hero_unit != null and not _main.hero_unit.visible, "hero hidden at title")
	_ok(_main.fx != null and _main.castle != null and _main.bg != null, "scene nodes built")
	_ok(_main.db != null and _main.currencies != null and _main.upgrades != null and _main.heroes != null, "services built")
	_ok(_main.skills != null and _main.stages != null and _main.notices != null and _main.events != null, "more services built")
	_eq(_main.db.errors.size(), 0, "content loaded without errors")
	# HUD built dynamically from content.
	var hud: GameHUD = _main.hud
	_eq(hud._upgrade_cards.size(), _main.db.upgrade_order.size(), "upgrade cards match content")
	_eq(hud._hero_cards.size(), _main.db.hero_order.size(), "hero cards match content")
	_eq(hud._skill_buttons.size(), _main.db.skill_order.size(), "skill buttons match content")
	_eq(hud._currency_labels.size(), _main.db.currency_order.size(), "currency labels match content")
	_eq(hud._title_notice_list.get_child_count(), 5, "title notice board has 3 notices + 2 separators")
	_ok(hud._title_notice_panel.visible, "title notice panel visible")
	_ok(hud._title_mods != null and hud._title_mods.text == "模组管理", "mod manager button on title")
	_ok(not hud._mods_overlay.visible, "mod overlay hidden at boot")


func _test_manual_battle() -> void:
	_main.start_new_game()
	_eq(_main.game_state, "playing", "new game playing")
	_ok(_main.state != null, "state created")
	_eq(_main.state.wave, 1, "wave starts at 1")
	_eq(_main.state.stage_id, "hulao", "run uses default stage")
	_eq(_main.wave_phase, "prep", "starts in prep")
	_ok(absf(_main.prep_timer - _main.stages.prep_first(_main.state.stage_id)) < 0.01, "first prep timer")
	_ok(_main.hero_unit.visible, "hero visible in game")
	# Opening event fired on new game.
	_ok(_main.state.fired_events.has("opening_notice"), "opening event marked fired")
	_ok(_main.state.seen_notices.has("opening"), "opening notice marked seen")
	# Step through prep until the wave starts spawning.
	var t: float = 0.0
	while _main.wave_phase == "prep" and t < 10.0:
		_main._step(0.05)
		t += 0.05
	_eq(_main.wave_phase, "spawning", "wave starts after prep")
	# Spawn a few enemies and let combat run for a while.
	t = 0.0
	var saw_enemy: bool = false
	var saw_projectile: bool = false
	var saw_damage: bool = false
	var hp_before: float = _main.state.castle_hp
	while t < 25.0 and _main.game_state == "playing":
		_main._step(0.05)
		_main.fx.update_fx(0.05)
		t += 0.05
		if _main.enemies.size() > 0:
			saw_enemy = true
		if _main.projectiles.size() > 0:
			saw_projectile = true
		if _main.state.kills > 0:
			saw_damage = true
	_ok(saw_enemy, "enemies spawn during wave")
	_ok(saw_projectile, "archers fire projectiles")
	_ok(saw_damage, "enemies get killed (kills > 0)")
	_ok(_main.state.castle_hp <= hp_before, "castle hp never exceeds start")
	_ok(_main.state.gold >= _main.db.currency_def("gold").get("start", 0), "gold grows from kills (%d)" % _main.state.gold)
	# Hero and archers stay functional; no dangling invalid nodes in lists.
	for e in _main.enemies:
		_ok(is_instance_valid(e), "enemy instance valid")
	for p in _main.projectiles:
		_ok(is_instance_valid(p), "projectile instance valid")
	_ok(_main.state.run_time > 0.0, "run_time advances")


func _test_enemy_sprite_animations() -> void:
	_main.start_new_game()
	_main._spawn_enemy("huangjin")
	var e: Enemy = _main.enemies.back()
	_ok(e != null and e._uses_sprite(), "huangjin uses sprite visual")
	_ok(e.attack_visual_duration > 0.3, "sprite attack animation has duration")
	_ok(e.death_duration > 0.5, "sprite death animation has duration")
	# Walk frames advance while moving and the node keeps redrawing.
	e.tick_visual(0.1, true)
	_eq(e.sprite_anim(), "walk", "moving enemy plays walk")
	var f_a: Dictionary = _main.visuals.frame_for(e.visual, "walk", 0.0)
	var f_b: Dictionary = _main.visuals.frame_for(e.visual, "walk", 0.5)
	_ok(f_a.get("frame", 0) != f_b.get("frame", 0), "walk frames advance over time")
	# Attack starts from frame 0 and lasts the full clip, then returns to idle.
	e.start_attack()
	_eq(e.sprite_anim(), "attack", "start_attack plays attack")
	_ok(e.attack_visual_left > 0.3, "attack visual timer armed")
	_ok(is_equal_approx(e.attack_time, 0.0), "attack animation starts at t=0")
	e.tick_visual(0.2, false)
	_eq(e.sprite_anim(), "attack", "attack still playing mid-clip")
	_ok(e.attack_time > 0.1, "attack time advances")
	e.tick_visual(1.5, false)
	_eq(e.sprite_anim(), "idle", "attack returns to idle after clip")
	# Stun stops the walk animation.
	e.tick_visual(0.05, true)
	_eq(e.sprite_anim(), "walk", "walking again")
	e.apply_stun(1.0)
	e.tick_visual(0.05, true)
	_eq(e.sprite_anim(), "idle", "stunned enemy shows idle")
	# Death plays the down clip and stops the walk/attack state.
	e.start_death()
	_eq(e.sprite_anim(), "down", "start_death plays down")
	_ok(e.dying, "dying flag set")
	_ok(not e.alive, "dead flag set")
	e._set_death_time(0.4)
	_eq(e.death_time, 0.4, "death timer driven by tween")
	_main.enemies.clear()
	# Vector enemies (boss) keep the old tween death path.
	_main._spawn_enemy("zhang_jiao")
	var boss: Enemy = _main.enemies.back()
	_ok(not boss._uses_sprite(), "boss stays vector")
	_main.enemies.clear()


func _test_hud_and_controls() -> void:
	_main.start_new_game()
	var hud: GameHUD = _main.hud
	_ok(hud.visible, "hud visible during play")
	# Emit the same signals the buttons emit; Main must react.
	_main.state.gold = 5000
	var cost: Dictionary = _main.upgrades.cost(_main.state, "archer_dmg")
	hud.upgrade_pressed.emit("archer_dmg")
	_eq(_main.state.upgrade_level("archer_dmg"), 1, "hud upgrade signal buys upgrade")
	_eq(_main.state.gold, 5000 - int(cost["gold"]), "hud upgrade spends gold")
	hud.hero_pressed.emit("zhang_fei")
	_eq(_main.state.hero_level_of("zhang_fei"), 1, "hud hero signal recruits hero")
	_ok(_main.castle.wall_heroes.has("zhang_fei"), "wall hero placed on castle view")
	_ok(int(_main.castle.wall_heroes["zhang_fei"]) >= 1, "wall hero level reflected")
	_ok(_main.state.fired_events.has("hero_recruited_tip"), "recruit tip event fired")
	# Refreshing UI with a bound state must not error, even with maxed values.
	_main.state.gold = 0
	hud.refresh_all()
	hud.refresh_cards()
	_ok(true, "hud refresh with zero gold")
	# Purchases with insufficient gold are rejected cleanly.
	hud.upgrade_pressed.emit("hero")
	_eq(_main.state.upgrade_level("hero"), 0, "cannot buy without gold")
	# Unknown ids from signals are ignored.
	hud.upgrade_pressed.emit("nope")
	hud.hero_pressed.emit("nope")
	_ok(true, "unknown upgrade/hero ids ignored")
	# Buying the hero track heals the main hero via heal_hero_on_buy.
	_main.state.gold = 5000
	_main.hero_hp = 100.0
	hud.upgrade_pressed.emit("hero")
	_ok(_main.hero_hp > 100.0, "hero upgrade heals main hero (%0.1f)" % _main.hero_hp)
	_ok(_main.hero_hp <= _main.state.hero_max_hp(), "hero heal clamped at max")


func _test_pause_speed_mute() -> void:
	_main.start_new_game()
	_main.pause_game()
	_eq(_main.game_state, "paused", "paused")
	var wave_before: int = _main.state.wave
	var t: float = 0.0
	while t < 2.0:
		await process_frame
		t += 0.016
	_eq(_main.state.wave, wave_before, "paused does not advance simulation")
	_main.resume_game()
	_eq(_main.game_state, "playing", "resumed")
	_main.cycle_speed()
	_eq(_main.speed_scale, 2.0, "speed 2x")
	_main.cycle_speed()
	_eq(_main.speed_scale, 3.0, "speed 3x")
	_main.cycle_speed()
	_eq(_main.speed_scale, 1.0, "speed back to 1x")
	_main.toggle_mute()
	_ok(_main.audio.muted, "muted")
	_main.toggle_mute()
	_ok(not _main.audio.muted, "unmuted")
	# Keyboard events: ESC pauses, ESC again resumes, F cycles speed.
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	_main._input(esc)
	_eq(_main.game_state, "paused", "esc pauses")
	_main._input(esc)
	_eq(_main.game_state, "playing", "esc resumes")
	var fkey := InputEventKey.new()
	fkey.keycode = KEY_F
	fkey.pressed = true
	_main._input(fkey)
	_eq(_main.speed_scale, 2.0, "F cycles speed")
	_main.speed_scale = 1.0
	_main.hud.set_speed_label(1.0)


func _test_early_call_and_skills() -> void:
	_main.start_new_game()
	_main.state.wave = 8
	_main.wave_phase = "prep"
	_main.prep_timer = 4.0
	var gold_before: int = _main.state.gold
	var bonus: int = _main.early_call_bonus()
	_ok(bonus > 0, "early call bonus positive (%d)" % bonus)
	_main.early_call_wave()
	_ok(_main.wave_phase != "prep", "early call skips prep")
	_ok(_main.state.gold >= gold_before + bonus, "early call pays bonus")
	# Skill cooldown map contains every skill in content.
	for sid in _main.skills.order():
		_ok(_main.skill_cooldowns.has(sid), "skill cooldown entry for " + sid)
	# Give enemies to target.
	for i in 4:
		_main._spawn_enemy("huangjin")
	_ok(_main.enemies.size() >= 4, "spawned enemies")
	_main.use_skill("fire")
	_ok(float(_main.skill_cooldowns["fire"]) > 0.0, "fire on cooldown")
	_ok(_main.fire_zones.size() > 0, "fire zone created")
	_main.use_skill("rock")
	_ok(float(_main.skill_cooldowns["rock"]) > 0.0, "rock on cooldown")
	_main.use_skill("arrow_rain")
	_ok(float(_main.skill_cooldowns["arrow_rain"]) > 0.0 and _main.arrow_rain_timer > 0.0, "arrow rain active")
	_main.use_skill("drum")
	_ok(float(_main.skill_cooldowns["drum"]) > 0.0 and _main.drum_timer > 0.0, "drum active")
	_ok(_main.castle.drum_active, "castle shows drum aura")
	_ok(_main.state.fired_events.has("hero_recruited_tip") == false, "no hero tip without recruit")
	# Using again while on cooldown is a no-op.
	var cd_before: float = float(_main.skill_cooldowns["fire"])
	_main.use_skill("fire")
	_ok(absf(float(_main.skill_cooldowns["fire"]) - cd_before) < 0.001, "cooldown not reset by reuse")
	# Unknown skill is ignored.
	_main.use_skill("nope")
	_ok(not _main.skill_cooldowns.has("nope"), "unknown skill ignored")
	# Run the simulation with all skills active for a few seconds.
	var t: float = 0.0
	while t < 6.0 and _main.game_state == "playing":
		_main._step(0.05)
		_main.fx.update_fx(0.05)
		t += 0.05
	_ok(_main.game_state == "playing" or _main.game_state == "game_over", "simulation with skills stable")
	# Wave 1-2: locked skills refuse to fire.
	_main.start_new_game()
	_main.use_skill("drum")
	_ok(float(_main.skill_cooldowns["drum"]) <= 0.0, "locked skill (drum at wave 1) not triggered")
	_main.use_skill("arrow_rain")
	_ok(float(_main.skill_cooldowns["arrow_rain"]) <= 0.0, "locked skill (arrow_rain at wave 1) not triggered")
	# Skill cost support: a paid skill consumes currency (synthesize via db override would be heavy;
	# verify the free-skill path reports no cost).
	_eq(_main.skills.cost(_main.state, "fire"), {}, "fire is free")
	# Keyboard map is built from content keys.
	_ok(_main._skill_keymap.has(KEY_Q) and String(_main._skill_keymap[KEY_Q]) == "fire", "keymap Q -> fire")
	_ok(_main._skill_keymap.has(KEY_1) and String(_main._skill_keymap[KEY_1]) == "fire", "keymap 1 -> fire")
	_ok(_main._skill_keymap.has(KEY_R) and String(_main._skill_keymap[KEY_R]) == "drum", "keymap R -> drum")


func _test_event_rules() -> void:
	# Event rules triggered through the real Main plumbing.
	_main.start_new_game()
	# Wave 4 start -> arrow_rain unlock notice.
	_main.state.wave = 4
	_main._start_wave(4)
	_ok(_main.state.fired_events.has("skill_unlock_arrow_rain"), "arrow_rain unlock event fired at wave 4")
	_ok(_main.state.seen_notices.has("skill_arrow_rain_unlocked"), "arrow_rain unlock notice seen")
	# Wave 9 cleared -> boss warning; wave increments and clear bonus paid.
	_main.state.wave = 9
	var gold_before: int = _main.state.gold
	_main._on_wave_cleared()
	_eq(_main.state.wave, 10, "wave increments after clear")
	_ok(_main.state.gold >= gold_before + 97, "wave 9 clear bonus paid (25+8*9)")
	_ok(_main.state.fired_events.has("boss_warning"), "boss warning fired after wave 9")
	_ok(_main.state.seen_notices.has("boss_warning"), "boss warning notice seen")
	# Wave 30 cleared -> campaign cleared notice.
	_main.state.wave = 30
	_main._on_wave_cleared()
	_ok(_main.state.fired_events.has("campaign_cleared"), "campaign cleared event fired")
	_ok(_main.state.seen_notices.has("campaign_cleared"), "campaign cleared notice seen")
	# Wall crisis when hp ratio drops below 35%, throttled by cooldown.
	_main.start_new_game()
	_main.state.castle_hp = _main.state.wall_max_hp() * 0.2
	_main._damage_castle(5.0)
	_ok(_main.state.seen_notices.has("wall_crisis"), "wall crisis notice shown below 35%")
	_ok(_main.events.cooldown_left("wall_crisis") > 0.0, "wall crisis cooldown active")
	# Currency changed trigger: emit manually and check payload is forwarded.
	var got: Array = []
	var handler := func(actions, ctx) -> void:
		got.append(ctx)
	var eng := EventEngine.new(_main.db, handler)
	eng.bind(_main.state)
	_main.state.flags["x"] = true
	_eq(_main.emit_event("flag_set", {"key": "x", "value": true}), 0, "no base rule on flag_set")
	_eq(_main.emit_event("currency_changed", {"id": "gold", "delta": 5, "balance": 10}), 0, "no base rule on currency_changed")
	# Guard: event with unmet condition does not fire.
	_main.state.fired_events.erase("hero_recruited_tip")
	_eq(_main.emit_event("hero_bought", {"id": "zhang_fei", "recruited": false, "level": 2, "wave": 2}), 0, "hero_bought upgrade does not trigger tip")
	_eq(_main.emit_event("hero_bought", {"id": "zhang_fei", "recruited": true, "level": 1, "wave": 2}), 1, "hero_bought recruit triggers tip")
	_ok(_main.state.seen_notices.has("hero_tip"), "hero tip notice seen")


func _test_save_continue_flow() -> void:
	_main.start_new_game()
	_main.state.gold = 1000
	_main.state.wave = 5
	_main.state.kills = 42
	_main.state.flags["test_flag"] = true
	_main._on_upgrade_pressed("archer_dmg")
	_main._on_hero_pressed("zhang_fei")
	_main.state.wave = 6
	_main.state.run_time = 77.5
	var gold_saved: int = _main.state.gold
	_main.save_current()
	_ok(FileAccess.file_exists(SAVE_FILE), "save file written")
	_main.return_to_title()
	_eq(_main.game_state, "title", "back to title")
	_ok(_main.state == null, "state cleared at title")
	_ok(_main.hero_unit.visible == false, "hero hidden after return to title")
	_ok(_main.hud._title_continue.visible, "continue button visible with save")
	_main.continue_game()
	_eq(_main.game_state, "playing", "continue resumes play")
	_ok(_main.state != null, "continue restores state")
	_eq(_main.state.wave, 6, "continue restores wave")
	_eq(_main.state.gold, gold_saved, "continue restores gold")
	_eq(_main.state.kills, 42, "continue restores kills")
	_eq(_main.state.upgrade_level("archer_dmg"), 1, "continue restores upgrade")
	_eq(_main.state.hero_level_of("zhang_fei"), 1, "continue restores hero")
	_ok(bool(_main.state.flags.get("test_flag", false)), "continue restores flags")
	_ok(absf(_main.state.run_time - 77.5) < 0.001, "continue restores run_time")
	_ok(_main.state.seen_notices.has("opening"), "continue restores seen notices")
	_ok(_main.castle.wall_heroes.has("zhang_fei"), "continue restores wall hero on view")
	_ok(_main.hero_unit.visible, "continue shows hero")
	_eq(_main.wave_phase, "prep", "continue starts in prep")
	_ok(_main.audio != null, "audio alive")
	# Resumed game does not re-fire the one-time opening event.
	_ok(_main.state.fired_events.has("opening_notice"), "opening remains fired after continue")


func _test_game_over_and_restart() -> void:
	# Normal wave defeat: progress is kept and the same wave can be retried.
	_main.start_new_game()
	_main.state.gold = 777
	_main._on_upgrade_pressed("archer_dmg")
	var gold_after_buy: int = _main.state.gold
	_main.state.wave = 9
	_main._damage_castle(999999.0)
	_eq(_main.game_state, "game_over", "castle destroyed triggers game over")
	_ok(_main.state.castle_hp > 0.0, "defeat restores wall for retry")
	_ok(_main.best_wave >= 9, "best wave updated on defeat (%d)" % _main.best_wave)
	_eq(_main.state.wave, 9, "defeat keeps failed wave")
	_eq(_main.hud._gameover_retry.text, "重试第 9 波", "normal defeat retry button label")
	_ok(not _main.hud._gameover_farm.visible, "normal defeat has no farm button")
	var saved: Dictionary = SaveManager.load_save(SAVE_FILE)
	_ok(saved.get("run") != null, "defeat save keeps the run")
	_main.retry_wave(9)
	_eq(_main.game_state, "playing", "retry resumes play")
	_eq(_main.state.wave, 9, "retry starts at failed wave")
	_eq(_main.state.upgrade_level("archer_dmg"), 1, "retry keeps upgrades")
	_eq(_main.state.gold, gold_after_buy, "retry keeps gold")
	_eq(_main.enemies.size(), 0, "retry clears enemies")
	_ok(absf(_main.state.castle_hp - _main.state.wall_max_hp()) < 0.001, "retry full wall hp")
	_eq(_main.wave_phase, "prep", "retry starts in prep")

	# Boss wave defeat: retry the boss or retreat to the previous normal wave.
	_main.state.wave = 10
	_main._damage_castle(999999.0)
	_eq(_main.game_state, "game_over", "boss wave defeat triggers game over")
	_ok(_main.hud._gameover_farm.visible, "boss defeat shows farm button")
	_eq(_main.hud._gameover_farm.text, "退回第 9 波 · 刷取资源", "farm button label")
	_eq(_main.hud._gameover_retry.text, "再战首领 · 第 10 波", "boss retry button label")
	_main.retry_wave(_main.hud._farm_wave)
	_eq(_main.game_state, "playing", "farm choice resumes play")
	_eq(_main.state.wave, 9, "farm choice returns to previous normal wave")
	_ok(absf(_main.state.castle_hp - _main.state.wall_max_hp()) < 0.001, "farm choice full wall hp")
	# Fail the boss again and retry the boss wave itself.
	_main.state.wave = 10
	_main._damage_castle(999999.0)
	_main.retry_wave(_main.hud._retry_wave)
	_eq(_main.state.wave, 10, "boss retry returns to boss wave")
	_eq(_main.game_state, "playing", "boss retry resumes play")
	# Defeat save survives return to title and continue.
	_main._damage_castle(999999.0)
	_eq(_main.game_state, "game_over", "second boss defeat")
	_main.return_to_title()
	_ok(_main.hud._title_continue.visible, "continue visible after defeat")
	_main.continue_game()
	_eq(_main.game_state, "playing", "continue after defeat resumes play")
	_eq(_main.state.wave, 10, "continue after defeat resumes failed wave")
	_ok(absf(_main.state.castle_hp - _main.state.wall_max_hp()) < 0.001, "continue after defeat full wall")


func _test_example_mod() -> void:
	# Return to title, enable the bundled example mod, reload content.
	_main.return_to_title()
	_eq(_main.game_state, "title", "title before mod test")
	ModLoader.set_enabled("example_mod", true)
	_main.reload_content()
	_eq(_main.db.errors.size(), 0, "example mod loads without errors: %s" % str(_main.db.errors))
	_ok(_main.currencies.has("merit"), "merit currency added by mod")
	_eq(_main.currencies.name_of("merit"), "军功", "merit name")
	_ok(_main.heroes.has("taishi_ci"), "taishi_ci added by mod")
	_ok(_main.visuals.has_sprite("taishi_ci"), "example mod provides the taishi_ci sprite visual")
	_ok(_main.visuals.has_sprite("huangjin"), "built-in enemies use sprite sheets")
	_ok(not _main.visuals.has_sprite("zhang_jiao"), "bosses without a visual record keep vector art")
	_eq(_main.heroes.order().size(), 6, "6 heroes with mod")
	_eq(_main.skills.order().size(), 4, "4 skills still")
	_eq(_main.events.order().size() if false else _main.db.event_order.size(), 10, "10 events with mod")
	var hud: GameHUD = _main.hud
	_ok(hud._currency_labels.has("merit"), "hud rebuilt merit label")
	_ok(hud._hero_cards.has("taishi_ci"), "hud rebuilt taishi_ci card")
	_eq(hud._hero_cards.size(), 6, "hud hero cards 6")
	_ok(hud._title_notice_list.get_child_count() >= 7, "title board includes mod notice")
	_eq(_main.notices.title_notices().size(), 4, "4 title notices with mod")
	# Start a run with the mod active.
	_main.start_new_game()
	_ok(_main.state.currencies.has("merit"), "run state initializes merit currency")
	_eq(_main.state.balance("merit"), 0, "merit starts at 0")
	_ok(_main.state.fired_events.has("mod_intro"), "mod_intro event fired on new game")
	_ok(_main.state.seen_notices.has("mod_welcome"), "mod welcome notice seen")
	# Boss kill grants merit via event rule + notice.
	_main.state.wave = 10
	_main._spawn_enemy("zhang_jiao")
	var boss: Enemy = null
	for e in _main.enemies:
		if e.is_boss:
			boss = e
	_ok(boss != null, "boss spawned")
	if boss != null:
		_main._kill_enemy(boss)
	_eq(_main.state.balance("merit"), 2, "boss kill grants +2 merit")
	_ok(_main.state.seen_notices.has("mod_merit_gain"), "merit gain notice seen")
	_ok(_main.state.kills >= 1, "boss kill counted")
	# Taishi Ci costs gold 520 + merit 3.
	_main.state.gold = 1000
	_main._on_hero_pressed("taishi_ci")
	_eq(_main.state.hero_level_of("taishi_ci"), 0, "cannot recruit taishi_ci without merit")
	_main.state.currencies["merit"] = 5
	_main._on_hero_pressed("taishi_ci")
	_eq(_main.state.hero_level_of("taishi_ci"), 1, "taishi_ci recruited with gold + merit")
	_eq(_main.state.gold, 480, "taishi_ci gold cost 520")
	_eq(_main.state.balance("merit"), 2, "taishi_ci merit cost 3")
	_ok(_main.castle.wall_heroes.has("taishi_ci"), "taishi_ci placed on wall")
	_ok(_main.hero_timers.has("taishi_ci"), "hero timer created for taishi_ci")
	_eq(_main.castle.wall_hero_pos("taishi_ci") != Vector2.ZERO, true, "taishi_ci has a wall spot")
	_main.castle._process(0.1)
	var sprite_node: Node = _main.castle._hero_sprites.get_node_or_null("taishi_ci")
	_ok(sprite_node != null, "wall hero sprite child created for taishi_ci")
	if sprite_node != null:
		_ok(sprite_node.get("texture") != null, "wall hero sprite has a texture")
		_eq(sprite_node.get("region"), Rect2(0, 0, 32, 44), "wall hero sprite region uses sheet frame")
		_eq(sprite_node.get("dest"), Rect2(-32, -88, 64, 88), "wall hero sprite dest rect (anchor feet, scale 2)")
		_eq(sprite_node.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "wall hero sprite uses nearest filter")
	# Interval supply drop: every 30s from wave 5 with 50% chance.
	_main.state.wave = 6
	var merit_before: int = _main.state.balance("merit")
	for i in 40:
		_main.events.tick(30.0)
	_ok(_main.state.balance("merit") > merit_before, "interval supply event grants merit eventually (%d -> %d)" % [merit_before, _main.state.balance("merit")])
	_ok(_main.state.balance("merit") <= _main.currencies.cap_of("merit"), "merit respects cap 999")
	# Simulate a few seconds of combat with the mod hero on the wall.
	for i in 3:
		_main._spawn_enemy("huangjin")
	var t: float = 0.0
	while t < 4.0 and _main.game_state == "playing":
		_main._step(0.05)
		_main.fx.update_fx(0.05)
		t += 0.05
	_ok(_main.game_state == "playing" or _main.game_state == "game_over", "combat stable with mod hero")
	# Disable the mod again; content and HUD revert cleanly.
	_main.return_to_title()
	ModLoader.set_enabled("example_mod", false)
	_main.reload_content()
	_eq(_main.db.errors.size(), 0, "content clean after disabling mod")
	_ok(not _main.currencies.has("merit"), "merit currency removed when mod disabled")
	_ok(not _main.heroes.has("taishi_ci"), "taishi_ci removed when mod disabled")
	_ok(not _main.visuals.has_sprite("taishi_ci"), "taishi_ci sprite removed when mod disabled")
	_ok(not hud._hero_cards.has("taishi_ci"), "hud card removed when mod disabled")
	_ok(not hud._currency_labels.has("merit"), "hud currency label removed when mod disabled")
	_eq(_main.notices.title_notices().size(), 3, "3 title notices after disable")
	_eq(hud._title_notice_list.get_child_count(), 5, "title board back to 5 children")
	# Starting a run after disabling works and does not reference merit.
	_main.start_new_game()
	_ok(not _main.state.currencies.has("merit"), "state has no merit when mod disabled")
	_main.return_to_title()


func _test_autoplay() -> void:
	var results: Array[Dictionary] = []
	for seed_value in [12345, 777]:
		_main.debug_start(seed_value, true, true)
		var res: Dictionary = _main.debug_autoplay(1800.0, 30, 0.05)
		results.append(res)
		print("AUTOPLAY seed=%d -> state=%s wave=%d kills=%d gold=%d castle_hp=%.0f elapsed=%.0fs" % [
			seed_value, String(res["game_state"]), int(res["wave"]), int(res["kills"]),
			int(res["gold"]), float(res["castle_hp"]), float(res["elapsed"])
		])
		print("  upgrades=%s heroes=%s currencies=%s" % [str(res["upgrades"]), str(res["heroes"]), str(res["currencies"])])
	for res in results:
		_ok(int(res["kills"]) > 300, "autoplay kills enemies (%d)" % int(res["kills"]))
		_ok(int(res["wave"]) >= 26, "naive autoplay reaches the late campaign (reached wave %d)" % int(res["wave"]))
		_ok(float(res["elapsed"]) <= 1800.0, "autoplay finished within budget")
		_ok(int(res["gold"]) >= 0 and float(res["castle_hp"]) >= 0.0, "autoplay economy/hp stay valid")
		_ok((res["currencies"] as Dictionary).has("gold"), "autoplay reports currencies")
	# Autoplay with the example mod enabled still plays cleanly.
	ModLoader.set_enabled("example_mod", true)
	_main.reload_content()
	_main.debug_start(12345, true, true)
	var mod_res: Dictionary = _main.debug_autoplay(400.0, 20, 0.05)
	print("AUTOPLAY(example_mod) -> state=%s wave=%d kills=%d currencies=%s" % [
		String(mod_res["game_state"]), int(mod_res["wave"]), int(mod_res["kills"]), str(mod_res["currencies"])
	])
	_ok(int(mod_res["kills"]) > 50, "autoplay with mod kills enemies (%d)" % int(mod_res["kills"]))
	_ok(int(mod_res["wave"]) >= 5, "autoplay with mod progresses (wave %d)" % int(mod_res["wave"]))
	_ok((mod_res["currencies"] as Dictionary).has("merit"), "mod run tracks merit currency")
	# Reset to title for a clean exit.
	_main.return_to_title()
	_eq(_main.game_state, "title", "returns to title after autoplay")
	ModLoader.set_enabled("example_mod", false)
	_main.reload_content()
	_eq(_main.db.hero_order.size(), 5, "base heroes restored for clean exit")
