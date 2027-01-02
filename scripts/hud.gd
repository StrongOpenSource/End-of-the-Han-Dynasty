class_name GameHUD
extends CanvasLayer
## All menus and HUD, built in code with one shared Theme and populated from ContentDB.
## Screens: title / playing / paused / game_over, plus the mod manager overlay.
## Cards, skill buttons, currency counters and title notices are rebuilt whenever content reloads.

signal new_game_requested
signal continue_requested
signal quit_requested
signal resume_requested
signal restart_requested
signal retry_wave_requested(wave: int)
signal return_to_title_requested
signal pause_requested
signal speed_cycle_requested
signal mute_toggle_requested
signal auto_toggle_requested
signal relic_chosen(id: String)
signal next_wave_requested
signal retry_previous_requested
signal auto_battle_toggle_requested
signal save_requested
signal upgrade_pressed(id: String)
signal hero_pressed(id: String)
signal garrison_pressed(id: String)
signal skill_pressed(id: String)
signal mods_reload_requested

const FONT_BODY: Font = preload("res://assets/fonts/HanmoHand.ttf")
const FONT_SERIF: Font = preload("res://assets/fonts/HanmoHand.ttf")

var game: Node = null
var state: RunState = null
var db: ContentDB = null

# Service views over the shared ContentDB (stateless wrappers).
var currencies: CurrencyModule = null
var upgrades: UpgradeModule = null
var heroes: HeroModule = null
var castle_mod: CastleModule = null
var skills: SkillModule = null
var enemies_mod: EnemyModule = null
var stages: StageModule = null
var notices_mod: NoticeModule = null

var _root: Control
var _theme: Theme
var _screen: String = "title"
var _tab: int = 0

# Top bar
var _wave_label: Label
var _phase_label: Label
var _currency_row: HBoxContainer
var _currency_labels: Dictionary = {}
var _hp_label: Label
var _hp_bar: ProgressBar
var _kills_label: Label
var _next_wave_button: Button
var _speed_button: Button
var _pause_button: Button
var _mute_button: Button
var _auto_button: Button
var _relic_overlay: Control
var _relic_row: HBoxContainer
var _relic_buttons: Array[Button] = []
var _relic_label: Label
var _preview_panel: PanelContainer
var _preview_label: Label
var _boss_box: VBoxContainer
var _boss_name: Label
var _boss_bar: ProgressBar

# Camp (home) widgets: town buildings, castle/archer panel, icon grid, popups
var _camp: Control
var _town: Control
var _side_buttons: VBoxContainer
var _extra_row: HFlowContainer
var _tab_upgrades: Button
var _tab_heroes: Button
var _roster_overlay: Control
var _roster_hint: Label
var _cards_scroll: ScrollContainer
var _cards_row: GridContainer
var _upgrade_cards: Dictionary = {}
var _hero_cards: Dictionary = {}
var _info_overlay: Control
var _info_title: Label
var _info_list: VBoxContainer
var _info_close: Button

# Bottom corners: round system buttons (left), 重试/战斗 or skills (right)
var _round_row: HBoxContainer
var _auto_battle_button: Button
var _save_button: Button
var _retry_button: Button
var _battle_row: HBoxContainer
var _skill_row: HBoxContainer
var _skill_buttons: Dictionary = {}
var _skill_bars: Dictionary = {}
var _stage_bar: ProgressBar
var _main_hp_label: Label
var _main_hp_bar: ProgressBar

# Title overlay
var _title_overlay: Control
var _title_continue: Button
var _title_new: Button
var _title_mods: Button
var _title_quit: Button
var _title_best: Label
var _title_hint: Label
var _title_notice_panel: PanelContainer
var _title_notice_list: VBoxContainer

# Mod overlay
var _mods_overlay: Control
var _mod_list: VBoxContainer
var _mod_errors_label: Label
var _mods_close: Button
var _mod_toggle_buttons: Dictionary = {}

# Pause / game over overlays
var _pause_overlay: Control
var _pause_resume: Button
var _pause_mute: Button
var _gameover_overlay: Control
var _gameover_hint: Label
var _gameover_stats: Label
var _gameover_best: Label
var _gameover_retry: Button
var _gameover_farm: Button
var _retry_wave: int = 1
var _farm_wave: int = 0

var _toast_label: Label
var _toast_tween: Tween


func _ready() -> void:
	layer = 10
	if db == null:
		db = ContentDB.shared()
	_init_modules()
	_theme = _build_theme()
	_build_root()
	_build_top_bar()
	_build_preview_and_boss()
	_build_camp()
	_build_corners()
	# Toast is built before the overlays so modal layers always cover it.
	_build_toast()
	_build_roster_overlay()
	_build_info_overlay()
	_build_title_overlay()
	_build_mods_overlay()
	_build_relic_overlay()
	_build_pause_overlay()
	_build_gameover_overlay()
	show_title(false, 0)


func _init_modules() -> void:
	currencies = CurrencyModule.new(db)
	upgrades = UpgradeModule.new(db, currencies)
	castle_mod = CastleModule.new(db)
	heroes = HeroModule.new(db, currencies)
	heroes.castle = castle_mod
	skills = SkillModule.new(db, currencies)
	enemies_mod = EnemyModule.new(db)
	stages = StageModule.new(db, enemies_mod)
	notices_mod = NoticeModule.new(db)


## Called by main after content/mods were reloaded (the db instance stays the same).
func on_content_reloaded() -> void:
	_init_modules()
	_rebuild_currencies()
	_rebuild_cards()
	_rebuild_skills()
	close_popups()
	_rebuild_title_notices()
	_refresh_title_hint()
	_refresh_mod_list()
	if state != null:
		refresh_all()


# =====================================================================
# Theme
# =====================================================================

func _sb(bg: Color, border: Color, border_w: int = 1, radius: int = 6, margin_h: int = 10, margin_v: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	radius = radius + 4 if radius < 30 else radius
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	# A thicker bottom edge gives buttons and panels the chunky toy-block look.
	sb.border_width_bottom = border_w + 2 if border_w > 0 and margin_h > 0 else border_w
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	return sb


func _variation(base: String, name: String) -> void:
	_theme.set_type_variation(name, base)


func _button_styles(variation: String, normal: StyleBoxFlat, hover: StyleBoxFlat, pressed: StyleBoxFlat, disabled: StyleBoxFlat, focus: StyleBoxFlat) -> void:
	if variation != "Button":
		_variation("Button", variation)
	_theme.set_stylebox("normal", variation, normal)
	_theme.set_stylebox("hover", variation, hover)
	_theme.set_stylebox("pressed", variation, pressed)
	_theme.set_stylebox("disabled", variation, disabled)
	_theme.set_stylebox("focus", variation, focus)


func _build_theme() -> Theme:
	_theme = Theme.new()
	var t: Theme = _theme
	t.default_font = FONT_BODY
	t.default_font_size = 15

	# ---- Typography scale: 84 / 34 / 22 / 17 / 15 / 14 / 13 / 12 ----
	_variation("Label", "TitleLabel")
	t.set_font("font", "TitleLabel", FONT_SERIF)
	t.set_font_size("font_size", "TitleLabel", 84)
	t.set_color("font_color", "TitleLabel", Palette.GOLD)
	t.set_color("font_outline_color", "TitleLabel", Color(0.05, 0.04, 0.06, 0.92))
	t.set_constant("outline_size", "TitleLabel", 12)

	_variation("Label", "HeadingLabel")
	t.set_font("font", "HeadingLabel", FONT_SERIF)
	t.set_font_size("font_size", "HeadingLabel", 34)
	t.set_color("font_color", "HeadingLabel", Palette.GOLD)
	t.set_color("font_outline_color", "HeadingLabel", Color(0.05, 0.04, 0.06, 0.9))
	t.set_constant("outline_size", "HeadingLabel", 6)

	_variation("Label", "SubtitleLabel")
	t.set_font("font", "SubtitleLabel", FONT_SERIF)
	t.set_font_size("font_size", "SubtitleLabel", 22)
	t.set_color("font_color", "SubtitleLabel", Palette.TEXT_STRONG)
	t.set_color("font_outline_color", "SubtitleLabel", Color(0.05, 0.04, 0.06, 0.9))
	t.set_constant("outline_size", "SubtitleLabel", 4)

	_variation("Label", "SectionLabel")
	t.set_font_size("font_size", "SectionLabel", 14)
	t.set_color("font_color", "SectionLabel", Palette.BORDER_BRIGHT)

	_variation("Label", "BodyLabel")
	t.set_font_size("font_size", "BodyLabel", 14)
	t.set_color("font_color", "BodyLabel", Palette.TEXT_BODY)

	_variation("Label", "SmallLabel")
	t.set_font_size("font_size", "SmallLabel", 13)
	t.set_color("font_color", "SmallLabel", Palette.TEXT_DIM)

	_variation("Label", "GoldLabel")
	t.set_font_size("font_size", "GoldLabel", 20)
	t.set_color("font_color", "GoldLabel", Palette.GOLD)
	t.set_color("font_outline_color", "GoldLabel", Color(0.05, 0.04, 0.06, 0.8))
	t.set_constant("outline_size", "GoldLabel", 4)

	_variation("Label", "CardName")
	t.set_font("font", "CardName", FONT_SERIF)
	t.set_font_size("font_size", "CardName", 17)
	t.set_color("font_color", "CardName", Palette.TEXT_STRONG)

	_variation("Label", "CardDesc")
	t.set_font_size("font_size", "CardDesc", 12)
	t.set_color("font_color", "CardDesc", Color("#cfd6ee"))

	_variation("Label", "CardLv")
	t.set_font_size("font_size", "CardLv", 12)
	t.set_color("font_color", "CardLv", Palette.GOLD_TEXT)

	_variation("Label", "CardCost")
	t.set_font_size("font_size", "CardCost", 13)
	t.set_color("font_color", "CardCost", Palette.GOLD)

	# ---- Buttons: base / PrimaryButton / TitleButton / GhostButton / RowButton / Tab / Card / Skill / Mini ----
	_button_styles(
		"Button",
		_sb(Palette.CARD, Palette.BORDER, 1, 6, 12, 6),
		_sb(Palette.CARD_HOVER, Palette.BORDER_BRIGHT, 1, 6, 12, 6),
		_sb(Palette.CARD_PRESSED, Palette.BORDER_BRIGHT, 1, 6, 12, 6),
		_sb(Palette.PANEL, Palette.BORDER_FAINT, 1, 6, 12, 6),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 2, 6, 12, 6)
	)
	t.set_font_size("font_size", "Button", 15)
	t.set_color("font_color", "Button", Palette.TEXT_STRONG)
	t.set_color("font_hover_color", "Button", Palette.TEXT)
	t.set_color("font_pressed_color", "Button", Palette.GOLD_BRIGHT)
	t.set_color("font_focus_color", "Button", Palette.TEXT)
	t.set_color("font_disabled_color", "Button", Palette.TEXT_MUTED)

	_button_styles(
		"PrimaryButton",
		_sb(Color("#e8843a"), Color("#8a3f16"), 2, 7, 14, 7),
		_sb(Color("#f59a4c"), Palette.GOLD_BRIGHT, 2, 7, 14, 7),
		_sb(Color("#c96a28"), Palette.GOLD_BRIGHT, 2, 7, 14, 7),
		_sb(Color("#343a55"), Palette.BORDER_FAINT, 1, 7, 14, 7),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 3, 7, 14, 7)
	)
	t.set_font("font", "PrimaryButton", FONT_SERIF)
	t.set_font_size("font_size", "PrimaryButton", 17)
	t.set_color("font_color", "PrimaryButton", Color("#fff3d6"))
	t.set_color("font_hover_color", "PrimaryButton", Color("#fffbe8"))
	t.set_color("font_pressed_color", "PrimaryButton", Palette.GOLD_BRIGHT)
	t.set_color("font_focus_color", "PrimaryButton", Color("#fffbe8"))
	t.set_color("font_disabled_color", "PrimaryButton", Palette.TEXT_MUTED)

	_button_styles(
		"TitleButton",
		_sb(Color("#d9503f"), Color("#7c241e"), 2, 8, 18, 10),
		_sb(Color("#ee6450"), Palette.GOLD, 2, 8, 18, 10),
		_sb(Color("#b23b2e"), Palette.GOLD, 2, 8, 18, 10),
		_sb(Color("#343a55"), Palette.BORDER_DIM, 2, 8, 18, 10),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 3, 8, 18, 10)
	)
	t.set_font("font", "TitleButton", FONT_SERIF)
	t.set_font_size("font_size", "TitleButton", 24)
	t.set_color("font_color", "TitleButton", Palette.TEXT_STRONG)
	t.set_color("font_hover_color", "TitleButton", Color("#fff6dc"))
	t.set_color("font_focus_color", "TitleButton", Color("#fff6dc"))

	_button_styles(
		"GhostButton",
		_sb(Color(0.27, 0.31, 0.49, 0.96), Palette.BORDER_DIM, 1, 8, 16, 8),
		_sb(Color(0.34, 0.39, 0.61, 1.0), Palette.BORDER_BRIGHT, 1, 8, 16, 8),
		_sb(Color(0.21, 0.24, 0.39, 1.0), Palette.BORDER_BRIGHT, 1, 8, 16, 8),
		_sb(Color(0.2, 0.22, 0.33, 0.85), Palette.BORDER_FAINT, 1, 8, 16, 8),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 3, 8, 16, 8)
	)
	t.set_font("font", "GhostButton", FONT_SERIF)
	t.set_font_size("font_size", "GhostButton", 20)
	t.set_color("font_color", "GhostButton", Color("#e8dcc0"))
	t.set_color("font_hover_color", "GhostButton", Color("#fff6dc"))
	t.set_color("font_pressed_color", "GhostButton", Palette.GOLD_BRIGHT)
	t.set_color("font_focus_color", "GhostButton", Color("#fff6dc"))
	t.set_color("font_disabled_color", "GhostButton", Palette.TEXT_MUTED)

	_button_styles(
		"RowButton",
		_sb(Palette.CARD, Palette.BORDER, 1, 6, 12, 6),
		_sb(Palette.CARD_HOVER, Palette.BORDER_BRIGHT, 1, 6, 12, 6),
		_sb(Palette.CARD_PRESSED, Palette.BORDER_BRIGHT, 1, 6, 12, 6),
		_sb(Palette.PANEL, Palette.BORDER_FAINT, 1, 6, 12, 6),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 2, 6, 12, 6)
	)
	t.set_font_size("font_size", "RowButton", 15)
	t.set_color("font_color", "RowButton", Palette.TEXT_STRONG)
	t.set_color("font_hover_color", "RowButton", Palette.TEXT)
	t.set_color("font_pressed_color", "RowButton", Palette.GOLD_BRIGHT)
	t.set_color("font_focus_color", "RowButton", Palette.TEXT)
	t.set_color("font_disabled_color", "RowButton", Palette.TEXT_MUTED)

	_button_styles(
		"TabButton",
		_sb(Palette.CARD, Palette.BORDER_DIM, 1, 6, 14, 6),
		_sb(Palette.CARD_HOVER, Palette.GOLD_DEEP, 1, 6, 14, 6),
		_sb(Color("#5a679c"), Palette.GOLD, 2, 6, 14, 6),
		_sb(Palette.PANEL, Palette.BORDER_FAINT, 1, 6, 14, 6),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 2, 6, 14, 6)
	)
	t.set_font_size("font_size", "TabButton", 15)
	t.set_color("font_color", "TabButton", Color("#d8c9a8"))
	t.set_color("font_pressed_color", "TabButton", Palette.GOLD_BRIGHT)
	t.set_color("font_hover_color", "TabButton", Palette.TEXT_STRONG)
	t.set_color("font_hover_pressed_color", "TabButton", Palette.GOLD_BRIGHT)
	t.set_color("font_focus_color", "TabButton", Palette.TEXT_STRONG)

	_button_styles(
		"CardButton",
		_sb(Palette.CARD, Palette.BORDER_DIM, 1, 8, 4, 4),
		_sb(Palette.CARD_HOVER, Palette.BORDER_BRIGHT, 1, 8, 4, 4),
		_sb(Palette.CARD_PRESSED, Palette.GOLD, 1, 8, 4, 4),
		_sb(Color("#2b2f47"), Palette.BORDER_FAINT, 1, 8, 4, 4),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 2, 8, 4, 4)
	)
	t.set_color("font_focus_color", "CardButton", Palette.TEXT_STRONG)

	_button_styles(
		"SkillButton",
		_sb(Color("#4b5684"), Color("#1b1e33"), 1, 8, 4, 4),
		_sb(Color("#5c69a0"), Palette.GOLD_BRIGHT, 2, 8, 4, 4),
		_sb(Color("#38416a"), Palette.GOLD, 2, 8, 4, 4),
		_sb(Color("#2b2f47"), Palette.BORDER_FAINT, 1, 8, 4, 4),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 2, 8, 4, 4)
	)
	t.set_font_size("font_size", "SkillButton", 15)
	t.set_color("font_color", "SkillButton", Palette.TEXT_STRONG)
	t.set_color("font_hover_color", "SkillButton", Color("#fff6dc"))
	t.set_color("font_focus_color", "SkillButton", Color("#fff6dc"))
	t.set_color("font_disabled_color", "SkillButton", Palette.TEXT_MUTED)

	_button_styles(
		"MiniButton",
		_sb(Color("#c9762f"), Color("#6e3a12"), 1, 5, 6, 2),
		_sb(Color("#e48d3f"), Palette.GOLD_BRIGHT, 1, 5, 6, 2),
		_sb(Color("#a95f22"), Palette.GOLD, 1, 5, 6, 2),
		_sb(Color("#2b2f47"), Palette.BORDER_FAINT, 1, 5, 6, 2),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 2, 5, 6, 2)
	)
	t.set_font_size("font_size", "MiniButton", 12)
	t.set_color("font_color", "MiniButton", Color("#f0d9a8"))
	t.set_color("font_hover_color", "MiniButton", Color("#fff3d6"))
	t.set_color("font_pressed_color", "MiniButton", Palette.GOLD_BRIGHT)
	t.set_color("font_disabled_color", "MiniButton", Palette.TEXT_MUTED)

	# ---- Camp buttons: BigButton (blue upgrade plates), TileButton (icon squares), RoundButton, TownButton ----
	_button_styles(
		"BigButton",
		_sb(Color("#3f7fd6"), Color("#1c3f78"), 3, 8, 10, 6),
		_sb(Color("#5296ea"), Palette.GOLD_BRIGHT, 3, 8, 10, 6),
		_sb(Color("#3268b4"), Palette.GOLD, 3, 8, 10, 6),
		_sb(Color("#3b4566"), Palette.BORDER_FAINT, 3, 8, 10, 6),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 3, 8, 10, 6)
	)
	_button_styles(
		"TileButton",
		_sb(Color("#8a6444"), Color("#4a2f1c"), 3, 6, 4, 4),
		_sb(Color("#a07752"), Palette.GOLD_BRIGHT, 3, 6, 4, 4),
		_sb(Color("#6f4f35"), Palette.GOLD, 3, 6, 4, 4),
		_sb(Color("#4a4250"), Palette.BORDER_FAINT, 3, 6, 4, 4),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 3, 6, 4, 4)
	)
	_button_styles(
		"RoundButton",
		_sb(Color("#4b5684"), Color("#1b1e33"), 3, 34, 2, 4),
		_sb(Color("#5c69a0"), Palette.GOLD_BRIGHT, 3, 34, 2, 4),
		_sb(Color("#38416a"), Palette.GOLD, 3, 34, 2, 4),
		_sb(Color("#2b2f47"), Palette.BORDER_FAINT, 3, 34, 2, 4),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 3, 34, 2, 4)
	)
	_button_styles(
		"TownButton",
		_sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 10, 0, 0),
		_sb(Color(1.0, 0.95, 0.75, 0.22), Palette.GOLD_BRIGHT, 2, 10, 0, 0),
		_sb(Color(1.0, 0.95, 0.75, 0.34), Palette.GOLD, 2, 10, 0, 0),
		_sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 10, 0, 0),
		_sb(Color(0, 0, 0, 0), Palette.GOLD_BRIGHT, 2, 10, 0, 0)
	)
	for v in ["BigButton", "TileButton", "RoundButton", "TownButton"]:
		t.set_color("font_color", v, Color("#fff6e2"))
		t.set_color("font_hover_color", v, Color.WHITE)
		t.set_color("font_pressed_color", v, Palette.GOLD_BRIGHT)
		t.set_color("font_focus_color", v, Color.WHITE)
		t.set_color("font_outline_color", v, Color(0.08, 0.06, 0.1, 0.9))
		t.set_constant("outline_size", v, 4)
	t.set_font_size("font_size", "TileButton", 14)
	t.set_font_size("font_size", "RoundButton", 12)

	var wall_fill := _sb(Color("#d8483c"), Color("#f0a07a"), 1, 5, 0, 0)
	var ally_fill := _sb(Color("#3f8fe0"), Color("#9fd0ff"), 1, 5, 0, 0)
	var stage_fill := _sb(Color("#57b548"), Color("#b6ec8a"), 1, 5, 0, 0)
	for pair in [["WallBar", wall_fill], ["AllyBar", ally_fill], ["StageBar", stage_fill]]:
		t.set_stylebox("background", pair[0], _sb(Color("#1d2036"), Color("#0e0f1c"), 2, 5, 0, 0))
		t.set_stylebox("fill", pair[0], pair[1])
		_variation("ProgressBar", pair[0])

	# ---- Panels ----
	var top_sb := StyleBoxFlat.new()
	top_sb.bg_color = Color(0.17, 0.19, 0.31, 0.95)
	top_sb.border_color = Palette.BORDER
	top_sb.border_width_bottom = 2
	top_sb.content_margin_left = 14
	top_sb.content_margin_right = 14
	top_sb.content_margin_top = 6
	top_sb.content_margin_bottom = 6
	t.set_stylebox("panel", "TopPanel", top_sb)
	_variation("PanelContainer", "TopPanel")

	var bottom_sb := StyleBoxFlat.new()
	bottom_sb.bg_color = Palette.PANEL_INSET
	bottom_sb.border_color = Palette.BORDER
	bottom_sb.border_width_top = 2
	bottom_sb.content_margin_left = 12
	bottom_sb.content_margin_right = 12
	bottom_sb.content_margin_top = 8
	bottom_sb.content_margin_bottom = 8
	t.set_stylebox("panel", "BottomPanel", bottom_sb)
	_variation("PanelContainer", "BottomPanel")

	var pill_sb := _sb(Color(0.17, 0.19, 0.31, 0.88), Color(0.48, 0.36, 0.22, 0.85), 1, 12, 12, 4)
	t.set_stylebox("panel", "PillPanel", pill_sb)
	_variation("PanelContainer", "PillPanel")

	var row_sb := _sb(Color(0.2, 0.23, 0.36, 0.95), Color(0.48, 0.36, 0.22, 0.8), 1, 8, 12, 10)
	t.set_stylebox("panel", "RowPanel", row_sb)
	_variation("PanelContainer", "RowPanel")

	var notice_sb := _sb(Color(0.17, 0.19, 0.31, 0.93), Palette.BORDER, 1, 10, 16, 14)
	notice_sb.shadow_color = Color(0, 0, 0, 0.35)
	notice_sb.shadow_size = 10
	t.set_stylebox("panel", "NoticePanel", notice_sb)
	_variation("PanelContainer", "NoticePanel")

	var overlay_sb := _sb(Color(0.18, 0.2, 0.33, 0.98), Color("#b08a4a"), 2, 12, 26, 20)
	overlay_sb.shadow_color = Color(0, 0, 0, 0.5)
	overlay_sb.shadow_size = 18
	t.set_stylebox("panel", "OverlayPanel", overlay_sb)
	_variation("PanelContainer", "OverlayPanel")

	# ---- Progress bars ----
	var hp_bg := _sb(Color("#1d2036"), Palette.BORDER_DIM, 1, 5, 0, 0)
	var hp_fill := _sb(Palette.DANGER, Color("#f0a07a"), 1, 5, 0, 0)
	t.set_stylebox("background", "HPBar", hp_bg)
	t.set_stylebox("fill", "HPBar", hp_fill)
	_variation("ProgressBar", "HPBar")

	var boss_bg := _sb(Color("#1d2036"), Palette.BORDER, 1, 4, 0, 0)
	var boss_fill := _sb(Color("#e0a23e"), Palette.GOLD_BRIGHT, 1, 4, 0, 0)
	t.set_stylebox("background", "BossBar", boss_bg)
	t.set_stylebox("fill", "BossBar", boss_fill)
	_variation("ProgressBar", "BossBar")
	return t


func _cost_pill_style() -> StyleBoxFlat:
	return _sb(Color(0.11, 0.12, 0.22, 0.85), Color(0.42, 0.33, 0.22, 0.9), 1, 4, 6, 2)


func _chip_style(accent: Color) -> StyleBoxFlat:
	return _sb(Color(accent.r, accent.g, accent.b, 0.28), Color(accent.r, accent.g, accent.b, 0.85), 1, 8, 2, 1)


func _divider(color: Color = Palette.DIVIDER) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


# =====================================================================
# Construction
# =====================================================================

func _build_root() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.theme = _theme
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	return l


func _button(text: String, variation: String = "") -> Button:
	var b := Button.new()
	b.text = text
	if variation != "":
		b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_ALL
	return b


## Anchors `c` to a point of the screen (0..1) with a pixel rectangle relative to it.
func _place(c: Control, anchor: Vector2, rect: Rect2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = rect.position.x
	c.offset_top = rect.position.y
	c.offset_right = rect.end.x
	c.offset_bottom = rect.end.y


func _layer(name_text: String, parent: Control) -> Control:
	var c := Control.new()
	c.name = name_text
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


## A labelled bar: the text sits inside the bar, like the HP / MP strips of the reference layout.
func _meter(parent: Control, variation: String, width: float) -> Array:
	var bar := ProgressBar.new()
	bar.theme_type_variation = variation
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(width, 22)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)
	var lbl := _label("", "SmallLabel")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.08, 0.95))
	lbl.add_theme_constant_override("outline_size", 5)
	bar.add_child(lbl)
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return [bar, lbl]


func _build_top_bar() -> void:
	var top: Control = _layer("TopBar", _root)

	_pause_button = _button("← 菜单", "TileButton")
	top.add_child(_pause_button)
	_place(_pause_button, Vector2.ZERO, Rect2(12, 10, 104, 44))
	_pause_button.tooltip_text = "暂停菜单（Esc / 空格）"
	_pause_button.pressed.connect(func() -> void: pause_requested.emit())

	var money := PanelContainer.new()
	money.theme_type_variation = "PillPanel"
	money.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(money)
	_place(money, Vector2.ZERO, Rect2(128, 12, 0, 40))
	_currency_row = HBoxContainer.new()
	_currency_row.add_theme_constant_override("separation", 14)
	money.add_child(_currency_row)
	_rebuild_currencies()

	var stage_box := VBoxContainer.new()
	stage_box.add_theme_constant_override("separation", 2)
	stage_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(stage_box)
	_place(stage_box, Vector2(0.5, 0.0), Rect2(-160, 8, 320, 56))
	var stage_meter: Array = _meter(stage_box, "StageBar", 320)
	_stage_bar = stage_meter[0]
	_wave_label = stage_meter[1]
	_phase_label = _label("整备中", "SmallLabel")
	_phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phase_label.add_theme_color_override("font_color", Color.WHITE)
	_phase_label.add_theme_color_override("font_outline_color", Color(0.08, 0.09, 0.18, 0.9))
	_phase_label.add_theme_constant_override("outline_size", 5)
	stage_box.add_child(_phase_label)

	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 5)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(bars)
	_place(bars, Vector2(1.0, 0.0), Rect2(-316, 8, 300, 50))
	var wall_meter: Array = _meter(bars, "WallBar", 300)
	_hp_bar = wall_meter[0]
	_hp_label = wall_meter[1]
	var ally_meter: Array = _meter(bars, "AllyBar", 300)
	_main_hp_bar = ally_meter[0]
	_main_hp_label = ally_meter[1]


func _rebuild_currencies() -> void:
	if _currency_row == null:
		return
	for child in _currency_row.get_children():
		_currency_row.remove_child(child)
		child.queue_free()
	_currency_labels.clear()
	for id in db.currency_order:
		var lbl := _label("", "GoldLabel")
		lbl.custom_minimum_size = Vector2(104 if id == currencies.primary_id() else 84, 0)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.tooltip_text = currencies.name_of(id)
		if id != currencies.primary_id():
			lbl.add_theme_font_size_override("font_size", 18)
			lbl.add_theme_color_override("font_color", currencies.color_of(id))
		_currency_row.add_child(lbl)
		_currency_labels[id] = lbl


func _build_preview_and_boss() -> void:
	_preview_panel = PanelContainer.new()
	_preview_panel.theme_type_variation = "PillPanel"
	_preview_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_preview_panel)
	_place(_preview_panel, Vector2(0.5, 0.0), Rect2(0, 62, 0, 0))
	_preview_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_preview_label = _label("下一波：黄巾流寇×8", "SmallLabel")
	_preview_panel.add_child(_preview_label)

	_boss_box = VBoxContainer.new()
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_theme_constant_override("separation", 2)
	_root.add_child(_boss_box)
	_boss_box.anchor_left = 0.5
	_boss_box.anchor_right = 0.5
	_boss_box.anchor_top = 0.0
	_boss_box.anchor_bottom = 0.0
	_boss_box.offset_left = -110.0
	_boss_box.offset_right = 350.0
	# Sits below the wave preview pill so the two never overlap.
	_boss_box.offset_top = 96.0
	_boss_box.offset_bottom = 142.0
	_boss_name = _label("张角 · 大贤良师", "SubtitleLabel")
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name.add_theme_font_size_override("font_size", 17)
	_boss_box.add_child(_boss_name)
	_boss_bar = ProgressBar.new()
	_boss_bar.theme_type_variation = "BossBar"
	_boss_bar.show_percentage = false
	_boss_bar.custom_minimum_size = Vector2(460, 10)
	_boss_box.add_child(_boss_bar)
	_boss_box.visible = false


func _scene_icon(key: String) -> Texture2D:
	var path: String = "res://assets/sprites/scene/%s.png" % key
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## A button with its icon stacked over the caption.
func _icon_button(text: String, icon_key: String, variation: String, size: Vector2, icon_px: int) -> Button:
	var b: Button = _button(text, variation)
	b.custom_minimum_size = size
	b.icon = _scene_icon(icon_key)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_constant_override("icon_max_width", icon_px)
	b.add_theme_constant_override("h_separation", 0)
	return b


## The home screen: town buildings on the left, castle upgrades and the icon grid on the right.
func _build_camp() -> void:
	_camp = _layer("Camp", _root)
	_town = _layer("Town", _camp)

	_side_buttons = VBoxContainer.new()
	_side_buttons.add_theme_constant_override("separation", 10)
	_side_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camp.add_child(_side_buttons)
	_place(_side_buttons, Vector2(1.0, 0.0), Rect2(-316, 72, 300, 0))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 9)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camp.add_child(grid)
	_place(grid, Vector2(1.0, 0.0), Rect2(-316, 236, 300, 0))
	var tile := Vector2(94, 88)
	_tab_heroes = _icon_button("招贤", "icon_shield", "TileButton", tile, 50)
	_tab_heroes.pressed.connect(func() -> void: _switch_tab(1))
	grid.add_child(_tab_heroes)
	for entry in [["宝物", "icon_chest", "relics"], ["计策", "icon_wand", "skills"], ["军情", "icon_notice", "notices"], ["战绩", "icon_trophy", "records"], ["帮助", "icon_book", "help"]]:
		var b: Button = _icon_button(entry[0], entry[1], "TileButton", tile, 50)
		b.pressed.connect(show_info.bind(entry[2]))
		grid.add_child(b)

	# Upgrades added by mods that have no building or plate of their own.
	_extra_row = HFlowContainer.new()
	_extra_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camp.add_child(_extra_row)
	_place(_extra_row, Vector2(1.0, 0.0), Rect2(-316, 432, 300, 0))

	_rebuild_cards()


func _build_corners() -> void:
	_round_row = HBoxContainer.new()
	_round_row.name = "RoundRow"
	_round_row.add_theme_constant_override("separation", 8)
	_round_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_round_row)
	_place(_round_row, Vector2(0.0, 1.0), Rect2(12, -84, 0, 72))
	var size := Vector2(74, 72)
	_mute_button = _icon_button("音效 开", "icon_sound", "RoundButton", size, 38)
	_mute_button.pressed.connect(func() -> void: mute_toggle_requested.emit())
	_auto_button = _icon_button("计策手动", "icon_wand", "RoundButton", size, 38)
	_auto_button.tooltip_text = "敌军成群时自动施放计策（A）"
	_auto_button.pressed.connect(func() -> void: auto_toggle_requested.emit())
	_auto_battle_button = _icon_button("手动出战", "icon_swords", "RoundButton", size, 38)
	_auto_battle_button.tooltip_text = "开启后，整备倒计时结束自动出战；提前出战可得赏金"
	_auto_battle_button.pressed.connect(func() -> void: auto_battle_toggle_requested.emit())
	_speed_button = _icon_button("速度 1x", "icon_speed", "RoundButton", size, 38)
	_speed_button.tooltip_text = "切换战斗速度（F）"
	_speed_button.pressed.connect(func() -> void: speed_cycle_requested.emit())
	_save_button = _icon_button("存档", "icon_save", "RoundButton", size, 38)
	_save_button.pressed.connect(func() -> void: save_requested.emit())
	for b in [_mute_button, _auto_button, _auto_battle_button, _speed_button, _save_button]:
		_round_row.add_child(b)

	_battle_row = HBoxContainer.new()
	_battle_row.name = "BattleRow"
	_battle_row.add_theme_constant_override("separation", 12)
	_battle_row.alignment = BoxContainer.ALIGNMENT_END
	_battle_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_battle_row)
	_place(_battle_row, Vector2(1.0, 1.0), Rect2(-16, -104, 0, 90))
	_battle_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_retry_button = _button("重试", "BigButton")
	_retry_button.custom_minimum_size = Vector2(112, 64)
	_retry_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_retry_button.add_theme_font_size_override("font_size", 24)
	_retry_button.tooltip_text = "再战上一波赚取铜钱，打完回到当前波次"
	_retry_button.pressed.connect(func() -> void: retry_previous_requested.emit())
	_battle_row.add_child(_retry_button)
	_next_wave_button = _button("战斗", "TitleButton")
	_next_wave_button.custom_minimum_size = Vector2(190, 86)
	_next_wave_button.add_theme_font_size_override("font_size", 32)
	_next_wave_button.icon = _scene_icon("icon_swords")
	_next_wave_button.expand_icon = true
	_next_wave_button.add_theme_constant_override("icon_max_width", 56)
	_next_wave_button.pressed.connect(func() -> void: next_wave_requested.emit())
	_battle_row.add_child(_next_wave_button)

	_skill_row = HBoxContainer.new()
	_skill_row.name = "SkillRow"
	_skill_row.add_theme_constant_override("separation", 8)
	_skill_row.alignment = BoxContainer.ALIGNMENT_END
	_skill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_row.visible = false
	_root.add_child(_skill_row)
	_place(_skill_row, Vector2(1.0, 1.0), Rect2(-16, -104, 0, 92))
	_skill_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_rebuild_skills()


## A dimmed full-screen layer with a centred panel; returns [overlay, content box].
func _popup(name_text: String, width: float) -> Array:
	var overlay := Control.new()
	overlay.name = name_text
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	_root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.07, 0.14, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "OverlayPanel"
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.custom_minimum_size = Vector2(width, 0)
	panel.add_child(vbox)
	return [overlay, vbox]


func _build_roster_overlay() -> void:
	var parts: Array = _popup("RosterOverlay", 848)
	_roster_overlay = parts[0]
	var vbox: VBoxContainer = parts[1]
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	vbox.add_child(head)
	head.add_child(_label("招 贤 纳 士", "HeadingLabel"))
	_roster_hint = _label("", "SmallLabel")
	_roster_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_roster_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_roster_hint)
	_tab_upgrades = _button("返回营地", "PrimaryButton")
	_tab_upgrades.custom_minimum_size = Vector2(120, 40)
	_tab_upgrades.pressed.connect(func() -> void: _switch_tab(0))
	head.add_child(_tab_upgrades)
	_cards_scroll = ScrollContainer.new()
	_cards_scroll.custom_minimum_size = Vector2(848, 498)
	_cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cards_scroll.follow_focus = true
	vbox.add_child(_cards_scroll)
	_cards_row = GridContainer.new()
	_cards_row.columns = 5
	_cards_row.add_theme_constant_override("h_separation", 9)
	_cards_row.add_theme_constant_override("v_separation", 9)
	_cards_scroll.add_child(_cards_row)
	_rebuild_hero_cards()


func _build_info_overlay() -> void:
	var parts: Array = _popup("InfoOverlay", 560)
	_info_overlay = parts[0]
	var vbox: VBoxContainer = parts[1]
	_info_title = _label("", "HeadingLabel")
	_info_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_info_title)
	vbox.add_child(_divider())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)
	_info_list = VBoxContainer.new()
	_info_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_info_list)
	_info_close = _button("返回营地", "GhostButton")
	_info_close.custom_minimum_size = Vector2(220, 44)
	_info_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_info_close.pressed.connect(close_popups)
	vbox.add_child(_info_close)


func _info_entry(heading: String, body: String, color: Color = Palette.GOLD_BRIGHT) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var h := _label(heading, "SubtitleLabel")
	h.add_theme_font_size_override("font_size", 18)
	h.add_theme_color_override("font_color", color)
	box.add_child(h)
	var b := _label(body, "BodyLabel")
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(540, 0)
	box.add_child(b)
	_info_list.add_child(box)


## Opens one of the camp pages: relics / skills / notices / records / help.
func show_info(page: String) -> void:
	if state == null:
		return
	close_popups()
	clear_toast()
	for child in _info_list.get_children():
		_info_list.remove_child(child)
		child.queue_free()
	match page:
		"relics":
			_info_title.text = "宝 物"
			for id in state.relics:
				var d: Dictionary = db.relic_def(id)
				_info_entry("%s ×%d" % [String(d.get("name", id)), int(state.relics[id])], String(d.get("desc", "")), db.color_of(String(d.get("accent", "#f0cf7a")), Palette.GOLD))
			if state.relics.is_empty():
				_info_entry("尚无宝物", "击败首领后可从三件宝物中任选其一，本局永久生效。")
		"skills":
			_info_title.text = "计 策"
			for id in skills.order():
				var d2: Dictionary = skills.def(id)
				var lock: String = "" if skills.is_unlocked(state, id) else "（第 %d 波解锁）" % skills.unlock_wave(id)
				_info_entry("%s  %s%s" % [skills.name_of(id), "/".join(skills.keys_of(id)), lock], String(d2.get("desc", "")), skills.accent(id))
		"notices":
			_info_title.text = "军 情"
			_info_entry("下一波来敌", stages.wave_preview_text(state.stage_id, state.wave))
			for n in notices_mod.title_notices():
				_info_entry(String(n["title"]), String(n["body"]), n["color"])
		"records":
			_info_title.text = "战 绩"
			_info_entry("当前波次", "第 %d 波" % state.wave)
			_info_entry("最高守至", "第 %d 波" % int(game.get("best_wave")))
			_info_entry("累计斩敌", "%d" % state.kills)
		_:
			_info_title.text = "帮 助"
			_info_entry("营地", "每打完一波回到营地。左侧建筑与右上两块大牌用铜钱强化，「招贤」招募并布置武将。")
			_info_entry("出战", "点「战斗」迎敌；「重试」再打上一波赚铜钱。开启「自动出战」后倒计时结束即开战。")
			_info_entry("城墙与将位", "弓弩只及近处，城楼上的武将按冷却自动施展本领，蓝条满时即可发动。")
			_info_entry("快捷键", "Q W E R 或 1 2 3 4 施放计策 · A 自动计策 · F 调速 · 空格 / Esc 暂停")
	_info_overlay.visible = true
	call_deferred("_focus_control", _info_close)


## True while any modal camp page or choice is on screen (auto battle waits for it).
func popup_open() -> bool:
	for overlay in [_roster_overlay, _info_overlay, _relic_overlay, _mods_overlay]:
		if overlay != null and overlay.visible:
			return true
	return false


func close_popups() -> void:
	if _info_overlay != null:
		_info_overlay.visible = false
	_switch_tab(0)


func _rebuild_cards() -> void:
	if _town == null:
		return
	for holder in [_town, _side_buttons, _extra_row]:
		for child in holder.get_children():
			holder.remove_child(child)
			child.queue_free()
	_upgrade_cards.clear()
	var town_ids: Array[String] = ["farm", "archer_speed", "pierce", "hero"]
	var spots: Array[Vector2] = [Vector2(6, 244), Vector2(124, 244), Vector2(6, 396), Vector2(124, 396)]
	var plates: Dictionary = {"wall": "icon_castle", "archer_dmg": "icon_bow"}
	for id in upgrades.order():
		var card: Dictionary
		var slot: int = town_ids.find(id)
		if plates.has(id):
			card = _make_plate(id, plates[id])
			_side_buttons.add_child(card["button"])
		elif slot >= 0:
			card = _make_building(id, "town_%s" % id)
			_town.add_child(card["button"])
			_place(card["button"], Vector2.ZERO, Rect2(spots[slot], Vector2(114, 158)))
		else:
			card = _make_plate(id, "")
			_extra_row.add_child(card["button"])
		_upgrade_cards[id] = card
	_rebuild_hero_cards()


func _rebuild_hero_cards() -> void:
	if _cards_row == null:
		return
	for child in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	_hero_cards.clear()
	for id in heroes.order():
		var card: Dictionary = _make_card(id)
		_hero_cards[id] = card
		_cards_row.add_child(card["button"])


func _outlined(text: String, size: int, color: Color = Color.WHITE) -> Label:
	var l := _label(text)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.1, 0.95))
	l.add_theme_constant_override("outline_size", 5)
	return l


func _picture(key: String, size: Vector2) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = _scene_icon(key)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = size
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic


## One upgrade as a town building: picture, name + level, cost underneath.
func _make_building(id: String, art: String) -> Dictionary:
	var btn := _button("", "TownButton")
	btn.pressed.connect(_on_upgrade_card.bind(id))
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", -2)
	btn.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_child(_picture(art, Vector2(112, 100)))
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(line)
	var name_label := _outlined("", 17)
	line.add_child(name_label)
	var lv_label := _outlined("", 13, Palette.GOLD_BRIGHT)
	line.add_child(lv_label)
	var cost_label := _outlined("", 14, Palette.GOLD)
	box.add_child(cost_label)
	return {"button": btn, "name": name_label, "lv": lv_label, "cost": cost_label}


## One upgrade as a wide blue plate: icon on the left, name + level over the cost.
func _make_plate(id: String, art: String) -> Dictionary:
	var btn := _button("", "BigButton")
	btn.custom_minimum_size = Vector2(300 if art != "" else 146, 72 if art != "" else 54)
	btn.pressed.connect(_on_upgrade_card.bind(id))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	btn.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	if art != "":
		row.add_child(_picture(art, Vector2(62, 58)))
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	row.add_child(box)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 8)
	box.add_child(line)
	var name_label := _outlined("", 22 if art != "" else 15)
	line.add_child(name_label)
	var lv_label := _outlined("", 14, Palette.GOLD_BRIGHT)
	line.add_child(lv_label)
	var cost_label := _outlined("", 17 if art != "" else 12, Palette.GOLD)
	box.add_child(cost_label)
	return {"button": btn, "name": name_label, "lv": lv_label, "cost": cost_label}


func _rebuild_skills() -> void:
	if _skill_row == null:
		return
	for child in _skill_row.get_children():
		_skill_row.remove_child(child)
		child.queue_free()
	_skill_buttons.clear()
	_skill_bars.clear()
	for id in skills.order():
		var d: Dictionary = skills.def(id)
		var btn := _button("%s\n%s" % [String(d.get("name", id)), String(d.get("key", ""))], "SkillButton")
		btn.custom_minimum_size = Vector2(88, 92)
		btn.clip_contents = true
		btn.tooltip_text = "%s（%s）：%s" % [String(d.get("name", id)), String(d.get("key", "")), String(d.get("desc", ""))]
		btn.pressed.connect(_on_skill_button.bind(id))
		var bar := ColorRect.new()
		var ac: Color = skills.accent(id)
		ac.a = 0.28
		bar.color = ac
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_left = 0.0
		bar.anchor_right = 1.0
		bar.anchor_top = 1.0
		bar.anchor_bottom = 1.0
		bar.offset_left = 2.0
		bar.offset_right = -2.0
		bar.offset_top = 0.0
		bar.offset_bottom = 0.0
		btn.add_child(bar)
		_skill_row.add_child(btn)
		_skill_buttons[id] = btn
		_skill_bars[id] = bar


func _on_skill_button(id: String) -> void:
	skill_pressed.emit(id)


func _make_card(id: String) -> Dictionary:
	var btn := _button("", "CardButton")
	btn.custom_minimum_size = Vector2(162, 160)
	btn.clip_contents = true
	btn.tooltip_text = ""
	btn.pressed.connect(_on_hero_card.bind(id))

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	btn.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	margin.add_child(vbox)

	# Header: accent glyph chip + name + level/status
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 6)
	vbox.add_child(head)
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.custom_minimum_size = Vector2(24, 24)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(chip)
	var glyph := _label("·", "CardName")
	glyph.add_theme_font_size_override("font_size", 17)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(glyph)
	var art: Texture2D = SpriteArt.portrait(String(heroes.def(id).get("visual", id)))
	if art != null:
		chip.custom_minimum_size = Vector2(36, 36)
		glyph.visible = false
		var face := TextureRect.new()
		face.texture = art
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(face)
	var name_label := _label("", "CardName")
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(name_label)
	var lv_label := _label("", "CardLv")
	lv_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(lv_label)

	var desc_label := _label("", "CardDesc")
	desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_label.clip_text = true
	desc_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	vbox.add_child(desc_label)

	var cost_label := _label("", "CardCost")
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.clip_text = true
	cost_label.add_theme_stylebox_override("normal", _cost_pill_style())
	vbox.add_child(cost_label)

			# Reserve the action row even when the button is hidden so cost pills line up
	# across recruited and unrecruited hero cards.
	var deploy_slot := HBoxContainer.new()
	deploy_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deploy_slot.custom_minimum_size = Vector2(0, 22)
	vbox.add_child(deploy_slot)
	var deploy := _button("登城", "MiniButton")
	deploy.custom_minimum_size = Vector2(0, 22)
	deploy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deploy.focus_mode = Control.FOCUS_NONE
	deploy.mouse_filter = Control.MOUSE_FILTER_STOP
	deploy.visible = false
	deploy.pressed.connect(_on_deploy_button.bind(id))
	deploy_slot.add_child(deploy)

	return {"button": btn, "chip": chip, "glyph": glyph, "name": name_label, "lv": lv_label, "desc": desc_label, "cost": cost_label, "deploy": deploy}


func _on_upgrade_card(id: String) -> void:
	upgrade_pressed.emit(id)


func _on_hero_card(id: String) -> void:
	hero_pressed.emit(id)


func _on_deploy_button(id: String) -> void:
	garrison_pressed.emit(id)


func _build_title_overlay() -> void:
	_title_overlay = Control.new()
	_title_overlay.name = "TitleOverlay"
	_title_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_title_overlay)
	_title_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.07, 0.16, 0.34)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_overlay.add_child(center)
	center.anchor_left = 0.0
	center.anchor_right = 0.68
	center.anchor_top = 0.0
	center.anchor_bottom = 1.0
	center.offset_left = 0.0
	center.offset_right = 0.0
	center.offset_top = 0.0
	center.offset_bottom = 0.0

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 9)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.custom_minimum_size = Vector2(540, 0)
	center.add_child(vbox)

	var title := _label("汉末.起源", "TitleLabel")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var sub := _label("黄巾四起 · 孤城独守", "SubtitleLabel")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub)
	var tline := _divider(Color(0.48, 0.36, 0.22, 0.55))
	tline.custom_minimum_size = Vector2(260, 1)
	tline.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(tline)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	vbox.add_child(spacer)

	_title_continue = _button("继续守城", "TitleButton")
	_title_continue.custom_minimum_size = Vector2(340, 52)
	_title_continue.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_continue.pressed.connect(func() -> void: continue_requested.emit())
	vbox.add_child(_title_continue)
	_title_new = _button("新的征程", "TitleButton")
	_title_new.custom_minimum_size = Vector2(340, 52)
	_title_new.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_new.pressed.connect(func() -> void: new_game_requested.emit())
	vbox.add_child(_title_new)
	_title_mods = _button("模组管理", "GhostButton")
	_title_mods.custom_minimum_size = Vector2(340, 46)
	_title_mods.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_mods.pressed.connect(_show_mods)
	vbox.add_child(_title_mods)
	_title_quit = _button("退出游戏", "GhostButton")
	_title_quit.custom_minimum_size = Vector2(340, 46)
	_title_quit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_quit.pressed.connect(func() -> void: quit_requested.emit())
	vbox.add_child(_title_quit)

	_title_best = _label("最高守至 第 0 波", "SmallLabel")
	_title_best.add_theme_color_override("font_outline_color", Color(0.08, 0.09, 0.18, 0.9))
	_title_best.add_theme_constant_override("outline_size", 5)
	_title_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_title_best)
	_title_hint = _label("强化城防 · 招贤纳士 · 施放计策，守住每一波来敌", "SmallLabel")
	_title_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_hint.custom_minimum_size = Vector2(520, 0)
	_title_hint.add_theme_color_override("font_color", Color("#fff6e2"))
	_title_hint.add_theme_stylebox_override("normal", _sb(Color(0.13, 0.15, 0.27, 0.82), Color(0, 0, 0, 0), 0, 8, 10, 5))
	vbox.add_child(_title_hint)

	# Right-hand notice board (content/notices.json placement "title").
	_title_notice_panel = PanelContainer.new()
	_title_notice_panel.theme_type_variation = "NoticePanel"
	_title_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_overlay.add_child(_title_notice_panel)
	_title_notice_panel.anchor_left = 1.0
	_title_notice_panel.anchor_right = 1.0
	_title_notice_panel.anchor_top = 0.0
	_title_notice_panel.anchor_bottom = 0.0
	_title_notice_panel.offset_left = -356.0
	_title_notice_panel.offset_right = -24.0
	_title_notice_panel.offset_top = 104.0
	_title_notice_panel.offset_bottom = 104.0
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 8)
	_title_notice_panel.add_child(nv)
	var nhead := _label("军 情 榜", "SubtitleLabel")
	nhead.add_theme_font_size_override("font_size", 19)
	nhead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nv.add_child(nhead)
	var nline := ColorRect.new()
	nline.color = Color(0.48, 0.36, 0.22, 0.8)
	nline.custom_minimum_size = Vector2(0, 1)
	nv.add_child(nline)
	_title_notice_list = VBoxContainer.new()
	_title_notice_list.add_theme_constant_override("separation", 8)
	nv.add_child(_title_notice_list)
	_rebuild_title_notices()
	_refresh_title_hint()


func _rebuild_title_notices() -> void:
	if _title_notice_list == null:
		return
	for child in _title_notice_list.get_children():
		_title_notice_list.remove_child(child)
		child.queue_free()
	var list: Array[Dictionary] = notices_mod.title_notices()
	for i in list.size():
		var n: Dictionary = list[i]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		var t := _label(String(n["title"]), "SubtitleLabel")
		t.add_theme_font_size_override("font_size", 18)
		t.add_theme_color_override("font_color", n["color"])
		box.add_child(t)
		var b := _label(String(n["body"]), "BodyLabel")
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(0, 0)
		box.add_child(b)
		_title_notice_list.add_child(box)
		if i < list.size() - 1:
			var line := ColorRect.new()
			line.color = Color(0.48, 0.36, 0.22, 0.35)
			line.custom_minimum_size = Vector2(0, 1)
			_title_notice_list.add_child(line)
	_title_notice_panel.visible = not list.is_empty()


func _refresh_title_hint() -> void:
	if _title_hint == null:
		return
	var parts: Array[String] = []
	for id in skills.order():
		var d: Dictionary = skills.def(id)
		var ks: Array[String] = skills.keys_of(id)
		if ks.is_empty():
			parts.append(String(d.get("name", id)))
		else:
			parts.append("%s %s" % [String(d.get("name", id)), "/".join(ks)])
	_title_hint.text = "强化城防 · 招贤布阵 · 施放计策，守住每一波来敌\n弓弩只及近处，出阵武将在阵前迎敌；城墙破损时优先修缮\n%s  ·  空格 暂停  ·  F 调速  ·  A 自动计策" % "  ".join(parts)


# =====================================================================
# Mod manager overlay
# =====================================================================

func _build_mods_overlay() -> void:
	_mods_overlay = Control.new()
	_mods_overlay.name = "ModsOverlay"
	_mods_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_mods_overlay.visible = false
	_root.add_child(_mods_overlay)
	_mods_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.025, 0.05, 0.74)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mods_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mods_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.theme_type_variation = "OverlayPanel"
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.custom_minimum_size = Vector2(780, 0)
	panel.add_child(vbox)

	var title := _label("模 组 管 理", "HeadingLabel")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var sub := _label("将模组文件夹放入 user://mods（或 res://mods），启用后立即生效；内容改动无需修改主代码", "SmallLabel")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(sub)
	vbox.add_child(_divider())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 168)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(scroll)
	_mod_list = VBoxContainer.new()
	_mod_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mod_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_mod_list)

	_mod_errors_label = _label("", "SmallLabel")
	_mod_errors_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mod_errors_label.add_theme_color_override("font_color", Color("#ff9a7a"))
	vbox.add_child(_mod_errors_label)

	_mods_close = _button("返回", "GhostButton")
	_mods_close.custom_minimum_size = Vector2(220, 46)
	_mods_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_mods_close.pressed.connect(_hide_mods)
	vbox.add_child(_mods_close)


func _show_mods() -> void:
	clear_toast()
	_mods_overlay.visible = true
	_refresh_mod_list()
	call_deferred("_focus_control", _mods_close)


func _hide_mods() -> void:
	_mods_overlay.visible = false
	if _screen == "title":
		call_deferred("_focus_control", _title_mods)


func _refresh_mod_list() -> void:
	if _mod_list == null:
		return
	for child in _mod_list.get_children():
		_mod_list.remove_child(child)
		child.queue_free()
	_mod_toggle_buttons.clear()
	if db.mod_reports.is_empty():
		var empty := _label("尚未发现模组。把包含 mod.json 的文件夹放入 user://mods 后重新打开本面板即可。", "SmallLabel")
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_mod_list.add_child(empty)
	else:
		for rep in db.mod_reports:
			_mod_list.add_child(_make_mod_row(rep))
	var errs: Array[String] = db.errors
	if errs.is_empty():
		_mod_errors_label.text = ""
	else:
		var lines: Array[String] = []
		for e in errs:
			lines.append("· " + e)
		_mod_errors_label.text = "内容加载问题（%d）：\n%s" % [errs.size(), "\n".join(lines)]


func _make_mod_row(rep: Dictionary) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.theme_type_variation = "RowPanel"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row_panel.add_child(row)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	info.add_child(head)
	var name_l := _label(String(rep.get("name", rep.get("id", "?"))), "CardName")
	head.add_child(name_l)
	var source_text: String = "内置" if String(rep.get("source", "")) == "builtin" else "用户"
	var ver_l := _label("v%s · %s · %s" % [String(rep.get("version", "?")), String(rep.get("author", "")), source_text], "SmallLabel")
	ver_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ver_l)

	var desc_text: String = String(rep.get("description", ""))
	if desc_text != "":
		var desc_l := _label(desc_text, "BodyLabel")
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(desc_l)

	var enabled: bool = bool(rep.get("enabled", false))
	var blocked: bool = bool(rep.get("blocked", false))
	var status_text: String = "已启用" if enabled else "未启用"
	var status_color: Color = Palette.GREEN if enabled else Palette.TEXT_DIM
	if blocked:
		status_text = "无法启用"
		status_color = Color("#ff9a7a")
	var status_l := _label(status_text, "SmallLabel")
	status_l.add_theme_color_override("font_color", status_color)
	info.add_child(status_l)

	var errs: Array = rep.get("errors", [])
	if not errs.is_empty():
		var err_lines: Array[String] = []
		for e in errs:
			err_lines.append("· " + String(e))
		var el := _label("\n".join(err_lines), "SmallLabel")
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.add_theme_color_override("font_color", Color("#ff9a7a"))
		info.add_child(el)

	var btn := _button("停用" if enabled else "启用", "RowButton" if enabled else "PrimaryButton")
	btn.custom_minimum_size = Vector2(96, 40)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(_on_mod_toggle.bind(String(rep.get("id", "")), not enabled))
	row.add_child(btn)
	_mod_toggle_buttons[String(rep.get("id", ""))] = btn
	return row_panel


func _on_mod_toggle(id: String, enable: bool) -> void:
	var err: Error = ModLoader.set_enabled(id, enable)
	if err != OK:
		toast("模组状态写入失败（错误 %d）" % err, Color("#ff8a6a"))
		return
	mods_reload_requested.emit()


# =====================================================================
# Pause / game over / toast
# =====================================================================

func _build_pause_overlay() -> void:
	_pause_overlay = Control.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_pause_overlay)
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.025, 0.05, 0.64)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "OverlayPanel"
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.custom_minimum_size = Vector2(360, 0)
	panel.add_child(vbox)
	var title := _label("暂 歇", "HeadingLabel")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var sub := _label("守城尚未结束，敌军仍在集结", "SmallLabel")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub)
	vbox.add_child(_divider())
	_pause_resume = _button("继续守城", "TitleButton")
	_pause_resume.custom_minimum_size = Vector2(320, 50)
	_pause_resume.pressed.connect(func() -> void: resume_requested.emit())
	vbox.add_child(_pause_resume)
	var restart := _button("重新开始", "GhostButton")
	restart.custom_minimum_size = Vector2(320, 44)
	restart.pressed.connect(func() -> void: restart_requested.emit())
	vbox.add_child(restart)
	var to_title := _button("返回标题", "GhostButton")
	to_title.custom_minimum_size = Vector2(320, 44)
	to_title.pressed.connect(func() -> void: return_to_title_requested.emit())
	vbox.add_child(to_title)
	_pause_mute = _button("音效：开", "GhostButton")
	_pause_mute.custom_minimum_size = Vector2(320, 44)
	_pause_mute.pressed.connect(func() -> void: mute_toggle_requested.emit())
	vbox.add_child(_pause_mute)


func _build_relic_overlay() -> void:
	_relic_overlay = Control.new()
	_relic_overlay.name = "RelicOverlay"
	_relic_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_relic_overlay.visible = false
	_root.add_child(_relic_overlay)
	_relic_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.07, 0.14, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_relic_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_relic_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "OverlayPanel"
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	var title := _label("缴 获 宝 物", "HeadingLabel")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	_relic_label = _label("首领伏诛，三选其一，本局永久生效", "SmallLabel")
	_relic_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_relic_label)
	_relic_row = HBoxContainer.new()
	_relic_row.add_theme_constant_override("separation", 14)
	vbox.add_child(_relic_row)


## Shows the three-way relic choice stored in state.relic_offer.
func show_relic_offer() -> void:
	if state == null or state.relic_offer.is_empty():
		return
	clear_toast()
	for child in _relic_row.get_children():
		_relic_row.remove_child(child)
		child.queue_free()
	_relic_buttons.clear()
	for id in state.relic_offer:
		var d: Dictionary = db.relic_def(id)
		var accent: Color = db.color_of(String(d.get("accent", "#f0cf7a")), Palette.GOLD)
		var btn := _button("", "CardButton")
		btn.custom_minimum_size = Vector2(216, 236)
		btn.pressed.connect(func() -> void: relic_chosen.emit(id))
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 10)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		btn.add_child(box)
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.custom_minimum_size = Vector2(76, 76)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		chip.add_theme_stylebox_override("panel", _sb(accent.darkened(0.35), accent, 3, 38, 4, 4))
		var glyph := _label(String(d.get("glyph", "宝")), "HeadingLabel")
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.add_theme_color_override("font_color", Color.WHITE)
		chip.add_child(glyph)
		box.add_child(chip)
		var name_label := _label(String(d.get("name", id)), "SubtitleLabel")
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(name_label)
		var desc := _label(String(d.get("desc", "")), "BodyLabel")
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(186, 40)
		box.add_child(desc)
		var owned: int = int(state.relics.get(id, 0))
		var have := _label("已有 %d" % owned if owned > 0 else "新获", "CardLv")
		have.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(have)
		_relic_row.add_child(btn)
		_relic_buttons.append(btn)
	_relic_overlay.visible = true
	call_deferred("_focus_control", _relic_buttons[0])


func hide_relic_offer() -> void:
	_relic_overlay.visible = false


func set_auto_label(active: bool) -> void:
	if _auto_button != null:
		_auto_button.text = "计策自动" if active else "计策手动"


func _build_gameover_overlay() -> void:
	_gameover_overlay = Control.new()
	_gameover_overlay.name = "GameOverOverlay"
	_gameover_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_gameover_overlay)
	_gameover_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.02, 0.02, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameover_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameover_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "OverlayPanel"
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.custom_minimum_size = Vector2(500, 0)
	panel.add_child(vbox)
	var title := _label("城 破", "TitleLabel")
	title.add_theme_color_override("font_color", Color("#e0573f"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	_gameover_hint = _label("孤城陷落，然汉室未绝——重整旗鼓，再守一程", "SubtitleLabel")
	_gameover_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gameover_hint.add_theme_font_size_override("font_size", 17)
	vbox.add_child(_gameover_hint)
	vbox.add_child(_divider())
	_gameover_stats = _label("坚守至 第 1 波 · 斩敌 0", "GoldLabel")
	_gameover_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_gameover_stats)
	_gameover_best = _label("最高守至 第 1 波", "SmallLabel")
	_gameover_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_gameover_best)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	vbox.add_child(spacer)
	_gameover_retry = _button("重整旗鼓", "TitleButton")
	_gameover_retry.custom_minimum_size = Vector2(340, 52)
	_gameover_retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_gameover_retry.pressed.connect(func() -> void: retry_wave_requested.emit(_retry_wave))
	vbox.add_child(_gameover_retry)
	_gameover_farm = _button("退回上一小关", "GhostButton")
	_gameover_farm.custom_minimum_size = Vector2(340, 46)
	_gameover_farm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_gameover_farm.pressed.connect(func() -> void: retry_wave_requested.emit(_farm_wave))
	_gameover_farm.visible = false
	vbox.add_child(_gameover_farm)
	var to_title := _button("返回标题", "GhostButton")
	to_title.custom_minimum_size = Vector2(300, 44)
	to_title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	to_title.pressed.connect(func() -> void: return_to_title_requested.emit())
	vbox.add_child(to_title)


func _build_toast() -> void:
	_toast_label = _label("", "SubtitleLabel")
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 20)
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.modulate.a = 0.0
	_root.add_child(_toast_label)
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.anchor_top = 1.0
	_toast_label.anchor_bottom = 1.0
	_toast_label.offset_left = -340.0
	_toast_label.offset_right = 340.0
	_toast_label.offset_top = -160.0
	_toast_label.offset_bottom = -120.0


# =====================================================================
# Public API
# =====================================================================

func bind_state(new_state: RunState) -> void:
	state = new_state
	refresh_all()


func set_auto_battle_label(active: bool) -> void:
	if _auto_battle_button != null:
		_auto_battle_button.text = "自动出战" if active else "手动出战"


func set_speed_label(speed_value: float) -> void:
	if _speed_button != null:
		_speed_button.text = "速度 %dx" % int(round(speed_value))


func set_mute_label(muted: bool) -> void:
	var text: String = "音效 关" if muted else "音效 开"
	if _mute_button != null:
		_mute_button.text = text
	if _pause_mute != null:
		_pause_mute.text = "音效：%s" % ("关" if muted else "开")


func show_title(has_save: bool, best_wave: int) -> void:
	close_popups()
	_relic_overlay.visible = false
	_screen = "title"
	_title_overlay.visible = true
	_pause_overlay.visible = false
	_gameover_overlay.visible = false
	_mods_overlay.visible = false
	_title_continue.visible = has_save
	_title_best.text = "最高守至 第 %d 波" % best_wave
	clear_toast()
	_rebuild_title_notices()
	_refresh_title_hint()
	_hide_gameplay_hud(true)
	call_deferred("_focus_title", has_save)


func _focus_title(has_save: bool) -> void:
	if _screen != "title" or _mods_overlay.visible:
		return
	if has_save and _title_continue.visible:
		_title_continue.grab_focus()
	else:
		_title_new.grab_focus()


func show_playing() -> void:
	close_popups()
	_relic_overlay.visible = false
	_screen = "playing"
	_title_overlay.visible = false
	_pause_overlay.visible = false
	_gameover_overlay.visible = false
	_mods_overlay.visible = false
	_hide_gameplay_hud(false)
	refresh_all()


func show_pause() -> void:
	close_popups()
	_screen = "paused"
	clear_toast()
	_pause_overlay.visible = true
	call_deferred("_focus_control", _pause_resume)


func hide_pause() -> void:
	_screen = "playing"
	_pause_overlay.visible = false


func show_game_over(wave_reached: int, kills: int, best_wave: int, info: Dictionary = {}) -> void:
	close_popups()
	_relic_overlay.visible = false
	_screen = "game_over"
	clear_toast()
	_pause_overlay.visible = false
	_gameover_overlay.visible = true
	_retry_wave = int(info.get("retry_wave", wave_reached))
	_farm_wave = int(info.get("farm_wave", 0))
	var is_boss: bool = bool(info.get("is_boss", false))
	_gameover_stats.text = "坚守至 第 %d 波 · 斩敌 %d" % [wave_reached, kills]
	_gameover_best.text = "最高守至 第 %d 波" % best_wave
	if is_boss:
		_gameover_hint.text = "首领关失利——可再战首领，或退回上一小关积攒资源"
		_gameover_retry.text = "再战首领 · 第 %d 波" % _retry_wave
	else:
		_gameover_hint.text = "小关失利——守城进度已保留，可自本关重新再战"
		_gameover_retry.text = "重试第 %d 波" % _retry_wave
	_gameover_farm.visible = is_boss and _farm_wave > 0
	if _gameover_farm.visible:
		_gameover_farm.text = "退回第 %d 波 · 刷取资源" % _farm_wave
	call_deferred("_focus_control", _gameover_retry)


func _focus_control(control: Control) -> void:
	if is_instance_valid(control) and control.is_visible_in_tree():
		control.grab_focus()


func _hide_gameplay_hud(hidden: bool) -> void:
	for node in [_root.get_node_or_null("TopBar"), _camp, _round_row, _battle_row, _skill_row, _preview_panel]:
		if node != null:
			(node as CanvasItem).visible = not hidden
	if _boss_box != null and hidden:
		_boss_box.visible = false
	if not hidden:
		_apply_mode()


## Camp widgets between waves, the skill bar while enemies are on the field.
func _apply_mode() -> void:
	if game == null or _camp == null or _screen == "title":
		return
	var field: Variant = game.get("enemies")
	var fighting: bool = String(game.get("wave_phase")) != "prep" or (field is Array and not (field as Array).is_empty())
	if fighting and (_roster_overlay.visible or _info_overlay.visible):
		close_popups()
	_camp.visible = not fighting
	_battle_row.visible = not fighting
	_skill_row.visible = fighting
	_retry_button.disabled = state == null or state.wave <= 1


func toast(text: String, color: Color = Color("#f2e6cf"), duration: float = 1.35) -> void:
	if _toast_label == null or _screen != "playing":
		return
	_toast_label.text = text
	_toast_label.add_theme_color_override("font_color", color)
	_toast_label.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(maxf(duration - 0.45, 0.2))
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.45)


func clear_toast() -> void:
	if _toast_label == null:
		return
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = null
	_toast_label.text = ""
	_toast_label.modulate.a = 0.0


## 1 opens the hero roster over the camp, 0 returns to the camp.
func _switch_tab(index: int) -> void:
	if _tab == index:
		return
	_tab = index
	if _roster_overlay == null:
		return
	if index == 1:
		_info_overlay.visible = false
		clear_toast()
	_roster_overlay.visible = index == 1
	_cards_scroll.scroll_vertical = 0
	refresh_cards()
	if index == 1:
		call_deferred("_focus_control", _tab_upgrades)


func refresh_all() -> void:
	if state == null:
		return
	if _screen == "title" or _screen == "game_over":
		return
	_refresh_top()
	refresh_cards()
	_refresh_skills_static()


func _refresh_top() -> void:
	if state == null or game == null:
		return
	_wave_label.text = "第 %d 波" % state.wave
	var every: int = stages.boss_every(state.stage_id)
	if every > 0:
		_stage_bar.max_value = every
		_stage_bar.value = (state.wave - 1) % every + 1
	for id in db.currency_order:
		if _currency_labels.has(id):
			var lbl: Label = _currency_labels[id]
			lbl.text = "%s %d" % [currencies.name_of(id), state.balance(id)]
	var max_hp: float = state.wall_max_hp()
	_hp_label.text = "城墙 %d / %d" % [int(ceil(state.castle_hp)), int(max_hp)]
	_hp_bar.max_value = max_hp
	_hp_bar.value = state.castle_hp
	_refresh_main_hp()
	var phase: String = String(game.get("wave_phase"))
	var preview_wave: int = state.wave + 1 if phase == "prep" else state.wave
	var prefix: String = "下一波：" if phase == "prep" else "来敌："
	_preview_label.text = "%s%s" % [prefix, stages.wave_preview_text(state.stage_id, preview_wave)]
	_apply_mode()


func _refresh_main_hp() -> void:
	var max_hp: float = state.hero_max_hp()
	var down: bool = float(game.get("hero_hp")) <= 0.0
	var hp: float = clampf(float(game.get("hero_hp")), 0.0, max_hp)
	_main_hp_bar.max_value = max_hp
	_main_hp_bar.value = hp
	_main_hp_label.text = "主将 重整中" if down else "主将 %d / %d" % [int(ceil(hp)), int(max_hp)]


func refresh_cards() -> void:
	if state == null:
		return
	for id in upgrades.order():
		if not _upgrade_cards.has(id):
			continue
		var card: Dictionary = _upgrade_cards[id]
		var btn: Button = card["button"]
		var d: Dictionary = upgrades.def(id)
		var lvl: int = state.upgrade_level(id)
		var cost: Dictionary = upgrades.cost(state, id)
		var up_name: String = String(d.get("name", id))
		(card["name"] as Label).text = up_name
		(card["lv"] as Label).text = "Lv.%d" % lvl
		var cost_label: Label = card["cost"]
		if not upgrades.is_unlocked(state, id):
			cost_label.text = "未解锁"
			cost_label.add_theme_color_override("font_color", Palette.TEXT_MUTED)
			btn.tooltip_text = "%s\n%s" % [up_name, upgrades.unlock_text(id)]
		else:
			var affordable: bool = currencies.can_afford(state, cost)
			cost_label.text = currencies.format_cost(cost)
			cost_label.add_theme_color_override("font_color", Palette.GOLD_BRIGHT if affordable else Color("#ff9a7a"))
			btn.tooltip_text = "%s Lv.%d → Lv.%d：%s（%s）" % [up_name, lvl, lvl + 1, String(d.get("short", "")), currencies.format_cost(cost)]
	for id in heroes.order():
		if not _hero_cards.has(id):
			continue
		var card2: Dictionary = _hero_cards[id]
		var btn2: Button = card2["button"]
		btn2.visible = _tab == 1
		var d2: Dictionary = heroes.def(id)
		var lvl2: int = state.hero_level_of(id)
		var cost2: Dictionary = heroes.cost(state, id)
		var accent2: Color = db.color_of(String(d2.get("accent", "#f0cf7a")), Palette.GOLD)
		var garrisoned: bool = lvl2 > 0 and castle_mod != null and castle_mod.is_garrisoned(state, id)
		var role_text: String = castle_mod.role_label(id) if castle_mod != null else "攻击"
		var hero_chip: PanelContainer = card2.get("chip", null)
		if hero_chip != null:
			hero_chip.add_theme_stylebox_override("panel", _chip_style(accent2))
		(card2["glyph"] as Label).text = String(d2.get("glyph", ""))
		(card2["glyph"] as Label).add_theme_color_override("font_color", accent2.lightened(0.12))
		(card2["name"] as Label).text = String(d2.get("name", id))
		var lv2_label: Label = card2["lv"]
		lv2_label.text = "未招募" if lvl2 <= 0 else "Lv.%d" % lvl2
		lv2_label.add_theme_color_override("font_color", Palette.TEXT_MUTED if lvl2 <= 0 else Palette.GOLD_TEXT)
		(card2["desc"] as Label).text = "【%s】%s" % [role_text, String(d2.get("desc", ""))]
		var cost_label2: Label = card2["cost"]
		var title_name: String = "%s · %s" % [String(d2.get("name", id)), String(d2.get("title", ""))]
		var deploy: Button = card2.get("deploy", null)
		if deploy != null:
			deploy.visible = lvl2 > 0
			deploy.text = "撤下" if garrisoned else "登城"
			deploy.disabled = (not garrisoned) and castle_mod != null and castle_mod.first_empty_slot(state) < 0
			deploy.tooltip_text = ("将%s撤下城墙转入后备" % String(d2.get("name", id))) if garrisoned else ("将%s派上城墙将位" % String(d2.get("name", id)))
		if not heroes.is_unlocked(state, id):
			cost_label2.text = "未解锁"
			cost_label2.add_theme_color_override("font_color", Palette.TEXT_MUTED)
			btn2.tooltip_text = "%s\n%s" % [title_name, heroes.unlock_text(id)]
		else:
			var affordable2: bool = currencies.can_afford(state, cost2)
			var cost_text: String = currencies.format_cost(cost2)
			if lvl2 <= 0:
				cost_label2.text = "招募 %s" % cost_text
			else:
				cost_label2.text = "升级 %s" % cost_text
			cost_label2.add_theme_font_size_override("font_size", 13 if cost_text.length() <= 10 else 11)
			cost_label2.add_theme_color_override("font_color", Palette.GOLD if affordable2 else Palette.DANGER_DIM)
			var state_text: String = "未招募" if lvl2 <= 0 else ("登城守备" if garrisoned else "后备")
			btn2.tooltip_text = "%s（守城武将 · %s · %s）\n%s\n%s：%s" % [title_name, role_text, state_text, String(d2.get("desc", "")), "招募" if lvl2 <= 0 else "升级", cost_text]
	var slots: int = castle_mod.slot_count() if castle_mod != null else 0
	_roster_hint.text = "招募后自动登城 · 城楼可布 %d 人 · 铜钱 %d" % [slots, state.balance(currencies.primary_id())]


func _refresh_skills_static() -> void:
	if state == null:
		return
	for id in skills.order():
		if not _skill_buttons.has(id):
			continue
		var btn: Button = _skill_buttons[id]
		if not skills.is_unlocked(state, id):
			var uw: int = skills.unlock_wave(id)
			if uw > 0:
				btn.text = "%s\n第%d波" % [skills.name_of(id), uw]
			else:
				btn.text = "%s\n未解锁" % skills.name_of(id)
			btn.disabled = true
		else:
			btn.disabled = false


func _process(_delta: float) -> void:
	if state == null or game == null:
		return
	if _screen != "playing" and _screen != "paused":
		return
	# Dynamic widgets: prep countdown, skill cooldowns, boss bar.
	var phase: String = String(game.get("wave_phase"))
	var prep_left: float = float(game.get("prep_timer"))
	var auto_on: bool = bool(game.get("auto_battle"))
	if phase == "prep":
		_phase_label.text = "备战 %.1fs" % maxf(prep_left, 0.0) if auto_on else "整备中 · 点「战斗」迎敌"
		var bonus: int = int(game.call("early_call_bonus")) if auto_on else 0
		_next_wave_button.text = "战斗 +%d" % bonus if bonus > 0 else "战斗"
	else:
		_phase_label.text = "首领来袭" if stages.wave_is_boss(state.stage_id, state.wave) else "敌军来袭"
	_apply_mode()
	_preview_panel.visible = _screen != "title" and not popup_open()
	_refresh_main_hp()

	var cds: Dictionary = game.get("skill_cooldowns")
	for id in skills.order():
		if not _skill_buttons.has(id):
			continue
		var btn: Button = _skill_buttons[id]
		var bar: ColorRect = _skill_bars[id]
		var d: Dictionary = skills.def(id)
		var sname: String = String(d.get("name", id))
		if not skills.is_unlocked(state, id):
			var uw: int = skills.unlock_wave(id)
			if uw > 0:
				btn.text = "%s\n第%d波" % [sname, uw]
			else:
				btn.text = "%s\n未解锁" % sname
			btn.disabled = true
			bar.offset_top = 0.0
			continue
		var cd: float = float(cds.get(id, 0.0))
		var total: float = maxf(skills.cooldown(id), 0.01)
		var bar_h: float = btn.size.y if btn.size.y > 1.0 else 98.0
		if cd > 0.0:
			btn.text = "%s\n%.1fs" % [sname, cd]
			btn.disabled = true
			bar.offset_top = -bar_h * clampf(cd / total, 0.0, 1.0)
		else:
			btn.text = "%s\n%s" % [sname, String(d.get("key", ""))]
			btn.disabled = false
			bar.offset_top = 0.0
		var bc: Color = skills.accent(id)
		bc.a = 0.28
		bar.color = bc

	# Boss bar
	var boss: Variant = game.get("active_boss")
	if boss != null and is_instance_valid(boss) and (boss as Enemy).alive:
		var e: Enemy = boss as Enemy
		_boss_box.visible = true
		var title_text: String = e.title_text
		_boss_name.text = "%s · %s" % [e.display_name, title_text] if title_text != "" else e.display_name
		_boss_bar.max_value = e.max_hp
		_boss_bar.value = e.hp
	else:
		_boss_box.visible = false
