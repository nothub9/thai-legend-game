# HeroRig22AndWeapons.gd — 22-Part No-FlipY Hero Rig + 3 Armor Tiers + 4 Weapon Classes (Godot 4.3)
# Dynamically builds the 22-part Hero Rig from HERO_01_Rig22_atlas.json with:
# - 1:1 Zero-Drift swap across TRAINEE (HERO_01), WARRIOR (HERO_06), MASTER (HERO_07)
# - Right upper arm NEVER uses flip_v (Sak Yant shoulder tattoo stays upright)
# - 3 head expressions (head_idle / head_shout / head_shock), flowing headband_tails, red waist_sash
# - All 4 weapons: H01 DAAB, H02 TWINSWORDS (dual-wield 5-hit X-Slash), H03 GREATSWORD (2-hand + VFX_04),
#   H04 SWORD_SHIELD (Bronze Shield Z=31 on l_arm_fore + VFX_05)
extends Node2D
class_name HeroRig22AndWeapons

signal weapon_class_changed(weapon_class: String)
signal armor_tier_changed(tier_id: String)
signal ultimate_eye_cutin_triggered(duration_sec: float, ult_id: String)

const LOCKED_HITBOX_SIZE := Vector2(38.0, 70.0)
const ULT_CUTIN_DURATION_SEC := 0.35
const ATLAS_JSON_PATH := "res://assets/hero/HERO_01_Rig22_atlas.json"

const ARMOR_TIER_TEXTURES := {
	"TRAINEE": "res://assets/hero/HERO_01_Rig22_Clean.png",
	"WARRIOR": "res://assets/hero/HERO_06_Rig22_Clean.png",
	"MASTER": "res://assets/hero/HERO_07_Rig22_Clean.png"
}

const WEAPON_CLASS_CONFIG := {
	"DAAB": {
		"hero_id": "H01",
		"name_th": "ดาบโค้งไทยมือเดียว",
		"sheet": "res://assets/weapons/HERO_05_Swords3_Tiers.png",
		"region": Rect2(40, 40, 940, 280),
		"combo_hits": 3,
		"attack_speed": 1.0,
		"reach_px": 78.0,
		"dmg_mult": 1.0,
		"has_offhand_weapon": false,
		"has_shield": false,
		"scale": 0.14
	},
	"TWINSWORDS": {
		"hero_id": "H02",
		"name_th": "ดาบคู่สั้นอยุธยา",
		"sheet": "res://assets/weapons/WEP_04_TwinSwords_Tiers3.png",
		"region": Rect2(60, 48, 1140, 175),
		"combo_hits": 5,
		"attack_speed": 1.32,
		"reach_px": 68.0,
		"dmg_mult": 0.80,
		"has_offhand_weapon": true,
		"has_shield": false,
		"scale": 0.11
	},
	"GREATSWORD": {
		"hero_id": "H03",
		"name_th": "ดาบใหญ่ศึกอยุธยา",
		"sheet": "res://assets/weapons/WEP_02_Greatsword_Tiers3.png",
		"region": Rect2(49, 290, 1181, 136),
		"combo_hits": 3,
		"attack_speed": 0.72,
		"reach_px": 112.0,
		"dmg_mult": 1.52,
		"has_offhand_weapon": false,
		"has_shield": false,
		"scale": 0.155
	},
	"SWORD_SHIELD": {
		"hero_id": "H04",
		"name_th": "ดาบและโล่สำริดกนก",
		"sheet": "res://assets/weapons/HERO_05_Swords3_Tiers.png",
		"shield_sheet": "res://assets/weapons/WEP_03_BronzeShield_Tiers3.png",
		"region": Rect2(40, 340, 940, 280),
		"shield_region": Rect2(356, 68, 312, 376),
		"combo_hits": 3,
		"attack_speed": 0.94,
		"reach_px": 74.0,
		"dmg_mult": 0.94,
		"has_offhand_weapon": false,
		"has_shield": true,
		"scale": 0.13
	}
}

const ELEMENT_TINT_COLORS := {
	"none": Color(1.0, 1.0, 1.0, 0.0),
	"earth": Color("#b45309"),
	"water": Color("#0ea5e9"),
	"wind": Color("#22c55e"),
	"fire": Color("#f97316"),
	"thunder": Color("#eab308"),
	"light": Color("#fef08a"),
	"dark": Color("#7c3aed")
}

var rig_root: Node2D
var parts_nodes: Dictionary = {}
var upper_arm_right: Sprite2D
var weapon_main_sprite: Sprite2D
var weapon_offhand_sprite: Sprite2D
var shield_sprite: Sprite2D
var slash_vfx_sprite: Sprite2D
var plus_fx_glow: Sprite2D
var element_aura_fx: ColorRect

var current_weapon_class: String = "DAAB"
var current_armor_tier: String = "TRAINEE"
var current_plus_level: int = 0
var current_element: String = "none"
var facing_dir: int = 1

var _atlas_data: Dictionary = {}
var _anim_time: float = 0.0
var _attack_timer: float = 0.0
var _attack_combo: int = 0
var _is_moving: bool = false
var _is_guarding: bool = false
var _head_mood: String = "head_idle"


func _ready() -> void:
	_load_atlas_and_build_rig()
	set_armor_tier(current_armor_tier)
	set_weapon_class(current_weapon_class)
	_enforce_no_flipy_sak_yant_lock()


func _load_atlas_and_build_rig() -> void:
	rig_root = Node2D.new()
	rig_root.name = "Rig22Root"
	rig_root.scale = Vector2(0.21, 0.21)
	add_child(rig_root)

	if FileAccess.file_exists(ATLAS_JSON_PATH):
		var f := FileAccess.open(ATLAS_JSON_PATH, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(parsed) == TYPE_DICTIONARY:
			_atlas_data = parsed

	var parts_def: Dictionary = _atlas_data.get("parts", {})
	var tex: Texture2D = load(ARMOR_TIER_TEXTURES["TRAINEE"])

	# Grounded assembly offsets in atlas-scale pixels (feet at y=0)
	var layout := {
		"headband_tails": {"pos": Vector2(-52, -370), "z": 1},
		"l_arm_upper": {"pos": Vector2(46, -245), "z": 2},
		"l_arm_fore": {"pos": Vector2(74, -185), "z": 3},
		"l_hand_grip": {"pos": Vector2(96, -155), "z": 4},
		"l_thigh": {"pos": Vector2(28, -135), "z": 5},
		"l_shin": {"pos": Vector2(36, -68), "z": 6},
		"l_sandal": {"pos": Vector2(44, -18), "z": 7},
		"pelvis": {"pos": Vector2(0, -172), "z": 8},
		"r_thigh": {"pos": Vector2(-24, -135), "z": 9},
		"r_shin": {"pos": Vector2(-30, -68), "z": 10},
		"r_sandal": {"pos": Vector2(-26, -18), "z": 11},
		"waist_sash": {"pos": Vector2(0, -188), "z": 12},
		"torso": {"pos": Vector2(0, -245), "z": 13},
		"head_idle": {"pos": Vector2(4, -365), "z": 14},
		"r_arm_upper": {"pos": Vector2(-52, -248), "z": 16},
		"r_arm_fore": {"pos": Vector2(-24, -188), "z": 18},
		"r_hand_grip": {"pos": Vector2(18, -168), "z": 19}
	}

	for part_name in layout.keys():
		var sp := Sprite2D.new()
		sp.name = part_name
		sp.texture = tex
		sp.region_enabled = true
		sp.position = layout[part_name]["pos"]
		sp.z_index = layout[part_name]["z"]
		sp.add_to_group("hero_rig22_part")
		if parts_def.has(part_name):
			var r: Array = parts_def[part_name]["rect"]
			sp.region_rect = Rect2(r[0], r[1], r[2], r[3])
		rig_root.add_child(sp)
		parts_nodes[part_name] = sp

	upper_arm_right = parts_nodes.get("r_arm_upper")

	# Main Weapon Sprite attached to r_hand_grip
	weapon_main_sprite = Sprite2D.new()
	weapon_main_sprite.name = "WeaponMain"
	weapon_main_sprite.z_index = 20
	weapon_main_sprite.position = Vector2(30, -172)
	weapon_main_sprite.rotation_degrees = -18.0
	rig_root.add_child(weapon_main_sprite)

	# Offhand Weapon (Twin Swords H02)
	weapon_offhand_sprite = Sprite2D.new()
	weapon_offhand_sprite.name = "WeaponOffhand"
	weapon_offhand_sprite.z_index = 5
	weapon_offhand_sprite.position = Vector2(96, -155)
	weapon_offhand_sprite.rotation_degrees = 15.0
	weapon_offhand_sprite.visible = false
	rig_root.add_child(weapon_offhand_sprite)

	# Bronze Shield (H04) at Z=31 on l_arm_fore
	shield_sprite = Sprite2D.new()
	shield_sprite.name = "BronzeShield"
	shield_sprite.z_index = 31
	shield_sprite.position = Vector2(92, -205)
	shield_sprite.visible = false
	rig_root.add_child(shield_sprite)

	# Slash VFX (Gate 2A locked opacity 0.72)
	slash_vfx_sprite = Sprite2D.new()
	slash_vfx_sprite.name = "SlashVFX"
	slash_vfx_sprite.z_index = 40
	slash_vfx_sprite.position = Vector2(210, -210)
	slash_vfx_sprite.modulate = Color(1.0, 0.95, 0.8, 0.72)
	slash_vfx_sprite.visible = false
	rig_root.add_child(slash_vfx_sprite)


func _process(delta: float) -> void:
	_anim_time += delta
	if _attack_timer > 0.0:
		_attack_timer = maxf(_attack_timer - delta, 0.0)
		if _attack_timer <= 0.0:
			if slash_vfx_sprite:
				slash_vfx_sprite.visible = false
			set_head_mood("head_idle")

	# Procedural breathing, headband flow, walk cycle, and weapon swing
	var bob := sin(_anim_time * (11.0 if _is_moving else 3.2)) * (9.0 if _is_moving else 3.5)
	if parts_nodes.has("torso"):
		parts_nodes["torso"].position.y = -245.0 + bob
	if parts_nodes.has("head_idle"):
		parts_nodes["head_idle"].position.y = -365.0 + bob * 1.15
	if parts_nodes.has("headband_tails"):
		parts_nodes["headband_tails"].position.y = -370.0 + bob
		parts_nodes["headband_tails"].rotation_degrees = sin(_anim_time * 7.5) * 9.0

	var leg_swing := sin(_anim_time * 12.0) * 18.0 if _is_moving else 0.0
	if parts_nodes.has("l_thigh"):
		parts_nodes["l_thigh"].rotation_degrees = leg_swing
	if parts_nodes.has("r_thigh"):
		parts_nodes["r_thigh"].rotation_degrees = -leg_swing

	# Weapon swing animation
	if weapon_main_sprite:
		if _attack_timer > 0.0:
			var t := 1.0 - (_attack_timer / 0.24)
			var swing_deg := lerpf(-75.0, 68.0, clampf(t, 0.0, 1.0))
			weapon_main_sprite.rotation_degrees = swing_deg
			if weapon_offhand_sprite and weapon_offhand_sprite.visible:
				weapon_offhand_sprite.rotation_degrees = -swing_deg * 0.85
		else:
			weapon_main_sprite.rotation_degrees = -22.0 + sin(_anim_time * 3.0) * 3.0
			if weapon_offhand_sprite and weapon_offhand_sprite.visible:
				weapon_offhand_sprite.rotation_degrees = 18.0 - sin(_anim_time * 3.0) * 3.0

	if shield_sprite and shield_sprite.visible:
		shield_sprite.position.x = 128.0 if _is_guarding else 92.0
		shield_sprite.scale = Vector2(0.75, 0.75) if _is_guarding else Vector2(0.65, 0.65)

	_enforce_no_flipy_sak_yant_lock()


func set_moving(moving: bool) -> void:
	_is_moving = moving


func set_guarding(guarding: bool) -> void:
	_is_guarding = guarding


func set_head_mood(mood_key: String) -> void:
	_head_mood = mood_key
	var parts_def: Dictionary = _atlas_data.get("parts", {})
	if parts_nodes.has("head_idle") and parts_def.has(mood_key):
		var r: Array = parts_def[mood_key]["rect"]
		parts_nodes["head_idle"].region_rect = Rect2(r[0], r[1], r[2], r[3])


func trigger_attack_visual(combo_step: int) -> void:
	_attack_combo = combo_step
	_attack_timer = 0.24
	set_head_mood("head_shout")
	if slash_vfx_sprite:
		slash_vfx_sprite.visible = true
		slash_vfx_sprite.modulate.a = 0.72
		if current_weapon_class == "GREATSWORD" and ResourceLoader.exists("res://assets/hero/VFX_04_Greatsword_Smear2.png"):
			slash_vfx_sprite.texture = load("res://assets/hero/VFX_04_Greatsword_Smear2.png")
			slash_vfx_sprite.region_enabled = true
			slash_vfx_sprite.region_rect = Rect2(20, 30, 565, 580) if combo_step % 2 == 1 else Rect2(650, 100, 615, 405)
			slash_vfx_sprite.scale = Vector2(0.85, 0.85)
		elif (current_weapon_class == "TWINSWORDS" or current_weapon_class == "SWORD_SHIELD") and ResourceLoader.exists("res://assets/hero/VFX_05_ShieldGuard_and_TwinFlurry.png"):
			slash_vfx_sprite.texture = load("res://assets/hero/VFX_05_ShieldGuard_and_TwinFlurry.png")
			slash_vfx_sprite.region_enabled = false
			slash_vfx_sprite.scale = Vector2(0.45, 0.45)
		elif ResourceLoader.exists("res://assets/hero/VFX_01_Slash3.png"):
			slash_vfx_sprite.texture = load("res://assets/hero/VFX_01_Slash3.png")
			slash_vfx_sprite.region_enabled = false
			slash_vfx_sprite.scale = Vector2(0.42, 0.42)


func _enforce_no_flipy_sak_yant_lock() -> void:
	if upper_arm_right:
		upper_arm_right.flip_v = false


func set_facing(dir: int) -> void:
	var clamped := 1 if dir >= 0 else -1
	if clamped == facing_dir:
		return
	facing_dir = clamped
	if rig_root:
		rig_root.scale.x = absf(rig_root.scale.x) * float(facing_dir)
	_enforce_no_flipy_sak_yant_lock()


func apply_loadout_from_bridge(bridge: Node) -> bool:
	if bridge.combat_swap_locked:
		return false
	var tier := str(bridge.outfit_data.get("careerOutfitId", "TRAINEE"))
	var w_class := str(bridge.weapon_data.get("weaponClass", "DAAB"))
	var plus_lvl := int(bridge.weapon_data.get("plusLevel", 0))
	var elem := str(bridge.element_card.get("element", "none"))
	set_armor_tier(tier)
	set_weapon_class(w_class)
	set_weapon_plus_fx(plus_lvl)
	set_element_card_fx(elem)
	_enforce_no_flipy_sak_yant_lock()
	return true


func set_armor_tier(tier_id: String) -> void:
	var valid_tier := tier_id if ARMOR_TIER_TEXTURES.has(tier_id) else "TRAINEE"
	current_armor_tier = valid_tier
	var tex_path: String = ARMOR_TIER_TEXTURES[valid_tier]
	if rig_root and ResourceLoader.exists(tex_path):
		var sheet_tex: Texture2D = load(tex_path)
		for child in rig_root.get_children():
			if child is Sprite2D and child.is_in_group("hero_rig22_part"):
				child.texture = sheet_tex
	_enforce_no_flipy_sak_yant_lock()
	armor_tier_changed.emit(valid_tier)


func set_weapon_class(weapon_class: String) -> void:
	var valid_class := weapon_class if WEAPON_CLASS_CONFIG.has(weapon_class) else "DAAB"
	current_weapon_class = valid_class
	var cfg: Dictionary = WEAPON_CLASS_CONFIG[valid_class]
	var sc := float(cfg.get("scale", 0.14)) / 0.21

	if weapon_main_sprite and ResourceLoader.exists(cfg["sheet"]):
		weapon_main_sprite.texture = load(cfg["sheet"])
		weapon_main_sprite.region_enabled = true
		weapon_main_sprite.region_rect = cfg["region"]
		weapon_main_sprite.scale = Vector2(sc, sc)
	if weapon_offhand_sprite:
		weapon_offhand_sprite.visible = bool(cfg["has_offhand_weapon"])
		if weapon_offhand_sprite.visible and ResourceLoader.exists(cfg["sheet"]):
			weapon_offhand_sprite.texture = load(cfg["sheet"])
			weapon_offhand_sprite.region_enabled = true
			weapon_offhand_sprite.region_rect = cfg["region"]
			weapon_offhand_sprite.scale = Vector2(sc * 0.9, sc * 0.9)
	if shield_sprite:
		shield_sprite.visible = bool(cfg["has_shield"])
		if shield_sprite.visible and cfg.has("shield_sheet") and ResourceLoader.exists(cfg["shield_sheet"]):
			shield_sprite.texture = load(cfg["shield_sheet"])
			shield_sprite.region_enabled = true
			shield_sprite.region_rect = cfg["shield_region"]
			shield_sprite.scale = Vector2(0.65, 0.65)

	weapon_class_changed.emit(valid_class)


func set_weapon_plus_fx(plus_level: int) -> void:
	current_plus_level = clampi(plus_level, 0, 10)
	if weapon_main_sprite:
		var glow := 1.0 + 0.05 * float(current_plus_level)
		weapon_main_sprite.modulate = Color(glow, glow, 1.0, 1.0)


func set_element_card_fx(element_id: String) -> void:
	current_element = element_id if ELEMENT_TINT_COLORS.has(element_id) else "none"


func get_active_weapon_profile() -> Dictionary:
	return WEAPON_CLASS_CONFIG.get(current_weapon_class, WEAPON_CLASS_CONFIG["DAAB"])


func trigger_ultimate_eye_cutin(ult_id: String = "SK_FIRE_TIGER") -> void:
	set_head_mood("head_shout")
	ultimate_eye_cutin_triggered.emit(ULT_CUTIN_DURATION_SEC, ult_id)
