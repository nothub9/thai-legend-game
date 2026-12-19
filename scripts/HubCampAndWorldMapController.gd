# HubCampAndWorldMapController.gd — Camp/Market Hub & UI_15 World Map (Godot 4.x)
extends Node
class_name HubCampAndWorldMapController

signal hub_location_changed(location_id: String)
signal world_map_toggled(is_open: bool)
signal stage_launch_requested(stage_id: String, difficulty_id: String)
signal hub_toast_message(message_th: String)

const HUB_CAMERA_ZOOM := 1.22
const EDGE_NPC_SAFE_INSET_PX := 45.0

const ELEMENT_LABELS_TH := {
	"none": "ไร้ธาตุ",
	"earth": "ธาตุดิน",
	"water": "ธาตุน้ำ",
	"wind": "ธาตุลม",
	"fire": "ธาตุไฟ",
	"thunder": "ธาตุสายฟ้า",
	"light": "ธาตุแสง",
	"dark": "ธาตุมืด"
}

const WORLD_MAP_NODES := {
	"EP1_1_1": {
		"title_th": "บทที่ 1-1 : เงามืดแห่งป่าศิลา",
		"unlocked": true,
		"status_th": "พร้อมออกศึก"
	},
	"EP2_2_1": {
		"title_th": "บทที่ 2-1 : เพลิงสมรภูมิด่านเจดีย์ร้าง",
		"unlocked": false,
		"status_th": "เร็วๆ นี้"
	},
	"EP3_3_1": {
		"title_th": "บทที่ 3-1 : ศึกประจันบานป้อมปราการทมิฬ",
		"unlocked": false,
		"status_th": "เร็วๆ นี้"
	}
}

@export var bridge: Node
@export var hero_rig: Node
@export var audio: Node
@export var wave_banner_node: CanvasItem
@export var pc_key_hint_nodes: Array[CanvasItem] = []

var current_hub_location: String = "MILITARY_CAMP"
var world_map_open: bool = false


func enter_hub(location_id: String = "MILITARY_CAMP") -> void:
	current_hub_location = location_id
	if wave_banner_node:
		wave_banner_node.visible = false
	for hint in pc_key_hint_nodes:
		if hint:
			hint.visible = false
	if bridge and bridge.has_method("set_combat_swap_locked"):
		bridge.set_combat_swap_locked(false)
	hub_location_changed.emit(current_hub_location)


func apply_safe_npc_edge_inset(npc_node: Node2D, base_x: float, is_left_edge: bool) -> void:
	if npc_node == null:
		return
	npc_node.position.x = base_x + EDGE_NPC_SAFE_INSET_PX if is_left_edge else base_x - EDGE_NPC_SAFE_INSET_PX


func get_element_label_th(element_id: String) -> String:
	return str(ELEMENT_LABELS_TH.get(element_id.to_lower(), ELEMENT_LABELS_TH["none"]))


func select_weapon_in_hub(weapon_class: String) -> bool:
	if bridge and bridge.combat_swap_locked:
		hub_toast_message.emit("ไม่สามารถสลับอาวุธระหว่างการต่อสู้ได้")
		return false
	if hero_rig and hero_rig.has_method("set_weapon_class"):
		hero_rig.set_weapon_class(weapon_class)
	if audio and audio.has_method("play_sfx"):
		audio.play_sfx("sfx_armor_equip_clink.wav")
	return true


func select_armor_in_hub(tier_id: String) -> bool:
	if bridge and bridge.combat_swap_locked:
		hub_toast_message.emit("ไม่สามารถสลับชุดเกราะระหว่างการต่อสู้ได้")
		return false
	if hero_rig and hero_rig.has_method("set_armor_tier"):
		hero_rig.set_armor_tier(tier_id)
	if audio and audio.has_method("play_sfx"):
		audio.play_sfx("sfx_armor_equip_clink.wav")
	return true


func set_world_map_open(open_state: bool) -> void:
	world_map_open = open_state
	world_map_toggled.emit(world_map_open)


func select_world_map_stage(stage_id: String, difficulty_id: String = "NORMAL") -> bool:
	if not WORLD_MAP_NODES.has(stage_id):
		return false
	var info: Dictionary = WORLD_MAP_NODES[stage_id]
	if not bool(info["unlocked"]):
		hub_toast_message.emit("%s — %s" % [str(info["title_th"]), str(info["status_th"])])
		return false
	set_world_map_open(false)
	stage_launch_requested.emit(stage_id, difficulty_id)
	return true
