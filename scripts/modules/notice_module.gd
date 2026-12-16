class_name NoticeModule
extends RefCounted
## Notices (公告) defined in content/notices.json.
##   placement "title" -> shown on the title-screen board, sorted by priority descending
##   placement "play"  -> style "toast" (HUD toast) or "banner" (big centre banner), triggered by events
## Text templates may reference event context keys, e.g. "斩将获军功 +{granted_merit}".

var db: ContentDB
var _fmt_re: RegEx = null


func _init(content_db: ContentDB) -> void:
	db = content_db


func def(id: String) -> Dictionary:
	return db.notice_def(id)


func has(id: String) -> bool:
	return db.notices.has(id)


## Title-screen notices, highest priority first.
func title_notices() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in db.notice_order:
		var d: Dictionary = db.notice_def(id)
		if String(d.get("placement", "play")) != "title":
			continue
		out.append({
			"id": id,
			"title": String(d.get("title", "")),
			"body": String(d.get("body", "")),
			"color": db.color_of(String(d.get("color", "#f0cf7a")), Palette.GOLD),
			"priority": int(d.get("priority", 0)),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["priority"]) > int(b["priority"]))
	return out


func play(id: String, world: Variant, ctx: Dictionary = {}) -> bool:
	if not db.notices.has(id):
		return false
	var d: Dictionary = db.notice_def(id)
	if String(d.get("placement", "play")) != "play":
		return false
	var st: Variant = ctx.get("state", null)
	if st is RunState:
		(st as RunState).seen_notices[id] = true
	var style: String = String(d.get("style", "toast"))
	var color: Color = db.color_of(String(d.get("color", "#f2e6cf")), Palette.TEXT)
	if style == "banner":
		var fx: Variant = world.get("fx")
		if fx is EffectsLayer:
			(fx as EffectsLayer).add_banner(
				format_text(String(d.get("title", "")), ctx),
				format_text(String(d.get("sub", "")), ctx),
				color,
				float(d.get("life", 2.0))
			)
	else:
		var hud: Variant = world.get("hud")
		if hud is GameHUD:
			(hud as GameHUD).toast(format_text(String(d.get("text", "")), ctx), color, float(d.get("duration", 2.0)))
	var snd: String = String(d.get("sound", ""))
	if snd != "":
		var audio: Variant = world.get("audio")
		if audio is AudioManager:
			(audio as AudioManager).play(snd, float(d.get("volume_db", -6.0)))
	return true


func seen(state: RunState, id: String) -> bool:
	return state != null and state.seen_notices.has(id)


## Replaces {key} / {key:format} placeholders using values from ctx.
func format_text(template: String, ctx: Dictionary) -> String:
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
