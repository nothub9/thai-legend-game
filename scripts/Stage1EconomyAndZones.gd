# Stage1EconomyAndZones.gd — EP1_1_1 4-Zone Progression & Economy Cap Manifest (Godot 4.x)
# Mirrors DEV04_03_Data_Schema_and_IDs.json v1.1.0 exactly so no entity exceeds Stage 1 caps.
extends Node
class_name Stage1EconomyAndZones

signal zone_changed(zone_id: String, zone_name_th: String)

const ZONE_BOUNDS := {
	"S01": {"name_th": "โซน 1 : ป่าศิลาอาคม", "min_x": 0.0, "max_x": 2900.0},
	"T01": {"name_th": "ถ้ำลับใต้น้ำตกศิลา", "min_x": 0.0, "max_x": 1800.0},
	"S02": {"name_th": "โซน 2 : ป้อมค่ายทมิฬ", "min_x": 2900.0, "max_x": 5680.0},
	"BOSS_ARENA": {"name_th": "โซน 3 : ลานพายุราชันย์ยักษ์ศิลา", "min_x": 5680.0, "max_x": 7400.0}
}

const DIFFICULTY_MULT := {
	"EASY": {"hp": 0.78, "dmg": 0.75},
	"NORMAL": {"hp": 1.00, "dmg": 1.00},
	"HARD": {"hp": 1.35, "dmg": 1.28}
}

const VALID_REF_KEYS := {
	"overworldRegularEnemies": [
		"EP1_ENM_S01_01", "EP1_ENM_S01_02", "EP1_ENM_S01_03", "EP1_ENM_S01_04", "EP1_ENM_S01_05",
		"EP1_ENM_S01_06", "EP1_ENM_S01_07", "EP1_ENM_S01_08", "EP1_ENM_S01_09", "EP1_ENM_S01_10",
		"EP1_ENM_S01_11", "EP1_ENM_S01_12", "EP1_ENM_S01_13", "EP1_ENM_S01_14", "EP1_ENM_S01_15",
		"EP1_ENM_S02_16", "EP1_ENM_S02_17", "EP1_ENM_S02_18", "EP1_ENM_S02_19", "EP1_ENM_S02_20",
		"EP1_ENM_S02_21", "EP1_ENM_S02_22", "EP1_ENM_S02_23", "EP1_ENM_S02_24", "EP1_ENM_S02_25",
		"EP1_ENM_S02_26", "EP1_ENM_S02_27"
	],
	"caveRegularEnemies": ["EP1_ENM_T01_01"],
	"miniBosses": ["EP1_BOSS_01_WARLORD", "EP1_BOSS_02_STONECAPTAIN"],
	"mainBoss": ["EP1_BOSS_03_STONEKING"],
	"chestsAndRelic": ["EP1_CHEST_S01_01", "EP1_CHEST_S01_02", "EP1_CHEST_S02_03", "EP1_RELIC_T01"],
	"secretZones": ["EP1_SECRET_T01"],
	"hostages": ["EP1_HOSTAGE_01", "EP1_HOSTAGE_02", "EP1_HOSTAGE_03"],
	"checkpoints": ["EP1_CHECKPOINT_S02"],
	"destructibleProps": [
		"EP1_PROP_01", "EP1_PROP_02", "EP1_PROP_03", "EP1_PROP_04", "EP1_PROP_05",
		"EP1_PROP_06", "EP1_PROP_07", "EP1_PROP_08", "EP1_PROP_09", "EP1_PROP_10",
		"EP1_PROP_11", "EP1_PROP_12", "EP1_PROP_13", "EP1_PROP_14", "EP1_PROP_15"
	]
}

var current_zone_id: String = "S01"
var _all_valid_lookup: Dictionary = {}


func _ready() -> void:
	for category in VALID_REF_KEYS.keys():
		for ref_key in VALID_REF_KEYS[category]:
			_all_valid_lookup[ref_key] = category


func is_valid_ref_key(ref_key: String) -> bool:
	return _all_valid_lookup.has(ref_key)


func get_difficulty_multipliers(difficulty_id: String) -> Dictionary:
	return DIFFICULTY_MULT.get(difficulty_id, DIFFICULTY_MULT["NORMAL"])


func update_current_zone(hero_x: float, in_cave: bool) -> String:
	var next_zone := "T01" if in_cave else (
		"BOSS_ARENA" if hero_x >= 5680.0 else (
			"S02" if hero_x >= 2900.0 else "S01"
		)
	)
	if next_zone != current_zone_id:
		current_zone_id = next_zone
		zone_changed.emit(next_zone, ZONE_BOUNDS[next_zone]["name_th"])
	return current_zone_id


func should_spawn_entity(ref_key: String, bridge: Node) -> bool:
	if not is_valid_ref_key(ref_key):
		push_warning("[Stage1EconomyAndZones] Unknown refKey rejected: %s" % ref_key)
		return false
	if bridge and bridge.has_method("is_ref_cleared") and bridge.is_ref_cleared(ref_key):
		return false
	return true
