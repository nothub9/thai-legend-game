# Stage1BossController.gd — EP1_1_1 3-Boss Combat & Phase Director (Godot 4.x)
# Implements BOSS_02 (Stone Captain - T01), BOSS_01 (Black Warlord 1v1 - S02),
# and BOSS_03 (Stone King Multi-Layer Z=20/22/25 + Phase 2 Thunderstorm - Boss Arena).
extends Node
class_name Stage1BossController

signal boss_encounter_started(boss_ref_key: String, boss_name_th: String, target_camera_zoom: float)
signal boss_phase_changed(boss_ref_key: String, phase: int)
signal boss_attack_started(boss_ref_key: String, attack_id: String, telegraph_sec: float)
signal boss_defeated_signal(boss_ref_key: String, role: String)
signal stoneking_fist_climbable_changed(is_climbable: bool)
signal sword_clash_window_opened(duration_sec: float)

const BOSS_SPECS := {
	"EP1_BOSS_02_STONECAPTAIN": {
		"name_th": "นายกองยักษ์ศิลา",
		"zone": "T01",
		"role": "MINIBOSS",
		"base_hp": 1150.0,
		"base_dmg": 34.0,
		"camera_zoom": 0.98,
		"is_stone": true
	},
	"EP1_BOSS_01_WARLORD": {
		"name_th": "ขุนศึกเกราะดำ",
		"zone": "S02",
		"role": "MINIBOSS",
		"base_hp": 1480.0,
		"base_dmg": 42.0,
		"camera_zoom": 1.54,
		"is_stone": false
	},
	"EP1_BOSS_03_STONEKING": {
		"name_th": "ราชันย์ยักษ์ศิลา",
		"zone": "BOSS_ARENA",
		"role": "MAIN_BOSS",
		"base_hp": 3200.0,
		"base_dmg": 55.0,
		"camera_zoom": 0.81,
		"is_stone": true
	}
}

const STONEKING_Z_BODY_CORE := 20
const STONEKING_Z_ARMS := 22
const STONEKING_Z_HANDS := 25

@export var bridge: Node
@export var audio: Node
@export var zones: Node

var active_boss_ref: String = ""
var active_boss_hp: float = 0.0
var active_boss_max_hp: float = 1.0
var active_boss_phase: int = 1
var active_attack_id: String = "IDLE"
var _attack_timer: float = 0.0
var _attack_index: int = 0
var _storm_lightning_timer: float = 0.0
var _fist_climbable: bool = false


func configure_stoneking_layers(body_core: CanvasItem, arms_node: CanvasItem, hands_node: CanvasItem) -> void:
	if body_core:
		body_core.z_index = STONEKING_Z_BODY_CORE
	if arms_node:
		arms_node.z_index = STONEKING_Z_ARMS
	if hands_node:
		hands_node.z_index = STONEKING_Z_HANDS


func start_boss_encounter(boss_ref_key: String, difficulty_id: String = "NORMAL") -> bool:
	if not BOSS_SPECS.has(boss_ref_key):
		return false
	if zones and zones.has_method("should_spawn_entity") and not zones.should_spawn_entity(boss_ref_key, bridge):
		return false

	var spec: Dictionary = BOSS_SPECS[boss_ref_key]
	var mult := {"hp": 1.0, "dmg": 1.0}
	if zones and zones.has_method("get_difficulty_multipliers"):
		mult = zones.get_difficulty_multipliers(difficulty_id)

	active_boss_ref = boss_ref_key
	active_boss_max_hp = float(spec["base_hp"]) * float(mult.get("hp", 1.0))
	active_boss_hp = active_boss_max_hp
	active_boss_phase = 1
	active_attack_id = "INTRO"
	_attack_timer = 1.4
	_attack_index = 0
	_fist_climbable = false

	if bridge and bridge.has_method("set_combat_swap_locked"):
		bridge.set_combat_swap_locked(true)
	if boss_ref_key == "EP1_BOSS_03_STONEKING" and audio and audio.has_method("on_boss03_roar"):
		audio.on_boss03_roar(false)

	boss_encounter_started.emit(boss_ref_key, str(spec["name_th"]), float(spec["camera_zoom"]))
	return true


func apply_damage_to_active_boss(amount: float, hit_chest_core: bool = false) -> Dictionary:
	if active_boss_ref.is_empty() or active_boss_hp <= 0.0:
		return {"applied": 0.0, "defeated": false}

	var spec: Dictionary = BOSS_SPECS[active_boss_ref]
	var final_dmg := maxf(amount, 1.0)
	if active_boss_ref == "EP1_BOSS_03_STONEKING":
		final_dmg *= 1.65 if hit_chest_core else 0.75

	active_boss_hp = maxf(active_boss_hp - final_dmg, 0.0)
	if audio and audio.has_method("on_enemy_hit"):
		audio.on_enemy_hit(bool(spec["is_stone"]))

	if active_boss_phase == 1 and active_boss_hp > 0.0 and active_boss_hp <= active_boss_max_hp * 0.5:
		_enter_phase_2()

	var defeated := active_boss_hp <= 0.0
	if defeated:
		_handle_boss_defeated()

	return {
		"applied": final_dmg,
		"hp": active_boss_hp,
		"max_hp": active_boss_max_hp,
		"phase": active_boss_phase,
		"defeated": defeated
	}


func _enter_phase_2() -> void:
	active_boss_phase = 2
	if active_boss_ref == "EP1_BOSS_03_STONEKING":
		_storm_lightning_timer = 3.5
		if audio and audio.has_method("set_boss03_phase2"):
			audio.set_boss03_phase2(true)
	boss_phase_changed.emit(active_boss_ref, 2)


func _handle_boss_defeated() -> void:
	var finished_ref := active_boss_ref
	var spec: Dictionary = BOSS_SPECS[finished_ref]
	var role := str(spec["role"])
	active_boss_ref = ""
	_set_fist_climbable(false)

	if bridge and bridge.has_method("report_boss_defeated"):
		bridge.report_boss_defeated(finished_ref, role)
	if bridge and bridge.has_method("set_combat_swap_locked"):
		bridge.set_combat_swap_locked(false)

	if finished_ref == "EP1_BOSS_03_STONEKING" and audio:
		if audio.has_method("set_boss03_phase2"):
			audio.set_boss03_phase2(false)
		if audio.has_method("on_boss03_roar"):
			audio.on_boss03_roar(true)
		if audio.has_method("on_stage_victory_fanfare"):
			audio.on_stage_victory_fanfare()

	boss_defeated_signal.emit(finished_ref, role)


func tick_boss_ai(delta: float) -> void:
	if active_boss_ref.is_empty() or active_boss_hp <= 0.0:
		return

	if active_boss_ref == "EP1_BOSS_03_STONEKING" and active_boss_phase == 2:
		_storm_lightning_timer -= delta
		if _storm_lightning_timer <= 0.0:
			_storm_lightning_timer = 5.5
			if audio and audio.has_method("on_storm_lightning"):
				audio.on_storm_lightning()

	_attack_timer -= delta
	if _attack_timer > 0.0:
		return

	_set_fist_climbable(false)
	match active_boss_ref:
		"EP1_BOSS_02_STONECAPTAIN":
			_step_stone_captain_pattern()
		"EP1_BOSS_01_WARLORD":
			_step_black_warlord_pattern()
		"EP1_BOSS_03_STONEKING":
			_step_stone_king_pattern()


func _step_stone_captain_pattern() -> void:
	var seq := ["HEAVY_CLUB_SLAM", "ROCK_SHOCKWAVE"]
	active_attack_id = seq[_attack_index % seq.size()]
	_attack_index += 1
	_attack_timer = 2.4 if active_boss_phase == 1 else 1.9
	boss_attack_started.emit(active_boss_ref, active_attack_id, 0.55)


func _step_black_warlord_pattern() -> void:
	var seq := ["GOLD_SWORD_CLASH", "RED_IAIDO_DASH", "FLAME_BLADE_COMBO"] if active_boss_phase == 2 else ["GOLD_SWORD_CLASH", "RED_IAIDO_DASH"]
	active_attack_id = seq[_attack_index % seq.size()]
	_attack_index += 1
	_attack_timer = 2.1 if active_boss_phase == 1 else 1.65
	if active_attack_id == "GOLD_SWORD_CLASH":
		sword_clash_window_opened.emit(0.45)
	boss_attack_started.emit(active_boss_ref, active_attack_id, 0.45)


func _step_stone_king_pattern() -> void:
	var seq := ["FIST_SLAM_CLIMBABLE", "PALM_SWEEP", "CLAW_STONE_PILLARS_3WAVE"]
	active_attack_id = seq[_attack_index % seq.size()]
	_attack_index += 1

	match active_attack_id:
		"FIST_SLAM_CLIMBABLE":
			_set_fist_climbable(true)
			_attack_timer = 3.2 if active_boss_phase == 1 else 2.8
			boss_attack_started.emit(active_boss_ref, active_attack_id, 0.65)
		"PALM_SWEEP":
			_attack_timer = 2.4 if active_boss_phase == 1 else 2.0
			if audio and audio.has_method("on_boss03_palm_sweep"):
				audio.on_boss03_palm_sweep()
			boss_attack_started.emit(active_boss_ref, active_attack_id, 0.50)
		"CLAW_STONE_PILLARS_3WAVE":
			_attack_timer = 2.8 if active_boss_phase == 1 else 2.3
			if audio and audio.has_method("on_boss03_earth_spikes"):
				audio.on_boss03_earth_spikes()
			boss_attack_started.emit(active_boss_ref, active_attack_id, 0.60)


func _set_fist_climbable(val: bool) -> void:
	if _fist_climbable == val:
		return
	_fist_climbable = val
	stoneking_fist_climbable_changed.emit(val)
