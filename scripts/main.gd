extends Node2D
## 汉末.起源 — main controller: run state, wave pacing, combat simulation and saves.
##
## Content (heroes, stratagems, enemies, upgrades, currencies, stages, notices, events) lives in
## res://content/*.json and enabled mods, loaded by ContentDB. Gameplay rules are split into
## service modules (scripts/modules/*) and two generic interpreters:
##   ActionRunner — executes declarative {"op": ...} lists from hero abilities / skills / events
##   EventEngine  — fires {"trigger", "conditions", "actions"} rules on gameplay triggers
## Rendering is split into BackgroundView / CastleView / Enemy / HeroUnit / Projectile / EffectsLayer;
## UI lives in GameHUD.

const SAVE_PATH := "user://save.json"
const SUBSTEP := 1.0 / 30.0
const SETTINGS_PATH := "user://settings.json"

# --- Content + services (rebuilt when mods are toggled) ---
var db: ContentDB = null
var currencies: CurrencyModule = null
var upgrades: UpgradeModule = null
var heroes: HeroModule = null
var castle_mod: CastleModule = null
var skills: SkillModule = null
var enemies_mod: EnemyModule = null
var stages: StageModule = null
var defeat: DefeatModule = null
var notices: NoticeModule = null
var events: EventEngine = null
var relic_mod: RelicModule = null
var runner: ActionRunner = null
var visuals: VisualLibrary = null

var state: RunState = null
var game_state: String = "title"  # title / playing / paused / game_over
var best_wave: int = 0
var speed_scale: float = 1.0
## Cast stratagems automatically once enough enemies are on the field (saved in settings).
var auto_skills: bool = false
## Off (default): the camp waits for the 战斗 button. On: the next wave starts after a short countdown.
var auto_battle: bool = false

# --- Wave runtime ---
var wave_phase: String = "prep"  # prep / spawning / fighting
var prep_timer: float = 0.0
var wave_time: float = 0.0
var spawn_queue: Array[Dictionary] = []
var spawn_index: int = 0
var enemies: Array[Enemy] = []
var minions: Array[Minion] = []
var projectiles: Array[Projectile] = []
var active_boss: Enemy = null

# --- Combat runtime ---
var hero_alive: bool = true
var hero_hp: float = 300.0
var hero_attack_timer: float = 0.0
var hero_down_timer: float = 0.0
## 出阵武将（关羽）当前的 x 坐标与移动状态：自动索敌时在驻守位与最远推进线之间移动。
var hero_x: float = 0.0
var hero_moving: bool = false
var archer_timers: Array[float] = []
var hero_timers: Dictionary = {}
var skill_cooldowns: Dictionary = {}
var arrow_rain_timer: float = 0.0
var arrow_rain_extra_timer: float = 0.0
var arrow_rain_rate: float = 2.2
var arrow_rain_extra_interval: float = 0.14
var drum_timer: float = 0.0
var drum_damage_mult: float = 1.5
var drum_speed_mult: float = 1.4
## Timed team-wide buffs granted by wall heroes (曹操 号令三军 / 小乔 天香鼓舞).
var rally_timer: float = 0.0
var rally_damage_mult: float = 1.25
var rally_speed_mult: float = 1.15
var haste_timer: float = 0.0
var haste_speed_mult: float = 1.5
var haste_cd_mult: float = 0.7
var fire_zones: Array[Dictionary] = []

# --- Visual nodes ---
var bg: BackgroundView
var title_cast: TitleCast
var world: Node2D
var castle: CastleView
var units_root: Node2D
var proj_root: Node2D
var fx: EffectsLayer
var hero_unit: HeroUnit
var hud: GameHUD
var audio: AudioManager

# --- Internals ---
var _rng := RandomNumberGenerator.new()
var _skill_keymap: Dictionary = {}
var _shake_trauma: float = 0.0
var _shake_t: float = 0.0
var _shake_last_usec: int = 0
var _debug_auto_buy: bool = false
var _debug_auto_skills: bool = false
var _debug_ai_timer: float = 0.0


func _ready() -> void:
	_rng.randomize()
	db = ContentDB.shared()
	_init_modules()
	_build_scene()
	audio = AudioManager.new()
	audio.name = "Audio"
	add_child(audio)
	hud = GameHUD.new()
	hud.name = "HUD"
	hud.game = self
	hud.db = db
	add_child(hud)
	_connect_hud()
	get_tree().set_auto_accept_quit(false)
	var meta: Dictionary = _load_meta()
	best_wave = int(meta["best_wave"])
	_load_settings()
	hud.set_speed_label(speed_scale)
	hud.set_mute_label(audio.muted)
	hud.set_auto_label(auto_skills)
	hud.set_auto_battle_label(auto_battle)
	hud.show_title(bool(meta["has_save"]), best_wave)
	# A real launch lands straight in the camp (the home screen); the title stays one tap away.
	if get_tree().current_scene == self:
		if bool(meta["has_save"]):
			continue_game()
		else:
			start_new_game()


func _main_hero_visual() -> String:
	return String(db.main_hero.get("visual", db.main_hero.get("id", "guan_yu")))


func _init_modules() -> void:
	if visuals == null:
		visuals = VisualLibrary.new(db)
	else:
		visuals.db = db
		visuals.invalidate()
	currencies = CurrencyModule.new(db)
	upgrades = UpgradeModule.new(db, currencies)
	castle_mod = CastleModule.new(db)
	heroes = HeroModule.new(db, currencies)
	heroes.castle = castle_mod
	skills = SkillModule.new(db, currencies)
	enemies_mod = EnemyModule.new(db)
	stages = StageModule.new(db, enemies_mod)
	defeat = DefeatModule.new(db, stages)
	notices = NoticeModule.new(db)
	relic_mod = RelicModule.new(db)
	events = EventEngine.new(db, _on_event_actions)
	runner = ActionRunner.new(self, db)
	_rebuild_keymap()


func _rebuild_keymap() -> void:
	_skill_keymap.clear()
	for id in skills.order():
		for key_name in skills.keys_of(id):
			var kc: int = _keycode_of(key_name)
			if kc != KEY_NONE and not _skill_keymap.has(kc):
				_skill_keymap[kc] = id


func _keycode_of(key_name: String) -> int:
	var s: String = key_name.strip_edges()
	if s == "":
		return KEY_NONE
	var kc: int = OS.find_keycode_from_string(s)
	if kc != KEY_NONE:
		return kc
	var up: String = s.to_upper()
	if up.length() == 1:
		var c: int = up.unicode_at(0)
		if (c >= 48 and c <= 57) or (c >= 65 and c <= 90):
			return c
	return KEY_NONE


## Re-reads content + mods (called by the HUD after toggling a mod).
func reload_content() -> void:
	db.reload()
	_init_modules()
	if castle != null:
		castle.db = db
		castle.visuals = visuals
	if hero_unit != null:
		hero_unit.configure_visuals(visuals, _main_hero_visual())
	if state != null:
		events.bind(state)
		for id in skills.order():
			if not skill_cooldowns.has(id):
				skill_cooldowns[id] = 0.0
		if castle_mod != null:
			castle_mod.sync(state)
			castle_mod.auto_garrison(state)
		if castle != null:
			castle.clear_heroes()
			castle.set_garrison(state.garrison)
		for id in heroes.order():
			if not hero_timers.has(id):
				hero_timers[id] = 0.0
			castle.set_wall_hero(id, state.hero_level_of(id))
	if hud != null:
		hud.on_content_reloaded()


func _build_scene() -> void:
	bg = BackgroundView.new()
	bg.name = "Background"
	bg.z_index = 0
	add_child(bg)
	title_cast = TitleCast.new()
	title_cast.name = "TitleCast"
	title_cast.visuals = visuals
	add_child(title_cast)

	world = Node2D.new()
	world.name = "World"
	world.z_index = 1
	add_child(world)

	castle = CastleView.new()
	castle.name = "Castle"
	castle.z_index = 0
	castle.db = db
	castle.visuals = visuals
	world.add_child(castle)

	units_root = Node2D.new()
	units_root.name = "Units"
	units_root.z_index = 2
	units_root.y_sort_enabled = true
	world.add_child(units_root)

	hero_unit = HeroUnit.new()
	hero_unit.name = "MainHero"
	hero_x = db.hero_x
	hero_unit.position = Vector2(hero_x, db.ground_y)
	hero_unit.visible = false
	units_root.add_child(hero_unit)
	hero_unit.configure_visuals(visuals, _main_hero_visual())

	proj_root = Node2D.new()
	proj_root.name = "Projectiles"
	proj_root.z_index = 5
	world.add_child(proj_root)

	fx = EffectsLayer.new()
	fx.name = "Effects"
	fx.z_index = 8
	world.add_child(fx)


func _connect_hud() -> void:
	hud.new_game_requested.connect(start_new_game)
	hud.continue_requested.connect(continue_game)
	hud.quit_requested.connect(quit_game)
	hud.resume_requested.connect(resume_game)
	hud.restart_requested.connect(start_new_game)
	hud.retry_wave_requested.connect(retry_wave)
	hud.return_to_title_requested.connect(return_to_title)
	hud.pause_requested.connect(pause_game)
	hud.speed_cycle_requested.connect(cycle_speed)
	hud.mute_toggle_requested.connect(toggle_mute)
	hud.auto_toggle_requested.connect(toggle_auto_skills)
	hud.auto_battle_toggle_requested.connect(toggle_auto_battle)
	hud.retry_previous_requested.connect(retry_previous_wave)
	hud.save_requested.connect(save_now)
	hud.relic_chosen.connect(choose_relic)
	hud.next_wave_requested.connect(start_battle)
	hud.upgrade_pressed.connect(_on_upgrade_pressed)
	hud.hero_pressed.connect(_on_hero_pressed)
	hud.garrison_pressed.connect(_on_garrison_pressed)
	hud.skill_pressed.connect(use_skill)
	hud.mods_reload_requested.connect(reload_content)


# =====================================================================
# Event plumbing
# =====================================================================

func _on_event_actions(actions: Variant, ctx: Dictionary) -> void:
	runner.run(actions, ctx)


func emit_event(trigger: String, payload: Dictionary = {}) -> int:
	if events == null:
		return 0
	return events.emit(trigger, payload)


func notify_currency_changed(cid: String, delta: int, reason: String) -> void:
	if delta == 0 or state == null:
		return
	emit_event("currency_changed", {
		"id": cid, "currency": cid, "delta": delta, "amount": delta,
		"reason": reason, "balance": state.balance(cid),
	})


func refresh_ui() -> void:
	if hud != null:
		hud.refresh_all()


# =====================================================================
# Save / meta
# =====================================================================

func _load_meta() -> Dictionary:
	var data: Dictionary = SaveManager.load_save(SAVE_PATH)
	if data.is_empty():
		return {"best_wave": 0, "has_save": false, "run": null}
	return {
		"best_wave": int(data.get("best_wave", 0)),
		"has_save": data.get("run") != null,
		"run": data.get("run"),
	}


func save_current() -> void:
	if state == null:
		return
	best_wave = maxi(best_wave, state.wave - 1)
	var err: Error = SaveManager.save_atomic(SAVE_PATH, SaveManager.make_data(state, best_wave))
	if err != OK and hud != null:
		hud.toast("存档写入失败（错误 %d）" % err, Color("#ff8a6a"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if game_state == "playing" or game_state == "paused":
			save_current()
		get_tree().quit()


# =====================================================================
# State transitions
# =====================================================================

func start_new_game() -> void:
	_clear_battlefield()
	state = RunState.new(db)
	best_wave = maxi(best_wave, 0)
	_reset_runtime_for_run()
	game_state = "playing"
	wave_phase = "prep"
	var first_prep: float = stages.prep_first(state.stage_id)
	prep_timer = first_prep
	hud.bind_state(state)
	hud.show_playing()
	var sub: String = String(stages.def(state.stage_id).get("subtitle", stages.display_name(state.stage_id)))
	fx.add_banner("第 1 波", "%s · %s" % [sub, "备战 %.0f 秒" % first_prep if auto_battle else "整备完毕，点「战斗」迎敌"], Palette.GOLD, 2.0)
	audio.play("horn", -8.0, 0.95)
	save_current()
	emit_event("game_start", {"resumed": false, "stage": state.stage_id})


func continue_game() -> void:
	var meta: Dictionary = _load_meta()
	var run_data: Variant = meta.get("run")
	if not (run_data is Dictionary):
		start_new_game()
		return
	_clear_battlefield()
	state = RunState.from_dict(run_data as Dictionary, db)
	_reset_runtime_for_run()
	game_state = "playing"
	wave_phase = "prep"
	prep_timer = stages.prep_time(state.stage_id)
	hud.bind_state(state)
	hud.show_playing()
	fx.add_banner("第 %d 波" % state.wave, "重整旗鼓 · 继续守城", Palette.GOLD, 1.8)
	audio.play("horn", -8.0, 0.95)
	if not state.relic_offer.is_empty():
		hud.show_relic_offer()
	emit_event("game_start", {"resumed": true, "stage": state.stage_id})


func retry_wave(wave: int) -> void:
	if state == null:
		return
	_clear_battlefield()
	defeat.prepare_retry(state, wave)
	_reset_runtime_for_run()
	game_state = "playing"
	wave_phase = "prep"
	prep_timer = stages.prep_time(state.stage_id)
	hud.bind_state(state)
	hud.show_playing()
	var target: int = state.wave
	var is_boss: bool = stages.wave_is_boss(state.stage_id, target)
	if is_boss:
		fx.add_banner("第 %d 波 · 再战首领" % target, "重整旗鼓 · 守军已就位", Color("#f0705a"), 2.0)
	else:
		fx.add_banner("第 %d 波" % target, "重整旗鼓 · 自本关再战", Palette.GOLD, 2.0)
	audio.play("horn", -8.0, 0.95)
	save_current()
	emit_event("game_start", {"resumed": true, "retry": true, "stage": state.stage_id, "wave": target})


func return_to_title() -> void:
	if state != null and (game_state == "playing" or game_state == "paused"):
		save_current()
	_clear_battlefield()
	game_state = "title"
	title_cast.visible = true
	state = null
	speed_scale = 1.0
	wave_phase = "prep"
	prep_timer = 0.0
	hero_unit.visible = false
	castle.set_hp_ratio(1.0)
	var meta: Dictionary = _load_meta()
	best_wave = int(meta["best_wave"])
	hud.set_speed_label(speed_scale)
	hud.show_title(bool(meta["has_save"]), best_wave)


func quit_game() -> void:
	if state != null and (game_state == "playing" or game_state == "paused"):
		save_current()
	get_tree().quit()


func pause_game() -> void:
	if game_state != "playing":
		return
	game_state = "paused"
	hud.show_pause()
	audio.play("click", -8.0)


func resume_game() -> void:
	if game_state != "paused":
		return
	game_state = "playing"
	hud.hide_pause()
	audio.play("click", -8.0)


func cycle_speed() -> void:
	if int(round(speed_scale)) == 1:
		speed_scale = 2.0
	elif int(round(speed_scale)) == 2:
		speed_scale = 3.0
	else:
		speed_scale = 1.0
	hud.set_speed_label(speed_scale)
	audio.play("click", -10.0)


func toggle_auto_skills() -> void:
	auto_skills = not auto_skills
	hud.set_auto_label(auto_skills)
	_save_settings()
	audio.play("click", -10.0)


func toggle_auto_battle() -> void:
	auto_battle = not auto_battle
	hud.set_auto_battle_label(auto_battle)
	if auto_battle and state != null and wave_phase == "prep":
		prep_timer = stages.prep_time(state.stage_id)
	_save_settings()
	audio.play("click", -10.0)


## The 战斗 button: march out against the next wave. Under 自动战斗 an early start pays a bounty.
func start_battle() -> void:
	if game_state != "playing" or state == null or wave_phase != "prep" or _awaiting_relic():
		return
	if auto_battle:
		early_call_wave()
		return
	_start_wave(state.wave)
	emit_event("early_call", {"bonus": 0, "wave": state.wave})


## The 重试 button: fight the previous wave again for its gold; clearing it returns here.
func retry_previous_wave() -> void:
	if game_state != "playing" or state == null or wave_phase != "prep" or state.wave <= 1 or _awaiting_relic():
		return
	state.wave -= 1
	_start_wave(state.wave)


func save_now() -> void:
	if state == null:
		return
	save_current()
	audio.play("click", -8.0)
	hud.toast("进度已保存", Palette.GOLD)


func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if data is Dictionary:
		auto_skills = bool((data as Dictionary).get("auto_skills", false))
		auto_battle = bool((data as Dictionary).get("auto_battle", false))
		audio.set_muted(bool((data as Dictionary).get("muted", false)))


func _save_settings() -> void:
	var f: FileAccess = FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"auto_skills": auto_skills, "auto_battle": auto_battle, "muted": audio.muted}))


func toggle_mute() -> void:
	audio.set_muted(not audio.muted)
	hud.set_mute_label(audio.muted)
	_save_settings()
	if not audio.muted:
		audio.play("click", -8.0)


func _clear_battlefield() -> void:
	title_cast.visible = false
	bg.set_dusk(false)
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	for p in projectiles:
		if is_instance_valid(p):
			p.queue_free()
	projectiles.clear()
	for m in minions:
		if is_instance_valid(m):
			m.queue_free()
	minions.clear()
	# Sweep dying enemies / stray projectiles that already left the live arrays
	# (death tweens would otherwise keep them visible after a restart or return to title).
	for child in units_root.get_children():
		if child is Enemy or child is Minion:
			child.queue_free()
	for child in proj_root.get_children():
		if child is Projectile:
			child.queue_free()
	fire_zones.clear()
	active_boss = null
	spawn_queue.clear()
	spawn_index = 0
	wave_time = 0.0
	hero_x = db.hero_x
	hero_moving = false
	hero_unit.position = Vector2(hero_x, db.ground_y)
	hero_unit.moving = false
	hero_unit.visible = false
	hero_unit.drum_aura = false
	hero_unit.set_down(false)
	for id in heroes.order():
		castle.set_wall_hero(id, 0)
	if fx != null:
		fx.clear_all()


func _reset_runtime_for_run() -> void:
	hero_alive = true
	hero_hp = state.hero_max_hp()
	hero_attack_timer = 0.0
	hero_down_timer = 0.0
	hero_x = db.hero_x
	hero_moving = false
	hero_unit.visible = true
	hero_unit.position = Vector2(hero_x, db.ground_y)
	hero_unit.moving = false
	hero_unit.set_down(false)
	hero_unit.set_hp(hero_hp, state.hero_max_hp())
	hero_unit.drum_aura = false
	hero_unit.tick_visual(0.0)
	archer_timers.clear()
	var interval: float = state.archer_interval()
	var archer_n: int = maxi(1, db.archer_count)
	for i in archer_n:
		archer_timers.append(interval * float(i) / float(archer_n))
	hero_timers.clear()
	for id in heroes.order():
		hero_timers[id] = 0.0
	castle.clear_heroes()
	if castle_mod != null:
		# Keep the player's exact line-up (including deliberate reserves); legacy saves are
		# already back-filled by RunState.from_dict.
		castle_mod.sync(state)
	castle.set_garrison(state.garrison)
	for id in heroes.order():
		castle.set_wall_hero(id, state.hero_level_of(id))
	skill_cooldowns.clear()
	for id in skills.order():
		skill_cooldowns[id] = 0.0
	arrow_rain_timer = 0.0
	arrow_rain_extra_timer = 0.0
	drum_timer = 0.0
	rally_timer = 0.0
	haste_timer = 0.0
	castle.set_drum(false)
	castle.set_hp_ratio(state.castle_hp / maxf(state.wall_max_hp(), 0.001))
	if events != null:
		events.bind(state)


# =====================================================================
# Input
# =====================================================================

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var key: int = key_event.keycode
	if key == KEY_ESCAPE:
		if game_state == "playing" and hud.popup_open() and not _awaiting_relic():
			hud.close_popups()
		elif game_state == "playing":
			pause_game()
		elif game_state == "paused":
			resume_game()
		get_viewport().set_input_as_handled()
		return
	if game_state != "playing":
		return
	match key:
		KEY_SPACE:
			pause_game()
			get_viewport().set_input_as_handled()
			return
		KEY_A:
			toggle_auto_skills()
			get_viewport().set_input_as_handled()
			return
		KEY_F:
			cycle_speed()
			get_viewport().set_input_as_handled()
			return
	if _skill_keymap.has(key):
		use_skill(String(_skill_keymap[key]))
		get_viewport().set_input_as_handled()


# =====================================================================
# Purchases
# =====================================================================

func _on_upgrade_pressed(id: String) -> void:
	if game_state != "playing" or state == null:
		return
	if not upgrades.has(id):
		return
	var res: Dictionary = upgrades.buy(state, id)
	if bool(res["ok"]):
		audio.play("buy", -6.0)
		if float(res["wall_healed"]) > 0.0:
			castle.set_hp_ratio(state.castle_hp / maxf(state.wall_max_hp(), 0.001))
			fx.add_text(Vector2(db.wall_x - 40.0, 250.0), "城墙加固 +%d" % int(round(float(res["wall_healed"]))), Color("#9ad0ff"), 18, 0.9, -36.0)
			fx.add_ring(Vector2(db.wall_x - 60.0, 320.0), 30.0, 150.0, Color(0.6, 0.8, 1.0, 0.5), 0.4, 4.0)
		var heal_hero_ratio: float = float(upgrades.def(id).get("heal_hero_on_buy", 0.0))
		if heal_hero_ratio > 0.0 and float(res["hero_max_gained"]) > 0.0 and hero_alive:
			heal_hero(float(res["hero_max_gained"]) * heal_hero_ratio)
			fx.add_ring(hero_unit.position + Vector2(0.0, -40.0), 20.0, 80.0, Color(0.95, 0.8, 0.45, 0.7), 0.35, 4.0)
		refresh_ui()
		emit_event("upgrade_bought", {"id": id, "level": int(res["level"]), "wave": state.wave})
	else:
		audio.play("error", -10.0)
		if not upgrades.is_unlocked(state, id):
			hud.toast(upgrades.unlock_text(id), Color("#ff9a7a"))
		else:
			hud.toast(currencies.shortage_message(upgrades.cost(state, id)), Color("#ff9a7a"))


func _on_hero_pressed(id: String) -> void:
	if game_state != "playing" or state == null:
		return
	if not heroes.has(id):
		return
	var was_level: int = state.hero_level_of(id)
	var res: Dictionary = heroes.buy(state, id)
	if bool(res["ok"]):
		var d: Dictionary = heroes.def(id)
		var accent: Color = db.color_of(String(d.get("accent", "#f0cf7a")), Palette.GOLD)
		castle.set_wall_hero(id, state.hero_level_of(id))
		if was_level == 0:
			# HeroModule.buy() already places a freshly recruited hero on the first free slot;
			# only assign here when that did not happen (e.g. a full wall keeps them in reserve).
			if not castle_mod.is_garrisoned(state, id):
				castle_mod.assign(state, id)
			castle.set_garrison(state.garrison)
			hero_timers[id] = 0.8
			audio.play("recruit", -5.0)
			fx.add_banner("%s 登城助战" % String(d.get("name", id)), "%s · %s" % [String(d.get("title", "")), String(d.get("desc", ""))], accent.lightened(0.2), 1.6)
			var pos: Vector2 = castle.wall_hero_pos(id)
			fx.add_ring(pos, 20.0, 120.0, accent, 0.5, 5.0)
			fx.add_burst(pos, accent, 14, 170.0, 0.6, 3.6, -20.0, "spark")
			if not castle_mod.is_garrisoned(state, id):
				hud.toast("将位已满，%s 暂居后备" % String(d.get("name", id)), Color("#f2c27a"))
		else:
			audio.play("buy", -6.0)
			fx.add_text(castle.wall_hero_pos(id) + Vector2(0.0, -30.0), "Lv.%d" % state.hero_level_of(id), accent.lightened(0.3), 18, 0.9, -36.0)
		refresh_ui()
		emit_event("hero_bought", {"id": id, "recruited": bool(res["recruited"]), "level": int(res["level"]), "wave": state.wave})
	else:
		audio.play("error", -10.0)
		if not heroes.is_unlocked(state, id):
			hud.toast(heroes.unlock_text(id), Color("#ff9a7a"))
		else:
			hud.toast(currencies.shortage_message(heroes.cost(state, id)), Color("#ff9a7a"))


## Called by the HUD card button: moves a recruited hero between the wall and the reserve.
func toggle_garrison(hero_id: String) -> bool:
	if game_state != "playing" or state == null or not heroes.has(hero_id):
		return false
	if state.hero_level_of(hero_id) <= 0:
		return false
	var d: Dictionary = heroes.def(hero_id)
	var accent: Color = db.color_of(String(d.get("accent", "#f0cf7a")), Palette.GOLD)
	var display: String = String(d.get("name", hero_id))
	if castle_mod.is_garrisoned(state, hero_id):
		var old_slot: int = castle_mod.slot_of(state, hero_id)
		castle_mod.unassign(state, hero_id)
		castle.set_garrison(state.garrison)
		hero_timers[hero_id] = 0.0
		audio.play("click", -8.0)
		fx.add_ring(castle.wall_hero_pos_at(old_slot), 10.0, 70.0, accent, 0.35, 3.0)
		hud.toast("%s 退下城墙，转入后备" % display, accent.lightened(0.2))
	else:
		if not castle_mod.assign(state, hero_id):
			audio.play("error", -10.0)
			hud.toast("将位已满，请先撤下一名武将", Color("#ff9a7a"))
			return false
		castle.set_garrison(state.garrison)
		hero_timers[hero_id] = 0.4
		audio.play("recruit", -10.0)
		var slot: int = castle_mod.slot_of(state, hero_id)
		fx.add_ring(castle.wall_hero_pos_at(slot), 14.0, 90.0, accent, 0.45, 4.0)
		hud.toast("%s 登上城墙" % display, accent.lightened(0.2))
	refresh_ui()
	return true


func _on_garrison_pressed(hero_id: String) -> void:
	toggle_garrison(hero_id)


## Places a specific recruited hero into a specific slot (used when clicking an empty slot).
func assign_hero_to_slot(hero_id: String, slot: int) -> bool:
	if game_state != "playing" or state == null or not heroes.has(hero_id):
		return false
	if state.hero_level_of(hero_id) <= 0:
		return false
	if not castle_mod.assign(state, hero_id, slot):
		return false
	castle.set_garrison(state.garrison)
	hero_timers[hero_id] = 0.4
	var d: Dictionary = heroes.def(hero_id)
	var accent: Color = db.color_of(String(d.get("accent", "#f0cf7a")), Palette.GOLD)
	fx.add_ring(castle.wall_hero_pos_at(slot), 12.0, 80.0, accent, 0.4, 4.0)
	audio.play("click", -8.0)
	refresh_ui()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if game_state != "playing" or state == null:
		return
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	_on_castle_clicked(mb.position)


## Click on a wall slot: a garrisoned hero steps down; an empty slot calls the first reserve.
func _on_castle_clicked(pos: Vector2) -> void:
	if game_state != "playing" or state == null or castle_mod == null:
		return
	var slot: int = castle.slot_at(pos)
	if slot < 0:
		return
	var hid: String = castle_mod.hero_at(state, slot)
	if hid != "":
		toggle_garrison(hid)
		return
	var reserve: Array[String] = castle_mod.reserve_ids(state)
	if reserve.is_empty():
		return
	assign_hero_to_slot(reserve[0], slot)


func heal_hero(amount: float) -> void:
	if state == null or not hero_alive or amount <= 0.0:
		return
	hero_hp = minf(state.hero_max_hp(), hero_hp + amount)
	hero_unit.set_hp(hero_hp, state.hero_max_hp())


# =====================================================================
# Wave flow
# =====================================================================

func early_call_bonus() -> int:
	return db.early_call_base + int(ceil(maxf(prep_timer, 0.0) * float(db.early_call_per_second)))


func early_call_wave() -> void:
	if game_state != "playing" or wave_phase != "prep":
		return
	var bonus: int = early_call_bonus()
	var pid: String = currencies.primary_id()
	var added: int = currencies.grant(state, pid, bonus, "early_call")
	notify_currency_changed(pid, added, "early_call")
	hud.toast("提前迎战 · 赏金 +%d" % added, Palette.GOLD)
	audio.play("coin", -8.0)
	prep_timer = 0.0
	_start_wave(state.wave)
	refresh_ui()
	emit_event("early_call", {"bonus": added, "wave": state.wave})


func _start_wave(wave: int) -> void:
	wave_phase = "spawning"
	wave_time = 0.0
	spawn_queue = stages.spawn_schedule(state.stage_id, wave)
	spawn_index = 0
	var is_boss_wave: bool = stages.wave_is_boss(state.stage_id, wave)
	bg.set_dusk(is_boss_wave)
	if is_boss_wave:
		var boss_id: String = stages.boss_for_wave(state.stage_id, wave)
		var bd: Dictionary = enemies_mod.def(boss_id)
		fx.add_banner("第 %d 波 · 首领来袭" % wave, "%s · %s" % [String(bd.get("name", boss_id)), String(bd.get("title", ""))], Color("#f0705a"), 2.4)
		audio.play("boss", -4.0)
		add_trauma(0.45)
	else:
		fx.add_banner("第 %d 波" % wave, stages.wave_preview_text(state.stage_id, wave), Palette.GOLD, 1.8)
		audio.play("horn", -9.0, 1.0)
	refresh_ui()
	emit_event("wave_start", {"wave": wave, "is_boss": is_boss_wave})


func _spawn_enemy(type_id: String) -> void:
	if state == null or not enemies_mod.has(type_id):
		return
	var stats: Dictionary = stages.enemy_scaled_stats(state.stage_id, type_id, state.wave)
	var is_boss: bool = bool(stats["is_boss"])
	var lane: float = 0.0 if is_boss else _rng.randf_range(-22.0, 22.0)
	var enemy := Enemy.new()
	enemy.setup(stats, lane, visuals)
	enemy.position = Vector2(db.spawn_x + _rng.randf_range(0.0, 26.0), db.ground_y + lane)
	if is_boss:
		enemy.stop_x = 30.0
		active_boss = enemy
		add_trauma(0.4)
	else:
		enemy.stop_x = _rng.randf_range(0.0, 34.0)
	units_root.add_child(enemy)
	enemies.append(enemy)


func _on_wave_cleared() -> void:
	var cleared: int = state.wave
	bg.set_dusk(false)
	var bonus: int = int(round((stages.wave_clear_bonus(state.stage_id, cleared) + state.stat("clear_income")) * state.stat("gold_mult")))
	var cid: String = stages.clear_bonus_currency(state.stage_id)
	var added: int = currencies.grant(state, cid, bonus, "wave_clear")
	notify_currency_changed(cid, added, "wave_clear")
	best_wave = maxi(best_wave, cleared)
	state.wave = cleared + 1
	wave_phase = "prep"
	prep_timer = stages.prep_time(state.stage_id)
	spawn_queue.clear()
	spawn_index = 0
	var campaign_cleared: bool = cleared >= stages.waves_total(state.stage_id)
	var next_is_boss: bool = stages.wave_is_boss(state.stage_id, state.wave)
	var sub: String = "斩敌赏金 +%d · %s" % [bonus, "下一波即将来袭" if auto_battle else "回营整备"]
	if campaign_cleared:
		sub = "斩敌赏金 +%d · 战役告捷！" % bonus
	elif next_is_boss:
		sub = "斩敌赏金 +%d · 下一波首领将至！" % bonus
	fx.add_banner("第 %d 波 已击退" % cleared, sub, Palette.GOLD, 1.9)
	audio.play("coin", -8.0, 0.9)
	if stages.wave_is_boss(state.stage_id, cleared) and relic_mod.make_offer(state, cleared, _rng):
		hud.show_relic_offer()
	refresh_ui()
	emit_event("wave_cleared", {"wave": cleared, "bonus": added, "campaign_cleared": campaign_cleared})
	save_current()


func _game_over() -> void:
	if game_state == "game_over":
		return
	best_wave = maxi(best_wave, state.wave)
	var info: Dictionary = defeat.plan(state.stage_id, state.wave)
	defeat.prepare_retry(state, int(info["retry_wave"]))
	game_state = "game_over"
	save_current()
	audio.play("gameover", -3.0)
	add_trauma(0.9)
	hud.show_game_over(state.wave, state.kills, best_wave, info)
	emit_event("game_over", {"wave": state.wave, "kills": state.kills})


# =====================================================================
# Relics
# =====================================================================

func _awaiting_relic() -> bool:
	return state != null and not state.relic_offer.is_empty()


func choose_relic(id: String) -> bool:
	if state == null or game_state != "playing" or not relic_mod.choose(state, id):
		return false
	var d: Dictionary = relic_mod.def(id)
	hud.hide_relic_offer()
	fx.add_banner("获得宝物 · %s" % String(d.get("name", id)), String(d.get("desc", "")), db.color_of(String(d.get("accent", "")), Palette.GOLD), 2.0)
	audio.play("recruit", -5.0)
	castle.set_hp_ratio(state.castle_hp / maxf(state.wall_max_hp(), 0.001))
	hero_unit.set_hp(hero_hp, state.hero_max_hp())
	refresh_ui()
	save_current()
	return true


# =====================================================================
# Main loop
# =====================================================================

func _process(delta: float) -> void:
	_update_shake()
	if game_state != "playing" or _awaiting_relic():
		return
	var scaled: float = delta * speed_scale
	var remaining: float = minf(scaled, 0.25)
	while remaining > 0.0 and game_state == "playing":
		var step: float = minf(remaining, SUBSTEP)
		_step(step)
		remaining -= step
	if game_state == "playing":
		fx.update_fx(scaled)


func _update_shake() -> void:
	if _shake_trauma <= 0.0:
		if world.position != Vector2.ZERO:
			world.position = Vector2.ZERO
		return
	var now: int = Time.get_ticks_usec()
	if _shake_last_usec == 0:
		_shake_last_usec = now
	var real_dt: float = float(now - _shake_last_usec) / 1000000.0
	_shake_last_usec = now
	_shake_trauma = maxf(_shake_trauma - 1.6 * real_dt, 0.0)
	var shake: float = _shake_trauma * _shake_trauma
	_shake_t += real_dt * 30.0
	world.position = Vector2(sin(_shake_t * 1.7), sin(_shake_t * 2.3)) * Vector2(10.0, 6.0) * shake
	if _shake_trauma <= 0.0:
		world.position = Vector2.ZERO
		_shake_last_usec = 0


func add_trauma(amount: float) -> void:
	if _shake_trauma <= 0.0:
		_shake_last_usec = Time.get_ticks_usec()
	_shake_trauma = minf(_shake_trauma + maxf(amount, 0.0), 1.0)


func _step(dt: float) -> void:
	if game_state != "playing" or state == null:
		return
	state.run_time += dt
	var regen: float = state.stat("wall_regen")
	if regen > 0.0 and wave_phase != "prep" and state.castle_hp < state.wall_max_hp():
		state.heal(state.wall_max_hp() * regen * dt)
		castle.set_hp_ratio(state.castle_hp / maxf(state.wall_max_hp(), 0.001))
	if auto_skills and not _debug_auto_skills:
		_auto_cast_skills()
	if events != null:
		events.tick(dt)

	# --- Timers / buffs ---
	for id in skills.order():
		if float(skill_cooldowns.get(id, 0.0)) > 0.0:
			skill_cooldowns[id] = maxf(0.0, float(skill_cooldowns[id]) - dt)
	if arrow_rain_timer > 0.0:
		arrow_rain_timer = maxf(0.0, arrow_rain_timer - dt)
	if drum_timer > 0.0:
		drum_timer = maxf(0.0, drum_timer - dt)
		if drum_timer <= 0.0:
			castle.set_drum(false)
			hero_unit.drum_aura = false
	if rally_timer > 0.0:
		rally_timer = maxf(0.0, rally_timer - dt)
	if haste_timer > 0.0:
		haste_timer = maxf(0.0, haste_timer - dt)

	# --- Wave phase ---
	if wave_phase == "prep" and auto_battle and not hud.popup_open():
		prep_timer -= dt
		if prep_timer <= 0.0:
			_start_wave(state.wave)
	elif wave_phase == "spawning" or wave_phase == "fighting":
		wave_time += dt
		while spawn_index < spawn_queue.size() and wave_time >= float(spawn_queue[spawn_index]["t"]):
			_spawn_enemy(String(spawn_queue[spawn_index]["type"]))
			spawn_index += 1
		if wave_phase == "spawning" and spawn_index >= spawn_queue.size():
			wave_phase = "fighting"

	# --- Hero (main general) ---
	_update_hero(dt)

	# --- Wall archers ---
	_update_archers(dt)

	# --- Recruited wall heroes ---
	_update_wall_heroes(dt)
	_sync_hero_charge()

	# --- Summoned minions ---
	_update_minions(dt)

	# --- Fire zones ---
	_update_fire_zones(dt)

	# --- Projectiles ---
	_update_projectiles(dt)

	# --- Enemies ---
	_update_enemies(dt)

	# --- Cleanup & wave completion ---
	enemies = enemies.filter(func(e: Enemy) -> bool: return is_instance_valid(e) and e.alive)
	if active_boss != null and (not is_instance_valid(active_boss) or not active_boss.alive):
		active_boss = null
	if game_state == "playing" and (wave_phase == "spawning" or wave_phase == "fighting"):
		if spawn_index >= spawn_queue.size() and enemies.is_empty():
			_on_wave_cleared()


# =====================================================================
# Hero (main general)
# =====================================================================

func _hero_dmg_mult() -> float:
	return _damage_mult()


## Combined damage multiplier from timed team buffs (战鼓 + 号令三军).
func _damage_mult() -> float:
	var m: float = 1.0
	if drum_timer > 0.0:
		m *= drum_damage_mult
	if rally_timer > 0.0:
		m *= rally_damage_mult
	if state != null:
		m *= state.stat("damage_mult")
	return m


## Combined attack-speed multiplier (战鼓 + 号令三军 + 天香鼓舞).
func _speed_mult() -> float:
	var m: float = 1.0
	if drum_timer > 0.0:
		m *= drum_speed_mult
	if rally_timer > 0.0:
		m *= rally_speed_mult
	if haste_timer > 0.0:
		m *= haste_speed_mult
	if state != null:
		m *= state.stat("team_speed_mult")
	return m


## Hero ability cooldown multiplier from 天香鼓舞.
func _cd_mult() -> float:
	return haste_cd_mult if haste_timer > 0.0 else 1.0


func _update_hero(dt: float) -> void:
	if hero_alive:
		_update_deployed_hero(dt)
		hero_attack_timer -= dt
		if hero_attack_timer <= 0.0:
			var acted: bool = _hero_attack()
			hero_attack_timer = state.hero_interval() / _speed_mult()
			if not acted:
				hero_attack_timer = minf(hero_attack_timer, 0.15)
	else:
		hero_moving = false
		hero_down_timer -= dt
		hero_unit.down_left = maxf(hero_down_timer, 0.0)
		if hero_down_timer <= 0.0:
			hero_alive = true
			hero_hp = state.hero_max_hp()
			# 重整旗鼓：回到阵前驻守位再战。
			hero_x = db.hero_x
			hero_unit.position = Vector2(hero_x, db.ground_y)
			hero_unit.set_down(false)
			hero_unit.set_hp(hero_hp, state.hero_max_hp())
			fx.add_ring(hero_unit.position + Vector2(0.0, -40.0), 16.0, 90.0, Color(0.6, 0.95, 0.65, 0.8), 0.45, 5.0)
			fx.add_text(hero_unit.position + Vector2(0.0, -130.0), "%s再战!" % db.main_hero_name, Color("#9ae08a"), 20, 1.0, -34.0, 10.0, true)
			audio.play("heal", -8.0)
			emit_event("hero_revived", {"wave": state.wave})
	hero_unit.moving = hero_moving and hero_alive
	hero_unit.tick_visual(dt)


## 出阵武将（关羽）的最远推进线：驻守位 + main_hero.max_advance。
func hero_max_x() -> float:
	return db.hero_x + maxf(0.0, float(db.main_hero.get("max_advance", 190.0)))


## 出阵武将（关羽）的索敌线：只响应 x <= 驻守位 + main_hero.engage_range 的敌人。
func hero_acquire_x() -> float:
	return db.hero_x + maxf(0.0, float(db.main_hero.get("engage_range", 280.0)))


## 出阵武将的自动索敌与推进：在索敌线内选取最近的敌人，向其推进（最多到最远推进线），
## 停在目标左侧 block_offset 处交战；没有目标时返回阵前驻守位 db.hero_x。
func _update_deployed_hero(dt: float) -> void:
	var mh: Dictionary = db.main_hero
	var home_x: float = db.hero_x
	var max_x: float = hero_max_x()
	var target: Enemy = DeployModule.pick_target(hero_x, enemies, hero_acquire_x())
	var desired_x: float = home_x
	if target != null:
		desired_x = DeployModule.melee_desired_x(home_x, max_x, target.position.x, float(mh.get("block_offset", 46.0)))
	var step: float = float(mh.get("move_speed", 115.0)) * _speed_mult() * dt
	var before: float = hero_x
	hero_x = DeployModule.step_toward_x(hero_x, desired_x, step)
	hero_moving = absf(hero_x - before) > 0.001
	hero_unit.position = Vector2(hero_x, db.ground_y)


func _hero_attack() -> bool:
	if not hero_alive:
		return false
	var mh: Dictionary = db.main_hero
	var from_x: float = hero_x - float(mh.get("attack_from_x", 64.0))
	var to_x: float = hero_x + float(mh.get("reach", 96.0))
	var targets: Array[Enemy] = []
	for e in enemies:
		if e.alive and e.position.x >= from_x and e.position.x <= to_x:
			targets.append(e)
	if targets.is_empty():
		return false
	targets.sort_custom(func(a: Enemy, b: Enemy) -> bool: return absf(a.position.x - hero_x) < absf(b.position.x - hero_x))
	var dmg: float = state.hero_damage() * _hero_dmg_mult()
	var count: int = mini(int(mh.get("cleave_targets", 3)), targets.size())
	var pierce: float = float(mh.get("pierce", 0.25))
	hero_unit.trigger_swing()
	for i in count:
		var target: Enemy = targets[i]
		_damage_enemy(target, dmg, pierce, false, "hero")
		fx.add_streak(hero_unit.position + Vector2(26.0, -56.0), target.position + Vector2(0.0, -32.0), Color(0.85, 1.0, 0.82, 0.85), 5.0, 0.15)
	fx.add_ring(hero_unit.position + Vector2(34.0, -40.0), 12.0, 62.0, Color(0.9, 1.0, 0.85, 0.5), 0.2, 3.0)
	add_trauma(0.07)
	audio.play("spear", -12.0, _rng.randf_range(0.92, 1.08))
	return true


func _damage_hero(amount: float) -> void:
	if not hero_alive:
		return
	hero_hp -= amount
	hero_unit.set_hp(maxf(hero_hp, 0.0), state.hero_max_hp())
	hero_unit.flash_hit()
	fx.add_text(hero_unit.position + Vector2(_rng.randf_range(-14.0, 14.0), -112.0), "-%d" % int(round(amount)), Color("#ff9a7a"), 14, 0.55, -30.0)
	if hero_hp <= 0.0:
		hero_hp = 0.0
		hero_alive = false
		hero_down_timer = float(db.main_hero.get("revive_time", 6.0)) * state.stat("revive_mult")
		hero_unit.set_down(true, hero_down_timer)
		fx.add_text(hero_unit.position + Vector2(0.0, -128.0), "出阵武将负伤!", Color("#ffd166"), 22, 1.2, -30.0, 10.0, true)
		add_trauma(0.45)
		audio.play("shout", -8.0, 0.8)
		emit_event("hero_down", {"wave": state.wave})


# =====================================================================
# Archers
# =====================================================================

func _in_wall_range(e: Enemy) -> bool:
	return e.alive and e.position.x <= db.archer_range_x


func _front_target() -> Enemy:
	var best: Enemy = null
	var best_x: float = INF
	for e in enemies:
		if e.alive and e.position.x <= db.archer_range_x and e.position.x < best_x:
			best_x = e.position.x
			best = e
	return best


func _random_target() -> Enemy:
	var alive_list: Array[Enemy] = []
	for e in enemies:
		if e.alive and e.position.x <= db.archer_range_x:
			alive_list.append(e)
	if alive_list.is_empty():
		return null
	return alive_list[_rng.randi_range(0, alive_list.size() - 1)]


func _update_archers(dt: float) -> void:
	var archer_n: int = db.archer_count
	if archer_timers.size() < archer_n:
		return
	var rain: bool = arrow_rain_timer > 0.0
	var interval: float = state.archer_interval() / _speed_mult()
	if rain:
		interval /= maxf(arrow_rain_rate, 0.1)
	interval = maxf(interval, 0.05)
	for i in archer_n:
		archer_timers[i] -= dt
		if archer_timers[i] <= 0.0:
			var target: Enemy = _front_target()
			if target != null:
				_fire_archer(i, target)
				archer_timers[i] = interval
			else:
				archer_timers[i] = 0.0
	if rain:
		arrow_rain_extra_timer -= dt
		if arrow_rain_extra_timer <= 0.0:
			var t: Enemy = _random_target()
			if t != null:
				_fire_archer(_rng.randi_range(0, archer_n - 1), t, true)
			arrow_rain_extra_timer = maxf(arrow_rain_extra_interval, 0.02)


func _fire_archer(index: int, target: Enemy, extra: bool = false) -> void:
	var dmg: float = _archer_damage_value() * _hero_dmg_mult()
	var is_crit: bool = _rng.randf() < _archer_crit_value()
	if is_crit:
		dmg *= state.archer_crit_mult()
	var proj := Projectile.new()
	proj.setup_arrow(castle.archer_bow_pos(index), target, dmg, state.archer_pierce(), is_crit)
	proj_root.add_child(proj)
	projectiles.append(proj)
	castle.trigger_archer(index)
	if not extra:
		audio.play("bow", -15.0, _rng.randf_range(0.92, 1.12))


## Archer damage / crit after passive wall-hero auras (e.g. 荀彧 王佐之才).
func _archer_damage_value() -> float:
	var base: float = state.archer_damage()
	if castle_mod != null:
		base = castle_mod.aura_value(state, "archer_damage", base)
	return base


func _archer_crit_value() -> float:
	var base: float = state.archer_crit_chance()
	if castle_mod != null:
		base = castle_mod.aura_value(state, "archer_crit_chance", base)
	return clampf(base, 0.0, 1.0)


# =====================================================================
# Recruited wall heroes
# =====================================================================

## 0..1 readiness of every garrisoned hero's ability, drawn as the bar above each tower slot.
func _sync_hero_charge() -> void:
	for id in state.garrison:
		var hid: String = String(id)
		if hid == "":
			continue
		var cd: float = float(heroes.def(hid).get("ability", {}).get("cooldown", 0.0))
		castle.hero_charge[hid] = 1.0 if cd <= 0.0 else clampf(1.0 - float(hero_timers.get(hid, 0.0)) / cd, 0.0, 1.0)


func _update_wall_heroes(dt: float) -> void:
	if state == null or castle_mod == null:
		return
	for id in castle_mod.garrisoned_ids(state):
		var lvl: int = state.hero_level_of(id)
		if lvl <= 0:
			continue
		if bool(heroes.ability_def(id).get("passive", false)):
			continue
		var cd: float = heroes.cooldown(id) * _cd_mult()
		cd *= castle_mod.aura_value(state, "hero_cooldown", 1.0)
		var t: float = float(hero_timers.get(id, 0.0)) - dt
		if t <= 0.0:
			if not enemies.is_empty():
				if _trigger_hero_ability(id, lvl):
					t = cd / _speed_mult()
				else:
					# Nothing in reach yet: check again shortly without burning the full cooldown.
					t = 0.2
			else:
				t = 0.0
		hero_timers[id] = t


func _trigger_hero_ability(id: String, lvl: int) -> bool:
	var d: Dictionary = heroes.def(id)
	var accent: Color = db.color_of(String(d.get("accent", "#f0cf7a")), Palette.GOLD)
	var from: Vector2 = castle.wall_hero_pos(id)
	var ctx: Dictionary = {
		"hero_id": id,
		"level": lvl,
		"wave": state.wave,
		"accent": accent,
		"source_pos": from,
		"hit": false,
		"state": state,
		"world": self,
	}
	runner.run(heroes.actions(id), ctx)
	var did_hit: bool = bool(ctx.get("hit", false))
	if heroes.requires_hit(id) and not did_hit:
		return false
	castle.trigger_hero(id)
	return true


# =====================================================================
# Summoned minions (左慈 符兵 / 孙策 江东子弟 / 刘备 弓义从)
# =====================================================================

## Spawns up to `count` helpers for the summoning hero, respecting the unit's max_active cap.
func spawn_minions(count: int, spec: Dictionary, from_pos: Vector2) -> int:
	if state == null or game_state != "playing":
		return 0
	var owner_id: String = String(spec.get("owner_id", ""))
	var max_active: int = maxi(1, int(spec.get("max_active", 8)))
	var active: int = 0
	for m in minions:
		if is_instance_valid(m) and m.alive and m.owner_id == owner_id:
			active += 1
	var can_spawn: int = mini(count, max_active - active)
	if can_spawn <= 0:
		return 0
	var base_x: float = db.wall_x + 16.0
	if from_pos.x > db.wall_x - 4.0 and from_pos.x < db.wall_x + 40.0:
		base_x = from_pos.x + 6.0
	# 出阵小兵有自己的驻守位与最远推进线（home_x → max_x），由 DeployModule 统一计算索敌与站位。
	var home_x: float = db.wall_x + 16.0 + float(spec.get("hold_offset", 48.0))
	var max_advance: float = maxf(0.0, float(spec.get("max_advance", 130.0)))
	spec["home_x"] = home_x
	spec["max_x"] = home_x + max_advance
	var spawned: int = 0
	for i in can_spawn:
		var m := Minion.new()
		m.visuals = visuals
		m.setup(spec, Vector2(base_x, db.ground_y + _rng.randf_range(-4.0, 4.0)))
		var lane: float = float(i) * 12.0 - float(can_spawn - 1) * 6.0
		m.lane_offset = lane
		m.home_x += lane
		m.max_x += lane
		m.position.x += lane
		units_root.add_child(m)
		minions.append(m)
		fx.add_burst(m.position + Vector2(0.0, -24.0), m.color, 8, 110.0, 0.4, 2.8, -40.0, "spark")
		spawned += 1
	return spawned


func _update_minions(dt: float) -> void:
	if minions.is_empty():
		return
	var speed_mult: float = _speed_mult()
	var dmg_mult: float = _damage_mult()
	for m in minions:
		if not is_instance_valid(m) or not m.alive:
			continue
		m.life -= dt
		if m.life <= 0.0:
			m.expire()
			continue
		# 出阵小兵独立索敌：只响应自己索敌线内的敌人；无目标时返回自己的驻守位。
		var target: Enemy = DeployModule.pick_target(m.position.x, enemies, m.acquire_x())
		var desired_x: float = m.home_x
		if target != null:
			if m.kind == "ranged":
				desired_x = DeployModule.ranged_desired_x(m.home_x, m.max_x, target.position.x, m.preferred_gap + m.lane_offset)
			else:
				desired_x = DeployModule.melee_desired_x(m.home_x, m.max_x, target.position.x, m.stop_gap + m.lane_offset)
		var before_x: float = m.position.x
		m.position.x = DeployModule.step_toward_x(m.position.x, desired_x, m.speed * speed_mult * dt)
		var moving: bool = absf(m.position.x - before_x) > 0.001
		m.attack_timer -= dt * speed_mult
		if target != null and m.attack_timer <= 0.0:
			if m.kind == "ranged":
				if target.position.x <= m.range_x:
					m.attack_timer = m.interval
					m.start_attack()
					var proj := Projectile.new()
					proj.setup_arrow(m.position + Vector2(8.0, -26.0 * m.body_scale), target, m.damage * dmg_mult, m.pierce, false, "minion")
					proj_root.add_child(proj)
					projectiles.append(proj)
			else:
				var gap: float = absf(target.position.x - m.position.x)
				if gap <= m.reach + target.radius + 12.0:
					m.attack_timer = m.interval
					m.start_attack()
					_damage_enemy(target, m.damage * dmg_mult, m.pierce, false, "minion")
					fx.add_streak(m.position + Vector2(10.0, -26.0 * m.body_scale), target.position + Vector2(0.0, -30.0 * target.body_scale), Color(m.color.r, m.color.g, m.color.b, 0.8), 2.6, 0.12)
					audio.play("hit", -24.0, _rng.randf_range(0.95, 1.15))
		m.tick_visual(dt, moving)
	minions = minions.filter(func(m: Minion) -> bool: return is_instance_valid(m) and m.alive)


# =====================================================================
# Active skills (stratagems)
# =====================================================================

func use_skill(id: String) -> void:
	if game_state != "playing" or state == null or _awaiting_relic():
		return
	if not skills.has(id):
		return
	var d: Dictionary = skills.def(id)
	if not skills.is_unlocked(state, id):
		audio.play("error", -10.0)
		hud.toast(skills.unlock_label(id), Color("#ff9a7a"))
		return
	if float(skill_cooldowns.get(id, 0.0)) > 0.0:
		audio.play("error", -10.0)
		hud.toast("「%s」尚在冷却" % String(d.get("name", id)), Color("#ff9a7a"))
		return
	if enemies.is_empty():
		audio.play("error", -10.0)
		hud.toast("敌军未至，稍候再用", Color("#ff9a7a"))
		return
	var cost: Dictionary = skills.cost(state, id)
	if not cost.is_empty():
		if not currencies.can_afford(state, cost):
			audio.play("error", -10.0)
			hud.toast(currencies.shortage_message(cost), Color("#ff9a7a"))
			return
		currencies.spend(state, cost, "skill:" + id)
	var ctx: Dictionary = {
		"skill_id": id,
		"wave": state.wave,
		"accent": skills.accent(id),
		"source_pos": Vector2(db.wall_x - 70.0, 360.0),
		"state": state,
		"world": self,
	}
	runner.run(skills.actions(id), ctx)
	skill_cooldowns[id] = skills.cooldown(id) * state.stat("skill_cd_mult")
	refresh_ui()
	emit_event("skill_cast", {"id": id, "wave": state.wave})


# =====================================================================
# Fire zones / projectiles / enemies
# =====================================================================

func _update_fire_zones(dt: float) -> void:
	if fire_zones.is_empty():
		return
	for z in fire_zones:
		z["time"] = float(z["time"]) - dt
		z["tick"] = float(z["tick"]) - dt
		var pos: Vector2 = z["pos"]
		var radius: float = float(z["radius"])
		var tick_interval: float = maxf(0.05, float(z.get("tick_interval", 0.25)))
		while float(z["tick"]) <= 0.0:
			z["tick"] = float(z["tick"]) + tick_interval
			var tick_dmg: float = float(z["dps"]) * tick_interval
			for e in enemies:
				if e.alive and e.position.distance_to(pos) <= radius:
					_damage_enemy(e, tick_dmg, float(z["pierce"]), false, "burn")
					if e.alive:
						e.apply_burn(float(z["dps"]) * float(z.get("burn_ratio", 0.35)), float(z.get("burn_time", 1.2)))
	fire_zones = fire_zones.filter(func(z: Dictionary) -> bool: return float(z["time"]) > 0.0)


func _update_projectiles(dt: float) -> void:
	if projectiles.is_empty():
		return
	for proj in projectiles:
		if not is_instance_valid(proj):
			continue
		proj.advance(dt)
		if proj.done:
			if not proj.lost:
				_resolve_projectile(proj)
			proj.queue_free()
	projectiles = projectiles.filter(func(p: Projectile) -> bool: return is_instance_valid(p) and not p.done)


func _resolve_projectile(proj: Projectile) -> void:
	if proj.kind == "arrow":
		var target: Enemy = proj.target
		if target != null and is_instance_valid(target) and target.alive:
			_damage_enemy(target, proj.damage, proj.pierce, proj.crit, proj.source)
			fx.add_burst(target.position + Vector2(0.0, -34.0), Color("#ffe9b0") if proj.crit else Color("#d8c8a8"), 5 if not proj.crit else 9, 130.0, 0.28, 2.6, 120.0, "spark")
			if proj.crit:
				audio.play("crit", -12.0, _rng.randf_range(0.95, 1.1))
			else:
				audio.play("hit", -20.0, _rng.randf_range(0.9, 1.15))
	else:
		var dest: Vector2 = proj.dest
		var radius: float = proj.radius
		var hit: bool = false
		for e in enemies:
			if e.alive and e.position.distance_to(dest) <= radius + e.radius * 0.5:
				_damage_enemy(e, proj.damage, proj.pierce, false, "skill")
				if e.alive:
					e.apply_burn(proj.burn_dps, proj.burn_time)
				hit = true
		var ic: Color = proj.impact_color
		fx.add_ring(dest, 20.0, radius * 1.15, Color(ic.r, ic.g, ic.b, 0.85), 0.4, 6.0)
		fx.add_burst(dest, Color("#ff8a3c"), 16, 190.0, 0.55, 4.0, -30.0, "spark")
		fx.add_text(dest + Vector2(0.0, -50.0), proj.impact_text, ic, 22, 0.9, -34.0, 10.0, true)
		audio.play(proj.impact_sound if proj.impact_sound != "" else "fire", -8.0)
		add_trauma(0.18)
		if not hit:
			fx.add_burst(dest, Color("#ffcf8a"), 6, 120.0, 0.4, 3.0, 40.0, "spark")


func _update_enemies(dt: float) -> void:
	if enemies.is_empty():
		return
	var hero_block_x: float = DeployModule.block_x(hero_x, float(db.main_hero.get("block_offset", 46.0)))
	var wall_block_x: float = db.wall_x + db.wall_block_offset
	for e in enemies:
		if not e.alive:
			continue
		var stunned: bool = false
		if e.stun_timer > 0.0:
			e.stun_timer = maxf(0.0, e.stun_timer - dt)
			stunned = true
		if e.slow_timer > 0.0:
			e.slow_timer = maxf(0.0, e.slow_timer - dt)
			if e.slow_timer <= 0.0:
				e.slow_factor = 1.0
		var slow_mult: float = e.slow_multiplier()
		if e.burn_time > 0.0:
			e.burn_time = maxf(0.0, e.burn_time - dt)
			e.burn_tick -= dt
			if e.burn_tick <= 0.0:
				e.burn_tick = 0.5
				_damage_enemy(e, e.burn_dps * 0.5, 0.5, false, "burn")
				if not e.alive:
					continue
				fx.add_burst(e.position + Vector2(0.0, -40.0 * e.body_scale), Color("#ff8a3c"), 3, 70.0, 0.35, 3.0, -60.0, "spark")
		if e.heal_power > 0.0 and e.heal_interval > 0.0:
			e.heal_timer -= dt
			if e.heal_timer <= 0.0:
				e.heal_timer = e.heal_interval
				_healer_pulse(e)
		var moving: bool = false
		var stop_x: float = (hero_block_x if hero_alive else wall_block_x) + e.stop_x
		if not stunned:
			if e.position.x > stop_x:
				var before: float = e.position.x
				e.position.x = maxf(stop_x, e.position.x - e.speed * slow_mult * dt)
				e.progress += before - e.position.x
				moving = true
		if e.position.x <= stop_x + 0.01:
			e.atk_timer -= dt * slow_mult
			if e.atk_timer <= 0.0:
				e.atk_timer = e.atk_interval
				e.start_attack()
				if hero_alive:
					_damage_hero(e.dmg)
					audio.play("hit", -18.0, _rng.randf_range(0.85, 1.05))
				else:
					_damage_castle(e.wall_dmg)
					if game_state != "playing":
						return
				if not e.alive:
					continue
		e.tick_visual(dt, moving)


func _healer_pulse(healer: Enemy) -> void:
	var best: Enemy = null
	var best_ratio: float = 0.999
	for e in enemies:
		if not e.alive or e == healer:
			continue
		if e.position.distance_to(healer.position) > healer.heal_range:
			continue
		if e.hp_ratio() < best_ratio:
			best_ratio = e.hp_ratio()
			best = e
	if best == null:
		return
	var amount: float = best.max_hp * healer.heal_power
	best.heal(amount)
	fx.add_ring(best.position + Vector2(0.0, -30.0 * best.body_scale), 8.0, 34.0, Color(0.55, 0.9, 0.6, 0.75), 0.4, 3.0)
	fx.add_text(best.position + Vector2(0.0, -72.0 * best.body_scale), "+%d" % int(round(amount)), Color("#8fe08a"), 14, 0.6, -30.0)


func _damage_enemy(enemy: Enemy, amount: float, pierce: float, crit: bool, source: String) -> void:
	if not enemy.alive or amount <= 0.0:
		return
	var eff_armor: float = clampf(enemy.armor - pierce, 0.0, 0.9)
	var dealt: float = amount * (1.0 - eff_armor)
	enemy.take_raw_damage(dealt)
	var show_number: bool = true
	var color: Color = Color("#fff2d0")
	var size: int = 16
	var serif: bool = false
	match source:
		"archer":
			show_number = crit
			if crit:
				color = Color("#ffd35a")
				size = 22
				serif = true
		"hero":
			color = Color("#c8f0b8")
			size = 17
		"ability":
			color = Color("#ffd9a0")
			size = 18
		"minion":
			color = Color("#d8f0c8")
			size = 15
		"skill":
			color = Color("#ffa25c")
			size = 22
			serif = true
		"burn":
			show_number = false
	if show_number:
		var top: float = -78.0 * enemy.body_scale
		fx.add_text(enemy.position + Vector2(_rng.randf_range(-10.0, 10.0), top), str(int(round(dealt))), color, size, 0.7, -44.0, 20.0, serif)
	if enemy.hp <= 0.0:
		_kill_enemy(enemy)


func _kill_enemy(enemy: Enemy) -> void:
	if not enemy.alive:
		return
	var gold: int = int(round(enemy.bounty * state.stat("gold_mult")))
	state.kills += 1
	var pid: String = currencies.primary_id()
	var added: int = currencies.grant(state, pid, gold, "kill")
	notify_currency_changed(pid, added, "kill")
	var was_boss: bool = enemy.is_boss
	var center: Vector2 = enemy.position + Vector2(0.0, -34.0 * enemy.body_scale)
	fx.add_coin_burst(center, gold)
	fx.add_burst(center, Color("#d9c7a3"), 10 if not was_boss else 26, 150.0 if not was_boss else 260.0, 0.5, 3.2, 160.0, "smoke")
	audio.play("die", -14.0, _rng.randf_range(0.85, 1.1))
	audio.play("coin", -16.0, _rng.randf_range(0.95, 1.15))
	enemy.start_death()
	add_trauma(0.06)
	if was_boss:
		active_boss = null
		add_trauma(0.75)
		fx.add_banner("斩获 %s!" % enemy.display_name, "首领伏诛 · 赏金 +%d" % gold, Palette.GOLD, 2.0)
		audio.play("recruit", -4.0)
	refresh_ui()
	var payload: Dictionary = {
		"type": enemy.type_id, "name": enemy.display_name, "bounty": gold,
		"kills": state.kills, "is_boss": was_boss, "wave": state.wave,
	}
	if was_boss:
		emit_event("boss_killed", payload)
	emit_event("enemy_killed", payload)


func _damage_castle(amount: float) -> void:
	if state == null:
		return
	state.take_damage(amount)
	castle.flash_hit()
	var max_hp: float = maxf(state.wall_max_hp(), 0.001)
	castle.set_hp_ratio(state.castle_hp / max_hp)
	add_trauma(clampf(amount / 55.0, 0.14, 0.55))
	fx.add_text(Vector2(db.wall_x - 46.0 + _rng.randf_range(-16.0, 16.0), db.ground_y - 64.0), "-%d" % int(round(amount)), Color("#ff8a6a"), 20, 0.8, -42.0, 24.0, true)
	audio.play("wall_hit", -8.0, _rng.randf_range(0.9, 1.08))
	refresh_ui()
	emit_event("wall_damaged", {"amount": amount, "ratio": state.castle_hp / max_hp, "wave": state.wave})
	if state.castle_hp <= 0.0:
		_game_over()


# =====================================================================
# Headless autoplay helpers (tests / balance)
# =====================================================================

func debug_start(seed_value: int = 12345, auto_buy: bool = true, auto_skills: bool = true) -> void:
	_rng.seed = seed_value
	_debug_auto_buy = auto_buy
	_debug_auto_skills = auto_skills
	_debug_ai_timer = 0.0
	auto_battle = true
	start_new_game()


func debug_autoplay(max_seconds: float = 900.0, max_wave: int = 60, dt: float = 0.05) -> Dictionary:
	var elapsed: float = 0.0
	while game_state == "playing" and elapsed < max_seconds and state.wave <= max_wave:
		if _awaiting_relic():
			choose_relic(state.relic_offer[0])
		auto_battle = true
		_debug_ai_timer -= dt
		if _debug_ai_timer <= 0.0:
			_debug_ai_timer = 0.35
			_debug_ai_tick()
		_step(dt)
		fx.update_fx(dt)
		elapsed += dt
		if game_state == "playing":
			_update_shake()
	return {
		"game_state": game_state,
		"wave": state.wave if state != null else 0,
		"kills": state.kills if state != null else 0,
		"gold": state.gold if state != null else 0,
		"currencies": state.currencies.duplicate() if state != null else {},
		"castle_hp": state.castle_hp if state != null else 0.0,
		"elapsed": elapsed,
		"upgrades": state.upgrades.duplicate() if state != null else {},
		"heroes": state.heroes.duplicate() if state != null else {},
		"garrison": state.garrison.duplicate() if state != null else [],
	}


func _debug_ai_tick() -> void:
	if state == null or game_state != "playing":
		return
	if _debug_auto_skills:
		_auto_cast_skills()
	if not _debug_auto_buy:
		return
	# Spend like a reasonable player: keep the wall standing, recruit heroes, then upgrade efficiently.
	if state.castle_hp < state.wall_max_hp() * 0.6 and upgrades.can_buy(state, "wall"):
		_on_upgrade_pressed("wall")
		return
	var recruit_priority: Array[String] = ["zhang_fei", "zhao_yun", "hua_tuo", "huang_zhong", "zhuge_liang"]
	for id in heroes.order():
		if not recruit_priority.has(id):
			recruit_priority.append(id)
	for id in recruit_priority:
		if heroes.has(id) and state.hero_level_of(id) == 0 and heroes.can_buy(state, id):
			_on_hero_pressed(id)
			return
	# Upgrade priority weighted by value; pick the cheapest affordable among the core tracks.
	var candidates: Array[String] = []
	for id in ["archer_dmg", "archer_speed", "pierce", "hero"]:
		if upgrades.has(id):
			candidates.append(id)
	candidates.sort_custom(func(a: String, b: String) -> bool: return _gold_cost(upgrades.cost(state, a)) < _gold_cost(upgrades.cost(state, b)))
	for id in candidates:
		if upgrades.can_buy(state, id):
			_on_upgrade_pressed(id)
			return
	for id in heroes.order():
		if state.hero_level_of(id) > 0 and heroes.can_buy(state, id):
			_on_hero_pressed(id)
			return


## Casts every ready stratagem once a real group of enemies (or a boss) is on the field.
func _auto_cast_skills() -> void:
	if enemies.size() < 5 and active_boss == null:
		return
	# Most impactful first (drum -> arrow rain -> rock -> fire, then any extras).
	var order: Array[String] = skills.order()
	for i in range(order.size() - 1, -1, -1):
		var sid: String = order[i]
		if sid == "drum" and drum_timer > 0.0:
			continue
		if sid == "arrow_rain" and arrow_rain_timer > 0.0:
			continue
		if float(skill_cooldowns.get(sid, 0.0)) <= 0.0 and skills.is_unlocked(state, sid):
			use_skill(sid)


func _gold_cost(cost: Dictionary) -> int:
	return int(cost.get(currencies.primary_id(), 0))
