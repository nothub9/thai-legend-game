# Stage1ZonePropsController.gd — EP1_1_1 Interactive Props, Hazards & Triggers (Godot 4.x)
extends Node
class_name Stage1ZonePropsController

signal crumbling_bridge_warning(bridge_id: String, warn_sec: float)
signal crumbling_bridge_collapsed(bridge_id: String)
signal bamboo_raft_moved(new_x: float)
signal secret_cave_entered(target_zone: String)
signal checkpoint_activated(ref_key: String, spawn_x: float)
signal enemy_hit_shock_triggered(enemy_ref_key: String, helmet_popped: bool)

const BRIDGE_COLLAPSE_WARNING_SEC := 0.85
const RAFT_MIN_X := 1580.0
const RAFT_MAX_X := 2120.0
const RAFT_SPEED_PX := 145.0
const WATERFALL_CAVE_X := 1480.0
const WATERFALL_TRIGGER_RADIUS_PX := 90.0
const CHECKPOINT_S02_X := 5380.0
const FLOOR_Y_PX := 561.0

@export var bridge: Node
@export var audio: Node
@export var zones: Node

var raft_x: float = RAFT_MIN_X
var raft_dir: int = 1
var raft_has_hero: bool = false
var _collapsing_bridges: Dictionary = {}
var _collapsed_bridges: Dictionary = {}
var _checkpoint_reached: bool = false


func trigger_crumbling_bridge(bridge_id: String) -> void:
	if _collapsed_bridges.has(bridge_id) or _collapsing_bridges.has(bridge_id):
		return
	_collapsing_bridges[bridge_id] = BRIDGE_COLLAPSE_WARNING_SEC
	if audio and audio.has_method("on_crumbling_bridge_creak"):
		audio.on_crumbling_bridge_creak()
	crumbling_bridge_warning.emit(bridge_id, BRIDGE_COLLAPSE_WARNING_SEC)


func set_hero_on_bamboo_raft(on_raft: bool) -> void:
	if on_raft and not raft_has_hero:
		if audio and audio.has_method("on_water_splash"):
			audio.on_water_splash(true)
	raft_has_hero = on_raft


func tick_props(delta: float, hero_x: float, in_cave: bool) -> void:
	for bridge_id in _collapsing_bridges.keys():
		_collapsing_bridges[bridge_id] -= delta
		if _collapsing_bridges[bridge_id] <= 0.0:
			_collapsing_bridges.erase(bridge_id)
			_collapsed_bridges[bridge_id] = true
			crumbling_bridge_collapsed.emit(bridge_id)

	if not in_cave and (raft_has_hero or raft_x > RAFT_MIN_X):
		raft_x += float(raft_dir) * RAFT_SPEED_PX * delta
		if raft_x >= RAFT_MAX_X:
			raft_x = RAFT_MAX_X
			raft_dir = -1
		elif raft_x <= RAFT_MIN_X:
			raft_x = RAFT_MIN_X
			raft_dir = 1
		bamboo_raft_moved.emit(raft_x)

	if not in_cave and not _checkpoint_reached and hero_x >= CHECKPOINT_S02_X:
		_checkpoint_reached = true
		if bridge and bridge.has_method("report_checkpoint_reached"):
			bridge.report_checkpoint_reached("EP1_CHECKPOINT_S02")
		checkpoint_activated.emit("EP1_CHECKPOINT_S02", CHECKPOINT_S02_X)


func try_enter_waterfall_secret_cave(hero_x: float, in_cave: bool) -> bool:
	if in_cave or absf(hero_x - WATERFALL_CAVE_X) > WATERFALL_TRIGGER_RADIUS_PX:
		return false
	if bridge and bridge.has_method("report_secret_found"):
		bridge.report_secret_found("EP1_SECRET_T01")
	secret_cave_entered.emit("T01")
	return true


func interact_break_prop(ref_key: String, is_clay_jar: bool, is_gunpowder: bool = false) -> bool:
	if zones and zones.has_method("should_spawn_entity") and not zones.should_spawn_entity(ref_key, bridge):
		return false
	if bridge and bridge.has_method("mark_ref_cleared"):
		if not bridge.mark_ref_cleared(ref_key):
			return false
	if audio and audio.has_method("on_prop_broken"):
		audio.on_prop_broken(is_clay_jar)
	if is_gunpowder and audio and audio.has_method("play_sfx"):
		audio.play_sfx("sfx_thunder_crack_rumble.wav", -4.0, 1.15)
	return true


func interact_open_chest_or_relic(ref_key: String) -> bool:
	if zones and zones.has_method("should_spawn_entity") and not zones.should_spawn_entity(ref_key, bridge):
		return false
	if audio and audio.has_method("on_chest_opened"):
		audio.on_chest_opened()
	if bridge and bridge.has_method("report_chest_opened"):
		bridge.report_chest_opened(ref_key)
	return true


func interact_rescue_hostage(ref_key: String) -> bool:
	if zones and zones.has_method("should_spawn_entity") and not zones.should_spawn_entity(ref_key, bridge):
		return false
	if bridge and bridge.has_method("report_hostage_rescued"):
		bridge.report_hostage_rescued(ref_key)
	return true


func trigger_human_enemy_hit_shock(enemy_ref_key: String, is_heavy_or_crit: bool) -> void:
	enemy_hit_shock_triggered.emit(enemy_ref_key, is_heavy_or_crit)
