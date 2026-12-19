# ThaiLegendBridge.gd — Autoload Singleton (Godot 4.3)
# Implements DEV04 Gameplay Bridge Contract v1.1 (12-point protocol)
# Strict Authority Boundary: Central DEV (CORE08) owns currency, net stats, potions, and rewards.
# Verified 1:1 against DEV04_02_Camp_Host_Sandbox.html & DEV04_03_Data_Schema_and_IDs.json.
extends Node
class_name ThaiLegendBridgeSingleton

signal outbound_event(event: Dictionary)
signal bridge_initialized(payload: Dictionary)
signal hero_data_synced(payload: Dictionary)
signal return_to_camp_confirmed(payload: Dictionary)
signal combat_swap_lock_changed(is_locked: bool)
signal qa_command_received(cmd: String, args: Dictionary)

const BRIDGE_VERSION := "1.1.0"
const BUILD_VERSION := "v07_FINAL_RC"
const STAGE_ID := "EP1_1_1"
const STANDALONE_SAVE_PATH := "user://thai_legend_standalone_v06.json"

var connected_to_camp: bool = false
var auto_start: bool = false
var stage_mode: String = "full"
var run_session_id: String = "STANDALONE_LOCAL_RUN"
var difficulty: String = "NORMAL"

# Combat Swap Lock: prevents switching weapon/outfit/skills while in active combat
var combat_swap_locked: bool = false

# Authoritative state injected 1:1 from Central DEV (never recalculated locally)
var hero_info: Dictionary = {
	"id": "H01",
	"name": "นักรบสยาม",
	"level": 1,
	"exp": 0,
	"careerTier": "TRAINEE"
}
var net_stats: Dictionary = {
	"hp": 420,
	"maxHp": 420,
	"sp": 120,
	"maxSp": 120,
	"ex": 0,
	"maxEx": 100,
	"atk": 95,
	"def": 18,
	"statPoints": 0
}
var weapon_data: Dictionary = {
	"id": "WEP_H01_TRAINEE",
	"weaponClass": "DAAB",
	"baseAtk": 60,
	"rarity": "COMMON",
	"plusLevel": 0,
	"imageUrl": ""
}
var outfit_data: Dictionary = {
	"careerOutfitId": "TRAINEE",
	"fashionOverrideId": ""
}
var element_card: Dictionary = {"element": "none"}
var amulets: Array = []
var skills_data: Dictionary = {
	"subSkill": {"id": "SK_EARTH_SLAM", "spCost": 35, "dmgMult": 1.9},
	"ultSkill": {"id": "SK_FIRE_TIGER", "exCost": 100, "dmgMult": 3.4}
}
var inventory: Dictionary = {
	"potions": 3,
	"manaElixirs": 1
}

# Anti-duplication ledger (persisted across checkpoint respawns)
var cleared_refs: Dictionary = {}
var event_log: Array[Dictionary] = []
var _event_seq: int = 0
var _js_message_callback: Variant = null
var _js_qa_callback: Variant = null
var last_outcome: String = ""
var _run_active: bool = false
var _return_pending: bool = false
var _completed_runs: Dictionary = {}


func _ready() -> void:
	_load_standalone_profile()
	if OS.has_feature("web"):
		_install_web_js_bridge()
	call_deferred("_emit_initial_ready")


func _emit_initial_ready() -> void:
	emit_bridge_event("BRIDGE_READY", {
		"buildVersion": BUILD_VERSION,
		"bridgeVersion": BRIDGE_VERSION,
		"stageId": STAGE_ID,
		"heroId": str(hero_info.get("id", "H01")),
		"engine": "GODOT_4.3",
		"supportedWeaponClasses": ["DAAB", "TWINSWORDS", "GREATSWORD", "SWORD_SHIELD"]
	})


func _install_web_js_bridge() -> void:
	if not Engine.has_singleton("JavaScriptBridge"):
		return
	var js = JavaScriptBridge
	_js_message_callback = js.create_callback(_on_web_message)
	_js_qa_callback = js.create_callback(_on_web_qa_command)
	var window = js.get_interface("window")
	if window == null:
		return
	window._godotThaiLegendReceive = _js_message_callback
	window._godotThaiLegendQA = _js_qa_callback
	js.eval("""
		(function() {
			if (window._thaiLegendBridgeInstalled) return;
			window._thaiLegendBridgeInstalled = true;
			window._thaiLegendLastEvents = [];
			window.ThaiLegendBridge = {
				dispatch: function(action, payload) {
					if (window._godotThaiLegendReceive) {
						window._godotThaiLegendReceive(JSON.stringify({
							target: "THAI_LEGEND_GAME",
							action: action,
							payload: payload || {}
						}));
					}
				}
			};
			window.ThaiLegendQA = {
				run: function(cmd, args) {
					if (window._godotThaiLegendQA) {
						window._godotThaiLegendQA(JSON.stringify({ cmd: cmd, args: args || {} }));
					}
				}
			};
			window.addEventListener("message", function(ev) {
				var d = ev && ev.data;
				if (ev.source !== window.parent || !d || d.target !== "THAI_LEGEND_GAME") return;
				if (window._godotThaiLegendReceive) {
					window._godotThaiLegendReceive(JSON.stringify(d));
				}
			});
		})();
	""")


func _on_web_message(args: Array) -> void:
	if args.is_empty():
		return
	var parsed = JSON.parse_string(str(args[0]))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	handle_inbound_action(str(parsed.get("action", "")), parsed.get("payload", {}))


func _on_web_qa_command(args: Array) -> void:
	if connected_to_camp or args.is_empty():
		return
	var parsed = JSON.parse_string(str(args[0]))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	qa_command_received.emit(str(parsed.get("cmd", "")), parsed.get("args", {}))


func handle_inbound_action(action: String, payload: Dictionary) -> void:
	match action:
		"PING_BRIDGE":
			emit_bridge_event("BRIDGE_READY", {
				"buildVersion": BUILD_VERSION,
				"bridgeVersion": BRIDGE_VERSION,
				"stageId": STAGE_ID,
				"heroId": str(hero_info.get("id", "H01")),
				"connectedToCamp": connected_to_camp
			})
		"INIT_STAGE_RUN":
			var next_id: String = str(payload.get("runSessionId", ""))
			if combat_swap_locked or _run_active or _return_pending or next_id.is_empty() or _completed_runs.has(next_id):
				return
			_apply_authoritative_payload(payload, true)
			_run_active = true
			emit_bridge_event("STAGE_START", {
				"stageId": STAGE_ID,
				"runSessionId": run_session_id,
				"difficulty": difficulty,
				"connectedToCamp": connected_to_camp,
				"mode": stage_mode,
				"potions": int(inventory.get("potions", 0)),
				"manaElixirs": int(inventory.get("manaElixirs", 0))
			})
			bridge_initialized.emit(payload)
		"SYNC_HERO_DATA":
			if combat_swap_locked:
				push_warning("[ThaiLegendBridge] Blocked SYNC_HERO_DATA equipment swap during Combat Swap Lock.")
				return
			if _return_pending:
				return
			if _run_active:
				if payload.has("hero") and str(payload.hero.get("id","")) != str(hero_info.get("id","")):
					return
				if payload.has("inventory") and (int(payload.inventory.get("potions",0)) > int(inventory.get("potions",0)) or int(payload.inventory.get("manaElixirs",0)) > int(inventory.get("manaElixirs",0))):
					return
			_apply_authoritative_payload(payload, false)
			hero_data_synced.emit(payload)
		"CONFIRM_RETURN_TO_CAMP":
			# Host must confirm only after durable commit. This checks identity and receipt presence,
			# not remote authenticity; this local bridge is not an online trust boundary.
			if not _return_pending or str(payload.get("runSessionId","")) != run_session_id or not payload.get("receipt",{}) is Dictionary or payload.get("receipt",{}).is_empty():
				return
			_completed_runs[run_session_id] = true
			_return_pending = false
			_run_active = false
			set_combat_swap_locked(false)
			return_to_camp_confirmed.emit(payload)


func _apply_authoritative_payload(payload: Dictionary, is_init: bool) -> void:
	if is_init:
		_event_seq = 0
		last_outcome = ""
		_return_pending = false
		connected_to_camp = bool(payload.get("connectedToCamp", false))
		auto_start = bool(payload.get("autoStart", false))
		stage_mode = str(payload.get("stageMode", "full"))
		run_session_id = str(payload.get("runSessionId", run_session_id))
		difficulty = str(payload.get("difficulty", "NORMAL"))
		cleared_refs.clear()
		for r in payload.get("clearedRefs", []):
			cleared_refs[str(r)] = true

	if payload.has("hero"):
		hero_info = payload["hero"].duplicate(true)
	if payload.has("stats"):
		# Strict 1:1 net stats from Central DEV — never add weapon/amulet bonuses locally
		net_stats = payload["stats"].duplicate(true)
	if payload.has("weapon"):
		weapon_data = payload["weapon"].duplicate(true)
	if payload.has("outfit"):
		outfit_data = payload["outfit"].duplicate(true)
	if payload.has("elementCard"):
		element_card = payload["elementCard"].duplicate(true)
	if payload.has("amulets"):
		amulets = payload["amulets"].duplicate(true)
	if payload.has("skills"):
		skills_data = payload["skills"].duplicate(true)
	if payload.has("inventory"):
		inventory = payload["inventory"].duplicate(true)


func set_combat_swap_locked(locked: bool) -> void:
	if combat_swap_locked == locked:
		return
	combat_swap_locked = locked
	combat_swap_lock_changed.emit(locked)


func is_ref_cleared(ref_key: String) -> bool:
	return cleared_refs.has(ref_key)


func mark_ref_cleared(ref_key: String) -> bool:
	if ref_key.is_empty() or cleared_refs.has(ref_key):
		return false
	cleared_refs[ref_key] = true
	return true


func get_cleared_refs_array() -> Array:
	return cleared_refs.keys()


# --- Atomic Save for Standalone Mode Only (never competes with CORE08 when connectedToCamp=true) ---

func save_standalone_profile() -> void:
	if connected_to_camp:
		return
	var tmp_path := STANDALONE_SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return
	var data := {
		"version": BUILD_VERSION,
		"weaponClass": weapon_data.get("weaponClass", "DAAB"),
		"careerOutfitId": outfit_data.get("careerOutfitId", "TRAINEE"),
		"clearedRefs": get_cleared_refs_array()
	}
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(STANDALONE_SAVE_PATH))


func _load_standalone_profile() -> void:
	if not FileAccess.file_exists(STANDALONE_SAVE_PATH):
		return
	var f := FileAccess.open(STANDALONE_SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		weapon_data["weaponClass"] = str(parsed.get("weaponClass", "DAAB"))
		outfit_data["careerOutfitId"] = str(parsed.get("careerOutfitId", "TRAINEE"))


# --- 12-Point Outbound Event Helpers ---

func report_item_used(item_id: String) -> bool:
	if item_id not in ["POTION_HP","ELIXIR_SP"] or _return_pending:
		return false
	var key := "potions" if item_id == "POTION_HP" else "manaElixirs"
	var current_count := int(inventory.get(key, 0))
	if current_count <= 0:
		return false
	inventory[key] = current_count - 1
	emit_bridge_event("ITEM_USED", {
		"itemId": item_id,
		"remaining": inventory[key]
	}, "%s_%04d" % [item_id, _event_seq + 1])
	return true


func report_enemy_killed(ref_key: String, enemy_type: String, is_boss_summon: bool = false, is_miniboss: bool = false) -> void:
	if is_boss_summon or is_miniboss:
		return
	if not mark_ref_cleared(ref_key):
		return
	emit_bridge_event("ENEMY_KILLED", {
		"refKey": ref_key,
		"enemyType": enemy_type
	}, ref_key)


func report_boss_defeated(ref_key: String, role: String) -> void:
	if not mark_ref_cleared(ref_key):
		return
	emit_bridge_event("BOSS_DEFEATED", {
		"refKey": ref_key,
		"role": role
	}, ref_key)


func report_chest_opened(ref_key: String) -> void:
	if not mark_ref_cleared(ref_key):
		return
	emit_bridge_event("CHEST_OPENED", {"refKey": ref_key}, ref_key)


func report_secret_found(ref_key: String = "EP1_SECRET_T01") -> void:
	if not mark_ref_cleared(ref_key):
		return
	emit_bridge_event("SECRET_FOUND", {"refKey": ref_key}, ref_key)


func report_hostage_rescued(ref_key: String) -> void:
	if not mark_ref_cleared(ref_key):
		return
	emit_bridge_event("HOSTAGE_RESCUED", {"refKey": ref_key}, ref_key)


func report_checkpoint_reached(ref_key: String = "EP1_CHECKPOINT_S02") -> void:
	if not mark_ref_cleared(ref_key):
		return
	emit_bridge_event("CHECKPOINT_REACHED", {
		"refKey": ref_key,
		"inventory": inventory.duplicate(true),
		"potions": int(inventory.get("potions",0)),
		"manaElixirs": int(inventory.get("manaElixirs",0)),
		"clearedRefs": get_cleared_refs_array()
	}, ref_key)


func report_checkpoint_respawn(ref_key: String = "EP1_CHECKPOINT_S02") -> void:
	if last_outcome != "DEFEAT" or _return_pending:
		return
	last_outcome = ""
	emit_bridge_event("CHECKPOINT_RESPAWN", {
		"checkpointRef": ref_key,
		"inventory": inventory.duplicate(true),
		"remainingPotions": int(inventory.get("potions",0)),
		"remainingElixirs": int(inventory.get("manaElixirs",0)),
		"clearedRefs": get_cleared_refs_array()
	}, "%s_RETRY_%04d" % [ref_key, _event_seq+1])


func report_stage_result(outcome: String, clear_time_sec: float, combo_max: int) -> void:
	if outcome not in ["VICTORY","DEFEAT","SURRENDER"] or _return_pending:
		return
	last_outcome = outcome
	emit_bridge_event("STAGE_RESULT", {
		"stageId": STAGE_ID,
		"outcome": outcome,
		"clearTimeSec": snapped(clear_time_sec, 0.01),
		"comboMax": combo_max,
		"clearedRefs": get_cleared_refs_array()
	}, "EP1_VICTORY_FINAL" if outcome == "VICTORY" else "%s_%04d" % [outcome,_event_seq+1])
	save_standalone_profile()


func request_return_to_camp(outcome: String = "") -> void:
	var final_out := outcome if not outcome.is_empty() else last_outcome
	if final_out.is_empty() or final_out != last_outcome or _return_pending:
		return
	if connected_to_camp:
		_return_pending = true
		set_combat_swap_locked(true)
	emit_bridge_event("RETURN_TO_CAMP_REQUEST", {
		"stageId": STAGE_ID,
		"outcome": final_out,
		"remainingPotions": int(inventory.get("potions",0)),
		"remainingElixirs": int(inventory.get("manaElixirs",0)),
		"clearedRefs": get_cleared_refs_array(),
		"inventory": inventory.duplicate(true)
	}, "EXIT_" + final_out)
	if not connected_to_camp:
		_run_active = false


func emit_minigame_start(minigame_id: String, run_ref: String, extra: Dictionary = {}) -> void:
	var payload := {
		"eventRefId": "%s:MINIGAME_START:%s" % [run_ref, minigame_id],
		"minigameId": minigame_id,
		"playerId": str(hero_info.get("id", "H01")),
		"refKey": run_ref
	}
	for k in extra.keys():
		payload[k] = extra[k]
	emit_bridge_event("MINIGAME_START", payload, run_ref)


func emit_minigame_result(minigame_id: String, run_ref: String, score: int, duration_sec: float, hostages_rescued: int, extra: Dictionary = {}) -> void:
	var raw := "%s|%s|%d|%.2f|%d" % [run_ref, minigame_id, score, duration_sec, hostages_rescued]
	var checksum := raw.sha256_text().substr(0, 16)
	var payload := {
		"eventRefId": "%s:MINIGAME_RESULT:%s" % [run_ref, minigame_id],
		"minigameId": minigame_id,
		"playerId": str(hero_info.get("id", "H01")),
		"score": score,
		"durationSec": snapped(duration_sec, 0.01),
		"hostagesRescued": hostages_rescued,
		"clientChecksum": checksum,
		"refKey": run_ref
	}
	for k in extra.keys():
		payload[k] = extra[k]
	emit_bridge_event("MINIGAME_RESULT", payload, run_ref)


func emit_bridge_event(event_type: String, extra: Dictionary = {}, explicit_ref_key: String = "") -> void:
	_event_seq += 1
	var ref_key: String = explicit_ref_key if not explicit_ref_key.is_empty() else str(extra.get("refKey", "%s_%04d" % [event_type, _event_seq]))
	var event_payload := {
		"type": event_type,
		"stageId": STAGE_ID,
		"runSessionId": run_session_id,
		"heroId": str(hero_info.get("id","")),
		"difficulty": difficulty,
		"refKey": ref_key,
		"eventRefId": "%s:%s:%s" % [run_session_id, event_type, ref_key],
		"timestampMs": Time.get_ticks_msec(),
		"data": extra.duplicate(true)
	}
	if not explicit_ref_key.is_empty():
		event_payload["refKey"] = explicit_ref_key
	elif extra.has("refKey"):
		event_payload["refKey"] = str(extra["refKey"])
	for k in extra.keys():
		if not event_payload.has(k):
			event_payload[k] = extra[k]

	outbound_event.emit(event_payload.duplicate(true))
	event_log.append(event_payload)
	if event_log.size() > 80:
		event_log.pop_front()

	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var msg_json := JSON.stringify({
			"source": "THAI_LEGEND_GAME",
			"event": event_payload
		})
		JavaScriptBridge.eval("window._thaiLegendLastEvents && window._thaiLegendLastEvents.push(%s); window.parent && window.parent.postMessage(%s, '*');" % [msg_json, msg_json])
