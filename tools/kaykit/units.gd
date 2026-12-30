extends RefCounted
## Cast list: how every character in the game is assembled from KayKit parts.
##
##   base   : KayKit character (Knight / Barbarian / Mage / Rogue / Rogue_Hooded)
##   show   : built-in accessory meshes to keep (everything else in hands / hat / cape is hidden)
##   tint   : {"body" | "head" | "cape" | "hat" | "legs" | "arms": {"col,row": "#hex"}} atlas swatches
##   head / right / left : [prop name, args...] entries from props.gd
##   anims  : overrides for idle / walk / attack / down
##   size   : render scale multiplier matching the in-game body_scale (keeps bosses sharp)

const SKIN_CELL := "0,0"
const HAIR_CELL := "1,0"
const INK := "#2a2228"
const WHITE_HAIR := "#eeeae2"
const YELLOW := "#f2bd2c"


## Recolours the clothing swatches of each base model: main cloth, secondary cloth and leather.
static func outfit(base: String, main: String, second: String, leather: String = "#7a4a32", cape: String = "") -> Dictionary:
	var t: Dictionary = {}
	match base:
		"Knight":
			t = {"body": {"3,0": main, "7,0": second, "6,0": second, "7,1": leather, "0,1": main, "2,1": leather, "1,1": second},
				"arms": {"3,0": main, "7,0": second, "6,0": second, "4,0": leather},
				"legs": {"3,0": main, "7,1": leather, "7,0": second, "6,0": second},
				"hat": {"3,0": second, "7,0": main}, "cape": {"0,1": cape if cape != "" else second}}
		"Barbarian":
			t = {"body": {"6,0": main, "2,1": leather, "7,0": second, "0,1": second, "3,0": second, "7,1": leather},
				"arms": {"6,0": main, "1,1": second, "7,2": second, "2,1": leather},
				"legs": {"3,2": main, "2,1": leather, "7,1": leather, "6,0": second},
				"hat": {"7,0": main, "2,1": leather}, "cape": {"7,0": cape if cape != "" else second}}
		"Mage":
			t = {"body": {"0,1": main, "3,0": second, "5,0": main, "4,0": second, "2,2": leather, "7,1": leather},
				"arms": {"0,1": main, "4,0": second, "7,2": second},
				"legs": {"3,2": second, "7,1": leather},
				"hat": {"1,1": main, "3,0": second, "5,0": second}, "cape": {"2,1": cape if cape != "" else second}}
		_:
			t = {"body": {"0,1": main, "6,0": second, "3,0": second, "1,1": leather, "5,0": leather, "7,1": leather},
				"arms": {"5,2": second, "0,1": main, "5,0": leather, "1,1": leather},
				"legs": {"3,2": second, "7,1": leather},
				"head": {"1,1": main},
				"cape": {"1,1": cape if cape != "" else main}}
	return t


static func _u(base: String, main: String, second: String, extra: Dictionary = {}) -> Dictionary:
	var u := {"base": base, "tint": outfit(base, main, second, String(extra.get("leather", "#7a4a32")), String(extra.get("cape", "")))}
	u.merge(extra, true)
	var head: Dictionary = u["tint"].get("head", {})
	head[HAIR_CELL] = String(extra.get("hair", INK))
	u["tint"]["head"] = head
	return u


static func _skin(u: Dictionary, hex: String) -> Dictionary:
	var head: Dictionary = u["tint"].get("head", {})
	head[SKIN_CELL] = hex
	u["tint"]["head"] = head
	return u


static func all() -> Dictionary:
	var u := {}
	var two_hand := {"idle": "2H_Melee_Idle", "walk": "Walking_A", "attack": "2H_Melee_Attack_Chop"}
	var thrust := {"attack": "1H_Melee_Attack_Stab"}
	var chop := {"attack": "1H_Melee_Attack_Chop"}
	var cast := {"attack": "Spellcast_Shoot"}
	var shoot := {"idle": "2H_Ranged_Aiming", "attack": "2H_Ranged_Shoot"}
	var draw_bow := {"attack": "1H_Ranged_Shoot"}

	# ---------------------------------------------------------------- 敌军
	u["huangjin"] = _u("Rogue", "#b08048", "#6f5138", {"hair": "#5a3a2a", "head": [["kerchief", YELLOW, "#d89b18"]], "right": [["spear", YELLOW]], "anims": thrust, "face": "left"})
	u["liukou"] = _u("Rogue_Hooded", "#4d5668", "#343a48", {"show": ["Knife", "Knife_Offhand", "Rogue_Cape"],
		"anims": {"walk": "Running_A", "attack": "Dualwield_Melee_Attack_Slice"}, "face": "left"})
	u["lishi"] = _u("Barbarian", "#d79a35", "#8a5a34", {"hair": "#5a3a2a", "show": ["2H_Axe"], "head": [["kerchief", YELLOW, "#d89b18"], ["beard", "#5a3522", "short"]],
		"anims": {"idle": "2H_Melee_Idle", "attack": "2H_Melee_Attack_Chop"}, "size": 1.25, "face": "left"})
	u["tieqi"] = _u("Knight", "#8a3a30", "#c9803c", {"show": ["Knight_Helmet", "Knight_Cape", "Round_Shield"], "cape": "#a8382c",
		"head": [["plume", "#d94a35"]], "right": [["spear", "#f0e6d0"]], "anims": {"walk": "Running_B", "attack": "1H_Melee_Attack_Stab"}, "size": 1.12, "face": "left"})
	u["dunbing"] = _u("Knight", "#6c7048", "#4d4536", {"show": ["Knight_Helmet", "Spike_Shield", "1H_Sword"], "anims": chop, "size": 1.08, "face": "left"})
	u["daoshi"] = _u("Mage", "#3f9a72", "#e8ddb4", {"show": [], "head": [["turban", YELLOW], ["beard", "#4a3a2e", "short"]],
		"right": [["talisman_staff", "#8cf0a0"]], "anims": cast, "face": "left"})

	# ---------------------------------------------------------------- 首领
	u["zhang_jiao"] = _u("Mage", "#f0b429", "#8a5a2a", {"hair": WHITE_HAIR, "show": ["Mage_Cape"], "cape": "#c98a1c",
		"head": [["turban", YELLOW], ["beard", WHITE_HAIR, "long"]], "right": [["talisman_staff", "#ffe066"]], "anims": cast, "size": 1.7, "face": "left"})
	u["hua_xiong"] = _u("Barbarian", "#b0382e", "#5a3a34", {"show": ["Barbarian_Cape"], "cape": "#7a241e",
		"head": [["headband", "#d94a35"], ["beard", INK, "wild"]], "right": [["broadsword"]], "anims": chop, "size": 1.8, "face": "left"})
	u["lv_bu"] = _skin(_u("Knight", "#3c3550", "#d99c34", {"show": ["Knight_Helmet", "Knight_Cape"], "cape": "#d0362c",
		"head": [["pheasant"]], "right": [["halberd"]], "anims": two_hand, "size": 1.85, "face": "left"}), "#f2c4a0")
	u["lv_bu"]["tint"]["hat"] = {"3,0": "#3c3550", "7,0": "#d99c34"}
	u["dong_zhuo"] = _u("Barbarian", "#6e3f8a", "#d9a43c", {"show": ["Barbarian_Cape", "Mug"], "cape": "#4a2760",
		"head": [["lord_hat", "#3a2350"], ["beard", INK, "wild"]], "anims": {"attack": "1H_Melee_Attack_Slice_Horizontal"},
		"size": 2.0, "wide": 1.28, "face": "left"})
	u["tiangong"] = _u("Mage", "#e8a31e", "#fff0c0", {"show": ["Mage_Cape"], "cape": "#b3261e", "leather": "#b3261e",
		"head": [["crown"], ["beard", INK, "long"]], "right": [["talisman_staff", "#ff7a4a"]], "anims": {"attack": "Spellcast_Long"}, "size": 1.9, "face": "left"})

	# ---------------------------------------------------------------- 出阵武将
	u["guan_yu"] = _skin(_u("Knight", "#23894f", "#d9a43c", {"show": ["Knight_Cape"], "cape": "#1c6b40",
		"head": [["kerchief", "#23894f", "#e8b64a"], ["beard", INK, "long"]], "right": [["guandao"]], "anims": two_hand, "size": 1.3}), "#d97058")

	# ---------------------------------------------------------------- 守城武将
	u["zhang_fei"] = _skin(_u("Barbarian", "#3d3a48", "#b4382e", {"show": [], "head": [["headband", "#b4382e"], ["beard", INK, "wild"]],
		"right": [["serpent_spear"]], "anims": {"idle": "2H_Melee_Idle", "attack": "2H_Melee_Attack_Stab"}}), "#c98e70")
	u["zhao_yun"] = _u("Knight", "#dfe6ee", "#5d8fd0", {"show": ["Knight_Helmet", "Knight_Cape"], "cape": "#f4f6fa", "leather": "#5a6a88",
		"head": [["plume", "#f4f6fa"]], "right": [["spear", "#d94a35"]], "anims": thrust})
	u["huang_zhong"] = _u("Rogue", "#d9a43c", "#8a5a34", {"hair": WHITE_HAIR, "show": ["Rogue_Cape"], "cape": "#a86a24",
		"head": [["headband", "#d94a35"], ["beard", WHITE_HAIR, "long"]], "right": [["bow", "#9a3f2c"]], "anims": draw_bow})
	u["zhuge_liang"] = _u("Mage", "#e9eef4", "#4f8fb8", {"show": ["Mage_Cape"], "cape": "#3f78a0",
		"head": [["scholar_hat", "#3f78a0"], ["beard", INK, "short"]], "right": [["feather_fan"]], "anims": cast})
	u["hua_tuo"] = _u("Mage", "#6fae6a", "#efe8d0", {"hair": WHITE_HAIR, "show": [], "head": [["scholar_hat", "#4f7f4a"], ["beard", WHITE_HAIR, "short"]],
		"right": [["gourd"]], "anims": {"attack": "Spellcast_Raise"}})
	u["gan_ning"] = _u("Rogue", "#2a9aa6", "#1f5560", {"show": ["Rogue_Cape"], "cape": "#17444e",
		"head": [["headband", "#f2b83d"], ["feathers", "#f4f6fa"], ["beard", INK, "short"]], "right": [["bow", "#c98d4a"]], "anims": draw_bow})
	u["xiahou_dun"] = _u("Knight", "#8f302a", "#d9b061", {"show": ["Knight_Cape"], "cape": "#4a1c1c",
		"head": [["headband", "#8f302a"], ["eyepatch"], ["beard", INK, "short"]], "right": [["broadsword"]], "anims": chop})
	u["yu_ji"] = _u("Mage", "#6a55b0", "#cfc6ff", {"hair": WHITE_HAIR, "show": [], "head": [["taoist_hat", "#4a3a8a", "#cfc6ff"], ["beard", WHITE_HAIR, "long"]],
		"right": [["talisman_staff", "#b9a8ff"]], "anims": cast})
	u["diao_chan"] = _u("Mage", "#ec6f9c", "#ffe4ee", {"show": ["Mage_Cape"], "cape": "#b03f70",
		"head": [["bun", INK, "#f0508a"], ["flower", "#ff8fb8"]], "right": [["round_fan", "#ffd6e4"]], "anims": cast})
	u["cao_cao"] = _u("Knight", "#34406a", "#d9b061", {"show": ["Knight_Cape"], "cape": "#a32632",
		"head": [["lord_hat", "#2b2f4a"], ["beard", INK, "long"]], "right": [["broadsword"]], "anims": {"attack": "Cheer"}})
	u["xiao_qiao"] = _u("Rogue", "#f0906a", "#fff0d0", {"hair": "#4a2c2a", "show": ["Rogue_Cape"], "cape": "#d0506a",
		"head": [["twin_buns", "#4a2c2a", "#ff6f91"]], "right": [["round_fan", "#ffc9d4"]], "anims": {"attack": "Cheer"}})
	u["xun_yu"] = _u("Mage", "#3f6a9a", "#cfe0f0", {"show": ["Spellbook"], "head": [["scholar_hat", "#2f3f5a"], ["beard", INK, "short"]], "anims": cast})
	u["zuo_ci"] = _u("Mage", "#4f8a5f", "#e6dfcf", {"hair": WHITE_HAIR, "show": ["Mage_Cape"], "cape": "#356046",
		"head": [["taoist_hat", "#3f6b52", "#e6dfcf"], ["beard", WHITE_HAIR, "long"]], "right": [["gourd"]], "anims": {"attack": "Spellcast_Raise"}})
	u["sun_ce"] = _u("Knight", "#cf5a2c", "#f0cf7a", {"show": ["Knight_Cape"], "cape": "#a82f1c",
		"head": [["headband", "#f0cf7a"], ["plume", "#d94a35"]], "right": [["spear", "#d94a35"]], "anims": thrust})
	u["liu_bei"] = _u("Knight", "#4a9a68", "#f0cf7a", {"show": ["Knight_Cape", "1H_Sword", "1H_Sword_Offhand"], "cape": "#2f6a48",
		"head": [["crown"], ["beard", INK, "short"]], "anims": {"attack": "Dualwield_Melee_Attack_Slice"}})

	# ---------------------------------------------------------------- 守军与召唤
	u["hero_default"] = _u("Knight", "#d8d8de", "#a8a8b4", {"show": ["Knight_Cape"], "cape": "#c8c8d0", "right": [["spear", "#d94a35"]], "anims": thrust})
	u["archer"] = _u("Rogue", "#4f78a8", "#394c6a", {"hair": "#4a2e24", "show": ["2H_Crossbow"], "head": [["headband", "#d94a35"]], "anims": shoot})
	u["minion_melee"] = _u("Rogue_Hooded", "#7a9a6a", "#4a5a44", {"show": ["Knife"], "anims": chop})
	u["minion_ranged"] = _u("Rogue", "#6a8aa0", "#3f5466", {"show": ["1H_Crossbow"], "head": [["headband", "#cfe0f0"]], "anims": {"attack": "1H_Ranged_Shoot"}})
	u["minion_zuo_ci"] = _u("Rogue_Hooded", "#f2d35a", "#4f8a5f", {"show": ["Knife"], "anims": chop})
	u["minion_sun_ce"] = _u("Rogue", "#d8633a", "#7a2f1f", {"show": ["Knife", "Knife_Offhand"], "head": [["headband", "#f0cf7a"]],
		"anims": {"attack": "Dualwield_Melee_Attack_Slice"}})
	u["minion_liu_bei"] = _u("Rogue", "#4a9a68", "#2f5a44", {"show": ["1H_Crossbow"], "head": [["headband", "#f0cf7a"]], "anims": {"attack": "1H_Ranged_Shoot"}})
	return u
