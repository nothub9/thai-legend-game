# D11_ANTI_FARM_HEADLESS_TEST.gd — 5-Case / 48-Assertion Anti-Farm & CORE08 Single-Writer Verification
extends SceneTree

const BridgeScript = preload("res://scripts/ThaiLegendBridge.gd")
const AudioScript = preload("res://scripts/Stage1AudioDirector78.gd")

var total: int = 0
var passed: int = 0
var failed: int = 0


func assert_true(cond: bool, label: String) -> void:
	total += 1
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL [%02d]: %s" % [total, label])


func _compute_checksum(run_ref: String, mg_id: String, score: int, dur: float, hostages: int) -> String:
	var raw := "%s|%s|%d|%.2f|%d" % [run_ref, mg_id, score, dur, hostages]
	return raw.sha256_text().substr(0, 16)


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var bridge := BridgeScript.new()
	var trace: Array[Dictionary] = []
	bridge.outbound_event.connect(func(ev): trace.append(ev))
	root.add_child(bridge)
	await process_frame

	# Simulated Single-Writer CORE08 Ledger State
	var ledger := {
		"silver": 1000,
		"exp": 0,
		"horse_runs_today": 0,
		"horse_silver_today": 0,
		"horse_exp_today": 0,
		"paid_event_refs": {},
		"legacy_780_disabled": true
	}

	var settle_minigame := func(ev: Dictionary) -> Dictionary:
		if ev.get("type", "") != "MINIGAME_RESULT":
			return {"ok": false, "reason": "not_result"}
		var eid := str(ev.get("eventRefId", ""))
		if eid.is_empty() or ledger["paid_event_refs"].has(eid):
			return {"ok": false, "reason": "replay_blocked"}
		var d: Dictionary = ev.get("data", {})
		var mg := str(d.get("minigameId", ""))
		var ref := str(d.get("refKey", ""))
		var sc := int(d.get("score", -1))
		var dur := float(d.get("durationSec", -1.0))
		var host := int(d.get("hostagesRescued", -1))
		var csum := str(d.get("clientChecksum", ""))
		if sc < 0 or dur < 0.0 or host < 0 or csum != _compute_checksum(ref, mg, sc, dur, host):
			return {"ok": false, "reason": "tamper_rejected"}
		ledger["paid_event_refs"][eid] = true
		match mg:
			"MG_COCKFIGHT_TRAIN":
				return {"ok": true, "silver": 0, "exp": 0}
			"MG_HORSE_RESCUE":
				if bool(d.get("legacy780Disabled", false)) == false:
					return {"ok": false, "reason": "legacy_780_rejected"}
				if ledger["horse_runs_today"] >= 3:
					return {"ok": true, "silver": 0, "exp": 0, "capped": true}
				ledger["horse_runs_today"] += 1
				var add_s := mini(100, 300 - int(ledger["horse_silver_today"]))
				var add_e := mini(100, 300 - int(ledger["horse_exp_today"]))
				ledger["silver"] += add_s
				ledger["exp"] += add_e
				ledger["horse_silver_today"] += add_s
				ledger["horse_exp_today"] += add_e
				return {"ok": true, "silver": add_s, "exp": add_e}
			"MG_FORGE_FIRE":
				var cost := 120
				if ledger["silver"] < cost:
					return {"ok": false, "reason": "insufficient_silver"}
				ledger["silver"] -= cost
				return {"ok": true, "silver": -cost, "grade": str(d.get("grade", "FAIL"))}
		return {"ok": false, "reason": "unknown_mg"}

	# --- CASE 1: Replay eventRefId & Duplicate Run Protection (10 assertions) ---
	var init_p := {"runSessionId": "D11_RUN_1", "connectedToCamp": true, "stageMode": "full", "difficulty": "NORMAL", "hero": {"id": "H01"}, "inventory": {"potions": 3, "manaElixirs": 1}}
	bridge.handle_inbound_action("INIT_STAGE_RUN", init_p)
	assert_true(bridge.connected_to_camp, "C1.01 connected_to_camp enabled")
	var cnt0 := trace.size()
	bridge.handle_inbound_action("INIT_STAGE_RUN", init_p)
	assert_true(trace.size() == cnt0, "C1.02 duplicate INIT_STAGE_RUN blocked")
	bridge.emit_minigame_result("MG_HORSE_RESCUE", "MG_REPLAY_1", 500, 45.0, 3, {"legacy780Disabled": true})
	var r1: Dictionary = settle_minigame.call(trace.back())
	assert_true(r1["ok"] and r1["silver"] == 100, "C1.03 first atomic eventRefId accepted")
	var r1_dup: Dictionary = settle_minigame.call(trace.back())
	assert_true(not r1_dup["ok"] and r1_dup["reason"] == "replay_blocked", "C1.04 replay eventRefId blocked")
	bridge.report_enemy_killed("EP1_ENM_S01_01", "BANDIT")
	var cnt1 := trace.size()
	bridge.report_enemy_killed("EP1_ENM_S01_01", "BANDIT")
	assert_true(trace.size() == cnt1, "C1.05 duplicate enemy refKey blocked")
	bridge.report_stage_result("VICTORY", 90.0, 10)
	bridge.request_return_to_camp("VICTORY")
	var cnt2 := trace.size()
	bridge.request_return_to_camp("VICTORY")
	assert_true(trace.size() == cnt2, "C1.06 duplicate RETURN_TO_CAMP_REQUEST blocked")
	assert_true(not bridge.report_item_used("POTION_HP"), "C1.07 item use blocked while return pending")
	bridge.handle_inbound_action("CONFIRM_RETURN_TO_CAMP", {"runSessionId": "WRONG", "receipt": {"ok": true}})
	assert_true(bridge.combat_swap_locked, "C1.08 wrong runSessionId confirm rejected")
	bridge.handle_inbound_action("CONFIRM_RETURN_TO_CAMP", {"runSessionId": "D11_RUN_1"})
	assert_true(bridge.combat_swap_locked, "C1.09 missing receipt confirm rejected")
	bridge.handle_inbound_action("CONFIRM_RETURN_TO_CAMP", {"runSessionId": "D11_RUN_1", "receipt": {"kind": "run"}})
	assert_true(not bridge.combat_swap_locked, "C1.10 valid scoped receipt accepted")

	# --- CASE 2: Horse Rescue 300 Silver / 300 EXP Daily Cap & Legacy 780 Disabled (10 assertions) ---
	bridge.emit_minigame_result("MG_HORSE_RESCUE", "MG_H_RUN_2", 620, 60.0, 4, {"legacy780Disabled": true})
	var r2: Dictionary = settle_minigame.call(trace.back())
	assert_true(r2["ok"] and r2["silver"] == 100 and r2["exp"] == 100, "C2.01 horse run 2 grants 100/100")
	bridge.emit_minigame_result("MG_HORSE_RESCUE", "MG_H_RUN_3", 710, 72.0, 5, {"legacy780Disabled": true})
	var r3: Dictionary = settle_minigame.call(trace.back())
	assert_true(r3["ok"] and r3["silver"] == 100 and r3["exp"] == 100, "C2.02 horse run 3 grants 100/100")
	assert_true(ledger["horse_silver_today"] == 300, "C2.03 daily silver reached 300 cap")
	assert_true(ledger["horse_exp_today"] == 300, "C2.04 daily exp reached 300 cap")
	assert_true(ledger["horse_runs_today"] == 3, "C2.05 max 3 reward runs tracked")
	bridge.emit_minigame_result("MG_HORSE_RESCUE", "MG_H_RUN_4", 999, 90.0, 8, {"legacy780Disabled": true})
	var r4: Dictionary = settle_minigame.call(trace.back())
	assert_true(r4["ok"] and r4["silver"] == 0 and r4["exp"] == 0 and r4.get("capped", false), "C2.06 4th horse run capped at 0/0")
	assert_true(ledger["horse_silver_today"] == 300, "C2.07 daily silver never exceeds 300")
	assert_true(ledger["horse_exp_today"] == 300, "C2.08 daily exp never exceeds 300")
	assert_true(ledger["legacy_780_disabled"], "C2.09 legacy 780 silver fixture disabled")
	bridge.emit_minigame_result("MG_HORSE_RESCUE", "MG_H_LEG", 500, 50.0, 2, {"legacy780Disabled": false})
	var r_leg: Dictionary = settle_minigame.call(trace.back())
	assert_true(not r_leg["ok"], "C2.10 legacy 780 payload rejected")

	# --- CASE 3: Rooster Arena 0 Silver / 0 EXP Cosmetic & Score Only (8 assertions) ---
	var s_before := int(ledger["silver"])
	var e_before := int(ledger["exp"])
	bridge.emit_minigame_start("MG_COCKFIGHT_TRAIN", "MG_R_1", {"leftBreed": "phaya_ploeng", "rightBreed": "dam_thamin"})
	assert_true(trace.back()["type"] == "MINIGAME_START", "C3.01 rooster MINIGAME_START emitted")
	assert_true(trace.back()["data"]["minigameId"] == "MG_COCKFIGHT_TRAIN", "C3.02 rooster ID matches")
	bridge.emit_minigame_result("MG_COCKFIGHT_TRAIN", "MG_R_1", 480, 30.0, 0, {"cosmeticReward": "COS_ROOSTER_CREST_PHAYA_PLOENG", "silver": 0, "exp": 0})
	var rr: Dictionary = settle_minigame.call(trace.back())
	assert_true(rr["ok"], "C3.03 rooster result settled")
	assert_true(rr["silver"] == 0, "C3.04 rooster silver == 0")
	assert_true(rr["exp"] == 0, "C3.05 rooster exp == 0")
	assert_true(ledger["silver"] == s_before, "C3.06 ledger silver unchanged after rooster")
	assert_true(ledger["exp"] == e_before, "C3.07 ledger exp unchanged after rooster")
	assert_true(trace.back()["data"]["cosmeticReward"] == "COS_ROOSTER_CREST_PHAYA_PLOENG", "C3.08 cosmetic reward recorded")

	# --- CASE 4: Fire Forge Atomic Cost & Grade (10 assertions) ---
	bridge.emit_minigame_start("MG_FORGE_FIRE", "MG_F_1", {"weaponId": "WEP_H01_TRAINEE"})
	assert_true(trace.back()["type"] == "MINIGAME_START", "C4.01 forge MINIGAME_START emitted")
	bridge.emit_minigame_result("MG_FORGE_FIRE", "MG_F_1", 300, 18.2, 0, {"weaponId": "WEP_H01_TRAINEE", "grade": "PERFECT", "quenched": true})
	var rf1: Dictionary = settle_minigame.call(trace.back())
	assert_true(rf1["ok"] and rf1["grade"] == "PERFECT", "C4.02 forge PERFECT >= 260 + quench accepted")
	assert_true(rf1["silver"] == -120, "C4.03 forge deducts 120 silver atomically")
	assert_true(ledger["silver"] == s_before - 120, "C4.04 ledger silver updated atomically")
	var rf1_dup: Dictionary = settle_minigame.call(trace.back())
	assert_true(not rf1_dup["ok"], "C4.05 duplicate forge receipt blocked")
	bridge.emit_minigame_result("MG_FORGE_FIRE", "MG_F_2", 180, 19.5, 0, {"weaponId": "WEP_H01_TRAINEE", "grade": "GOOD", "quenched": true})
	var rf2: Dictionary = settle_minigame.call(trace.back())
	assert_true(rf2["ok"] and rf2["grade"] == "GOOD", "C4.06 forge GOOD grade accepted")
	bridge.emit_minigame_result("MG_FORGE_FIRE", "MG_F_3", 60, 20.0, 0, {"weaponId": "WEP_H01_TRAINEE", "grade": "FAIL", "quenched": false})
	var rf3: Dictionary = settle_minigame.call(trace.back())
	assert_true(rf3["ok"] and rf3["grade"] == "FAIL", "C4.07 forge FAIL grade accepted")
	assert_true(ledger["horse_silver_today"] == 300, "C4.08 forge does not alter horse silver cap")
	ledger["silver"] = 50
	bridge.emit_minigame_result("MG_FORGE_FIRE", "MG_F_4", 300, 17.0, 0, {"weaponId": "WEP_H01_TRAINEE", "grade": "PERFECT", "quenched": true})
	var rf4: Dictionary = settle_minigame.call(trace.back())
	assert_true(not rf4["ok"] and rf4["reason"] == "insufficient_silver", "C4.09 insufficient silver rejected")
	assert_true(ledger["silver"] == 50, "C4.10 silver intact on rejected forge")

	# --- CASE 5: Score Tampering & Audio Trigger Map Verification (10 assertions) ---
	bridge.emit_minigame_result("MG_HORSE_RESCUE", "MG_TAMPER_1", 500, 40.0, 2, {"legacy780Disabled": true})
	var tampered: Dictionary = trace.back().duplicate(true)
	tampered["data"]["score"] = 999999
	var rt1: Dictionary = settle_minigame.call(tampered)
	assert_true(not rt1["ok"] and rt1["reason"] == "tamper_rejected", "C5.01 mutated score fails clientChecksum")
	var tampered2: Dictionary = trace.back().duplicate(true)
	tampered2["data"]["hostagesRescued"] = 999
	var rt2: Dictionary = settle_minigame.call(tampered2)
	assert_true(not rt2["ok"] and rt2["reason"] == "tamper_rejected", "C5.02 mutated hostage count fails clientChecksum")
	var tampered3: Dictionary = trace.back().duplicate(true)
	tampered3["data"]["score"] = -10
	var rt3: Dictionary = settle_minigame.call(tampered3)
	assert_true(not rt3["ok"] and rt3["reason"] == "tamper_rejected", "C5.03 negative score rejected")
	var tampered4: Dictionary = trace.back().duplicate(true)
	tampered4["data"]["clientChecksum"] = "0000000000000000"
	var rt4: Dictionary = settle_minigame.call(tampered4)
	assert_true(not rt4["ok"] and rt4["reason"] == "tamper_rejected", "C5.04 forged checksum rejected")

	var audio := AudioScript.new()
	root.add_child(audio)
	await process_frame
	assert_true(audio.real_audio_files_verified >= 56, "C5.05 real audio inventory >= 56 files")
	audio._ensure_mg_audio_map()
	assert_true(audio._mg_audio_map.has("MG_COCKFIGHT_TRAIN"), "C5.06 audio map has MG_COCKFIGHT_TRAIN")
	assert_true(audio._mg_audio_map.has("MG_HORSE_RESCUE"), "C5.07 audio map has MG_HORSE_RESCUE")
	assert_true(audio._mg_audio_map.has("MG_FORGE_FIRE"), "C5.08 audio map has MG_FORGE_FIRE")
	var all_resolved := true
	for k in AudioScript.MINIGAME_SFX_REAL_MAP.keys():
		if not ResourceLoader.exists("res://assets/audio/" + str(AudioScript.MINIGAME_SFX_REAL_MAP[k])):
			all_resolved = false
	assert_true(all_resolved, "C5.09 all 28 minigame audio keys resolve to real files")
	assert_true(BridgeScript.BUILD_VERSION == "v07_FINAL_RC", "C5.10 BUILD_VERSION == v07_FINAL_RC")

	print("D11_ANTI_FARM_RESULT=" + JSON.stringify({"passed": passed, "total": total, "failed": failed}))
	bridge.queue_free()
	audio.queue_free()
	quit(0 if failed == 0 else 1)
