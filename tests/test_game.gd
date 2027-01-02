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
	_test_camp_flow()
	_test_manual_battle()
	_test_enemy_sprite_animations()
	_test_relics_and_auto_skills()
	_test_hud_and_controls()
	_test_pause_speed_mute()
	_test_early_call_and_skills()
	_test_event_rules()
	_test_save_continue_flow()
	_test_game_over_and_restart()
	_test_castle_garrison()
	_test_castle_abilities()
	_test_castle_summons()
	_test_castle_buffs_and_aura()
	_test_deployed_hero()
	_test_minion_targeting()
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


## Default flow: the camp waits for 战斗; 重试 replays a wave; popups pause auto battle.
func _test_camp_flow() -> void:
	_main.auto_battle = false
	_main.start_new_game()
	for i in 200:
		_main._step(0.05)
	_eq(_main.wave_phase, "prep", "camp waits for the battle button")
	_ok(_main.hud._camp.visible and _main.hud._battle_row.visible, "camp widgets shown between waves")
	_ok(not _main.hud._skill_row.visible, "skill bar hidden in camp")
	_ok(_main.hud._retry_button.disabled, "nothing to retry on wave 1")
	var gold: int = _main.state.gold
	_main.start_battle()
	_ok(_main.wave_phase != "prep", "battle button starts the wave")
	_eq(_main.state.gold, gold, "no early bounty without a countdown")
	_main.hud.refresh_all()
	_ok(_main.hud._skill_row.visible and not _main.hud._camp.visible, "skill bar replaces the camp in battle")
	_main.start_new_game()
	_main.state.wave = 5
	_main.retry_previous_wave()
	_eq(_main.state.wave, 4, "retry fights the previous wave")
	_ok(_main.wave_phase != "prep", "retry starts at once")
	_main.start_new_game()
	_main.hud._switch_tab(1)
	_ok(_main.hud.popup_open() and _main.hud._roster_overlay.visible, "roster opens over the camp")
	var timer: float = 3.0
	_main.auto_battle = true
	_main.prep_timer = timer
	_main._step(0.5)
	_eq(_main.prep_timer, timer, "countdown holds while a popup is open")
	_main.hud.close_popups()
	_main._step(0.5)
	_ok(_main.prep_timer < timer, "countdown resumes after closing")
	for page in ["relics", "skills", "notices", "records", "help"]:
		_main.hud.show_info(page)
		_ok(_main.hud._info_overlay.visible and _main.hud._info_list.get_child_count() > 0, "camp page " + page)
	_main.hud.close_popups()


func _test_manual_battle() -> void:
	# The remaining scenarios run with the countdown flow.
	_main.auto_battle = true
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
	# Bosses are sprite actors too.
	_main._spawn_enemy("zhang_jiao")
	var boss: Enemy = _main.enemies.back()
	_ok(boss._uses_sprite(), "boss uses its sprite sheet")
	# Enemies with an unknown visual borrow a stock figure instead of vanishing.
	var stray := Enemy.new()
	var stats: Dictionary = _main.stages.enemy_scaled_stats(_main.state.stage_id, "huangjin", 1)
	stats["visual"] = "no_such_visual"
	stray.setup(stats, 0.0, _main.visuals)
	_eq(stray.visual, SpriteArt.FALLBACK_ENEMY, "unknown visual falls back")
	_ok(stray._uses_sprite(), "fallback enemy draws a sprite")
	stray.free()
	_main.enemies.clear()


func _test_relics_and_auto_skills() -> void:
	_main.start_new_game()
	var st: RunState = _main.state
	_eq(_main.db.relic_order.size(), 12, "12 base relics load")
	# Clearing a boss wave offers three distinct relics and freezes the battle until one is taken.
	st.wave = 10
	_main._start_wave(10)
	_main._on_wave_cleared()
	_eq(st.relic_offer.size(), 3, "boss wave offers three relics")
	_ok(st.relic_offer[0] != st.relic_offer[1] and st.relic_offer[1] != st.relic_offer[2] and st.relic_offer[0] != st.relic_offer[2], "offer has no duplicates")
	_ok(_main.hud._relic_overlay.visible, "relic overlay shown")
	var frozen: float = st.run_time
	_main._process(0.2)
	_eq(st.run_time, frozen, "battle waits for the choice")
	var saved: RunState = RunState.from_dict(st.to_dict(), _main.db)
	_eq(saved.relic_offer, st.relic_offer, "pending offer survives a save")
	_ok(not _main.choose_relic("no_such_relic"), "cannot take a relic that was not offered")
	var picked: String = st.relic_offer[1]
	_ok(_main.choose_relic(picked), "take an offered relic")
	_eq(int(st.relics.get(picked, 0)), 1, "relic owned once")
	_ok(st.relic_offer.is_empty() and not _main.hud._relic_overlay.visible, "offer closed")
	_eq(int(RunState.from_dict(st.to_dict(), _main.db).relics.get(picked, 0)), 1, "relics survive a save")
	_ok(not _main.relic_mod.make_offer(st, 10, _main._rng), "one offer per boss wave")
	# Effects stack on top of upgrades; wall relics repair the added HP.
	st.relics = {}
	var base_dmg: float = st.archer_damage()
	var base_wall: float = st.wall_max_hp()
	st.castle_hp = 100.0
	st.relic_offer.assign(["hangtu"])
	_main.choose_relic("hangtu")
	_eq(st.wall_max_hp(), base_wall * 1.25, "wall relic raises max hp")
	_eq(st.castle_hp, 100.0 + base_wall * 0.25, "added wall hp is repaired")
	st.relics = {"yangyou": 2}
	_ok(is_equal_approx(st.archer_damage(), base_dmg * 1.44), "relic stacks multiply")
	# 玉玺 and 屯田 raise the wave income.
	st.relics = {"yuxi": 1}
	st.upgrades["farm"] = 2
	st.wave = 3
	var before: int = st.gold
	_main._on_wave_cleared()
	var expected: int = int(round((_main.stages.wave_clear_bonus(st.stage_id, 3) + 28.0) * 1.2))
	_eq(st.gold - before, expected, "farm + seal raise the wave bonus")
	# Auto stratagems fire once a crowd is on the field.
	_main.start_new_game()
	_ok(not _main.auto_skills, "auto skills default off")
	_main.toggle_auto_skills()
	for i in 6:
		_main._spawn_enemy("huangjin")
	_main._step(0.05)
	_ok(float(_main.skill_cooldowns.get("fire", 0.0)) > 0.0, "auto casts a ready stratagem")
	_eq(float(_main.skill_cooldowns.get("drum", 0.0)), 0.0, "locked stratagems are not cast")
	_main.toggle_auto_skills()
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


## Starts a clean run with the given heroes recruited (all unlocks open, plenty of gold).
func _fresh_castle(ids: Array) -> void:
	_main.start_new_game()
	_main.state.wave = 10
	_main.state.gold = 99999
	for id in ids:
		_main._on_hero_pressed(String(id))


## Spawns a durable test enemy at a specific x position.
func _place_enemy(x: float, lane: float = 0.0, hp: float = 5000.0) -> Enemy:
	_main._spawn_enemy("huangjin")
	var e: Enemy = _main.enemies[_main.enemies.size() - 1]
	e.position = Vector2(x, _main.db.ground_y + lane)
	e.max_hp = hp
	e.hp = hp
	return e


func _test_castle_garrison() -> void:
	_main.start_new_game()
	_main.state.wave = 10
	_main.state.gold = 99999
	var cm: CastleModule = _main.castle_mod
	_ok(cm != null, "castle module exists")
	_eq(cm.slot_count(), 15, "castle has 15 wall slots")
	_eq(_main.state.garrison.size(), 15, "run state garrison matches slots")
	_eq(_main.castle.garrison.size(), 15, "castle view mirrors garrison length")
	var seen_pos: Dictionary = {}
	for i in cm.slot_count():
		var p: Vector2 = _main.castle.wall_hero_pos_at(i)
		_eq(_main.castle.slot_at(p), i, "slot_at resolves slot %d" % i)
		_ok(not seen_pos.has(p), "slot %d has a unique wall position" % i)
		seen_pos[p] = true
	_eq(_main.castle.slot_at(Vector2(700.0, 300.0)), -1, "open ground hits no slot")
	# Recruiting places the hero on the first empty slot.
	_main._on_hero_pressed("zhang_fei")
	_eq(cm.slot_of(_main.state, "zhang_fei"), 0, "first recruit mans slot 0")
	_eq(String(_main.castle.garrison[0]), "zhang_fei", "castle view updated after recruit")
	_main._on_hero_pressed("zhao_yun")
	_eq(cm.slot_of(_main.state, "zhao_yun"), 1, "second recruit mans slot 1")
	# Toggle to reserve and call back by clicking the vacant slot.
	_ok(_main.toggle_garrison("zhang_fei"), "toggle_garrison steps hero down")
	_eq(cm.slot_of(_main.state, "zhang_fei"), -1, "zhang_fei moved to reserve")
	_eq(cm.reserve_ids(_main.state).size(), 1, "one hero in reserve")
	_eq(String(_main.castle.garrison[0]), "", "slot 0 is vacant on the wall")
	_main._on_castle_clicked(_main.castle.wall_hero_pos_at(0))
	_eq(cm.slot_of(_main.state, "zhang_fei"), 0, "clicking a vacant slot calls the first reserve")
	# Clicking an occupied slot sends the hero back to reserve.
	_main._on_castle_clicked(_main.castle.wall_hero_pos_at(0))
	_eq(cm.slot_of(_main.state, "zhang_fei"), -1, "clicking an occupied slot sends the hero down")
	# Assigning onto an occupied slot pushes the occupant to reserve.
	_ok(_main.assign_hero_to_slot("zhang_fei", 1), "assign_hero_to_slot into an occupied slot")
	_eq(cm.slot_of(_main.state, "zhang_fei"), 1, "zhang_fei takes slot 1")
	_eq(cm.slot_of(_main.state, "zhao_yun"), -1, "displaced occupant drops to reserve")
	_eq(cm.reserve_ids(_main.state).size(), 1, "reserve still holds one hero")
	_ok(_main.assign_hero_to_slot("zhao_yun", 0), "reserve hero refills vacant slot 0")
	_eq(cm.slot_of(_main.state, "zhao_yun"), 0, "zhao_yun back at slot 0")
	_eq(cm.reserve_ids(_main.state).size(), 0, "no reserves left")
	# Invalid slots are refused.
	_ok(not _main.castle_mod.assign(_main.state, "zhao_yun", 99), "out-of-range slot refused")
	# Recruit the rest: all 15 slots end up filled by distinct heroes.
	for id in _main.db.hero_order:
		if _main.state.hero_level_of(id) <= 0:
			_main._on_hero_pressed(id)
	_eq(cm.garrisoned_ids(_main.state).size(), 15, "all 15 recruited heroes man the wall")
	_eq(cm.reserve_ids(_main.state).size(), 0, "no reserve when the wall is full")
	var unique: Dictionary = {}
	for id in cm.garrisoned_ids(_main.state):
		unique[id] = true
	_eq(unique.size(), 15, "each hero occupies exactly one slot")
	# Unassigning frees the slot; auto_garrison refills it.
	var free_slot: int = cm.slot_of(_main.state, "gan_ning")
	_ok(free_slot >= 0, "gan_ning has a slot")
	_ok(cm.unassign(_main.state, "gan_ning"), "unassign succeeds")
	_eq(cm.first_empty_slot(_main.state), free_slot, "unassign frees the hero's slot")
	cm.auto_garrison(_main.state)
	_eq(cm.slot_of(_main.state, "gan_ning"), free_slot, "auto_garrison refills the empty slot")
	# Garrison (including a deliberate reserve) survives save + continue.
	_main.start_new_game()
	_main.state.wave = 10
	_main.state.gold = 99999
	_main._on_hero_pressed("zhang_fei")
	_main._on_hero_pressed("cao_cao")
	_main._on_hero_pressed("zuo_ci")
	_main.toggle_garrison("cao_cao")
	_ok(not cm.is_garrisoned(_main.state, "cao_cao"), "cao_cao is a reserve before saving")
	_main.save_current()
	_main.return_to_title()
	_main.continue_game()
	_eq(_main.game_state, "playing", "continue resumes after garrison test")
	_eq(_main.state.garrison.size(), 15, "continue restores garrison length")
	_eq(_main.castle_mod.slot_of(_main.state, "zhang_fei"), 0, "continue restores zhang_fei's slot")
	_eq(_main.castle_mod.slot_of(_main.state, "zuo_ci"), 2, "continue restores zuo_ci's slot")
	_eq(_main.castle_mod.slot_of(_main.state, "cao_cao"), -1, "continue keeps cao_cao in reserve")
	_ok(String(_main.castle.garrison[0]) == "zhang_fei" and String(_main.castle.garrison[1]) == "", "castle view mirrors restored garrison")
	# A new recruit fills the empty slot instead of displacing the reserve hero.
	_main._on_hero_pressed("gan_ning")
	_eq(_main.castle_mod.slot_of(_main.state, "gan_ning"), 1, "new recruit fills empty slot 1")
	_eq(_main.castle_mod.slot_of(_main.state, "cao_cao"), -1, "reserve hero stays in reserve")


func _test_castle_abilities() -> void:
	# 甘宁「锦帆夜袭」: one arrow at each of the front-most enemies in range.
	_fresh_castle(["gan_ning"])
	var targets: Array[Enemy] = []
	for i in 5:
		targets.append(_place_enemy(640.0 - float(i) * 22.0, float(i) * 4.0 - 8.0))
	var proj_before: int = _main.projectiles.size()
	_ok(_main._trigger_hero_ability("gan_ning", 1), "gan_ning arrow_volley fires")
	_eq(_main.projectiles.size(), proj_before + 3, "arrow_volley launches 3 arrows")
	var hp_before: Array = []
	for e in targets:
		hp_before.append(e.hp)
	var t: float = 0.0
	while t < 1.2:
		_main._step(0.05)
		_main.fx.update_fx(0.05)
		t += 0.05
	var damaged: int = 0
	for i in targets.size():
		var e: Enemy = targets[i]
		if not is_instance_valid(e) or not e.alive or e.hp < float(hp_before[i]):
			damaged += 1
	_eq(damaged, 3, "arrow_volley hits the 3 front-most enemies")

	# 于吉「太平雷法」: chain lightning jumps across nearby enemies with falloff + stun.
	_fresh_castle(["yu_ji"])
	var chain: Array[Enemy] = []
	for i in 4:
		chain.append(_place_enemy(600.0 - float(i) * 30.0, 0.0))
	_ok(_main._trigger_hero_ability("yu_ji", 1), "yu_ji chain_lightning fires")
	var hit_count: int = 0
	for e in chain:
		if e.hp < 5000.0:
			hit_count += 1
	_eq(hit_count, 4, "chain_lightning jumps through 4 targets")
	var dmg_first: float = 5000.0 - chain[3].hp
	var dmg_last: float = 5000.0 - chain[0].hp
	_ok(dmg_first > dmg_last and dmg_last > 0.0, "chain_lightning damage falls off on each jump (%.1f -> %.1f)" % [dmg_first, dmg_last])
	for e in chain:
		_ok(e.stun_timer > 0.3, "chain_lightning stuns every target it hits")

	# 貂蝉「倾城」: arcane burst damages + slows a clustered group, sparing distant enemies.
	_fresh_castle(["diao_chan"])
	var cluster: Array[Enemy] = []
	for i in 3:
		cluster.append(_place_enemy(600.0, float(i) * 12.0 - 12.0))
	var far_enemy: Enemy = _place_enemy(800.0, 0.0)
	_ok(_main._trigger_hero_ability("diao_chan", 1), "diao_chan arcane_burst fires")
	for e in cluster:
		_ok(e.hp < 5000.0, "arcane_burst damages clustered enemy")
		_ok(e.slow_timer > 0.0 and absf(e.slow_factor - 0.5) < 0.001, "arcane_burst slows clustered enemy to half speed")
		_ok(absf(e.slow_multiplier() - 0.5) < 0.001, "slowed enemy reports the slow multiplier")
	_ok(far_enemy.hp >= 5000.0 and far_enemy.slow_timer <= 0.0, "arcane_burst spares enemies outside its radius")
	# Slow wears off as the enemy ticks.
	cluster[0].slow_timer = 0.01
	cluster[0].position.x = 600.0
	_main._update_enemies(0.05)
	_ok(cluster[0].slow_timer <= 0.0 and absf(cluster[0].slow_multiplier() - 1.0) < 0.001, "slow expires and speed returns to normal")


func _test_castle_summons() -> void:
	# 左慈「撒豆成兵」: two melee talisman soldiers march out and cut down the front enemy.
	_fresh_castle(["zuo_ci"])
	_eq(_main.minions.size(), 0, "no minions before summoning")
	var foe: Enemy = _place_enemy(646.0, 0.0)
	_ok(_main._trigger_hero_ability("zuo_ci", 1), "zuo_ci summon fires")
	_eq(_main.minions.size(), 2, "zuo_ci summons 2 talisman soldiers")
	for m in _main.minions:
		_eq(m.owner_id, "zuo_ci", "minion owner recorded")
		_eq(m.kind, "melee", "zuo_ci soldiers are melee")
		_eq(m.display_name, "符兵", "zuo_ci soldier name")
		_ok(m.alive and m.life > 10.0, "zuo_ci soldier alive with full duration")
		_eq(m.get_parent(), _main.units_root, "minion parented under the units root")
	var foe_hp_before: float = foe.hp
	var t: float = 0.0
	while t < 3.0:
		_main._update_minions(0.05)
		t += 0.05
	_ok(foe.hp < foe_hp_before, "melee minions march out and damage the front enemy (%.0f -> %.0f)" % [foe_hp_before, foe.hp])
	_ok(_main.minions[0].position.x > _main.db.wall_x + 16.0, "melee minions advance from the wall")
	# max_active cap: repeated summons never exceed 8 active soldiers.
	for i in 6:
		_main._trigger_hero_ability("zuo_ci", 1)
	var active_zuo: int = 0
	for m in _main.minions:
		if m.alive and m.owner_id == "zuo_ci":
			active_zuo += 1
	_eq(active_zuo, 8, "zuo_ci active soldiers capped at max_active 8")
	# Duration expiry: soldiers fade out and are removed from the roster.
	var doomed: Minion = _main.minions[0]
	doomed.life = 0.02
	_main._update_minions(0.05)
	_ok(not doomed.alive, "expired minion is marked dead")
	_ok(not _main.minions.has(doomed), "expired minion removed from roster")

	# 孙策「江东子弟」: three fast melee retainers.
	_fresh_castle(["sun_ce"])
	_ok(_main._trigger_hero_ability("sun_ce", 1), "sun_ce summon fires")
	_eq(_main.minions.size(), 3, "sun_ce summons 3 retainers")
	for m in _main.minions:
		_eq(m.owner_id, "sun_ce", "sun_ce owner recorded")
		_eq(m.kind, "melee", "sun_ce retainers are melee")
		_eq(m.display_name, "江东子弟", "sun_ce retainer name")

	# 刘备「桃园义从」: two ranged 出阵 units with their own acquire line and advance cap.
	_fresh_castle(["liu_bei"])
	var mark: Enemy = _place_enemy(796.0, 0.0)
	var proj_before: int = _main.projectiles.size()
	_ok(_main._trigger_hero_ability("liu_bei", 1), "liu_bei summon fires")
	_eq(_main.minions.size(), 2, "liu_bei summons 2 archer retainers")
	for m in _main.minions:
		_eq(m.kind, "ranged", "liu_bei retainers are ranged")
		_eq(m.display_name, "弓义从", "liu_bei retainer name")
	var t2: float = 0.0
	while t2 < 1.0:
		_main._update_minions(0.05)
		t2 += 0.05
	_ok(_main.projectiles.size() > proj_before, "ranged minions shoot at enemies in range")
	var m0: Minion = _main.minions[0]
	_eq(m0.home_x, _main.db.wall_x + 16.0 + m0.hold_offset + m0.lane_offset, "ranged minion home line near the gate")
	_ok(absf(m0.position.x - m0.max_x) < 0.01, "ranged minion advances to its own max advance line (%.1f vs %.1f)" % [m0.position.x, m0.max_x])
	_ok(m0.max_x <= m0.home_x + 130.0 + 0.01, "ranged minion never exceeds its max_advance")
	_ok(is_instance_valid(mark) and mark.alive, "target enemy still alive after ranged volley")


func _test_castle_buffs_and_aura() -> void:
	# 曹操「乱世奸雄」: team-wide damage + attack-speed rally.
	_fresh_castle(["cao_cao"])
	_eq(_main._damage_mult(), 1.0, "no damage buff before rally")
	_ok(_main._trigger_hero_ability("cao_cao", 1), "cao_cao rally fires")
	_ok(_main.rally_timer > 5.0, "rally timer active")
	_ok(absf(_main.rally_damage_mult - 1.28) < 0.001, "rally damage mult 1.28 at level 1 (1.25 + 0.03)")
	_ok(absf(_main.rally_speed_mult - 1.20) < 0.001, "rally speed mult 1.20 at level 1 (1.18 + 0.02)")
	_ok(absf(_main._damage_mult() - 1.28) < 0.001, "rally multiplies team damage")
	_ok(absf(_main._speed_mult() - 1.20) < 0.001, "rally multiplies team attack speed")
	_main._step(0.05)
	_ok(_main.rally_timer < 6.0, "rally timer counts down")
	_main.rally_timer = 0.0
	_ok(absf(_main._damage_mult() - 1.0) < 0.001, "damage mult returns to 1 after rally ends")

	# 小乔「天香」: attack-speed surge that also shortens hero cooldowns.
	_fresh_castle(["xiao_qiao"])
	_ok(_main._trigger_hero_ability("xiao_qiao", 1), "xiao_qiao haste fires")
	_ok(_main.haste_timer > 4.0, "haste timer active")
	_ok(absf(_main.haste_speed_mult - 1.65) < 0.001, "haste speed mult 1.65 at level 1 (1.6 + 0.05)")
	_ok(absf(_main._speed_mult() - 1.65) < 0.001, "haste multiplies team attack speed")
	_ok(absf(_main._cd_mult() - 0.63) < 0.001, "haste shortens hero cooldowns to 0.63x (0.65 - 0.02)")
	_main.haste_timer = 0.0
	_ok(absf(_main._cd_mult() - 1.0) < 0.001, "cooldown mult returns to 1 after haste ends")
	# Timed buffs stack multiplicatively with each other and with 战鼓.
	_main.drum_timer = 5.0
	_main.rally_timer = 5.0
	_main.haste_timer = 5.0
	_ok(absf(_main._damage_mult() - _main.drum_damage_mult * _main.rally_damage_mult) < 0.001, "drum and rally stack on damage")
	_ok(absf(_main._speed_mult() - _main.drum_speed_mult * _main.rally_speed_mult * _main.haste_speed_mult) < 0.001, "drum, rally and haste stack on speed")

	# 荀彧「王佐之才」: passive aura buffs archers and shortens hero cooldowns.
	_fresh_castle(["xun_yu"])
	var cm: CastleModule = _main.castle_mod
	var base_dmg: float = _main.state.archer_damage()
	var base_crit: float = _main.state.archer_crit_chance()
	_ok(absf(_main._archer_damage_value() - base_dmg * 1.12) < 0.01, "xun_yu aura raises archer damage by 12%")
	_ok(absf(_main._archer_crit_value() - clampf(base_crit + 0.06, 0.0, 1.0)) < 0.001, "xun_yu aura adds 6% archer crit")
	_ok(absf(cm.aura_value(_main.state, "hero_cooldown", 1.0) - 0.90) < 0.001, "xun_yu aura cuts hero cooldown to 0.90x")
	var auras: Dictionary = cm.aura_stats(_main.state)
	_ok(auras.has("archer_damage") and auras.has("archer_crit_chance") and auras.has("hero_cooldown"), "aura stats list all three buffs")
	# Passive heroes never roll an active cooldown.
	_main.hero_timers.erase("xun_yu")
	_main._update_wall_heroes(0.05)
	_ok(not _main.hero_timers.has("xun_yu"), "passive hero skipped by active cooldown loop")
	# Levelling the aura hero strengthens the buff.
	_main._on_hero_pressed("xun_yu")
	_eq(_main.state.hero_level_of("xun_yu"), 2, "xun_yu upgraded to level 2")
	_ok(absf(_main._archer_damage_value() - base_dmg * 1.14) < 0.01, "level 2 aura raises archer damage to 1.14x")
	_ok(absf(cm.aura_value(_main.state, "hero_cooldown", 1.0) - 0.885) < 0.001, "level 2 aura cuts hero cooldown to 0.885x")
	# Stepping the hero down removes the aura.
	_ok(_main.toggle_garrison("xun_yu"), "toggle xun_yu off the wall")
	_ok(absf(_main._archer_damage_value() - base_dmg) < 0.001, "archer damage reverts when xun_yu leaves the wall")
	_ok(absf(_main._archer_crit_value() - base_crit) < 0.001, "archer crit reverts when xun_yu leaves the wall")
	_ok(cm.aura_stats(_main.state).is_empty(), "no aura stats without garrisoned aura heroes")


func _test_deployed_hero() -> void:
	_main.start_new_game()
	var db: ContentDB = _main.db
	_eq(_main.hero_x, db.hero_x, "deployed hero starts at the home post")
	_eq(_main.hero_max_x(), db.hero_x + float(db.main_hero.get("max_advance", 190.0)), "max advance line = home + max_advance")
	_eq(_main.hero_acquire_x(), db.hero_x + float(db.main_hero.get("engage_range", 280.0)), "acquire line = home + engage_range")
	_ok(_main.hero_max_x() < db.archer_range_x, "max advance line stays inside the archer range line")
	# An enemy far to the right (outside the acquire line) does not pull the hero out.
	var foe: Enemy = _place_enemy(1000.0, 0.0)
	for i in 20:
		_main._update_hero(0.05)
	_eq(_main.hero_x, db.hero_x, "hero ignores enemies beyond the acquire line")
	_ok(not _main.hero_moving, "hero stays idle at home without a target in range")
	# Enemy inside the acquire line: hero marches out and stops block_offset left of it.
	foe.position.x = 778.0
	foe.hp = 5000.0
	var t: float = 0.0
	while t < 4.0:
		_main._update_hero(0.05)
		t += 0.05
	var stop_gap: float = float(db.main_hero.get("block_offset", 46.0))
	_ok(absf(_main.hero_x - (778.0 - stop_gap)) < 1.5, "hero advances to strike distance from the target (%.1f)" % _main.hero_x)
	_ok(_main.hero_x <= _main.hero_max_x() + 0.01, "hero never passes the max advance line")
	_eq(_main.hero_unit.position.x, _main.hero_x, "hero visual follows the runtime x")
	_ok(not _main.hero_moving, "hero stops moving once in strike distance")
	# A distant enemy inside the acquire line can only pull the hero up to the max advance line.
	foe.position.x = _main.hero_acquire_x() - 1.0
	foe.hp = 5000.0
	t = 0.0
	while t < 6.0:
		_main._update_hero(0.05)
		t += 0.05
	_ok(absf(_main.hero_x - _main.hero_max_x()) < 0.5, "hero stops at the max advance line against a distant enemy (%.1f)" % _main.hero_x)
	_ok(_main.hero_x < db.archer_range_x, "hero never runs to the far right edge")
	# Hero still attacks from the advanced position.
	_main.hero_attack_timer = 0.0
	_main._update_hero(0.05)
	_ok(foe.hp < 5000.0, "hero attacks an enemy from the advanced position")
	# No target left: hero walks back to the home post.
	_main.enemies.clear()
	t = 0.0
	while t < 6.0:
		_main._update_hero(0.05)
		t += 0.05
	_ok(absf(_main.hero_x - db.hero_x) < 0.5, "hero returns home when no target remains (%.1f)" % _main.hero_x)
	# Enemies stop in front of the hero wherever he currently stands.
	_main.hero_x = 678.0
	_main.hero_unit.position = Vector2(678.0, db.ground_y)
	var foe2: Enemy = _place_enemy(878.0, 0.0)
	for i in 160:
		_main._update_enemies(0.05)
	var expected_stop: float = 678.0 + stop_gap + foe2.stop_x
	_ok(absf(foe2.position.x - expected_stop) < 1.0, "enemy stops at hero_x + block_offset (%.1f vs %.1f)" % [foe2.position.x, expected_stop])
	# Going down and reviving brings the hero back to the home post.
	_main.hero_x = 738.0
	_main.hero_unit.position = Vector2(738.0, db.ground_y)
	_main._damage_hero(99999.0)
	_ok(not _main.hero_alive, "hero goes down when hp reaches zero")
	_main.hero_down_timer = 0.01
	_main._update_hero(0.05)
	_ok(_main.hero_alive, "hero revives after the down timer")
	_eq(_main.hero_x, db.hero_x, "hero returns to the home post on revive")
	_eq(_main.hero_unit.position.x, db.hero_x, "hero visual snaps home on revive")


func _test_minion_targeting() -> void:
	# 左慈符兵: independent auto-targeting with home line, acquire line and max advance.
	_fresh_castle(["zuo_ci"])
	var db: ContentDB = _main.db
	var far_foe: Enemy = _place_enemy(1000.0, 0.0)
	_ok(_main._trigger_hero_ability("zuo_ci", 1), "zuo_ci summon fires")
	_eq(_main.minions.size(), 2, "two talisman soldiers spawned")
	var m: Minion = _main.minions[0]
	m.life = 99.0
	var base_home: float = db.wall_x + 16.0 + m.hold_offset
	_ok(absf(m.home_x - (base_home + m.lane_offset)) < 0.01, "minion home line derived from wall + hold_offset")
	_eq(m.max_x, m.home_x + m.max_advance, "minion max advance line = home + max_advance")
	_ok(absf(m.acquire_x() - (m.home_x + m.engage_range)) < 0.01, "minion acquire line = home + engage_range")
	_ok(m.acquire_x() < 876.0, "minion does not acquire the far spawn point")
	# Far enemy: minions stay at their home line (no rush to the right edge).
	for i in 60:
		_main._update_minions(0.05)
	_ok(absf(m.position.x - m.home_x) < 2.0, "minions hold at home while enemies are outside their range (%.1f vs %.1f)" % [m.position.x, m.home_x])
	_eq(far_foe.hp, 5000.0, "far enemy is untouched")
	# Enemy walks into the acquire line: minions march out to melee range and strike.
	far_foe.position.x = 796.0
	for i in 80:
		_main._update_minions(0.05)
	_ok(m.position.x > m.home_x + 20.0, "minions advance toward an enemy inside their acquire line (%.1f)" % m.position.x)
	_ok(m.position.x <= m.max_x + 0.01, "minion never passes its max advance line")
	_ok(far_foe.hp < 5000.0, "melee minion damages the acquired enemy")
	# A distant enemy at the acquire edge can only pull the minion to its max advance line.
	far_foe.position.x = m.acquire_x() - 1.0
	far_foe.hp = 5000.0
	for i in 80:
		_main._update_minions(0.05)
	_ok(absf(m.position.x - m.max_x) < 2.0, "minion stops at its max advance line against a distant enemy (%.1f vs %.1f)" % [m.position.x, m.max_x])
	# Enemy gone: minions walk back to their home line.
	_main.enemies.clear()
	for i in 120:
		_main._update_minions(0.05)
	_ok(absf(m.position.x - m.home_x) < 2.0, "minions return home when no target remains (%.1f vs %.1f)" % [m.position.x, m.home_x])

	# 弓义从: ranged 出阵 units with their own acquire/range and advance cap.
	_fresh_castle(["liu_bei"])
	var distant: Enemy = _place_enemy(1000.0, 0.0)
	_ok(_main._trigger_hero_ability("liu_bei", 1), "liu_bei summon fires")
	var archer: Minion = _main.minions[0]
	archer.life = 99.0
	_eq(archer.acquire_x(), minf(archer.home_x + archer.engage_range, archer.range_x), "ranged minion acquire line capped by range_x")
	_ok(archer.acquire_x() <= db.archer_range_x + 0.01, "ranged minion only acquires enemies inside range_x")
	for i in 40:
		_main._update_minions(0.05)
	_ok(absf(archer.position.x - archer.home_x) < 2.0, "ranged minion waits at home with no target in range")
	distant.position.x = 816.0
	var proj_before: int = _main.projectiles.size()
	for i in 40:
		_main._update_minions(0.05)
	_ok(archer.position.x > archer.home_x + 10.0, "ranged minion advances toward a target in range")
	_ok(archer.position.x <= archer.max_x + 0.01, "ranged minion respects its max advance line")
	_ok(_main.projectiles.size() > proj_before, "ranged minion fires once the target is in range")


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
	_ok(_main.visuals.has_sprite("zhang_jiao"), "bosses use sprite sheets")
	_eq(_main.heroes.order().size(), 16, "16 heroes with mod")
	_eq(_main.skills.order().size(), 4, "4 skills still")
	_eq(_main.events.order().size() if false else _main.db.event_order.size(), 10, "10 events with mod")
	var hud: GameHUD = _main.hud
	_ok(hud._currency_labels.has("merit"), "hud rebuilt merit label")
	_ok(hud._hero_cards.has("taishi_ci"), "hud rebuilt taishi_ci card")
	_eq(hud._hero_cards.size(), 16, "hud hero cards 16")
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
	# Full wall: with all 15 base heroes recruited, a 16th hero (from the mod) waits in reserve
	# until a slot is freed, then deploys into it.
	_main.start_new_game()
	_main.state.wave = 10
	_main.state.gold = 99999
	_main.state.currencies["merit"] = 10
	for id in _main.db.hero_order:
		if id != "taishi_ci" and _main.state.hero_level_of(id) <= 0:
			_main._on_hero_pressed(id)
	_eq(_main.castle_mod.garrisoned_ids(_main.state).size(), 15, "base wall full with 15 heroes")
	_eq(_main.castle_mod.reserve_ids(_main.state).size(), 0, "no base hero left in reserve")
	_main._on_hero_pressed("taishi_ci")
	_eq(_main.state.hero_level_of("taishi_ci"), 1, "taishi_ci recruited even with a full wall")
	_eq(_main.castle_mod.reserve_ids(_main.state).size(), 1, "taishi_ci waits in reserve on a full wall")
	_ok(_main.castle_mod.reserve_ids(_main.state).has("taishi_ci"), "reserve lists taishi_ci")
	_ok(not _main.toggle_garrison("taishi_ci"), "cannot deploy taishi_ci while the wall is full")
	_ok(_main.toggle_garrison("zhang_fei"), "step zhang_fei down to free slot 0")
	_ok(_main.toggle_garrison("taishi_ci"), "taishi_ci deploys into the freed slot")
	_eq(_main.castle_mod.slot_of(_main.state, "taishi_ci"), 0, "taishi_ci takes the freed slot 0")
	_eq(_main.castle_mod.reserve_ids(_main.state).size(), 1, "zhang_fei is now the reserve")
	_main.return_to_title()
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
	_eq(_main.db.hero_order.size(), 15, "base heroes restored for clean exit")
