extends SceneTree
## Headless logic tests for 汉末.起源: content database, mod overlay, service modules,
## event engine, run state and save migration.
## Run: godot --headless --path . --script res://tests/test_logic.gd

const TEST_SAVE := "user://test_save.json"
const TMP_MODS_A := "user://test_mods_a"
const TMP_MODS_B := "user://test_mods_b"
const TMP_MODS_C := "user://test_mods_c"
const TMP_MODS_D := "user://test_mods_d"

var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_cleanup_tmp()
	_test_content_load()
	_test_modules()
	_test_castle_module()
	_test_deploy_module()
	_test_content_overlay()
	_test_mod_dependencies()
	_test_validation_drops()
	_test_visuals()
	_test_font_coverage()
	_test_events()
	_test_run_state_purchases()
	_test_run_state_roundtrip()
	_test_save_manager()
	_test_balance_shape()
	_cleanup_tmp()
	_cleanup_test_save()
	print("RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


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


# ---------------------------------------------------------------------
# Helpers for temporary mod folders
# ---------------------------------------------------------------------

func _write_json(path: String, data: Variant) -> void:
	var dir_path: String = path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


func _write_text(path: String, text: String) -> void:
	var dir_path: String = path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _remove_dir_recursive(path: String) -> void:
	var abs_path: String = ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	var da: DirAccess = DirAccess.open(path)
	if da == null:
		return
	for f in da.get_files():
		DirAccess.remove_absolute(abs_path.path_join(f))
	for sub in da.get_directories():
		_remove_dir_recursive(path.path_join(sub))
	DirAccess.remove_absolute(abs_path)


func _cleanup_tmp() -> void:
	for d in [TMP_MODS_A, TMP_MODS_B, TMP_MODS_C, TMP_MODS_D]:
		_remove_dir_recursive(d)


func _make_patch_mod() -> void:
	var base: String = TMP_MODS_A.path_join("patch_mod")
	_write_json(base.path_join("mod.json"), {
		"id": "patch_mod", "name": "测试补丁", "version": "1.2.3", "author": "测试",
		"description": "覆盖 / 新增 / 删除 内容", "priority": 5, "enabled_by_default": true,
	})
	_write_json(base.path_join("content/currencies.json"), [
		{"id": "jade", "name": "玉璧", "glyph": "玉", "color": "#8ad0c0", "start": 5, "cap": 20, "primary": false},
	])
	_write_json(base.path_join("content/upgrades.json"), [
		{"id": "archer_dmg", "base_cost": {"gold": 10}},
		{"id": "test_up", "name": "测试强化", "glyph": "测", "short": "弓弩手伤害 +1",
			"base_cost": {"gold": 20}, "growth": 1.0, "accent": "#ffffff",
			"effects": [{"stat": "archer_damage", "add_per_level": 1.0}]},
	])
	_write_json(base.path_join("content/heroes.json"), [
		{"id": "hua_tuo", "remove": true},
		{"id": "test_hero", "name": "测试武将", "title": "试炼", "glyph": "试", "visual": "test_hero",
			"accent": "#c98a5a", "desc": "测试用武将", "recruit_cost": {"gold": 10, "jade": 2},
			"upgrade_base": {"gold": 5}, "upgrade_growth": 1.2, "max_level": 3,
			"unlock": {"wave": 1},
			"ability": {"cooldown": 2.0, "requires_hit": true, "actions": [
				{"op": "damage_front", "damage": 10, "pierce": 0.0, "source": "ability"},
			]}},
	])
	_write_json(base.path_join("content/skills.json"), [
		{"id": "test_skill", "name": "测试计策", "key": "T", "alt_key": "9", "cooldown": 5.0,
			"unlock": {"wave": 1}, "accent": "#ffffff", "desc": "测试",
			"actions": [{"op": "grant_currency", "currency": "jade", "amount": 1}]},
	])
	_write_json(base.path_join("content/notices.json"), [
		{"id": "test_title", "placement": "title", "priority": 99, "title": "测试公告", "body": "测试正文", "color": "#ffffff"},
	])
	_write_json(base.path_join("content/events.json"), [
		{"id": "test_flag", "trigger": "wave_start", "conditions": [{"type": "wave", "gte": 2}],
			"actions": [{"op": "set_flag", "key": "test_flag"}]},
		{"id": "test_interval", "trigger": "interval", "every": 1.0,
			"actions": [{"op": "grant_currency", "currency": "jade", "amount": 1}]},
	])
	_write_json(base.path_join("content/levels.json"), {
		"defaults": {"pool": [{"type": "huangjin", "unlock": 1, "weight": 1.0}]},
		"stages": [
			{"id": "test_stage", "name": "测试关", "order": 2, "waves": 5, "boss_every": 0,
				"prep_first": 1.0, "prep": 2.0, "clear_bonus": {"currency": "gold", "base": 10, "per_wave": 2},
				"scaling": {"hp": 1.1, "bounty": 1.05, "dmg": 1.02, "wall_dmg": 1.0}},
		],
	})


# ---------------------------------------------------------------------

func _test_content_load() -> void:
	var db: ContentDB = ContentDB.shared()
	_eq(db.errors.size(), 0, "base content has no errors: %s" % str(db.errors))
	_eq(db.currency_order.size(), 1, "base has 1 currency")
	_eq(db.primary_currency_id, "gold", "primary currency is gold")
	_eq(db.upgrade_order.size(), 6, "base has 6 upgrades")
	_eq(db.hero_order.size(), 15, "base has 15 heroes")
	_eq(db.enemy_order.size(), 11, "base has 11 enemies")
	_eq(db.boss_order.size(), 5, "base has 5 bosses")
	_eq(db.skill_order.size(), 4, "base has 4 skills")
	_eq(db.event_order.size(), 7, "base has 7 events")
	_eq(db.stage_order.size(), 1, "base has 1 stage")
	_eq(db.default_stage_id, "hulao", "default stage hulao")
	_ok(db.loaded_packs.size() >= 1, "base pack listed")
	_eq(String(db.loaded_packs[0]["id"]), "han_castle_base", "base pack id")
	# Config mirrors.
	_ok(absf(db.view_w - 1280.0) < 0.01 and absf(db.view_h - 720.0) < 0.01, "view size mirrored")
	_eq(db.archer_count, 6, "archer count")
	_eq(db.archer_spots.size(), db.archer_count, "archer spot count matches count")
	_eq(db.wall_hero_spots.size(), 15, "wall has 15 planned hero slots")
	_eq(db.main_hero_name, "关羽", "main hero name")
	_eq(db.early_call_base, 8, "early call base")
	_eq(db.early_call_per_second, 2, "early call per second")
	_eq(db.base_stats.size() >= 9, true, "base stats mirrored")
	_ok(db.primary_currency() == "gold", "primary_currency()")
	_ok(db.color_of("#ff0000").r > 0.99, "color_of parses hex")
	_ok(db.color_of("not-a-color", Color(0.5, 0.5, 0.5)).is_equal_approx(Color(0.5, 0.5, 0.5)), "color_of fallback")
	# Unlock rules.
	var rs := RunState.new(db)
	_ok(db.unlock_ok({"wave": 1}, rs), "wave 1 unlock ok at wave 1")
	_ok(not db.unlock_ok({"wave": 4}, rs), "wave 4 unlock blocked at wave 1")
	rs.wave = 4
	_ok(db.unlock_ok({"wave": 4}, rs), "wave 4 unlock ok at wave 4")
	_ok(not db.unlock_ok({"flag": "x"}, rs), "flag unlock blocked")
	rs.flags["x"] = true
	_ok(db.unlock_ok({"flag": "x"}, rs), "flag unlock ok")
	_ok(not db.unlock_ok({"hero": "zhang_fei"}, rs), "hero unlock blocked")
	rs.heroes["zhang_fei"] = 1
	_ok(db.unlock_ok({"hero": "zhang_fei"}, rs), "hero unlock ok")
	_ok(db.unlock_label({"wave": 3}).contains("3"), "unlock label mentions wave")
	# compute_stats.
	var s0: Dictionary = db.compute_stats({})
	_ok(absf(float(s0["archer_damage"]) - 14.0) < 0.001, "base archer damage")
	_ok(absf(float(s0["archer_interval"]) - 1.15) < 0.001, "base archer interval")
	var s3: Dictionary = db.compute_stats({"archer_dmg": 2, "archer_speed": 2, "pierce": 100})
	_ok(absf(float(s3["archer_damage"]) - 24.0) < 0.001, "archer_dmg adds 5/level")
	_ok(float(s3["archer_interval"]) < 1.15, "archer_speed lowers interval")
	_ok(absf(float(s3["archer_pierce"]) - 0.8) < 0.001, "pierce respects cap 0.8")
	_ok(absf(float(s3["archer_crit_chance"]) - 0.65) < 0.001, "crit chance respects cap 0.65")


func _test_modules() -> void:
	var db: ContentDB = ContentDB.shared()
	var cm := CurrencyModule.new(db)
	var um := UpgradeModule.new(db, cm)
	var hm := HeroModule.new(db, cm)
	var sm := SkillModule.new(db, cm)
	var em := EnemyModule.new(db)
	var stm := StageModule.new(db, em)
	var nm := NoticeModule.new(db)

	# --- CurrencyModule ---
	_eq(cm.primary_id(), "gold", "currency primary id")
	_eq(cm.name_of("gold"), "铜钱", "currency name")
	_eq(cm.glyph_of("gold"), "钱", "currency glyph")
	_eq(cm.start_amount("gold"), 200, "currency start")
	_eq(cm.cap_of("gold"), 0, "currency cap unlimited")
	_eq(cm.normalize(45), {"gold": 45}, "normalize number -> primary")
	_eq(cm.normalize({"gold": 240}), {"gold": 240}, "normalize dict")
	_eq(cm.normalize(null), {}, "normalize null")
	_eq(cm.normalize(-5), {}, "normalize negative")
	_eq(cm.format_cost({"gold": 45}), "45 铜钱", "format cost")
	_eq(cm.format_cost({}), "免费", "format free cost")
	_eq(cm.shortage_message({"gold": 45}), "铜钱不足", "shortage message")
	var rs := RunState.new(db)
	_eq(cm.balance(rs, "gold"), 200, "balance start")
	_ok(cm.can_afford(rs, {"gold": 200}), "can afford exact")
	_ok(not cm.can_afford(rs, {"gold": 201}), "cannot afford over")
	_ok(not cm.spend(rs, {"gold": 201}), "spend rejected when short")
	_eq(rs.gold, 200, "balance unchanged after rejected spend")
	_ok(cm.spend(rs, {"gold": 50}), "spend ok")
	_eq(rs.gold, 150, "balance after spend")
	_eq(cm.grant(rs, "gold", 30, "test"), 30, "grant returns added")
	_eq(rs.gold, 180, "balance after grant")
	_eq(int(rs.total_earned["gold"]), 30, "grant tracks total_earned")
	_eq(cm.grant(rs, "gold", 0), 0, "grant zero ignored")
	_eq(cm.grant(rs, "nope", 10), 0, "grant unknown currency ignored")
	_eq(cm.grant_all(rs, {"gold": 20}), {"gold": 20}, "grant_all")
	_eq(rs.gold, 200, "grant_all balance")

	# --- UpgradeModule ---
	_eq(um.order().size(), 6, "upgrade order")
	_ok(um.has("archer_dmg") and not um.has("nope"), "upgrade has")
	var c0: Dictionary = um.cost(rs, "archer_dmg")
	_eq(c0, {"gold": 45}, "archer_dmg base cost")
	_eq(um.can_buy(rs, "archer_dmg"), true, "can buy at start")
	var before_dmg: float = rs.archer_damage()
	var res: Dictionary = um.buy(rs, "archer_dmg")
	_ok(bool(res["ok"]), "upgrade buy ok")
	_eq(int(res["level"]), 1, "upgrade level 1")
	_eq(rs.gold, 200 - 45, "upgrade cost deducted")
	_eq(int(um.cost(rs, "archer_dmg")["gold"]), 52, "upgrade cost grows (45*1.16=52)")
	_ok(rs.archer_damage() > before_dmg, "upgrade raises stat")
	_ok(not um.can_buy(rs, "nope"), "unknown upgrade cannot buy")
	_ok(not bool(um.buy(rs, "nope")["ok"]), "unknown upgrade buy fails")
	var rs_broke := RunState.new(db)
	rs_broke.gold = 0
	_ok(not bool(um.buy(rs_broke, "archer_dmg")["ok"]), "no gold no buy")
	_eq(rs_broke.gold, 0, "gold stays zero")
	# wall upgrade repairs
	var rs_wall := RunState.new(db)
	rs_wall.take_damage(400.0)
	var hp_before: float = rs_wall.castle_hp
	var max_before: float = rs_wall.wall_max_hp()
	rs_wall.gold = 99999
	var res_wall: Dictionary = um.buy(rs_wall, "wall")
	_ok(bool(res_wall["ok"]), "wall upgrade ok")
	_ok(absf(rs_wall.wall_max_hp() - (max_before + 140.0)) < 0.001, "wall max +140")
	_ok(absf(rs_wall.castle_hp - (hp_before + 140.0)) < 0.001, "wall repaired by upgrade")
	_ok(absf(float(res_wall["wall_healed"]) - 140.0) < 0.001, "buy reports wall_healed")
	# hero upgrade reports hero_max_gained
	var rs_hero := RunState.new(db)
	rs_hero.gold = 99999
	var res_h: Dictionary = um.buy(rs_hero, "hero")
	_ok(bool(res_h["ok"]), "hero upgrade ok")
	_ok(absf(float(res_h["hero_max_gained"]) - 30.0) < 0.001, "buy reports hero_max_gained")
	_ok(absf(rs_hero.hero_max_hp() - 250.0) < 0.001, "hero max hp +30")
	_ok(absf(rs_hero.hero_damage() - 38.0) < 0.001, "hero damage +8")
	_ok(um.stats(rs_hero).has("archer_damage"), "upgrade stats mirror")

	# --- HeroModule ---
	_eq(hm.order().size(), 15, "hero order")
	_eq(hm.max_level("zhang_fei"), 0, "unlimited max level = 0")
	_eq(hm.cooldown("zhang_fei"), 5.0, "hero cooldown")
	_eq(hm.requires_hit("zhang_fei"), true, "zhang_fei requires hit")
	_eq(hm.requires_hit("hua_tuo"), false, "hua_tuo passive")
	_ok(hm.actions("zhao_yun").size() > 0, "hero actions non-empty")
	var rs_h := RunState.new(db)
	rs_h.gold = 5000
	_eq(hm.cost(rs_h, "zhang_fei"), {"gold": 240}, "recruit cost")
	_ok(not hm.is_recruited(rs_h, "zhang_fei"), "not recruited at start")
	var rb: Dictionary = hm.buy(rs_h, "zhang_fei")
	_ok(bool(rb["ok"]) and bool(rb["recruited"]), "recruit zhang_fei")
	_eq(rs_h.hero_level_of("zhang_fei"), 1, "hero level 1")
	_eq(rs_h.gold, 5000 - 240, "recruit cost deducted")
	var up_cost: Dictionary = hm.cost(rs_h, "zhang_fei")
	_eq(int(up_cost["gold"]), 110, "upgrade base cost at level 1")
	_ok(bool(hm.buy(rs_h, "zhang_fei")["ok"]), "upgrade zhang_fei")
	_eq(rs_h.hero_level_of("zhang_fei"), 2, "hero level 2")
	_eq(rs_h.gold, 5000 - 240 - 110, "hero upgrade cost deducted")
	_eq(int(hm.cost(rs_h, "zhang_fei")["gold"]), int(round(110.0 * 1.18)), "hero upgrade cost grows")
	_ok(not hm.can_buy(rs_h, "nope"), "unknown hero rejected")
	_ok(hm.unlocked_ids(rs_h).size() == 6, "6 base heroes unlocked at wave 1")

	# --- SkillModule ---
	_eq(sm.order().size(), 4, "skill order")
	_eq(sm.name_of("fire"), "火攻", "skill name")
	_eq(sm.cooldown("fire"), 18.0, "skill cooldown")
	_eq(sm.keys_of("fire"), ["Q", "1"], "skill keys")
	_eq(sm.id_for_key("Q"), "fire", "id_for_key Q")
	_eq(sm.id_for_key("1"), "fire", "id_for_key 1")
	_eq(sm.id_for_key("R"), "drum", "id_for_key R")
	_eq(sm.id_for_key("Z"), "", "id_for_key unknown")
	_eq(sm.cost(rs_h, "fire"), {}, "free skill cost empty")
	_ok(sm.can_afford(rs_h, "fire"), "free skill affordable")
	_ok(sm.is_unlocked(rs_h, "fire"), "fire unlocked at wave 1")
	_ok(not sm.is_unlocked(rs_h, "arrow_rain"), "arrow_rain locked at wave 1")
	_eq(sm.unlock_wave("arrow_rain"), 4, "arrow_rain unlock wave 4")
	_eq(sm.unlock_wave("drum"), 7, "drum unlock wave 7")
	rs_h.wave = 7
	_ok(sm.is_unlocked(rs_h, "arrow_rain") and sm.is_unlocked(rs_h, "drum"), "skills unlocked at wave 7")
	_ok(sm.actions("fire").size() > 0, "skill actions")
	_ok(sm.accent("fire").r > 0.8, "skill accent color")

	# --- EnemyModule ---
	_eq(em.order().size(), 11, "enemy order")
	_eq(em.boss_order().size(), 5, "boss order")
	_ok(em.is_boss("zhang_jiao") and not em.is_boss("huangjin"), "is_boss")
	_eq(em.display_name("huangjin"), "黄巾流寇", "enemy display name")
	_eq(em.visual_of("huangjin"), "huangjin", "enemy visual")
	var cols: Dictionary = em.colors_of("huangjin")
	_ok((cols["turban"] as Color).r > 0.5, "enemy colors parsed")
	for tid in em.order():
		var s1: Dictionary = stm.enemy_scaled_stats("hulao", tid, 1)
		var s10: Dictionary = stm.enemy_scaled_stats("hulao", tid, 10)
		_ok(float(s10["max_hp"]) > float(s1["max_hp"]), "%s hp grows" % tid)
		_ok(int(s10["bounty"]) > int(s1["bounty"]), "%s bounty grows" % tid)
		_ok(float(s1["max_hp"]) > 0.0 and float(s1["speed"]) > 0.0, "%s base stats positive" % tid)
		_ok(float(s1["wall_dmg"]) > 0.0, "%s wall_dmg positive" % tid)
	for bid in em.boss_order():
		var b: Dictionary = stm.enemy_scaled_stats("hulao", bid, 30)
		_ok(bool(b["is_boss"]), "%s flagged boss" % bid)
		_ok(float(b["max_hp"]) > 1000.0, "%s wave 30 hp substantial" % bid)
		_ok(String(b["title"]) != "", "%s has title" % bid)
	var sample: Dictionary = stm.enemy_scaled_stats("hulao", "huangjin", 5)
	for key in ["type", "name", "title", "visual", "is_boss", "max_hp", "speed", "armor", "bounty",
			"dmg", "atk_interval", "wall_dmg", "radius", "scale", "spacing",
			"heal_power", "heal_interval", "heal_range", "turban", "cloth", "accent"]:
		_ok(sample.has(key), "scaled stats has key " + key)
	_ok(stm.enemy_scaled_stats("hulao", "nope", 1).is_empty(), "unknown enemy stats empty")

	# --- StageModule ---
	_eq(stm.default_stage_id(), "hulao", "stage default id")
	_eq(stm.display_name(), "虎牢关", "stage name")
	_eq(stm.waves_total(), 30, "stage waves 30")
	_eq(stm.is_endless(), true, "stage endless")
	_ok(absf(stm.prep_first() - 3.0) < 0.001 and absf(stm.prep_time() - 4.0) < 0.001, "prep timers")
	_eq(stm.boss_every(), 10, "boss every 10")
	_eq(stm.boss_list().size(), 5, "boss list size")
	_eq(stm.clear_bonus_currency(), "gold", "clear bonus currency")
	_eq(stm.wave_clear_bonus("hulao", 1), 33, "wave 1 clear bonus 25+8")
	_eq(stm.wave_clear_bonus("hulao", 10), 105, "wave 10 clear bonus 25+80")
	_ok(stm.wave_is_boss("hulao", 10) and not stm.wave_is_boss("hulao", 9), "wave_is_boss")
	_eq(stm.boss_for_wave("hulao", 10), "zhang_jiao", "wave 10 boss")
	_eq(stm.boss_for_wave("hulao", 20), "hua_xiong", "wave 20 boss")
	_eq(stm.boss_for_wave("hulao", 30), "lv_bu", "wave 30 boss")
	_eq(stm.boss_for_wave("hulao", 40), "dong_zhuo", "wave 40 boss")
	_eq(stm.boss_for_wave("hulao", 50), "tiangong", "wave 50 boss")
	_eq(stm.boss_for_wave("hulao", 60), "zhang_jiao", "wave 60 boss cycles")
	_eq(stm.boss_for_wave("hulao", 9), "", "no boss on normal wave")
	_ok(stm.hp_mult("hulao", 10) > 3.0 and stm.bounty_mult("hulao", 10) < stm.hp_mult("hulao", 10), "scaling multipliers")

	# --- DefeatModule ---
	var dm := DefeatModule.new(db, stm)
	var p9: Dictionary = dm.plan("hulao", 9)
	_eq(int(p9["retry_wave"]), 9, "normal defeat retries same wave")
	_eq(bool(p9["is_boss"]), false, "wave 9 is not a boss wave")
	_eq(int(p9["farm_wave"]), 0, "normal defeat has no farm wave")
	var p10: Dictionary = dm.plan("hulao", 10)
	_eq(bool(p10["is_boss"]), true, "wave 10 is a boss wave")
	_eq(int(p10["retry_wave"]), 10, "boss defeat retries boss wave")
	_eq(int(p10["farm_wave"]), 9, "boss defeat can farm previous normal wave")
	_eq(int(dm.plan("hulao", 20)["farm_wave"]), 19, "wave 20 farm wave 19")
	_eq(int(dm.plan("hulao", 1)["retry_wave"]), 1, "wave 1 retry clamps to 1")
	_eq(dm.previous_normal_wave("hulao", 10), 9, "previous_normal_wave 10 -> 9")
	_eq(dm.previous_normal_wave("hulao", 9), 8, "previous_normal_wave 9 -> 8")
	_eq(dm.previous_normal_wave("hulao", 1), 0, "previous_normal_wave 1 -> 0")
	var rs_d := RunState.new(db)
	rs_d.gold = 500
	rs_d.upgrades["archer_dmg"] = 3
	rs_d.wave = 10
	rs_d.take_damage(999999.0)
	_eq(rs_d.castle_hp, 0.0, "wall destroyed before retry")
	dm.prepare_retry(rs_d, 9)
	_eq(rs_d.wave, 9, "prepare_retry sets target wave")
	_ok(absf(rs_d.castle_hp - rs_d.wall_max_hp()) < 0.001, "prepare_retry restores full wall")
	_eq(rs_d.gold, 500, "prepare_retry keeps gold")
	_eq(rs_d.upgrade_level("archer_dmg"), 3, "prepare_retry keeps upgrades")
	dm.prepare_retry(rs_d, 0)
	_eq(rs_d.wave, 1, "prepare_retry clamps wave to 1")
	dm.prepare_retry(null, 5)
	_ok(true, "prepare_retry tolerates null state")

	# --- NoticeModule ---
	var titles: Array[Dictionary] = nm.title_notices()
	_eq(titles.size(), 3, "3 title notices")
	_ok(int(titles[0]["priority"]) >= int(titles[1]["priority"]) and int(titles[1]["priority"]) >= int(titles[2]["priority"]), "title notices sorted by priority")
	_ok(nm.has("opening") and not nm.has("nope"), "notice has")
	_eq(nm.format_text("斩将获军功 +{n}", {"n": 2}), "斩将获军功 +2", "format_text simple")
	_eq(nm.format_text("伤害 {x:%.1f}", {"x": 12.345}), "伤害 12.3", "format_text format")
	_eq(nm.format_text("第{wave}波", {}), "第波", "format_text missing key")
	_eq(nm.play("nope", null), false, "play unknown notice false")
	_eq(nm.play("title_welcome", null), false, "play title notice false")


func _test_castle_module() -> void:
	var db: ContentDB = ContentDB.shared()
	var cm := CurrencyModule.new(db)
	var hm := HeroModule.new(db, cm)
	var castle := CastleModule.new(db)
	hm.castle = castle
	# --- Slots & roles ---
	_eq(castle.slot_count(), db.wall_hero_spots.size(), "castle slot count matches content")
	_eq(castle.role_of("zhang_fei"), "attack", "role_of attack")
	_eq(castle.role_of("cao_cao"), "buff", "role_of buff")
	_eq(castle.role_of("zuo_ci"), "summon", "role_of summon")
	_eq(castle.role_of("hua_tuo"), "support", "role_of support")
	_eq(castle.role_of("nope"), "attack", "unknown hero role defaults to attack")
	_eq(castle.role_label("zhang_fei"), "攻击", "role label attack")
	_eq(castle.role_label("cao_cao"), "增益", "role label buff")
	_eq(castle.role_label("zuo_ci"), "召唤", "role label summon")
	_eq(castle.role_label("hua_tuo"), "辅助", "role label support")
	_eq(castle.role_label("nope"), "攻击", "unknown role label falls back to attack")
	for op in ["arrow_volley", "chain_lightning", "arcane_burst", "summon"]:
		_ok(ActionRunner.KNOWN_OPS.has(op), "action runner knows op " + op)
	# --- Assign / reserve ---
	var rs := RunState.new(db)
	_eq(rs.garrison.size(), db.wall_hero_spots.size(), "new state garrison sized to slots")
	_eq(castle.first_empty_slot(rs), 0, "first empty slot 0")
	_ok(not castle.assign(rs, "zhang_fei"), "cannot assign an unrecruited hero")
	_ok(castle.slot_pos(0) == db.wall_hero_spots[0], "slot_pos mirrors content positions")
	_ok(castle.slot_pos(999) == Vector2.ZERO and castle.slot_pos(-1) == Vector2.ZERO, "invalid slot_pos returns zero")
	rs.gold = 99999
	rs.heroes["zhang_fei"] = 1
	rs.heroes["cao_cao"] = 1
	rs.heroes["zuo_ci"] = 1
	rs.heroes["xun_yu"] = 1
	# HeroModule.buy auto-garrisons a fresh recruit and keeps the slot on upgrades.
	_ok(bool(hm.buy(rs, "zhao_yun")["ok"]), "buy zhao_yun")
	_eq(castle.slot_of(rs, "zhao_yun"), 0, "buy auto-garrisons to slot 0")
	_ok(bool(hm.buy(rs, "zhao_yun")["ok"]), "upgrade zhao_yun")
	_eq(castle.slot_of(rs, "zhao_yun"), 0, "upgrading keeps the hero's slot")
	_ok(castle.assign(rs, "zhang_fei"), "assign zhang_fei to first empty slot")
	_eq(castle.slot_of(rs, "zhang_fei"), 1, "zhang_fei takes slot 1")
	_ok(castle.assign(rs, "zhang_fei"), "re-assign with default slot is a no-op success")
	_eq(castle.slot_of(rs, "zhang_fei"), 1, "already-garrisoned hero keeps its slot")
	_ok(castle.is_garrisoned(rs, "zhang_fei") and not castle.is_garrisoned(rs, "cao_cao"), "is_garrisoned reflects the wall")
	# Assigning onto an occupied slot displaces the occupant to reserve.
	_ok(castle.assign(rs, "cao_cao", 1), "assign cao_cao onto occupied slot 1")
	_eq(castle.slot_of(rs, "cao_cao"), 1, "cao_cao takes slot 1")
	_eq(castle.slot_of(rs, "zhang_fei"), -1, "zhang_fei displaced to reserve")
	var res_ids: Array[String] = castle.reserve_ids(rs)
	_eq(res_ids.size(), 3, "displaced and never-assigned heroes wait in reserve")
	_eq(res_ids[0], "zhang_fei", "reserve lists zhang_fei first (hero_order)")
	_eq(res_ids[1], "xun_yu", "reserve keeps hero_order for the rest")
	# Swap two slots.
	castle.assign(rs, "zuo_ci", 2)
	_ok(castle.swap(rs, 1, 2), "swap slots 1 and 2")
	_eq(castle.hero_at(rs, 1), "zuo_ci", "swap moves zuo_ci to slot 1")
	_eq(castle.hero_at(rs, 2), "cao_cao", "swap moves cao_cao to slot 2")
	_ok(not castle.swap(rs, 1, 1), "swap same slot refused")
	_ok(not castle.swap(rs, -1, 2), "swap negative slot refused")
	_ok(not castle.swap(rs, 0, 999), "swap out of range refused")
	# Unassign and auto_garrison.
	_ok(castle.unassign(rs, "zuo_ci"), "unassign zuo_ci")
	_eq(castle.slot_of(rs, "zuo_ci"), -1, "zuo_ci in reserve")
	_ok(not castle.unassign(rs, "zuo_ci"), "unassigning a reserve hero returns false")
	_eq(castle.first_empty_slot(rs), 1, "slot 1 is the first empty slot")
	castle.auto_garrison(rs)
	_eq(castle.slot_of(rs, "zhang_fei"), 1, "auto_garrison fills first empty slot with earliest reserve hero")
	_eq(castle.slot_of(rs, "xun_yu"), 3, "auto_garrison places the next reserve hero in slot 3")
	_eq(castle.slot_of(rs, "zuo_ci"), 4, "auto_garrison places the last reserve hero in slot 4")
	_eq(castle.reserve_ids(rs).size(), 0, "no reserves left after auto_garrison")
	_eq(castle.garrisoned_ids(rs).size(), 5, "five heroes on the wall")
	# Assigning to an out-of-range slot fails and leaves the roster untouched.
	_ok(not castle.assign(rs, "cao_cao", 999), "assign out-of-range slot refused")
	_eq(castle.slot_of(rs, "cao_cao"), 2, "hero keeps its slot after refused assign")
	# --- Passive auras ---
	var rs_aura := RunState.new(db)
	rs_aura.heroes["xun_yu"] = 1
	_ok(castle.aura_stats(rs_aura).is_empty(), "no aura while xun_yu is not garrisoned")
	_ok(absf(castle.aura_value(rs_aura, "archer_damage", 20.0) - 20.0) < 0.001, "aura_value passthrough without aura")
	_ok(castle.assign(rs_aura, "xun_yu"), "garrison xun_yu")
	var stats: Dictionary = castle.aura_stats(rs_aura)
	_ok(stats.has("archer_damage") and stats.has("archer_crit_chance") and stats.has("hero_cooldown"), "xun_yu aura stats present")
	_ok(absf(castle.aura_value(rs_aura, "archer_damage", 20.0) - 22.4) < 0.001, "aura_value scales archer damage 20*1.12")
	_ok(absf(castle.aura_value(rs_aura, "archer_crit_chance", 0.1) - 0.16) < 0.001, "aura_value adds crit chance 0.1+0.06")
	_ok(absf(castle.aura_value(rs_aura, "hero_cooldown", 1.0) - 0.90) < 0.001, "aura_value scales cooldown to 0.90")
	rs_aura.heroes["xun_yu"] = 3
	_ok(absf(castle.aura_value(rs_aura, "archer_damage", 20.0) - 20.0 * 1.16) < 0.001, "damage aura scales per level (lvl3 -> 1.16)")
	_ok(absf(castle.aura_value(rs_aura, "archer_crit_chance", 0.1) - 0.18) < 0.001, "crit aura scales per level (lvl3 -> +0.08)")
	_ok(absf(castle.aura_value(rs_aura, "hero_cooldown", 1.0) - 0.87) < 0.001, "cooldown aura scales per level (lvl3 -> 0.87)")
	rs_aura.heroes["xun_yu"] = 50
	_ok(absf(castle.aura_value(rs_aura, "hero_cooldown", 1.0) - 0.55) < 0.001, "cooldown aura clamps at min 0.55")
	castle.unassign(rs_aura, "xun_yu")
	rs_aura.heroes["xun_yu"] = 1
	_ok(castle.aura_stats(rs_aura).is_empty(), "stepping the aura hero down clears the aura")
	# Non-aura heroes contribute nothing.
	rs_aura.heroes["zhang_fei"] = 1
	castle.assign(rs_aura, "zhang_fei")
	_ok(castle.aura_stats(rs_aura).is_empty(), "non-aura hero adds no aura stats")


class FakeEnemy extends RefCounted:
	var position: Vector2 = Vector2.ZERO
	var alive: bool = true

	func _init(x: float, is_alive: bool = true) -> void:
		position = Vector2(x, 0.0)
		alive = is_alive


func _test_deploy_module() -> void:
	# --- Target picking: nearest living enemy inside the acquire line ---
	var enemies: Array = [
		FakeEnemy.new(700.0), FakeEnemy.new(620.0), FakeEnemy.new(500.0, false), FakeEnemy.new(640.0),
	]
	var picked: Variant = DeployModule.pick_target(400.0, enemies, 660.0)
	_ok(picked != null and absf(float(picked.position.x) - 620.0) < 0.01, "pick_target selects the nearest living enemy within the acquire line")
	_ok(DeployModule.pick_target(400.0, enemies, 600.0) == null, "pick_target ignores enemies beyond the acquire line")
	_ok(DeployModule.pick_target(400.0, [FakeEnemy.new(500.0, false)], 660.0) == null, "pick_target ignores dead enemies")
	var tie: Array = [FakeEnemy.new(500.0), FakeEnemy.new(300.0)]
	var tied: Variant = DeployModule.pick_target(400.0, tie, 660.0)
	_ok(tied != null and absf(float(tied.position.x) - 300.0) < 0.01, "pick_target breaks ties toward the front (smaller x)")
	_eq(DeployModule.pick_target(400.0, [], 660.0), null, "pick_target returns null with no enemies")
	_ok(DeployModule.pick_target(400.0, [FakeEnemy.new(100.0)], 660.0, 200.0) == null, "pick_target respects min_x")
	# --- Desired positions clamp between home line and max advance line ---
	_ok(absf(DeployModule.melee_desired_x(382.0, 572.0, 600.0, 46.0) - 554.0) < 0.01, "melee desired x stops stop_gap left of the target")
	_ok(absf(DeployModule.melee_desired_x(382.0, 572.0, 660.0, 46.0) - 572.0) < 0.01, "melee desired x clamps at max advance")
	_ok(absf(DeployModule.melee_desired_x(382.0, 572.0, 420.0, 46.0) - 382.0) < 0.01, "melee desired x clamps at the home line")
	_ok(absf(DeployModule.ranged_desired_x(394.0, 504.0, 620.0, 90.0) - 504.0) < 0.01, "ranged desired x clamps at max advance")
	_ok(absf(DeployModule.ranged_desired_x(394.0, 504.0, 440.0, 90.0) - 394.0) < 0.01, "ranged desired x clamps at the home line")
	_ok(absf(DeployModule.ranged_desired_x(394.0, 504.0, 560.0, 90.0) - 470.0) < 0.01, "ranged desired x keeps preferred gap")
	# --- Step / block helpers ---
	_ok(absf(DeployModule.step_toward_x(400.0, 500.0, 30.0) - 430.0) < 0.01, "step_toward_x moves by step")
	_ok(absf(DeployModule.step_toward_x(495.0, 500.0, 30.0) - 500.0) < 0.01, "step_toward_x never overshoots")
	_eq(DeployModule.step_toward_x(400.0, 500.0, -5.0), 400.0, "negative step is ignored")
	_ok(absf(DeployModule.block_x(500.0, 46.0) - 546.0) < 0.01, "block_x adds block_offset")
	# --- Content fields that drive deploy ranges ---
	var db: ContentDB = ContentDB.shared()
	_ok(float(db.main_hero.get("move_speed", 0.0)) > 0.0, "main_hero has move_speed")
	_ok(float(db.main_hero.get("max_advance", 0.0)) > 0.0, "main_hero has max_advance")
	_ok(float(db.main_hero.get("engage_range", 0.0)) > 0.0, "main_hero has engage_range")
	_ok(db.hero_x + float(db.main_hero.get("max_advance", 0.0)) < db.archer_range_x, "hero max advance line stays inside archer range")
	_ok(db.hero_x + float(db.main_hero.get("engage_range", 0.0)) >= db.archer_range_x, "hero acquire line reaches the archer range line")
	for hid in ["zuo_ci", "sun_ce", "liu_bei"]:
		var unit: Dictionary = {}
		for a in db.hero_def(hid).get("ability", {}).get("actions", []):
			if String(a.get("op", "")) == "summon":
				unit = a.get("unit", {})
		_ok(not unit.is_empty(), "%s has a summon unit" % hid)
		_ok(float(unit.get("engage_range", 0.0)) > 0.0, "%s summon has engage_range" % hid)
		_ok(float(unit.get("max_advance", 0.0)) > 0.0, "%s summon has max_advance" % hid)
		_ok(unit.has("preferred_gap"), "%s summon has preferred_gap" % hid)


func _test_content_overlay() -> void:
	_make_patch_mod()
	var mods: Array[Dictionary] = ModLoader.scan([TMP_MODS_A])
	_eq(mods.size(), 1, "scan finds one mod")
	var man: Dictionary = mods[0]["manifest"]
	_eq(String(man.get("id", "")), "patch_mod", "manifest id")
	_eq(String(man.get("version", "")), "1.2.3", "manifest version")
	_eq(String(mods[0]["source"]), "user", "scan source user")
	_ok(ModLoader.is_enabled(man, {}), "enabled_by_default true")
	_ok(not ModLoader.is_enabled(man, {"patch_mod": false}), "explicit disable wins")
	var db := ContentDB.new()
	db.load_content("res://content", mods, {"patch_mod": true})
	_eq(db.errors.size(), 0, "patched content has no errors: %s" % str(db.errors))
	_eq(db.mod_reports.size(), 1, "one mod report")
	_ok(bool(db.mod_reports[0]["enabled"]), "mod report enabled")
	_eq(db.loaded_packs.size(), 2, "base + mod loaded")
	_eq(String(db.loaded_packs[1]["id"]), "patch_mod", "mod pack listed second")

	# New currency appended.
	_eq(db.currency_order.size(), 2, "patched currency order size")
	_eq(db.currency_order[1], "jade", "jade appended")
	_eq(db.primary_currency_id, "gold", "primary stays gold")
	_eq(int(db.currency_def("jade").get("cap", 0)), 20, "jade cap")
	var cm := CurrencyModule.new(db)
	var rs := RunState.new(db)
	_eq(rs.balance("jade"), 5, "jade start balance")
	_eq(cm.grant(rs, "jade", 100), 15, "jade grant respects cap 20")
	_eq(rs.balance("jade"), 20, "jade at cap")
	_eq(cm.grant(rs, "jade", 5), 0, "capped currency grants nothing")
	_eq(cm.format_cost({"gold": 520, "jade": 3}), "520 铜钱 + 3 玉璧", "multi-currency cost format")
	_eq(cm.shortage_message({"gold": 520, "jade": 3}), "资源不足（需 520 铜钱 + 3 玉璧）", "multi-currency shortage")

	# Upgrade deep-merge patch + new upgrade.
	_eq(db.upgrade_order.size(), 7, "upgrade appended")
	_eq(db.upgrade_order[6], "test_up", "test_up appended at end")
	var um := UpgradeModule.new(db, cm)
	_eq(um.cost(rs, "archer_dmg"), {"gold": 10}, "archer_dmg base_cost patched")
	_eq(String(um.def("archer_dmg").get("name", "")), "强弓", "patched upgrade keeps name")
	_eq(um.def("archer_dmg").get("effects", []).size(), 1, "patched upgrade keeps effects")
	_eq(int((um.def("archer_dmg").get("unlock", {}) as Dictionary).get("wave", 0)), 1, "patched upgrade keeps unlock")
	_eq(um.cost(rs, "test_up"), {"gold": 20}, "new upgrade cost")
	rs.upgrades["test_up"] = 2
	_ok(absf(rs.archer_damage() - 16.0) < 0.001, "new upgrade effect applies (+1/level)")

	# Hero remove + new hero with multi-currency cost.
	_eq(db.hero_order.size(), 15, "hero count stays 15 (one removed, one added)")
	_ok(not db.heroes.has("hua_tuo"), "hua_tuo removed by mod")
	_eq(db.hero_order[14], "test_hero", "test_hero appended")
	_eq(db.wall_hero_spots.size(), 15, "hero slots fixed at 15 regardless of hero count")
	var hm := HeroModule.new(db, cm)
	_eq(hm.cost(rs, "test_hero"), {"gold": 10, "jade": 2}, "test hero multi-currency recruit cost")
	rs.gold = 100
	rs.currencies["jade"] = 1
	_ok(not hm.can_buy(rs, "test_hero"), "cannot recruit without enough jade")
	rs.currencies["jade"] = 2
	_ok(hm.can_buy(rs, "test_hero"), "can recruit with both currencies")
	var r: Dictionary = hm.buy(rs, "test_hero")
	_ok(bool(r["ok"]) and bool(r["recruited"]), "recruit test hero")
	_eq(rs.gold, 90, "gold spent on test hero")
	_eq(rs.balance("jade"), 0, "jade spent on test hero")
	rs.gold = 1000
	rs.currencies["jade"] = 100
	_ok(bool(hm.buy(rs, "test_hero")["ok"]), "upgrade test hero")
	_ok(bool(hm.buy(rs, "test_hero")["ok"]), "upgrade test hero to max 3")
	_ok(not hm.can_buy(rs, "test_hero"), "max_level reached blocks purchase")
	_eq(rs.hero_level_of("test_hero"), 3, "test hero level 3")

	# Skill appended + key map.
	_eq(db.skill_order.size(), 5, "skill appended")
	var sm := SkillModule.new(db, cm)
	_eq(sm.id_for_key("T"), "test_skill", "new skill key T")
	_eq(sm.id_for_key("9"), "test_skill", "new skill alt key 9")
	_eq(sm.order()[4], "test_skill", "new skill at end")

	# Notice priority sort with new notice.
	var nm := NoticeModule.new(db)
	var titles: Array[Dictionary] = nm.title_notices()
	_eq(String(titles[0]["id"]), "test_title", "priority 99 notice first")
	_eq(titles.size(), 4, "4 title notices after mod")

	# Events appended.
	_eq(db.event_order.size(), 9, "2 events appended")
	_eq(db.event_def("test_interval").get("every", 0.0), 1.0, "interval event every")

	# Stage patch: defaults pool overridden (array replace), new stage deep-merged with defaults.
	_eq(db.stage_order.size(), 2, "stage appended")
	_eq(db.stage_order[1], "test_stage", "test_stage order 2")
	_eq(db.default_stage_id, "hulao", "default stage unchanged")
	var em := EnemyModule.new(db)
	var stm := StageModule.new(db, em)
	_eq(stm.waves_total("test_stage"), 5, "test stage waves 5")
	_eq(stm.boss_every("test_stage"), 0, "test stage boss_every 0")
	_ok(absf(stm.prep_first("test_stage") - 1.0) < 0.001, "test stage prep_first")
	_eq(stm.wave_clear_bonus("test_stage", 2), 14, "test stage clear bonus 10+2*2")
	_eq(stm.wave_composition("test_stage", 1).size(), 1, "test stage pool overridden to 1 type")
	_eq(int(stm.wave_composition("test_stage", 5)[0]["count"]), 12, "test stage wave 5 count = 7 + 1.1*5")
	_eq(stm.wave_composition("test_stage", 10).size(), 1, "no boss on test stage wave 10")
	# Hulao still uses the base pool (defaults were patched by mod though: base defaults pool now overridden!)
	_eq(db.stage_def("hulao").get("pool", []).size(), 1, "mod defaults pool applies to hulao too")
	# New stage scaling.
	_ok(absf(stm.hp_mult("test_stage", 3) - 1.21) < 0.001, "test stage custom scaling")

	# Disabled mod -> nothing applied.
	var db2 := ContentDB.new()
	db2.load_content("res://content", mods, {"patch_mod": false})
	_eq(db2.currency_order.size(), 1, "disabled mod adds no currency")
	_eq(db2.hero_order.size(), 15, "disabled mod keeps hua_tuo")
	_ok(db2.heroes.has("hua_tuo"), "hua_tuo present when mod disabled")
	_eq(db2.mod_reports.size(), 1, "disabled mod still reported")
	_ok(not bool(db2.mod_reports[0]["enabled"]), "report says disabled")
	_eq(db2.errors.size(), 0, "disabled mod has no errors")


func _test_mod_dependencies() -> void:
	# dep_a <- dep_b (dep_b has higher priority but depends on dep_a), dep_c needs missing, cycle pair.
	_write_json(TMP_MODS_B.path_join("dep_a/mod.json"), {"id": "dep_a", "name": "A", "version": "1", "priority": 1})
	_write_json(TMP_MODS_B.path_join("dep_a/content/currencies.json"), [
		{"id": "coin_a", "name": "甲币", "start": 0},
	])
	_write_json(TMP_MODS_B.path_join("dep_b/mod.json"), {
		"id": "dep_b", "name": "B", "version": "1", "priority": 50, "dependencies": ["dep_a"],
	})
	_write_json(TMP_MODS_B.path_join("dep_b/content/currencies.json"), [
		{"id": "coin_b", "name": "乙币", "start": 0},
	])
	_write_json(TMP_MODS_B.path_join("dep_c/mod.json"), {
		"id": "dep_c", "name": "C", "version": "1", "dependencies": ["missing_mod"],
	})
	_write_json(TMP_MODS_B.path_join("dep_c/content/currencies.json"), [
		{"id": "coin_c", "name": "丙币", "start": 0},
	])
	_write_json(TMP_MODS_B.path_join("cycle_1/mod.json"), {"id": "cycle_1", "name": "环1", "dependencies": ["cycle_2"]})
	_write_json(TMP_MODS_B.path_join("cycle_2/mod.json"), {"id": "cycle_2", "name": "环2", "dependencies": ["cycle_1"]})
	_write_json(TMP_MODS_B.path_join("dep_disabled/mod.json"), {"id": "dep_disabled", "name": "停用", "enabled_by_default": false})
	_write_json(TMP_MODS_B.path_join("dep_needs_disabled/mod.json"), {
		"id": "dep_needs_disabled", "name": "需停用", "dependencies": ["dep_disabled"],
	})
	# Broken manifest.
	_write_text(TMP_MODS_B.path_join("broken/mod.json"), "{ not json")

	var mods: Array[Dictionary] = ModLoader.scan([TMP_MODS_B])
	_eq(mods.size(), 8, "scan finds 8 folders")
	var enabled: Dictionary = {
		"dep_a": true, "dep_b": true, "dep_c": true, "cycle_1": true, "cycle_2": true,
		"dep_needs_disabled": true, "broken": true,
	}
	var db := ContentDB.new()
	db.load_content("res://content", mods, enabled)
	# dep_a must be applied before dep_b despite dep_b's higher priority.
	var order: Array[String] = []
	for p in db.loaded_packs:
		if String(p["kind"]) == "mod":
			order.append(String(p["id"]))
	_eq(order.size(), 2, "only dep_a and dep_b loaded")
	_eq(order[0], "dep_a", "dependency applied before dependent")
	_eq(order[1], "dep_b", "dependent applied after dependency")
	_ok(db.currencies.has("coin_a") and db.currencies.has("coin_b"), "both mods' currencies present")
	_ok(not db.currencies.has("coin_c"), "mod with missing dependency blocked")
	_ok(not db.mod_reports.is_empty(), "reports exist")
	var by_id: Dictionary = {}
	for rep in db.mod_reports:
		by_id[String(rep["id"])] = rep
	_ok(bool(by_id["dep_c"]["blocked"]), "dep_c blocked")
	_ok(str(by_id["dep_c"]["errors"]).contains("missing_mod"), "dep_c error mentions missing mod")
	_ok(bool(by_id["cycle_1"]["blocked"]) and bool(by_id["cycle_2"]["blocked"]), "cycle pair blocked")
	_ok(str(by_id["cycle_1"]["errors"]).contains("循环") or str(by_id["cycle_2"]["errors"]).contains("循环"), "cycle error mentions loop")
	_ok(bool(by_id["dep_needs_disabled"]["blocked"]), "depends on disabled -> blocked")
	_ok(str(by_id["dep_needs_disabled"]["errors"]).contains("未启用"), "error mentions disabled dependency")
	_ok(bool(by_id["broken"]["blocked"]), "broken manifest blocked")
	_ok(not bool(by_id["dep_disabled"]["enabled"]), "disabled mod reported disabled")
	_ok(not db.errors.is_empty(), "blocked mods produce errors")
	# Every error line is prefixed with its mod id so the mod panel can group them.
	var tagged: bool = true
	for e in db.errors:
		if not String(e).begins_with("["):
			tagged = false
	_ok(tagged, "errors are pack-tagged")
	# Report errors are attached to the right mod.
	_ok((by_id["dep_c"]["errors"] as Array).size() > 0, "dep_c report has its errors")

	# Built-in example mod is discovered but disabled by default.
	var all_mods: Array[Dictionary] = ModLoader.scan()
	var example: Dictionary = {}
	for m in all_mods:
		if String((m["manifest"] as Dictionary).get("id", "")) == "example_mod":
			example = m
	_ok(not example.is_empty(), "builtin example_mod discovered")
	if not example.is_empty():
		_eq(String(example["source"]), "builtin", "example_mod source builtin")
		_ok(not ModLoader.is_enabled(example["manifest"] as Dictionary, {}), "example_mod disabled by default")
		_ok(ModLoader.is_enabled(example["manifest"] as Dictionary, {"example_mod": true}), "example_mod can be enabled")


func _test_validation_drops() -> void:
	var base: String = TMP_MODS_C.path_join("bad_mod")
	_write_json(base.path_join("mod.json"), {"id": "bad_mod", "name": "坏数据", "version": "0.1"})
	_write_json(base.path_join("content/enemies.json"), [
		{"id": "good_enemy", "name": "好敌人", "hp": 10, "speed": 10, "bounty": 1, "dmg": 1, "wall_dmg": 1, "radius": 10, "scale": 1.0},
		{"id": "bad_enemy", "name": "缺字段敌人", "hp": 10},
	])
	_write_json(base.path_join("content/upgrades.json"), [
		{"id": "bad_stat", "name": "坏属性", "base_cost": {"gold": 10}, "effects": [{"stat": "no_such_stat", "add_per_level": 1}]},
		{"id": "bad_currency", "name": "坏货币", "base_cost": {"nope": 10}, "effects": [{"stat": "archer_damage", "add_per_level": 1}]},
		{"id": "no_effects", "name": "无效果", "base_cost": {"gold": 10}, "effects": []},
	])
	_write_json(base.path_join("content/heroes.json"), [
		{"id": "bad_op_hero", "name": "坏动作", "recruit_cost": {"gold": 1}, "upgrade_base": {"gold": 1},
			"ability": {"actions": [{"op": "explode_everything"}]}},
		{"id": "bad_notice_hero", "name": "坏公告引用", "recruit_cost": {"gold": 1}, "upgrade_base": {"gold": 1},
			"ability": {"actions": [{"op": "show_notice", "id": "does_not_exist"}]}},
	])
	_write_json(base.path_join("content/skills.json"), [
		{"id": "bad_cd", "name": "零冷却", "cooldown": 0.0, "actions": [{"op": "damage_all", "damage": 1}]},
		{"id": "bad_event_ref", "name": "坏事件引用", "cooldown": 1.0, "actions": [{"op": "fire_event", "id": "nope"}]},
	])
	_write_json(base.path_join("content/notices.json"), [
		{"id": "bad_place", "placement": "sky", "text": "x"},
		{"id": "empty_toast", "placement": "play", "style": "toast"},
	])
	_write_json(base.path_join("content/events.json"), [
		{"id": "bad_trigger", "trigger": "on_everything", "actions": [{"op": "damage_all", "damage": 1}]},
		{"id": "bad_cond", "trigger": "wave_start", "conditions": [{"type": "moon_phase"}], "actions": [{"op": "damage_all", "damage": 1}]},
		{"id": "no_actions", "trigger": "wave_start", "actions": []},
	])
	_write_json(base.path_join("content/levels.json"), {
		"stages": [
			{"id": "bad_stage", "name": "零波", "waves": 0},
			{"id": "ok_stage", "name": "好关卡", "waves": 3, "pool": [{"type": "huangjin", "unlock": 1, "weight": 1}], "bosses": []},
		],
	})
	var mods: Array[Dictionary] = ModLoader.scan([TMP_MODS_C])
	var db := ContentDB.new()
	db.load_content("res://content", mods, {"bad_mod": true})
	_ok(db.enemies.has("good_enemy"), "good enemy kept")
	_ok(not db.enemies.has("bad_enemy"), "enemy missing fields dropped")
	_ok(not db.upgrades.has("bad_stat"), "upgrade with unknown stat dropped")
	_ok(not db.upgrades.has("bad_currency"), "upgrade with unknown currency dropped")
	_ok(not db.upgrades.has("no_effects"), "upgrade without effects dropped")
	_ok(not db.heroes.has("bad_op_hero"), "hero with unknown op dropped")
	_ok(not db.heroes.has("bad_notice_hero"), "hero with dangling notice ref dropped")
	_ok(not db.skills.has("bad_cd"), "skill with zero cooldown dropped")
	_ok(not db.skills.has("bad_event_ref"), "skill with dangling event ref dropped")
	_ok(not db.notices.has("bad_place") and not db.notices.has("empty_toast"), "bad notices dropped")
	_ok(not db.events.has("bad_trigger") and not db.events.has("bad_cond") and not db.events.has("no_actions"), "bad events dropped")
	_ok(not db.stages.has("bad_stage") and db.stages.has("ok_stage"), "bad stage dropped, good stage kept")
	_ok(db.errors.size() >= 10, "validation recorded errors (%d)" % db.errors.size())
	_eq(db.mod_reports.size(), 1, "mod report exists")
	_ok((db.mod_reports[0]["errors"] as Array).size() >= 10, "mod report collects errors")
	# Base content untouched and still valid.
	_ok(db.hero_order.size() == 15 and db.enemy_order.size() == 12, "base records survive bad mod")
	_eq(db.event_order.size(), 7, "no bad events added")


func _test_visuals() -> void:
	# --- Base pack ships sprite sheets for the whole cast (enemies, bosses, heroes, summons) ---
	var base_db: ContentDB = ContentDB.shared()
	for tid in base_db.enemy_order:
		_ok(base_db.visual_order.has(tid), "%s has a base visual record" % tid)
	for hid in base_db.hero_order + [String(base_db.main_hero.get("visual", "guan_yu")), "archer", "hero_default", "minion_melee", "minion_ranged"]:
		_ok(base_db.visual_order.has(hid), "%s has a base visual record" % hid)
	var base_vl := VisualLibrary.new(base_db)
	_ok(base_vl.has_sprite("huangjin"), "base huangjin uses a sprite sheet")
	_ok(base_vl.has_sprite("zhang_jiao"), "bosses use sprite sheets too")
	_ok(base_vl.frame_for("no_such_visual", "walk", 0.0).is_empty(), "frame_for returns {} without a sprite record")
	for enemy_id in ["huangjin", "liukou", "lishi", "tieqi", "dunbing", "daoshi"]:
		_ok(base_vl.has_sprite(enemy_id), "%s visual resolves" % enemy_id)
		_eq(base_vl.anim_names(enemy_id).size(), 4, "%s has idle/walk/attack/down" % enemy_id)
		_eq(base_vl.filter_of(enemy_id), CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "%s uses mipmap filter" % enemy_id)
		var ff: Dictionary = base_vl.frame_for(enemy_id, "walk", 0.0)
		_ok(not ff.is_empty(), "%s walk frame resolves" % enemy_id)
		var cell: Dictionary = base_db.visual_def(enemy_id).get("frame", {})
		_eq(ff.get("frame_size", Vector2.ZERO), Vector2(float(cell["w"]), float(cell["h"])), "%s frame size" % enemy_id)
		_ok(base_vl.anim_duration(enemy_id, "attack") > 0.3, "%s attack duration" % enemy_id)
		_ok(base_vl.anim_duration(enemy_id, "down") > 0.5, "%s down duration" % enemy_id)
		_eq(base_vl.anim_duration(enemy_id, "missing"), 0.0, "%s missing anim duration is 0" % enemy_id)
		var fd: Dictionary = base_vl.frame_for(enemy_id, "down", 99.0)
		_eq(String(fd.get("anim", "")), "down", "%s down anim chosen" % enemy_id)
		_eq(fd.get("frame", -1), 7, "%s down anim holds its last frame" % enemy_id)

	# --- Example mod ships a 2x2 sheet sprite for taishi_ci ---
	var mods: Array[Dictionary] = ModLoader.scan()
	var ex_db := ContentDB.new()
	ex_db.load_content("res://content", mods, {"example_mod": true})
	_eq(ex_db.errors.size(), 0, "example mod with visuals loads clean: %s" % str(ex_db.errors))
	_ok(ex_db.visual_order.has("taishi_ci"), "example_mod adds visual taishi_ci")
	_eq(String(ex_db.visual_def("taishi_ci").get("kind", "")), "sheet", "taishi_ci visual kind")
	var vl := VisualLibrary.new(ex_db)
	_ok(vl.has_sprite("taishi_ci"), "VisualLibrary resolves taishi_ci sprite")
	_ok(not vl.has_sprite("no_such_visual"), "unknown visuals have no sprite")
	_eq(vl.anim_names("taishi_ci").size(), 2, "taishi_ci has 2 anims")
	var f0: Dictionary = vl.frame_for("taishi_ci", "idle", 0.0)
	_ok(not f0.is_empty(), "taishi_ci idle frame resolves")
	_eq(f0.get("region", Rect2()), Rect2(0, 0, 32, 44), "taishi_ci idle frame 0 region")
	_eq(String(f0.get("anim", "")), "idle", "taishi_ci idle anim chosen")
	_eq(f0.get("frame_size", Vector2.ZERO), Vector2(32, 44), "taishi_ci frame size")
	_eq(f0.get("anchor", Vector2.ZERO), Vector2(0.5, 1.0), "taishi_ci anchor")
	_eq(f0.get("scale", Vector2.ZERO), Vector2(2.0, 2.0), "taishi_ci scale")
	_eq(vl.filter_of("taishi_ci"), CanvasItem.TEXTURE_FILTER_NEAREST, "taishi_ci nearest filter")
	_ok(f0.get("texture") is Texture2D, "taishi_ci frame carries a Texture2D")
	var f1: Dictionary = vl.frame_for("taishi_ci", "idle", 0.5)
	_eq(f1.get("region", Rect2()), Rect2(32, 0, 32, 44), "taishi_ci idle frame 1 at t=0.5 (fps 2.5)")
	var fa: Dictionary = vl.frame_for("taishi_ci", "attack", 0.0)
	_eq(fa.get("region", Rect2()), Rect2(0, 44, 32, 44), "taishi_ci attack uses row 1")
	_eq(String(fa.get("anim", "")), "attack", "attack anim chosen")
	var fw: Dictionary = vl.frame_for("taishi_ci", "walk", 0.0)
	_eq(String(fw.get("anim", "")), "idle", "missing walk anim falls back to idle")
	_eq(VisualLibrary.dest_rect(f0, Vector2(100, 200), 1.0), Rect2(68, 112, 64, 88), "dest_rect puts feet anchor on origin")
	_eq(VisualLibrary.dest_rect(f0, Vector2.ZERO, 0.5), Rect2(-16, -44, 32, 44), "dest_rect respects body_scale")

	# --- Custom temp mod: single + atlas (raw user:// PNG) and bad records dropped ---
	var base: String = TMP_MODS_D.path_join("visual_mod")
	_write_json(base.path_join("mod.json"), {"id": "visual_mod", "name": "视觉测试", "version": "0.1", "enabled_by_default": true})
	var img := Image.create(24, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.9, 0.3, 0.2, 1.0))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base.path_join("sprites")))
	img.save_png(base.path_join("sprites/atlas.png"))
	var tex_user: String = "user://test_mods_d/visual_mod/sprites/atlas.png"
	_write_json(base.path_join("content/visuals.json"), [
		{"id": "single_ok", "kind": "single", "texture": tex_user, "anchor": [0.5, 0.5], "scale": [1.5, 1.5]},
		{"id": "atlas_ok", "kind": "atlas", "texture": tex_user,
			"frames": {"a0": {"x": 0, "y": 0, "w": 12, "h": 16}, "a1": {"x": 12, "y": 0, "w": 12, "h": 16}},
			"anim": {"idle": {"frames": ["a0", "a1"], "fps": 4.0}, "attack": ["a1"]}},
		{"id": "atlas_tp", "kind": "atlas", "texture": tex_user,
			"frames": {"tp0": {"frame": {"x": 0, "y": 0, "w": 12, "h": 16}, "rotated": false}, "tp1": {"frame": {"x": 12, "y": 0, "w": 12, "h": 16}, "rotated": false}},
			"anim": {"idle": {"frames": ["tp0", "tp1"], "fps": 4.0}}},
		{"id": "atlas_ase", "kind": "atlas", "texture": tex_user,
			"frames": [{"filename": "ase0", "frame": {"x": 0, "y": 0, "w": 12, "h": 16}, "duration": 100}, {"filename": "ase1", "frame": {"x": 12, "y": 0, "w": 12, "h": 16}, "duration": 100}],
			"anim": {"idle": {"frames": ["ase0", "ase1"], "fps": 5.0}}},
		{"id": "bad_kind", "kind": "spine", "texture": tex_user},
		{"id": "bad_missing", "kind": "single", "texture": "user://test_mods_d/visual_mod/sprites/nope.png"},
		{"id": "bad_prefix", "kind": "single", "texture": "C:/Windows/win.ini"},
		{"id": "bad_sheet", "kind": "sheet", "texture": tex_user, "frame": {"w": 0, "h": 10}, "anim": {"idle": {"row": 0, "frames": 1, "fps": 4}}},
		{"id": "bad_atlas", "kind": "atlas", "texture": tex_user,
			"frames": {"a0": {"x": 0, "y": 0, "w": 12, "h": 16}}, "anim": {"idle": {"frames": ["a0", "missing_frame"], "fps": 4}}},
		{"id": "removed_visual", "kind": "single", "texture": tex_user},
		{"id": "removed_visual", "remove": true},
	])
	var vmods: Array[Dictionary] = ModLoader.scan([TMP_MODS_D])
	var vdb := ContentDB.new()
	vdb.load_content("res://content", vmods, {"visual_mod": true})
	_ok(vdb.visuals.has("single_ok") and vdb.visuals.has("atlas_ok"), "valid single & atlas visuals kept")
	_ok(vdb.visuals.has("atlas_tp") and vdb.visuals.has("atlas_ase"), "TexturePacker Hash & Aseprite array frame tables kept")
	_ok(not vdb.visuals.has("bad_kind"), "visual with unknown kind dropped")
	_ok(not vdb.visuals.has("bad_missing"), "visual with missing texture dropped")
	_ok(not vdb.visuals.has("bad_prefix"), "visual with non res:// user:// path dropped")
	_ok(not vdb.visuals.has("bad_sheet"), "sheet visual with zero frame dropped")
	_ok(not vdb.visuals.has("bad_atlas"), "atlas visual with dangling frame name dropped")
	_ok(not vdb.visuals.has("removed_visual"), "visual remove marker removes the record")
	_ok(vdb.errors.size() >= 5, "visual validation recorded errors (%d)" % vdb.errors.size())
	_eq(vdb.mod_reports.size(), 1, "visual mod report exists")
	_ok((vdb.mod_reports[0]["errors"] as Array).size() >= 5, "mod report collects visual errors")
	var vvl := VisualLibrary.new(vdb)
	_ok(vvl.has_sprite("single_ok"), "single visual loads raw user:// PNG")
	var fs: Dictionary = vvl.frame_for("single_ok", "idle", 0.0)
	_eq(fs.get("region", Rect2()), Rect2(0, 0, 24, 16), "single visual region is the whole texture")
	_eq(fs.get("scale", Vector2.ZERO), Vector2(1.5, 1.5), "single visual vector scale")
	_eq(fs.get("anchor", Vector2.ZERO), Vector2(0.5, 0.5), "single visual anchor")
	_eq(vvl.filter_of("single_ok"), CanvasItem.TEXTURE_FILTER_LINEAR, "default filter is linear")
	var fat: Dictionary = vvl.frame_for("atlas_ok", "idle", 0.3)
	_eq(fat.get("region", Rect2()), Rect2(12, 0, 12, 16), "atlas idle frame 1 at t=0.3 (fps 4)")
	var fat2: Dictionary = vvl.frame_for("atlas_ok", "attack", 0.0)
	_eq(fat2.get("region", Rect2()), Rect2(12, 0, 12, 16), "atlas array-form anim resolves")
	_eq(String(fat2.get("anim", "")), "attack", "atlas attack anim chosen")
	_eq(vvl.anim_names("atlas_ok").size(), 2, "atlas has 2 anims")
	var ftp: Dictionary = vvl.frame_for("atlas_tp", "idle", 0.3)
	_eq(ftp.get("region", Rect2()), Rect2(12, 0, 12, 16), "TexturePacker Hash frames resolve")
	var fase: Dictionary = vvl.frame_for("atlas_ase", "idle", 0.25)
	_eq(fase.get("region", Rect2()), Rect2(12, 0, 12, 16), "Aseprite array frames resolve (fps 5)")
	vvl.invalidate()
	_ok(vvl.has_sprite("atlas_ok"), "invalidate() keeps library usable")


func _test_font_coverage() -> void:
	# Guards against tofu: every CJK character shown by scripts/content/mods must exist in
	# the subset font. Regenerate it with `python tools/gen_assets.py` after text edits.
	var font: Font = load("res://assets/fonts/HanmoHand.ttf") as Font
	_ok(font != null, "subset font loads")
	var chars: Dictionary = {}
	_collect_font_chars("res://scripts", ".gd", chars)
	_collect_font_chars("res://scenes", ".tscn", chars)
	_collect_font_chars("res://content", ".json", chars)
	_collect_font_chars("res://mods", ".json", chars)
	var missing: Array[String] = []
	for code in chars.keys():
		var c: int = int(code)
		if font != null and not font.has_char(c):
			missing.append(String.chr(c))
	_ok(missing.is_empty(), "subset font covers all game text (missing: %s)" % "".join(missing))


func _collect_font_chars(dir_path: String, ext: String, out_chars: Dictionary) -> void:
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var file_name: String = da.get_next()
	while file_name != "":
		if da.current_is_dir():
			if not file_name.begins_with("."):
				_collect_font_chars(dir_path.path_join(file_name), ext, out_chars)
		elif file_name.ends_with(ext):
			var text: String = FileAccess.get_file_as_string(dir_path.path_join(file_name))
			for i in text.length():
				var code: int = text.unicode_at(i)
				if code >= 128:
					out_chars[code] = true
		file_name = da.get_next()
	da.list_dir_end()


func _test_events() -> void:
	var db: ContentDB = ContentDB.shared()
	var fired: Array = []
	var handler := func(actions, ctx) -> void:
		fired.append({"actions": actions, "ctx": ctx.duplicate()})
	var eng := EventEngine.new(db, handler)
	var rs := RunState.new(db)
	eng.bind(rs)

	# once + payload condition.
	_eq(eng.emit("game_start", {"resumed": true}), 0, "resumed start does not show opening")
	_eq(eng.emit("game_start", {"resumed": false, "stage": "hulao"}), 1, "opening fires on new game")
	_eq(eng.emit("game_start", {"resumed": false}), 0, "opening fires only once")
	_ok(rs.fired_events.has("opening_notice"), "once event persisted in fired_events")
	_eq(fired.size(), 1, "handler called once")
	_eq(String(fired[0]["ctx"]["event_id"]), "opening_notice", "ctx event_id")
	_eq(String(fired[0]["ctx"]["trigger"]), "game_start", "ctx trigger")
	_eq(String(fired[0]["ctx"]["stage"]), "hulao", "payload keys copied into ctx")

	# wave conditions on wave_start / wave_cleared.
	_eq(eng.emit("wave_start", {"wave": 3, "is_boss": false}), 0, "no unlock event at wave 3")
	_eq(eng.emit("wave_start", {"wave": 4, "is_boss": false}), 1, "arrow_rain unlock at wave 4")
	_eq(eng.emit("wave_start", {"wave": 4}), 0, "arrow_rain unlock once")
	_eq(eng.emit("wave_start", {"wave": 7}), 1, "drum unlock at wave 7")
	_eq(eng.emit("wave_cleared", {"wave": 8, "bonus": 1, "campaign_cleared": false}), 0, "no boss warning before wave 9")
	_eq(eng.emit("wave_cleared", {"wave": 9, "bonus": 1, "campaign_cleared": false}), 1, "boss warning at wave 9")
	_eq(eng.emit("wave_cleared", {"wave": 9}), 0, "boss warning once")

	# cooldown + wall_ratio.
	rs.castle_hp = rs.wall_max_hp() * 0.5
	_eq(eng.emit("wall_damaged", {"amount": 10, "ratio": 0.5, "wave": 5}), 0, "wall crisis not at 50%")
	rs.castle_hp = rs.wall_max_hp() * 0.2
	_eq(eng.emit("wall_damaged", {"amount": 10, "ratio": 0.2, "wave": 5}), 1, "wall crisis below 35%")
	_ok(eng.cooldown_left("wall_crisis") > 20.0, "wall crisis cooldown started")
	_eq(eng.emit("wall_damaged", {"amount": 10, "ratio": 0.2, "wave": 5}), 0, "wall crisis throttled by cooldown")
	eng.tick(25.0)
	_eq(eng.emit("wall_damaged", {"amount": 10, "ratio": 0.2, "wave": 5}), 1, "wall crisis fires after cooldown")
	rs.castle_hp = rs.wall_max_hp() * 0.35
	eng.tick(25.0)
	_eq(eng.emit("wall_damaged", {"amount": 1, "ratio": 0.35, "wave": 5}), 0, "wall_ratio below is exclusive")

	# campaign_cleared payload condition.
	_eq(eng.emit("wave_cleared", {"wave": 30, "bonus": 10, "campaign_cleared": true}), 1, "campaign cleared fires")
	_eq(eng.emit("wave_cleared", {"wave": 30, "campaign_cleared": true}), 0, "campaign cleared once")

	# hero_bought payload condition.
	_eq(eng.emit("hero_bought", {"id": "zhang_fei", "recruited": false, "level": 2, "wave": 2}), 0, "hero tip ignores upgrade")
	_eq(eng.emit("hero_bought", {"id": "zhang_fei", "recruited": true, "level": 1, "wave": 2}), 1, "hero tip fires on recruit")

	# Direct condition evaluation.
	rs.wave = 6
	rs.kills = 40
	rs.run_time = 120.0
	rs.flags["met_liubei"] = true
	rs.upgrades["archer_dmg"] = 3
	rs.heroes["zhao_yun"] = 2
	rs.currencies["gold"] = 300
	rs.stage_id = "hulao"
	rs.castle_hp = rs.wall_max_hp() * 0.7
	_ok(eng.check_conditions([{"type": "wave", "eq": 6}]), "cond wave eq")
	_ok(eng.check_conditions([{"type": "wave", "gte": 6, "lte": 6}]), "cond wave range")
	_ok(not eng.check_conditions([{"type": "wave", "gt": 6}]), "cond wave gt")
	_ok(eng.check_conditions([{"type": "flag", "key": "met_liubei"}]), "cond flag true")
	_ok(not eng.check_conditions([{"type": "flag", "key": "met_liubei", "value": false}]), "cond flag false")
	_ok(not eng.check_conditions([{"type": "flag", "key": "nope"}]), "cond flag missing")
	_ok(eng.check_conditions([{"type": "currency", "id": "gold", "gte": 300}]), "cond currency gte")
	_ok(not eng.check_conditions([{"type": "currency", "gte": 301}]), "cond currency default primary")
	_ok(eng.check_conditions([{"type": "kills", "gte": 40}]), "cond kills")
	_ok(eng.check_conditions([{"type": "run_time", "gte": 100}]), "cond run_time")
	_ok(eng.check_conditions([{"type": "upgrade_level", "id": "archer_dmg", "eq": 3}]), "cond upgrade_level")
	_ok(eng.check_conditions([{"type": "hero_level", "id": "zhao_yun", "eq": 2}]), "cond hero_level")
	_ok(not eng.check_conditions([{"type": "hero_level", "id": "zhang_fei", "gte": 1}]), "cond hero_level zero")
	_ok(eng.check_conditions([{"type": "hero_level", "id": "main", "eq": 0}]), "cond hero_level main maps to hero upgrade")
	_ok(eng.check_conditions([{"type": "wall_ratio", "below": 0.9, "above": 0.5}]), "cond wall_ratio between")
	_ok(not eng.check_conditions([{"type": "wall_ratio", "below": 0.3}]), "cond wall_ratio below fails")
	_ok(eng.check_conditions([{"type": "chance", "p": 1.0}]), "cond chance 1.0")
	_ok(not eng.check_conditions([{"type": "chance", "p": 0.0}]), "cond chance 0.0")
	_ok(eng.check_conditions([{"type": "stage", "id": "hulao"}]), "cond stage")
	_ok(not eng.check_conditions([{"type": "stage", "id": "other"}]), "cond stage mismatch")
	_ok(eng.check_conditions([{"type": "wave", "eq": 1, "negate": true}]), "cond negate")
	_ok(eng.check_conditions([{"type": "payload", "key": "recruited", "eq": true}], {"recruited": true}), "cond payload eq bool")
	_ok(not eng.check_conditions([{"type": "payload", "key": "recruited", "eq": true}], {"recruited": false}), "cond payload eq false")
	_ok(eng.check_conditions([{"type": "payload", "key": "wave", "ne": 3}], {"wave": 4}), "cond payload ne")
	_ok(eng.check_conditions([{"type": "payload", "key": "type", "in": ["lv_bu", "hua_xiong"]}], {"type": "lv_bu"}), "cond payload in")
	_ok(not eng.check_conditions([{"type": "payload", "key": "type", "in": ["lv_bu"]}], {"type": "huangjin"}), "cond payload in mismatch")
	_ok(eng.check_conditions([{"type": "payload", "key": "is_boss", "truthy": true}], {"is_boss": true}), "cond payload truthy")
	_ok(eng.check_conditions([{"type": "payload", "key": "missing", "truthy": false}]), "cond payload missing falsy")
	_ok(eng.check_conditions([{"type": "payload", "key": "is_boss"}], {"is_boss": false}), "cond payload exists")
	_ok(eng.check_conditions({"type": "wave", "gte": 1}), "cond dict form")
	_ok(eng.check_conditions([], {}), "empty conditions pass")
	_ok(eng.check_conditions(null, {}), "null conditions pass")
	_ok(eng.check_conditions([{"type": "wave", "gte": 1}, {"type": "flag", "key": "met_liubei"}]), "all conditions must pass")
	_ok(not eng.check_conditions([{"type": "wave", "gte": 1}, {"type": "flag", "key": "nope"}]), "one failing condition fails")

	# Disabled rule never fires; unknown id does not fire.
	rs.fired_events.clear()
	_eq(eng.fire("nope"), false, "fire unknown id false")
	_eq(eng.emit("game_over", {"wave": 6, "kills": 40}), 0, "no rules on game_over in base content")

	# Interval + flag-triggered rules via the patched mod DB.
	_make_patch_mod()
	var mods: Array[Dictionary] = ModLoader.scan([TMP_MODS_A])
	var mdb := ContentDB.new()
	mdb.load_content("res://content", mods, {"patch_mod": true})
	var fired2: Array = []
	var handler2 := func(actions, ctx) -> void:
		fired2.append({"actions": actions, "ctx": ctx.duplicate()})
	var eng2 := EventEngine.new(mdb, handler2)
	var rs2 := RunState.new(mdb)
	eng2.bind(rs2)
	eng2.tick(0.5)
	_eq(fired2.size(), 0, "interval event not yet due")
	eng2.tick(0.6)
	_eq(fired2.size(), 1, "interval event fires at 1s")
	_eq(String(fired2[0]["ctx"]["event_id"]), "test_interval", "interval ctx event_id")
	_ok(bool(fired2[0]["ctx"].get("interval", false)), "interval payload flag")
	eng2.tick(1.0)
	_eq(fired2.size(), 2, "interval event repeats")
	_eq(eng2.emit("wave_start", {"wave": 1}), 0, "test_flag condition wave gte 2 not met")
	_eq(eng2.emit("wave_start", {"wave": 2}), 1, "test_flag fires at wave 2")
	# Unbound engine never fires.
	var before_unbound: int = fired2.size()
	var eng3 := EventEngine.new(mdb, handler2)
	_eq(eng3.emit("wave_start", {"wave": 5}), 0, "unbound engine does not fire")
	eng3.tick(5.0)
	_eq(fired2.size(), before_unbound, "unbound tick is a safe no-op")


func _test_run_state_purchases() -> void:
	var db: ContentDB = ContentDB.shared()
	var rs := RunState.new(db)
	_eq(rs.gold, 200, "start gold")
	_eq(rs.wave, 1, "start wave")
	_eq(rs.stage_id, "hulao", "start stage")
	_ok(absf(rs.castle_hp - rs.wall_max_hp()) < 0.001, "full wall hp")
	_eq(rs.hero_max_hp(), 220.0, "hero base hp")
	_eq(rs.archer_damage(), 14.0, "archer base damage")
	# Legacy RunState helpers still work on the primary currency.
	var cost: int = rs.upgrade_cost("archer_dmg")
	_eq(cost, 45, "RunState upgrade_cost")
	_ok(rs.can_buy_upgrade("archer_dmg"), "can_buy_upgrade")
	_ok(rs.buy_upgrade("archer_dmg"), "buy_upgrade")
	_eq(rs.gold, 155, "gold deducted")
	_eq(rs.upgrade_level("archer_dmg"), 1, "level incremented")
	_ok(rs.archer_damage() > 14.0, "damage increased")
	_ok(not rs.can_buy_upgrade("nope"), "unknown upgrade rejected")
	# heal/damage clamps.
	rs.castle_hp = rs.wall_max_hp() - 10.0
	_eq(rs.heal(500.0), 10.0, "heal clamped")
	_eq(rs.castle_hp, rs.wall_max_hp(), "hp at max after heal")
	rs.take_damage(999999.0)
	_eq(rs.castle_hp, 0.0, "damage clamped at zero")
	# add_gold.
	var rs5 := RunState.new(db)
	rs5.add_gold(50)
	rs5.add_gold(-10)
	rs5.add_gold(0)
	_eq(rs5.gold, 250, "add_gold")
	_eq(int(rs5.total_earned["gold"]), 50, "total_earned")
	# Legacy hero buy.
	var rs4 := RunState.new(db)
	rs4.gold = 5000
	var rcost: int = rs4.hero_cost("zhang_fei")
	_eq(rcost, 240, "hero_cost recruit")
	_ok(rs4.buy_hero("zhang_fei"), "buy_hero")
	_eq(rs4.hero_level_of("zhang_fei"), 1, "hero level 1")
	_eq(rs4.gold, 5000 - 240, "recruit cost deducted")
	var ucost: int = rs4.hero_cost("zhang_fei")
	_ok(ucost == 110, "hero_cost upgrade")
	_ok(rs4.buy_hero("zhang_fei"), "upgrade hero via RunState")
	_eq(rs4.gold, 5000 - 240 - 110, "hero upgrade deducted")
	_ok(not rs4.buy_hero("nope"), "unknown hero rejected")


func _test_run_state_roundtrip() -> void:
	var db: ContentDB = ContentDB.shared()
	var rs := RunState.new(db)
	rs.gold = 777
	rs.wave = 12
	rs.kills = 345
	rs.total_earned["gold"] = 4321
	rs.run_time = 123.5
	rs.upgrades["archer_dmg"] = 4
	rs.upgrades["archer_speed"] = 3
	rs.upgrades["pierce"] = 2
	rs.upgrades["wall"] = 5
	rs.upgrades["hero"] = 2
	rs.heroes["zhang_fei"] = 2
	rs.heroes["hua_tuo"] = 1
	rs.garrison[2] = "zhang_fei"
	rs.garrison[7] = "hua_tuo"
	rs.garrison[9] = "zhang_fei"   # duplicate assignment must be dropped
	rs.garrison[10] = "nobody"     # unknown hero must be dropped
	rs.garrison[11] = "zhao_yun"   # not recruited -> dropped
	rs.flags["met_liubei"] = true
	rs.fired_events["opening_notice"] = true
	rs.seen_notices["opening"] = true
	rs.take_damage(250.0)
	var json_text: String = JSON.stringify(rs.to_dict())
	var parsed: Variant = JSON.parse_string(json_text)
	_ok(parsed is Dictionary, "json parsed to dict")
	var restored: RunState = RunState.from_dict(parsed as Dictionary, db)
	_eq(restored.gold, rs.gold, "roundtrip gold")
	_eq(restored.wave, rs.wave, "roundtrip wave")
	_eq(restored.kills, rs.kills, "roundtrip kills")
	_eq(int(restored.total_earned["gold"]), 4321, "roundtrip total_earned")
	_ok(absf(restored.castle_hp - rs.castle_hp) < 0.001, "roundtrip castle_hp")
	_ok(absf(restored.run_time - 123.5) < 0.001, "roundtrip run_time")
	_eq(restored.stage_id, "hulao", "roundtrip stage_id")
	_eq(restored.balance("gold"), 777, "roundtrip currencies")
	for id in db.upgrade_order:
		_eq(restored.upgrade_level(id), rs.upgrade_level(id), "roundtrip upgrade " + id)
	for hid in db.hero_order:
		_eq(restored.hero_level_of(hid), rs.hero_level_of(hid), "roundtrip hero " + hid)
	_eq(restored.garrison.size(), db.wall_hero_spots.size(), "roundtrip garrison length")
	_eq(restored.garrison[2], "zhang_fei", "roundtrip garrison slot 2")
	_eq(restored.garrison[7], "hua_tuo", "roundtrip garrison slot 7")
	_eq(restored.garrison[9], "", "roundtrip duplicate garrison dropped")
	_eq(restored.garrison[10], "", "roundtrip unknown garrison hero dropped")
	_eq(restored.garrison[11], "", "roundtrip unrecruited garrison hero dropped")
	_ok(bool(restored.flags.get("met_liubei", false)), "roundtrip flags")
	_ok(restored.fired_events.has("opening_notice"), "roundtrip fired_events")
	_ok(restored.seen_notices.has("opening"), "roundtrip seen_notices")
	# Defensive defaults.
	var empty := RunState.from_dict({}, db)
	_eq(empty.gold, 200, "empty dict gold default")
	_eq(empty.wave, 1, "empty dict wave default")
	_ok(absf(empty.castle_hp - empty.wall_max_hp()) < 0.001, "empty dict hp default")
	_eq(empty.stage_id, "hulao", "empty dict stage default")
	var junk := RunState.from_dict({
		"gold": -50, "wave": -3, "castle_hp": 999999.0, "upgrades": {"archer_dmg": -4},
		"heroes": "bad", "flags": "bad", "run_time": -9.0, "stage_id": "unknown_stage",
	}, db)
	_eq(junk.gold, 0, "junk gold clamped")
	_eq(junk.wave, 1, "junk wave clamped")
	_eq(junk.upgrade_level("archer_dmg"), 0, "junk upgrade clamped")
	_ok(junk.castle_hp <= junk.wall_max_hp(), "junk hp clamped")
	_eq(junk.stage_id, "hulao", "junk stage falls back to default")
	_eq(junk.flags.size(), 0, "junk flags sanitized")
	_eq(junk.run_time, 0.0, "junk run_time clamped")
	# Legacy flat gold field still accepted.
	var legacy := RunState.from_dict({"gold": 321, "wave": 3, "castle_hp": 400.0}, db)
	_eq(legacy.gold, 321, "legacy gold field accepted")
	_eq(legacy.wave, 3, "legacy wave")
	# Legacy saves without a garrison array keep their recruited heroes on the wall.
	var legacy_heroes := RunState.from_dict({"gold": 10, "heroes": {"zhang_fei": 1, "hua_tuo": 2}}, db)
	_eq(legacy_heroes.garrison.size(), db.wall_hero_spots.size(), "legacy garrison length")
	_eq(legacy_heroes.garrison[0], "zhang_fei", "legacy zhang_fei takes slot 0")
	_eq(legacy_heroes.garrison[1], "hua_tuo", "legacy hua_tuo takes slot 1")
	_eq(legacy_heroes.garrison[2], "", "legacy remaining slots empty")


func _test_save_manager() -> void:
	_cleanup_test_save()
	var db: ContentDB = ContentDB.shared()
	var rs := RunState.new(db)
	rs.gold = 321
	rs.wave = 7
	rs.buy_upgrade("archer_dmg")
	rs.gold = 123
	rs.flags["x"] = true
	rs.fired_events["ev"] = true
	rs.seen_notices["n"] = true
	rs.run_time = 42.0
	var data: Dictionary = SaveManager.make_data(rs, 6)
	_eq(int(data["version"]), 2, "make_data version 2")
	_eq(SaveManager.save_atomic(TEST_SAVE, data), OK, "save_atomic ok")
	_ok(FileAccess.file_exists(TEST_SAVE), "save file exists")
	_ok(not FileAccess.file_exists(TEST_SAVE + ".tmp"), "tmp file cleaned up")
	var loaded: Dictionary = SaveManager.load_save(TEST_SAVE)
	_eq(int(loaded.get("version", 0)), SaveManager.SAVE_VERSION, "loaded version")
	_eq(int(loaded.get("best_wave", 0)), 6, "loaded best_wave")
	var loaded_run: RunState = RunState.from_dict(loaded.get("run", {}) as Dictionary, db)
	_eq(loaded_run.gold, 123, "loaded run gold")
	_eq(loaded_run.wave, 7, "loaded run wave")
	_eq(loaded_run.upgrade_level("archer_dmg"), 1, "loaded run upgrade")
	_ok(bool(loaded_run.flags.get("x", false)), "loaded run flags")
	_ok(loaded_run.fired_events.has("ev") and loaded_run.seen_notices.has("n"), "loaded run event/notice memory")
	# Rotation to .bak.
	var rs2 := RunState.new(db)
	rs2.wave = 9
	rs2.gold = 456
	_eq(SaveManager.save_atomic(TEST_SAVE, SaveManager.make_data(rs2, 8)), OK, "second save ok")
	_ok(FileAccess.file_exists(TEST_SAVE + ".bak"), "bak created")
	_eq(int(SaveManager.load_save(TEST_SAVE).get("best_wave", 0)), 8, "newest save loaded")
	# Corrupt primary -> falls back to .bak.
	var f: FileAccess = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string("{ this is not json !!!")
	f.close()
	_eq(int(SaveManager.load_save(TEST_SAVE).get("best_wave", 0)), 6, "corrupt primary falls back to bak")
	# Future version rejected.
	var f2: FileAccess = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f2.store_string(JSON.stringify({"version": SaveManager.SAVE_VERSION + 5, "best_wave": 99, "run": null}))
	f2.close()
	_eq(int(SaveManager.load_save(TEST_SAVE).get("best_wave", 0)), 6, "future primary falls back to valid bak")
	_eq(SaveManager.save_atomic(TEST_SAVE + ".bak", {"version": SaveManager.SAVE_VERSION + 5, "best_wave": 99, "run": null}), OK, "future bak written")
	_ok(SaveManager.load_save(TEST_SAVE).is_empty(), "future versions rejected entirely")
	# v1 -> v2 migration.
	var v1: Dictionary = {
		"version": 1, "best_wave": 4,
		"run": {"wave": 5, "castle_hp": 400.0, "gold": 123, "total_earned": 55, "kills": 7,
			"upgrades": {"archer_dmg": 2}, "heroes": {"zhang_fei": 1}},
	}
	_eq(SaveManager.save_atomic(TEST_SAVE, v1), OK, "v1 save written")
	var migrated: Dictionary = SaveManager.load_save(TEST_SAVE)
	_eq(int(migrated.get("version", 0)), 2, "v1 migrated to v2")
	var mrun: Dictionary = migrated.get("run", {})
	_ok(mrun.get("currencies", {}) is Dictionary, "v1 currencies dict created")
	_eq(int((mrun.get("currencies", {}) as Dictionary).get("gold", 0)), 123, "v1 gold moved to currencies")
	_ok(not mrun.has("gold"), "v1 gold key removed")
	_eq(int((mrun.get("total_earned", {}) as Dictionary).get("gold", 0)), 55, "v1 total_earned migrated")
	_ok(mrun.has("flags") and mrun.has("fired_events") and mrun.has("seen_notices") and mrun.has("run_time"), "v1 event fields added")
	var mstate: RunState = RunState.from_dict(mrun, db)
	_eq(mstate.gold, 123, "migrated state gold")
	_eq(mstate.upgrade_level("archer_dmg"), 2, "migrated state upgrade")
	_eq(mstate.hero_level_of("zhang_fei"), 1, "migrated state hero")
	# Validation.
	_ok(not SaveManager._validate({"version": 2, "best_wave": 0}), "missing run key rejected")
	_ok(not SaveManager._validate({"version": 2, "best_wave": -1, "run": null}), "negative best rejected")
	_ok(not SaveManager._validate({"version": 2, "best_wave": 0, "run": {"wave": 0, "castle_hp": 1.0, "currencies": {}}}), "wave 0 run rejected")
	_ok(not SaveManager._validate({"version": 2, "best_wave": 0, "run": {"wave": 1, "castle_hp": 1.0, "currencies": 5}}), "non-dict currencies rejected")
	_ok(not SaveManager._validate({"version": 2, "best_wave": 0, "run": {"wave": 1, "currencies": {}}}), "missing castle_hp rejected")
	_ok(SaveManager._validate({"version": 2, "best_wave": 0, "run": null}), "valid meta-only accepted")
	_ok(SaveManager._validate({"version": 2, "best_wave": 0, "run": {"wave": 1, "castle_hp": 10.0, "currencies": {"gold": 5}}}), "valid run accepted")
	# Meta-only save clears the run.
	_eq(SaveManager.save_atomic(TEST_SAVE, {"version": 2, "best_wave": 8, "run": null}), OK, "meta-only save")
	var meta_only: Dictionary = SaveManager.load_save(TEST_SAVE)
	_eq(meta_only.get("run"), null, "run cleared in meta-only save")
	_eq(int(meta_only.get("best_wave", 0)), 8, "best_wave preserved")
	# Nothing loadable -> {}.
	_cleanup_test_save()
	_ok(SaveManager.load_save(TEST_SAVE).is_empty(), "missing save returns empty")


func _cleanup_test_save() -> void:
	for p in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp", TEST_SAVE + ".bak.bak", TEST_SAVE + ".bak.tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_balance_shape() -> void:
	var db: ContentDB = ContentDB.shared()
	var em := EnemyModule.new(db)
	var stm := StageModule.new(db, em)
	var sc: Dictionary = stm.scaling("hulao")
	_ok(float(sc["hp"]) > 1.05 and float(sc["hp"]) < 1.25, "hp growth moderate")
	_ok(float(sc["bounty"]) > 1.0 and float(sc["bounty"]) < float(sc["hp"]), "bounty grows slower than hp")
	_ok(float(sc["dmg"]) > 1.0 and float(sc["dmg"]) <= float(sc["hp"]), "dmg growth moderate")
	_ok(float(sc["wall_dmg"]) >= 1.0 and float(sc["wall_dmg"]) < float(sc["dmg"]), "wall dmg grows slowest")
	# Every wave 1..80: non-empty composition, valid totals, monotonic schedule, boss last on boss waves.
	for wave in range(1, 81):
		var comp: Array[Dictionary] = stm.wave_composition("hulao", wave)
		_ok(comp.size() > 0, "wave %d has composition" % wave)
		var total: int = stm.wave_total_enemies("hulao", wave)
		var limit: int = (int(8.0 + 0.5 * float(wave)) + 1) if stm.wave_is_boss("hulao", wave) else (36 + 1)
		_ok(total > 0 and total <= limit, "wave %d total %d in range" % [wave, total])
		var sched: Array[Dictionary] = stm.spawn_schedule("hulao", wave)
		_eq(sched.size(), total, "wave %d schedule length" % wave)
		var last_t: float = -1.0
		for ev in sched:
			var t: float = float(ev["t"])
			_ok(t >= last_t, "wave %d schedule monotonic" % wave)
			last_t = t
		_ok(stm.wave_preview_text("hulao", wave) != "", "wave %d preview text" % wave)
		if wave % 10 == 0:
			_ok(stm.wave_is_boss("hulao", wave), "wave %d is boss" % wave)
			var boss_id: String = stm.boss_for_wave("hulao", wave)
			_ok(em.is_boss(boss_id), "wave %d boss id valid" % wave)
			_eq(String(sched[sched.size() - 1]["type"]), boss_id, "wave %d boss spawns last" % wave)
		else:
			_ok(not stm.wave_is_boss("hulao", wave), "wave %d not boss" % wave)
			_eq(stm.boss_for_wave("hulao", wave), "", "wave %d no boss id" % wave)
	# Unlock waves introduce their enemy type.
	var pool: Array = stm.def("hulao").get("pool", [])
	for raw in pool:
		var entry: Dictionary = raw as Dictionary
		var tid: String = String(entry["type"])
		var unlock: int = int(entry["unlock"])
		var found: bool = false
		for g in stm.wave_composition("hulao", unlock):
			if String(g["type"]) == tid and int(g["count"]) > 0:
				found = true
		_ok(found, "%s appears on unlock wave %d" % [tid, unlock])
	# Preview text names the boss in brackets.
	_ok(stm.wave_preview_text("hulao", 10).contains("【张角】"), "boss preview text")
	# 30-wave enemy total in the expected band.
	var total30: int = 0
	for wave in range(1, 31):
		total30 += stm.wave_total_enemies("hulao", wave)
	_ok(total30 > 400 and total30 < 1200, "30-wave enemy count reasonable (%d)" % total30)
	# Skill metadata.
	var prev_unlock: int = 0
	for sid in db.skill_order:
		var d: Dictionary = db.skill_def(sid)
		for key in ["name", "key", "cooldown", "unlock", "accent", "desc", "actions"]:
			_ok(d.has(key), "skill %s has %s" % [sid, key])
		_ok(int((d["unlock"] as Dictionary).get("wave", 0)) >= prev_unlock, "skill %s unlock order" % sid)
		prev_unlock = int((d["unlock"] as Dictionary).get("wave", 0))
		_ok((d["actions"] as Array).size() > 0, "skill %s has actions" % sid)
	# Upgrade / hero / enemy / notice metadata.
	for id in db.upgrade_order:
		var u: Dictionary = db.upgrade_def(id)
		for key in ["name", "glyph", "short", "base_cost", "growth", "accent", "unlock", "effects"]:
			_ok(u.has(key), "upgrade %s has %s" % [id, key])
	for hid in db.hero_order:
		var h: Dictionary = db.hero_def(hid)
		for key in ["name", "title", "glyph", "visual", "role", "recruit_cost", "upgrade_base", "upgrade_growth", "accent", "desc", "unlock", "ability"]:
			_ok(h.has(key), "hero %s has %s" % [hid, key])
		_ok(["attack", "buff", "summon", "support"].has(String(h.get("role", ""))), "hero %s role valid" % hid)
		var ab: Dictionary = h["ability"] as Dictionary
		for key in ["cooldown", "requires_hit", "actions"]:
			_ok(ab.has(key), "hero %s ability has %s" % [hid, key])
		if bool(ab.get("passive", false)):
			_ok((h.get("aura", []) as Array).size() > 0, "passive hero %s carries an aura" % hid)
		else:
			_ok((ab.get("actions", []) as Array).size() > 0, "hero %s has actions" % hid)
	for eid in db.enemy_order:
		var e: Dictionary = db.enemy_def(eid)
		for key in ["name", "visual", "turban", "cloth", "accent"]:
			_ok(e.has(key), "enemy %s has %s" % [eid, key])
	for nid in db.notice_order:
		var nd: Dictionary = db.notice_def(nid)
		_ok(nd.has("placement"), "notice %s has placement" % nid)
	# Archer spots fit on the wall; wall hero slots sit on the wall face in five ordered floors.
	for spot in db.archer_spots:
		_ok(spot.x >= 0.0 and spot.x <= db.wall_x and spot.y < db.ground_y, "archer spot on wall")
	var rows: Dictionary = {}
	for spot in db.wall_hero_spots:
		_ok(spot.x >= 0.0 and spot.x <= db.wall_x and spot.y > db.wall_top_y and spot.y < db.ground_y, "hero slot on wall face")
		if not rows.has(spot.y):
			rows[spot.y] = []
		(rows[spot.y] as Array).append(spot.x)
	var counts: Array = rows.values().map(func(r: Array) -> int: return r.size())
	_eq(counts, [3, 3, 3, 3, 3], "five tower floors hold 3 heroes each")
	for row in rows.values():
		for i in range(1, row.size()):
			_ok(row[i] - row[i - 1] >= 72.0, "slot frames on a floor do not overlap")
	# Every hero role has at least one representative in the base roster.
	var role_counts: Dictionary = {}
	for hid in db.hero_order:
		var role: String = String(db.hero_def(hid).get("role", "attack"))
		role_counts[role] = int(role_counts.get(role, 0)) + 1
	_ok(int(role_counts.get("attack", 0)) >= 8, "attack heroes present")
	_ok(int(role_counts.get("buff", 0)) >= 3, "buff heroes present")
	_ok(int(role_counts.get("summon", 0)) >= 3, "summon heroes present")
	_ok(int(role_counts.get("support", 0)) >= 1, "support heroes present")
	# Content files on disk are valid JSON and match the schema expectations.
	for table in ContentDB.TABLE_FILES:
		var path: String = ContentDB.BASE_DIR.path_join(table + ".json")
		_ok(FileAccess.file_exists(path), "content/%s.json exists" % table)
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_ok(parsed is Array, "content/%s.json is an array" % table)
	# Example mod files are valid JSON too.
	var mod_root: String = "res://mods/example_mod"
	_ok(FileAccess.file_exists(mod_root.path_join("mod.json")), "example mod manifest exists")
	for table in ContentDB.TABLE_FILES:
		var mp: String = mod_root.path_join("content/" + table + ".json")
		if FileAccess.file_exists(mp):
			var mp_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(mp))
			_ok(mp_parsed is Array, "example mod %s.json is an array" % table)
