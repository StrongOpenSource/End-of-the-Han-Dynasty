class_name ActionRunner
extends RefCounted
## Declarative action interpreter shared by hero abilities, stratagems and event rules.
##
## Content JSON describes *what* happens as a list of {"op": ...} dictionaries; this class
## knows *how* to apply each op against the running battle (world = main.gd). Adding new
## content normally never touches this file; adding a brand-new kind of effect means adding
## one op here (and listing it in KNOWN_OPS so ContentDB can validate content).

const KNOWN_OPS: Array[String] = [
	"damage_area", "stun_area", "damage_all", "damage_front", "damage_chain",
	"talisman", "fire_zone", "heal_wall", "heal_hero", "buff",
	"arrow_volley", "chain_lightning", "arcane_burst", "summon",
	"fx_ring", "fx_streak", "fx_text", "fx_burst", "fx_banner", "fx_boulders",
	"sound", "trauma", "toast", "show_notice",
	"grant_currency", "spend_currency", "set_flag", "clear_flag", "fire_event",
	"grant_upgrade", "grant_hero", "spawn_enemy",
]

var world: Variant = null
var db: ContentDB = null
var _fmt_re: RegEx = null


func _init(main_node: Node, content_db: ContentDB) -> void:
	world = main_node
	db = content_db


# =====================================================================
# Entry point
# =====================================================================

func run(actions: Variant, ctx: Dictionary) -> Dictionary:
	_prepare_ctx(ctx)
	if actions is Array:
		for raw in (actions as Array):
			if not (raw is Dictionary):
				continue
			var a: Dictionary = raw as Dictionary
			if not _should_run(a, ctx):
				continue
			_exec(a, ctx)
	return ctx


func _prepare_ctx(ctx: Dictionary) -> void:
	if not ctx.has("world"):
		ctx["world"] = world
	if not ctx.has("db"):
		ctx["db"] = db
	if not ctx.has("state"):
		ctx["state"] = world.get("state")
	var st: Variant = ctx["state"]
	if not ctx.has("wave"):
		ctx["wave"] = int(st.wave) if st != null else 1
	if not ctx.has("level"):
		ctx["level"] = 0
	if not ctx.has("hit"):
		ctx["hit"] = false
	if not ctx.has("healed_wall"):
		ctx["healed_wall"] = 0.0
	if not ctx.has("accent"):
		ctx["accent"] = Palette.GOLD
	if not ctx.has("source_pos"):
		ctx["source_pos"] = Vector2(db.wall_x - 70.0, 360.0)
	if not ctx.has("hero_id"):
		ctx["hero_id"] = ""


func _should_run(a: Dictionary, ctx: Dictionary) -> bool:
	var cond: String = String(a.get("if", ""))
	match cond:
		"", "always":
			return true
		"hit":
			return bool(ctx.get("hit", false))
		"no_hit":
			return not bool(ctx.get("hit", false))
		"healed":
			return float(ctx.get("healed_wall", 0.0)) > 0.5
		"hero_alive":
			return bool(world.get("hero_alive"))
		"hero_down":
			return not bool(world.get("hero_alive"))
	return true


# =====================================================================
# Value / colour / text / position helpers
# =====================================================================

## Resolves a numeric spec: number, or {"base": x, "per_level": y, "per_wave": z, "scale", "min", "max"}.
func val(spec: Variant, ctx: Dictionary) -> float:
	if spec is Dictionary:
		var d: Dictionary = spec as Dictionary
		var v: float = float(d.get("base", 0.0))
		v += float(d.get("per_level", 0.0)) * float(ctx.get("level", 0))
		v += float(d.get("per_wave", 0.0)) * float(ctx.get("wave", 1))
		if d.has("scale"):
			v *= float(d["scale"])
		if d.has("min"):
			v = maxf(v, float(d["min"]))
		if d.has("max"):
			v = minf(v, float(d["max"]))
		return v
	if spec == null:
		return 0.0
	return float(spec)


func resolve_color(spec: Variant, ctx: Dictionary) -> Color:
	var c: Color = Palette.GOLD
	var alpha_override: float = -1.0
	if spec is String:
		c = _named_color(String(spec), ctx)
	elif spec is Dictionary:
		var d: Dictionary = spec as Dictionary
		c = _named_color(String(d.get("color", "accent")), ctx)
		if d.has("lighten"):
			c = c.lightened(float(d["lighten"]))
		if d.has("darken"):
			c = c.darkened(float(d["darken"]))
		if d.has("alpha"):
			alpha_override = float(d["alpha"])
	if alpha_override >= 0.0:
		c.a = alpha_override
	return c


func _named_color(color_name: String, ctx: Dictionary) -> Color:
	match color_name:
		"accent":
			var ac: Color = ctx.get("accent", Palette.GOLD)
			return ac
		"gold":
			return Palette.GOLD
		"red":
			return Palette.RED
		"green":
			return Palette.GREEN
		"white":
			return Color.WHITE
	if color_name.begins_with("#"):
		return Color.from_string(color_name, Color.WHITE)
	return Color.from_string(color_name, Palette.GOLD)


func resolve_pos(spec: Variant, ctx: Dictionary) -> Vector2:
	if spec is Dictionary:
		var d: Dictionary = spec as Dictionary
		return Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
	if spec is Array:
		var arr: Array = spec as Array
		if arr.size() >= 2:
			return Vector2(float(arr[0]), float(arr[1]))
		return Vector2.ZERO
	var key: String = String(spec) if spec != null else ""
	match key:
		"hero_front":
			return Vector2(db.hero_x + 56.0, db.ground_y)
		"hero":
			var hu: Variant = world.get("hero_unit")
			if hu is Node2D:
				return (hu as Node2D).position
			return Vector2(db.hero_x, db.ground_y)
		"wall_hero":
			var sp: Vector2 = ctx.get("source_pos", Vector2(db.wall_x - 70.0, 360.0))
			return sp
		"wall":
			return Vector2(db.wall_x - 70.0, 360.0)
		"center":
			return Vector2(db.view_w * 0.5, db.view_h * 0.5)
		"last_pos", "last_target":
			var lp: Vector2 = ctx.get("last_pos", Vector2(db.view_w * 0.55, db.ground_y))
			return lp
		"first_target":
			var fp: Vector2 = ctx.get("first_target_pos", ctx.get("last_pos", Vector2(db.view_w * 0.55, db.ground_y)))
			return fp
	return Vector2.ZERO


func _offset_of(a: Dictionary, key: String) -> Vector2:
	return _vec(a.get(key, null))


func _vec(spec: Variant) -> Vector2:
	if spec is Array and (spec as Array).size() >= 2:
		var arr: Array = spec as Array
		return Vector2(float(arr[0]), float(arr[1]))
	if spec is Dictionary:
		var d: Dictionary = spec as Dictionary
		return Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
	return Vector2.ZERO


func _format_text(template: String, ctx: Dictionary) -> String:
	if _fmt_re == null:
		_fmt_re = RegEx.new()
		_fmt_re.compile("\\{([A-Za-z0-9_]+)(?::([^}]+))?\\}")
	var out: String = ""
	var last: int = 0
	for m in _fmt_re.search_all(template):
		out += template.substr(last, m.get_start() - last)
		var key: String = m.get_string(1)
		var fmt: String = m.get_string(2)
		var v: Variant = ctx.get(key, "")
		if fmt != "":
			out += fmt % v
		elif v is float:
			var f: float = float(v)
			if is_equal_approx(f, roundf(f)):
				out += str(int(roundf(f)))
			else:
				out += str(snappedf(f, 0.1))
		else:
			out += str(v)
		last = m.get_end()
	out += template.substr(last)
	return out


func _pitch(spec: Variant, ctx: Dictionary) -> float:
	if spec is Array and (spec as Array).size() >= 2:
		var arr: Array = spec as Array
		return _randf_range(float(arr[0]), float(arr[1]))
	if spec == null:
		return 1.0
	return val(spec, ctx)


func _randf_range(a: float, b: float) -> float:
	var rng: Variant = world.get("_rng")
	if rng is RandomNumberGenerator:
		return (rng as RandomNumberGenerator).randf_range(a, b)
	return randf_range(a, b)


func _randi_range(a: int, b: int) -> int:
	var rng: Variant = world.get("_rng")
	if rng is RandomNumberGenerator:
		return (rng as RandomNumberGenerator).randi_range(a, b)
	return randi_range(a, b)


# =====================================================================
# Enemy targeting helpers
# =====================================================================

func _alive(_ctx: Dictionary) -> Array[Enemy]:
	var out: Array[Enemy] = []
	var raw: Variant = world.get("enemies")
	if raw is Array:
		for e in (raw as Array):
			if e is Enemy and (e as Enemy).alive:
				out.append(e as Enemy)
	return out


func _front(range_x: float, ctx: Dictionary) -> Enemy:
	var best: Enemy = null
	var best_x: float = INF
	for e in _alive(ctx):
		if e.position.x <= range_x and e.position.x < best_x:
			best_x = e.position.x
			best = e
	return best


func _densest(radius: float, max_x: float, ctx: Dictionary) -> Enemy:
	var list: Array[Enemy] = _alive(ctx)
	var best: Enemy = null
	var best_count: int = -1
	for e in list:
		if e.position.x > max_x:
			continue
		var count: int = 0
		for o in list:
			if o.position.x <= max_x and o.position.distance_to(e.position) <= radius:
				count += 1
		if count > best_count:
			best_count = count
			best = e
	return best


func _range_x(a: Dictionary) -> float:
	if a.has("range_x"):
		return float(a["range_x"])
	return db.archer_range_x


func _fx() -> EffectsLayer:
	var f: Variant = world.get("fx")
	if f is EffectsLayer:
		return f as EffectsLayer
	return null


func _audio() -> AudioManager:
	var a: Variant = world.get("audio")
	if a is AudioManager:
		return a as AudioManager
	return null


# =====================================================================
# Op dispatch
# =====================================================================

func _exec(a: Dictionary, ctx: Dictionary) -> void:
	var op: String = String(a.get("op", ""))
	match op:
		"damage_area":
			_op_damage_area(a, ctx)
		"stun_area":
			_op_stun_area(a, ctx)
		"damage_all":
			_op_damage_all(a, ctx)
		"damage_front":
			_op_damage_front(a, ctx)
		"damage_chain":
			_op_damage_chain(a, ctx)
		"talisman":
			_op_talisman(a, ctx)
		"fire_zone":
			_op_fire_zone(a, ctx)
		"heal_wall":
			_op_heal_wall(a, ctx)
		"heal_hero":
			_op_heal_hero(a, ctx)
		"buff":
			_op_buff(a, ctx)
		"arrow_volley":
			_op_arrow_volley(a, ctx)
		"chain_lightning":
			_op_chain_lightning(a, ctx)
		"arcane_burst":
			_op_arcane_burst(a, ctx)
		"summon":
			_op_summon(a, ctx)
		"fx_ring":
			_op_fx_ring(a, ctx)
		"fx_streak":
			_op_fx_streak(a, ctx)
		"fx_text":
			_op_fx_text(a, ctx)
		"fx_burst":
			_op_fx_burst(a, ctx)
		"fx_banner":
			_op_fx_banner(a, ctx)
		"fx_boulders":
			_op_fx_boulders(a, ctx)
		"sound":
			_op_sound(a, ctx)
		"trauma":
			world.add_trauma(val(a.get("amount", 0.0), ctx))
		"toast":
			_op_toast(a, ctx)
		"show_notice":
			_op_show_notice(a, ctx)
		"grant_currency":
			_op_grant_currency(a, ctx)
		"spend_currency":
			_op_spend_currency(a, ctx)
		"set_flag":
			_op_set_flag(a, ctx)
		"clear_flag":
			_op_clear_flag(a, ctx)
		"fire_event":
			_op_fire_event(a, ctx)
		"grant_upgrade":
			_op_grant_upgrade(a, ctx)
		"grant_hero":
			_op_grant_hero(a, ctx)
		"spawn_enemy":
			_op_spawn_enemy(a, ctx)


# --- Combat ops -------------------------------------------------------

func _op_damage_area(a: Dictionary, ctx: Dictionary) -> void:
	var center: Vector2 = resolve_pos(a.get("center", "hero_front"), ctx) + _offset_of(a, "offset")
	var radius: float = val(a.get("radius", 120.0), ctx)
	var dmg: float = val(a.get("damage", 0.0), ctx)
	var pierce: float = val(a.get("pierce", 0.0), ctx)
	var source: String = String(a.get("source", "ability"))
	var stun: float = val(a.get("stun", 0.0), ctx)
	var any: bool = false
	for e in _alive(ctx):
		if e.position.distance_to(center) <= radius:
			any = true
			world._damage_enemy(e, dmg, pierce, false, source)
			if stun > 0.0 and e.alive:
				e.apply_stun(stun)
	if any:
		ctx["hit"] = true
		ctx["last_pos"] = center


func _op_stun_area(a: Dictionary, ctx: Dictionary) -> void:
	var center: Vector2 = resolve_pos(a.get("center", "hero_front"), ctx) + _offset_of(a, "offset")
	var radius: float = val(a.get("radius", 120.0), ctx)
	var stun: float = val(a.get("stun", 0.0), ctx)
	var any: bool = false
	for e in _alive(ctx):
		if e.position.distance_to(center) <= radius:
			e.apply_stun(stun)
			any = true
	if any:
		ctx["hit"] = true


func _op_damage_all(a: Dictionary, ctx: Dictionary) -> void:
	var dmg: float = val(a.get("damage", 0.0), ctx)
	var pierce: float = val(a.get("pierce", 0.0), ctx)
	var source: String = String(a.get("source", "skill"))
	var stun: float = val(a.get("stun", 0.0), ctx)
	var any: bool = false
	for e in _alive(ctx):
		any = true
		world._damage_enemy(e, dmg, pierce, false, source)
		if stun > 0.0 and e.alive:
			e.apply_stun(stun)
	if any:
		ctx["hit"] = true


func _op_damage_front(a: Dictionary, ctx: Dictionary) -> void:
	var target: Enemy = _front(_range_x(a), ctx)
	if target == null:
		return
	var dmg: float = val(a.get("damage", 0.0), ctx)
	var pierce: float = val(a.get("pierce", 0.0), ctx)
	var source: String = String(a.get("source", "ability"))
	world._damage_enemy(target, dmg, pierce, false, source)
	ctx["hit"] = true
	ctx["first_target_pos"] = target.position
	ctx["last_target_pos"] = target.position
	ctx["last_pos"] = target.position


func _op_damage_chain(a: Dictionary, ctx: Dictionary) -> void:
	var first: Enemy = _front(_range_x(a), ctx)
	if first == null:
		return
	var band: float = val(a.get("band", 70.0), ctx)
	var x_tol: float = val(a.get("x_tolerance", 24.0), ctx)
	var max_targets: int = int(a.get("max_targets", 4))
	var candidates: Array[Enemy] = []
	for e in _alive(ctx):
		if absf(e.position.y - first.position.y) <= band and e.position.x >= first.position.x - x_tol:
			candidates.append(e)
	candidates.sort_custom(func(x: Enemy, y: Enemy) -> bool: return x.position.x < y.position.x)
	var dmg: float = val(a.get("damage", 0.0), ctx)
	var pierce: float = val(a.get("pierce", 0.0), ctx)
	var source: String = String(a.get("source", "ability"))
	var last_pos: Vector2 = first.position
	for i in mini(max_targets, candidates.size()):
		var e2: Enemy = candidates[i]
		world._damage_enemy(e2, dmg, pierce, false, source)
		last_pos = e2.position
	ctx["hit"] = true
	ctx["first_target_pos"] = first.position
	ctx["last_target_pos"] = last_pos
	ctx["last_pos"] = last_pos


func _op_talisman(a: Dictionary, ctx: Dictionary) -> void:
	var radius: float = val(a.get("radius", 90.0), ctx)
	var max_x: float = float(a.get("max_x", db.archer_range_x))
	var target: Enemy = null
	if String(a.get("target", "densest")) == "front":
		target = _front(max_x, ctx)
	else:
		target = _densest(radius, max_x, ctx)
	if target == null:
		return
	var from_pos: Vector2 = resolve_pos(a.get("from", "wall_hero"), ctx) + _vec(a.get("from_offset", [8.0, -18.0]))
	var dest: Vector2 = target.position + _vec(a.get("dest_offset", [0.0, -20.0]))
	var proj := Projectile.new()
	proj.setup_talisman(from_pos, dest, val(a.get("damage", 0.0), ctx), val(a.get("burn_dps", 0.0), ctx), val(a.get("burn_time", 0.0), ctx), radius)
	proj.pierce = val(a.get("pierce", 0.2), ctx)
	proj.impact_text = String(a.get("text", "火计!"))
	proj.impact_color = resolve_color(a.get("impact_color", "#ffb066"), ctx)
	proj.impact_sound = String(a.get("impact_sound", "fire"))
	var proj_root: Variant = world.get("proj_root")
	if proj_root is Node:
		(proj_root as Node).add_child(proj)
	var plist: Variant = world.get("projectiles")
	if plist is Array:
		(plist as Array).append(proj)
	ctx["hit"] = true
	ctx["last_pos"] = target.position
	ctx["last_target_pos"] = target.position
	var snd: String = String(a.get("sound", ""))
	if snd != "":
		var audio: AudioManager = _audio()
		if audio != null:
			audio.play(snd, float(a.get("volume_db", -12.0)), _pitch(a.get("pitch", null), ctx))


func _op_fire_zone(a: Dictionary, ctx: Dictionary) -> void:
	var radius: float = val(a.get("radius", 130.0), ctx)
	var max_x: float = float(a.get("max_x", INF))
	var target: Enemy = null
	if String(a.get("target", "densest")) == "front":
		target = _front(max_x, ctx)
	else:
		target = _densest(radius, max_x, ctx)
	if target == null:
		return
	var pos: Vector2 = target.position + _vec(a.get("offset", [0.0, 10.0]))
	var duration: float = maxf(0.1, val(a.get("duration", 3.0), ctx))
	var total: float = val(a.get("total", 0.0), ctx)
	var zone: Dictionary = {
		"pos": pos, "radius": radius, "time": duration, "tick": 0.0,
		"dps": total / duration,
		"pierce": val(a.get("pierce", 0.0), ctx),
		"burn_ratio": val(a.get("burn_ratio", 0.35), ctx),
		"burn_time": val(a.get("burn_time", 1.2), ctx),
		"tick_interval": val(a.get("tick_interval", 0.25), ctx),
	}
	var f: EffectsLayer = _fx()
	if f != null:
		f.add_fire_zone(pos, radius, duration)
	var zones: Variant = world.get("fire_zones")
	if zones is Array:
		(zones as Array).append(zone)
	ctx["hit"] = true
	ctx["last_pos"] = pos


func _op_heal_wall(a: Dictionary, ctx: Dictionary) -> void:
	var st: Variant = ctx.get("state")
	if not (st is RunState):
		return
	var rs: RunState = st as RunState
	var amount: float = val(a.get("flat", 0.0), ctx) + val(a.get("ratio", 0.0), ctx) * rs.wall_max_hp()
	var healed: float = rs.heal(amount)
	ctx["healed_wall"] = healed
	ctx["healed"] = healed
	var castle: Variant = world.get("castle")
	if castle is CastleView:
		(castle as CastleView).set_hp_ratio(rs.castle_hp / maxf(rs.wall_max_hp(), 0.001))
	world.refresh_ui()


func _op_heal_hero(a: Dictionary, ctx: Dictionary) -> void:
	var st: Variant = ctx.get("state")
	if not (st is RunState):
		return
	var rs: RunState = st as RunState
	var amount: float = val(a.get("flat", 0.0), ctx) + val(a.get("percent", 0.0), ctx) * rs.hero_max_hp()
	if amount > 0.0:
		world.heal_hero(amount)


func _op_buff(a: Dictionary, ctx: Dictionary) -> void:
	var kind: String = String(a.get("kind", ""))
	var time: float = val(a.get("time", 5.0), ctx)
	ctx["buff_time"] = time
	match kind:
		"arrow_rain":
			world.arrow_rain_timer = time
			world.arrow_rain_extra_timer = float(a.get("extra_start", 0.05))
			world.arrow_rain_rate = float(a.get("rate", 2.2))
			world.arrow_rain_extra_interval = float(a.get("extra_interval", 0.14))
		"drum":
			world.drum_timer = time
			world.drum_damage_mult = float(a.get("dmg_mult", 1.5))
			world.drum_speed_mult = float(a.get("speed_mult", 1.4))
			var castle: Variant = world.get("castle")
			if castle is CastleView:
				(castle as CastleView).set_drum(true)
			var hu: Variant = world.get("hero_unit")
			if hu is HeroUnit:
				(hu as HeroUnit).drum_aura = true
		"rally":
			world.rally_timer = time
			world.rally_damage_mult = maxf(1.0, val(a.get("dmg_mult", 1.25), ctx))
			world.rally_speed_mult = maxf(1.0, val(a.get("speed_mult", 1.15), ctx))
		"haste":
			world.haste_timer = time
			world.haste_speed_mult = maxf(1.0, val(a.get("speed_mult", 1.5), ctx))
			world.haste_cd_mult = clampf(val(a.get("cd_mult", 0.7), ctx), 0.2, 1.0)


# --- Hero-attack ops (volley / chain lightning / arcane burst / summon) ----

## Fires one homing arrow at each of the front-most enemies in range.
func _op_arrow_volley(a: Dictionary, ctx: Dictionary) -> void:
	var max_x: float = _range_x(a)
	var count: int = maxi(1, int(a.get("count", 3)))
	var candidates: Array[Enemy] = []
	for e in _alive(ctx):
		if e.position.x <= max_x:
			candidates.append(e)
	if candidates.is_empty():
		return
	candidates.sort_custom(func(x: Enemy, y: Enemy) -> bool: return x.position.x < y.position.x)
	var dmg: float = val(a.get("damage", 0.0), ctx)
	var pierce: float = val(a.get("pierce", 0.0), ctx)
	var source: String = String(a.get("source", "ability"))
	var from_pos: Vector2 = resolve_pos(a.get("from", "wall_hero"), ctx) + _vec(a.get("from_offset", [8.0, -22.0]))
	var proj_root: Variant = world.get("proj_root")
	var plist: Variant = world.get("projectiles")
	var last_pos: Vector2 = candidates[0].position
	for i in mini(count, candidates.size()):
		var target: Enemy = candidates[i]
		var proj := Projectile.new()
		proj.setup_arrow(from_pos, target, dmg, pierce, false, source)
		if proj_root is Node:
			(proj_root as Node).add_child(proj)
		if plist is Array:
			(plist as Array).append(proj)
		last_pos = target.position
	ctx["hit"] = true
	ctx["first_target_pos"] = candidates[0].position
	ctx["last_target_pos"] = last_pos
	ctx["last_pos"] = last_pos
	var snd: String = String(a.get("sound", ""))
	if snd != "":
		var audio: AudioManager = _audio()
		if audio != null:
			audio.play(snd, float(a.get("volume_db", -12.0)), _pitch(a.get("pitch", null), ctx))


## Lightning bolt that jumps between nearby enemies, losing power on each jump.
func _op_chain_lightning(a: Dictionary, ctx: Dictionary) -> void:
	var max_x: float = _range_x(a)
	var first: Enemy = _front(max_x, ctx)
	if first == null:
		return
	var max_targets: int = maxi(1, int(a.get("targets", 4)))
	var jump: float = val(a.get("jump_radius", 170.0), ctx)
	var dmg: float = val(a.get("damage", 0.0), ctx)
	var pierce: float = val(a.get("pierce", 0.0), ctx)
	var falloff: float = clampf(val(a.get("falloff", 0.8), ctx), 0.1, 1.0)
	var stun: float = val(a.get("stun", 0.0), ctx)
	var source: String = String(a.get("source", "ability"))
	var color: Color = resolve_color(a.get("color", "#cfe0ff"), ctx)
	var width: float = val(a.get("width", 4.0), ctx)
	var life: float = val(a.get("life", 0.16), ctx)
	var from_pos: Vector2 = resolve_pos(a.get("from", "wall_hero"), ctx) + _vec(a.get("from_offset", [8.0, -24.0]))
	var pool: Array[Enemy] = _alive(ctx)
	var hit: Array[Enemy] = []
	var current: Enemy = first
	var last_enemy: Enemy = first
	var prev_pos: Vector2 = from_pos
	var f: EffectsLayer = _fx()
	var mult: float = 1.0
	for _i in max_targets:
		if current == null:
			break
		hit.append(current)
		last_enemy = current
		world._damage_enemy(current, dmg * mult, pierce, false, source)
		if stun > 0.0 and current.alive:
			current.apply_stun(stun)
		var target_pos: Vector2 = current.position + Vector2(0.0, -34.0)
		if f != null:
			f.add_streak(prev_pos, target_pos, color, width, life)
		prev_pos = target_pos
		mult *= falloff
		var next: Enemy = null
		var best_d: float = jump
		for e in pool:
			if not e.alive or hit.has(e):
				continue
			var d: float = e.position.distance_to(current.position)
			if d <= best_d:
				best_d = d
				next = e
		current = next
	ctx["hit"] = true
	ctx["first_target_pos"] = first.position
	ctx["last_target_pos"] = last_enemy.position
	ctx["last_pos"] = last_enemy.position


## Arcane explosion around the densest enemy cluster; can slow survivors.
func _op_arcane_burst(a: Dictionary, ctx: Dictionary) -> void:
	var radius: float = val(a.get("radius", 100.0), ctx)
	var max_x: float = float(a.get("max_x", db.archer_range_x))
	var target: Enemy = null
	if String(a.get("target", "densest")) == "front":
		target = _front(max_x, ctx)
	else:
		target = _densest(radius, max_x, ctx)
	if target == null:
		return
	var center: Vector2 = target.position + _vec(a.get("offset", [0.0, 0.0]))
	var dmg: float = val(a.get("damage", 0.0), ctx)
	var pierce: float = val(a.get("pierce", 0.0), ctx)
	var slow: float = val(a.get("slow", 0.0), ctx)
	var slow_time: float = val(a.get("slow_time", 0.0), ctx)
	var source: String = String(a.get("source", "ability"))
	var any: bool = false
	for e in _alive(ctx):
		if e.position.distance_to(center) <= radius + e.radius * 0.5:
			any = true
			world._damage_enemy(e, dmg, pierce, false, source)
			if e.alive and slow > 0.0 and slow_time > 0.0:
				e.apply_slow(slow, slow_time)
	if any:
		ctx["hit"] = true
		ctx["last_pos"] = center
		ctx["last_target_pos"] = center


## Calls a squad of temporary helpers onto the field (see main.gd spawn_minions).
func _op_summon(a: Dictionary, ctx: Dictionary) -> void:
	var unit: Variant = a.get("unit", null)
	if not (unit is Dictionary):
		return
	var u: Dictionary = unit as Dictionary
	var spec: Dictionary = {
		"kind": String(u.get("kind", "melee")),
		"name": String(u.get("name", "义兵")),
		"glyph": String(u.get("glyph", "")),
		"color": String(u.get("color", "#a8d88f")),
		"hp": val(u.get("hp", 100.0), ctx),
		"damage": val(u.get("damage", 10.0), ctx),
		"interval": maxf(0.1, val(u.get("interval", 0.8), ctx)),
		"speed": maxf(10.0, val(u.get("speed", 160.0), ctx)),
		"duration": maxf(1.0, val(u.get("duration", 12.0), ctx)),
		"reach": maxf(0.0, val(u.get("reach", 60.0), ctx)),
		"scale": maxf(0.3, val(u.get("scale", 0.8), ctx)),
		"max_active": maxi(1, int(u.get("max_active", 8))),
		"hold_offset": val(u.get("hold_offset", 48.0), ctx),
		# 出阵单位的索敌与推进范围（见 DeployModule / main._update_minions）。
		"engage_range": maxf(20.0, val(u.get("engage_range", 260.0), ctx)),
		"max_advance": maxf(0.0, val(u.get("max_advance", 130.0), ctx)),
		"preferred_gap": maxf(0.0, val(u.get("preferred_gap", 90.0), ctx)),
		"range_x": val(u.get("range_x", db.archer_range_x), ctx),
		"pierce": val(u.get("pierce", 0.0), ctx),
		"owner_id": String(ctx.get("hero_id", "")),
	}
	var count: int = maxi(1, int(a.get("count", 1)))
	var from_pos: Vector2 = resolve_pos(a.get("from", "wall_hero"), ctx)
	var spawned: int = 0
	if world.has_method("spawn_minions"):
		spawned = int(world.call("spawn_minions", count, spec, from_pos))
	ctx["summoned"] = spawned
	if spawned > 0:
		ctx["hit"] = true


# --- Visual / audio ops ----------------------------------------------

func _op_fx_ring(a: Dictionary, ctx: Dictionary) -> void:
	var f: EffectsLayer = _fx()
	if f == null:
		return
	var pos: Vector2 = resolve_pos(a.get("pos", "last_pos"), ctx) + _offset_of(a, "offset")
	f.add_ring(pos, val(a.get("r0", 20.0), ctx), val(a.get("r1", 100.0), ctx), resolve_color(a.get("color", "accent"), ctx), val(a.get("life", 0.4), ctx), val(a.get("width", 4.0), ctx))


func _op_fx_streak(a: Dictionary, ctx: Dictionary) -> void:
	var f: EffectsLayer = _fx()
	if f == null:
		return
	var from_pos: Vector2 = resolve_pos(a.get("from", "source_pos"), ctx) + _offset_of(a, "from_offset")
	var to_pos: Vector2 = resolve_pos(a.get("to", "last_target"), ctx) + _offset_of(a, "to_offset")
	f.add_streak(from_pos, to_pos, resolve_color(a.get("color", "accent"), ctx), val(a.get("width", 4.0), ctx), val(a.get("life", 0.18), ctx))


func _op_fx_text(a: Dictionary, ctx: Dictionary) -> void:
	var f: EffectsLayer = _fx()
	if f == null:
		return
	var pos: Vector2 = resolve_pos(a.get("pos", "last_pos"), ctx) + _offset_of(a, "offset")
	var text: String = _format_text(String(a.get("text", "")), ctx)
	f.add_text(pos, text, resolve_color(a.get("color", "#fff2d0"), ctx), int(a.get("size", 16)), val(a.get("life", 0.8), ctx), float(a.get("rise", -46.0)), float(a.get("gravity", 20.0)), bool(a.get("serif", false)))


func _op_fx_burst(a: Dictionary, ctx: Dictionary) -> void:
	var f: EffectsLayer = _fx()
	if f == null:
		return
	var pos: Vector2 = resolve_pos(a.get("pos", "last_pos"), ctx) + _offset_of(a, "offset")
	f.add_burst(pos, resolve_color(a.get("color", "#ff8a3c"), ctx), int(a.get("count", 8)), float(a.get("speed", 150.0)), float(a.get("life", 0.5)), float(a.get("size", 3.2)), float(a.get("gravity", 160.0)), String(a.get("kind", "spark")))


func _op_fx_banner(a: Dictionary, ctx: Dictionary) -> void:
	var f: EffectsLayer = _fx()
	if f == null:
		return
	f.add_banner(_format_text(String(a.get("title", "")), ctx), _format_text(String(a.get("sub", "")), ctx), resolve_color(a.get("color", "gold"), ctx), float(a.get("life", 2.0)))


func _op_fx_boulders(a: Dictionary, ctx: Dictionary) -> void:
	var f: EffectsLayer = _fx()
	if f == null:
		return
	var targets: Array[Enemy] = _alive(ctx)
	if targets.is_empty():
		return
	var count: int = mini(int(a.get("count", 8)), targets.size())
	var radius: float = val(a.get("radius", 20.0), ctx)
	var per: float = val(a.get("radius_per_target", 0.4), ctx)
	var delay: float = val(a.get("delay", 0.3), ctx)
	for _i in count:
		var e: Enemy = targets[_randi_range(0, targets.size() - 1)]
		f.add_boulder(e.position + Vector2(0.0, 4.0), radius + e.radius * per, _randf_range(0.0, delay))


func _op_sound(a: Dictionary, ctx: Dictionary) -> void:
	var audio: AudioManager = _audio()
	if audio == null:
		return
	audio.play(String(a.get("name", "")), float(a.get("volume_db", 0.0)), _pitch(a.get("pitch", null), ctx))


# --- UI / notices ----------------------------------------------------

func _op_toast(a: Dictionary, ctx: Dictionary) -> void:
	var hud: Variant = world.get("hud")
	if hud is GameHUD:
		(hud as GameHUD).toast(_format_text(String(a.get("text", "")), ctx), resolve_color(a.get("color", "#f2e6cf"), ctx))


func _op_show_notice(a: Dictionary, ctx: Dictionary) -> void:
	var nm: Variant = world.get("notices")
	if nm is NoticeModule:
		(nm as NoticeModule).play(String(a.get("id", "")), world, ctx)


# --- Economy / state ops ---------------------------------------------

func _op_grant_currency(a: Dictionary, ctx: Dictionary) -> void:
	var st: Variant = ctx.get("state")
	if not (st is RunState):
		return
	var cm: Variant = world.get("currencies")
	if not (cm is CurrencyModule):
		return
	var cid: String = String(a.get("currency", db.primary_currency_id))
	var added: int = (cm as CurrencyModule).grant(st as RunState, cid, int(round(val(a.get("amount", 0.0), ctx))), String(a.get("reason", "event")))
	ctx["granted"] = added
	ctx["granted_" + cid] = added
	world.notify_currency_changed(cid, added, String(a.get("reason", "event")))
	world.refresh_ui()


func _op_spend_currency(a: Dictionary, ctx: Dictionary) -> void:
	var st: Variant = ctx.get("state")
	if not (st is RunState):
		return
	var cm: Variant = world.get("currencies")
	if not (cm is CurrencyModule):
		return
	var cid: String = String(a.get("currency", db.primary_currency_id))
	var amount: int = int(round(val(a.get("amount", 0.0), ctx)))
	if (cm as CurrencyModule).spend(st as RunState, {cid: amount}, String(a.get("reason", "event"))):
		world.notify_currency_changed(cid, -amount, String(a.get("reason", "event")))
	world.refresh_ui()


func _op_set_flag(a: Dictionary, ctx: Dictionary) -> void:
	var st: Variant = ctx.get("state")
	if not (st is RunState):
		return
	var rs: RunState = st as RunState
	var key: String = String(a.get("key", ""))
	if key == "":
		return
	var value: Variant = a.get("value", true)
	rs.flags[key] = value
	world.emit_event("flag_set", {"key": key, "value": value})


func _op_clear_flag(a: Dictionary, ctx: Dictionary) -> void:
	var st: Variant = ctx.get("state")
	if not (st is RunState):
		return
	var rs: RunState = st as RunState
	rs.flags.erase(String(a.get("key", "")))


func _op_fire_event(a: Dictionary, ctx: Dictionary) -> void:
	var eng: Variant = world.get("events")
	if eng is EventEngine:
		var payload: Variant = a.get("payload", {})
		(eng as EventEngine).fire(String(a.get("id", "")), payload as Dictionary if payload is Dictionary else {})


func _op_grant_upgrade(a: Dictionary, ctx: Dictionary) -> void:
	var st: Variant = ctx.get("state")
	if not (st is RunState):
		return
	var rs: RunState = st as RunState
	var id: String = String(a.get("id", ""))
	if not db.upgrades.has(id):
		return
	rs.upgrades[id] = rs.upgrade_level(id) + maxi(1, int(a.get("levels", 1)))
	rs.castle_hp = minf(rs.castle_hp, rs.wall_max_hp())
	var castle: Variant = world.get("castle")
	if castle is CastleView:
		(castle as CastleView).set_hp_ratio(rs.castle_hp / maxf(rs.wall_max_hp(), 0.001))
	world.refresh_ui()


func _op_grant_hero(a: Dictionary, ctx: Dictionary) -> void:
	var st: Variant = ctx.get("state")
	if not (st is RunState):
		return
	var rs: RunState = st as RunState
	var id: String = String(a.get("id", ""))
	if not db.heroes.has(id):
		return
	var lvl: int = rs.hero_level_of(id) + maxi(1, int(a.get("levels", 1)))
	rs.heroes[id] = lvl
	var cm: Variant = world.get("castle_mod")
	if cm is CastleModule:
		(cm as CastleModule).assign(rs, id)
	var castle: Variant = world.get("castle")
	if castle is CastleView:
		(castle as CastleView).set_garrison(rs.garrison)
		(castle as CastleView).set_wall_hero(id, lvl)
	world.refresh_ui()


func _op_spawn_enemy(a: Dictionary, ctx: Dictionary) -> void:
	var tid: String = String(a.get("type", ""))
	if not db.enemies.has(tid):
		return
	var count: int = maxi(1, int(a.get("count", 1)))
	for _i in count:
		world._spawn_enemy(tid)
