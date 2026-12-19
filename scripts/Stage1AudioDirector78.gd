# Stage1AudioDirector78.gd — Real Audio Controller (Godot 4.3)
# Zero placeholder synth audio. Binds all real audio files from res://assets/audio/
# (EP1 base + 19 trigger-map + Phase 2A + Phase 2B + VO + BGM).
extends Node
class_name Stage1AudioDirector78

const AUDIO_ROOT := "res://assets/audio/"

const WATERFALL_CENTER_X := 1620.0
const WATERFALL_RADIUS_PX := 580.0
const WAR_BANNER_XS := [980.0, 2955.0, 4795.0, 5645.0]
const WAR_BANNER_RADIUS_PX := 320.0
const S01_END_X := 2900.0
const BOSS03_ARENA_START_X := 5680.0

const BOSS03_PALM_SLICE := Vector2(0.00, 0.82)
const BOSS03_SPIKE_SLICE := Vector2(0.75, 1.70)

var _stream_cache: Dictionary = {}
var _amb_players: Dictionary = {}
var _bgm_player: AudioStreamPlayer
var _vo_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _ladder_step_cooldown: float = 0.0
var _current_bgm: String = ""
var _boss03_phase2: bool = false
var real_audio_files_verified: int = 0


func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = "BGM"
	_bgm_player.volume_db = -6.0
	add_child(_bgm_player)

	_vo_player = AudioStreamPlayer.new()
	_vo_player.bus = "SFX"
	_vo_player.volume_db = 0.0
	add_child(_vo_player)

	for i in range(16):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_pool.append(p)

	for amb_file in [
		"amb_s01_forest_wind_leaves.ogg",
		"amb_s01_river_waterfall.ogg",
		"amb_t01_cave_echo_drips.ogg",
		"amb_boss_storm_rain.ogg",
		"sfx_torch_fire_crackle.wav"
	]:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX" if amb_file.begins_with("sfx_") else "BGM"
		p.volume_db = -80.0
		add_child(p)
		_amb_players[amb_file] = p

	_scan_real_audio_inventory()


func _scan_real_audio_inventory() -> void:
	var dir := DirAccess.open(AUDIO_ROOT)
	if dir == null:
		return
	var count := 0
	dir.list_dir_begin()
	var fn := dir.get_next()
	while fn != "":
		if not dir.current_is_dir():
			var lower := fn.to_lower()
			if lower.ends_with(".wav") or lower.ends_with(".ogg") or lower.ends_with(".mp3"):
				count += 1
		fn = dir.get_next()
	dir.list_dir_end()
	real_audio_files_verified = count


func _load_real_stream(filename: String) -> AudioStream:
	if _stream_cache.has(filename):
		return _stream_cache[filename]
	var path := AUDIO_ROOT + filename
	if not ResourceLoader.exists(path):
		return null
	var stream: AudioStream = load(path)
	_stream_cache[filename] = stream
	return stream


func play_bgm(filename: String, volume_db: float = -6.0) -> void:
	if _current_bgm == filename and _bgm_player.playing:
		return
	var stream := _load_real_stream(filename)
	if stream == null:
		return
	_current_bgm = filename
	_bgm_player.stream = stream
	_bgm_player.volume_db = volume_db
	_bgm_player.play()


func play_vo(filename: String) -> void:
	var stream := _load_real_stream(filename)
	if stream == null:
		return
	_vo_player.stream = stream
	_vo_player.play()


func _ensure_loop_playing(filename: String, target_db: float) -> void:
	var p: AudioStreamPlayer = _amb_players.get(filename)
	if p == null:
		return
	if p.stream == null:
		p.stream = _load_real_stream(filename)
	if p.stream == null:
		return
	if target_db > -60.0 and not p.playing:
		p.play()
	p.volume_db = lerpf(p.volume_db, target_db, 0.12)
	if p.volume_db <= -72.0 and p.playing:
		p.stop()


func update_environment_audio(hero_x: float, in_cave: bool, delta: float, is_climbing: bool, vertical_speed: float) -> void:
	var forest_db := -8.0 if (not in_cave and hero_x <= S01_END_X) else -80.0
	var cave_db := -4.0 if in_cave else -80.0
	var storm_db := -80.0
	if not in_cave and hero_x >= BOSS03_ARENA_START_X:
		storm_db = -2.0 if _boss03_phase2 else -4.0

	_ensure_loop_playing("amb_s01_forest_wind_leaves.ogg", forest_db)
	_ensure_loop_playing("amb_t01_cave_echo_drips.ogg", cave_db)
	_ensure_loop_playing("amb_boss_storm_rain.ogg", storm_db)

	var wf_dist := absf(hero_x - WATERFALL_CENTER_X)
	var wf_db := -80.0
	if not in_cave and wf_dist < WATERFALL_RADIUS_PX:
		var ratio := 1.0 - (wf_dist / WATERFALL_RADIUS_PX)
		wf_db = linear_to_db(maxf(ratio * 0.85, 0.001))
	_ensure_loop_playing("amb_s01_river_waterfall.ogg", wf_db)

	var nearest_torch := 99999.0
	for tx in WAR_BANNER_XS:
		nearest_torch = minf(nearest_torch, absf(hero_x - tx))
	var torch_db := -80.0
	if not in_cave and nearest_torch < WAR_BANNER_RADIUS_PX:
		var ratio := 1.0 - (nearest_torch / WAR_BANNER_RADIUS_PX)
		torch_db = linear_to_db(maxf(ratio * 0.75, 0.001))
	_ensure_loop_playing("sfx_torch_fire_crackle.wav", torch_db)

	if _ladder_step_cooldown > 0.0:
		_ladder_step_cooldown -= delta
	if is_climbing and absf(vertical_speed) > 10.0 and _ladder_step_cooldown <= 0.0:
		play_sfx("sfx_ladder_wood_step.wav")
		_ladder_step_cooldown = 0.24


func set_boss03_phase2(active: bool) -> void:
	_boss03_phase2 = active
	if active:
		play_sfx("sfx_boss03_stoneking_roar.wav", 0.0, 1.0)


func play_sfx(filename: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> AudioStreamPlayer:
	var stream := _load_real_stream(filename)
	if stream == null:
		return null
	var p := _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch_scale
	p.play()
	return p


func play_sfx_slice(filename: String, start_sec: float, end_sec: float, volume_db: float = 0.0) -> void:
	var p := play_sfx(filename, volume_db, 1.0)
	if p == null:
		return
	p.seek(start_sec)
	var duration := maxf(end_sec - start_sec, 0.05)
	get_tree().create_timer(duration).timeout.connect(func():
		if is_instance_valid(p) and p.playing:
			p.stop()
	)


func on_weapon_attack(weapon_class: String, combo_step: int) -> void:
	match weapon_class:
		"GREATSWORD":
			play_sfx("sfx_gs_cleave_impact3.wav" if combo_step >= 3 else "sfx_gs_swing_heavy1.wav")
		"TWINSWORDS":
			play_sfx("sfx_twin_xslash_finisher.wav" if combo_step >= 5 else "sfx_twin_flurry_slash.wav")
		"SWORD_SHIELD":
			play_sfx("sfx_shield_bash_stun.wav" if combo_step >= 3 else "sfx_twin_flurry_slash.wav")
		_:
			play_sfx("sfx_twin_flurry_slash.wav", 0.0, 0.96 + 0.06 * float(combo_step % 3))


func on_shield_guard(is_perfect: bool) -> void:
	play_sfx("sfx_shield_perfect_parry.wav" if is_perfect else "sfx_shield_block_bronze.wav")


func on_combo3_bird_scatter() -> void:
	play_sfx("sfx_bird_flock_scatter.wav")


func on_water_splash(is_raft_landing: bool) -> void:
	if is_raft_landing:
		play_sfx("sfx_water_fall_splash.wav", linear_to_db(0.32), 1.08)
	else:
		play_sfx("sfx_water_fall_splash.wav", 0.0, 1.0)


func on_storm_lightning() -> void:
	play_sfx("sfx_thunder_crack_rumble.wav")


func on_prop_broken(is_clay_jar: bool) -> void:
	play_sfx("sfx_prop_clayjar_shatter.wav" if is_clay_jar else "sfx_prop_woodbarrel_smash.wav")


func on_crumbling_bridge_creak() -> void:
	play_sfx("sfx_bridge_wood_creak.wav")


func on_chest_opened() -> void:
	play_sfx("sfx_chest_teak_open.wav")


func on_enemy_hit(is_stone_or_clay: bool) -> void:
	play_sfx("sfx_hit_stone_golem_crumble.wav" if is_stone_or_clay else "sfx_hit_flesh_armor.wav")


func on_hero_hurt() -> void:
	play_sfx("sfx_hero_hurt_and_lowhp.wav")


func on_boss03_roar(is_death: bool = false) -> void:
	play_sfx("sfx_boss03_stoneking_roar.wav", 0.0, 0.88 if is_death else 1.0)


func on_boss03_palm_sweep() -> void:
	play_sfx_slice("sfx_boss03_palm_scrape_and_spikes.wav", BOSS03_PALM_SLICE.x, BOSS03_PALM_SLICE.y)


func on_boss03_earth_spikes() -> void:
	play_sfx_slice("sfx_boss03_palm_scrape_and_spikes.wav", BOSS03_SPIKE_SLICE.x, BOSS03_SPIKE_SLICE.y)


func on_stage_victory_fanfare() -> void:
	play_sfx("sfx_thai_victory_fanfare_and_gong.wav")


# --- Minigames Audio Trigger Map (MINIGAMES_AUDIO_TRIGGER_MAP.json) ---
const MINIGAME_AUDIO_MAP_PATH := "res://assets/data/MINIGAMES_AUDIO_TRIGGER_MAP.json"
const MINIGAME_SFX_REAL_MAP := {
	"bgm_rooster_village_drums": "BGM_04_EP1_Duel_WarDrums.mp3",
	"bgm_camp_war_drums": "BGM_04_EP1_Duel_WarDrums.mp3",
	"bgm_warhorse_gallop_chase": "BGM_01_EP1_Explore.mp3",
	"bgm_stage1_action": "BGM_01_EP1_Explore.mp3",
	"bgm_blacksmith_hearth_ambience": "sfx_torch_fire_crackle.wav",
	"bgm_camp_ambient": "bgm_hub_military_camp.ogg",
	"sfx_rooster_crow_start": "sfx_bird_flock_scatter.wav",
	"sfx_referee_whistle_drumroll": "SFX_10_War_Drum_Intro.mp3",
	"sfx_wing_flap_whoosh": "sfx_bird_flock_scatter.wav",
	"sfx_spur_clash_impact": "SFX_08_Sword_Clash_Cinema.mp3",
	"sfx_crit_hit": "sfx_hit_flesh_armor.wav",
	"sfx_village_crowd_cheer": "sfx_thai_victory_fanfare_and_gong.wav",
	"sfx_horse_neigh_confirm": "sfx_armor_equip_clink.wav",
	"sfx_hoofbeats_dirt_loop": "sfx_ladder_wood_step.wav",
	"sfx_horse_jump_whoosh": "sfx_gs_swing_heavy1.wav",
	"sfx_cloth_wind_duck": "sfx_twin_flurry_slash.wav",
	"sfx_daab_rope_cut_cheer": "sfx_twin_xslash_finisher.wav",
	"sfx_sword_slash_hit": "sfx_twin_flurry_slash.wav",
	"sfx_bamboo_crash_thud": "sfx_prop_woodbarrel_smash.wav",
	"sfx_block_heavy": "sfx_shield_block_bronze.wav",
	"sfx_fire_bellows_roar": "sfx_torch_fire_crackle.wav",
	"sfx_anvil_clang_golden_ring": "sfx_forge_anvil_craft.wav",
	"sfx_anvil_clang_solid": "sfx_forge_anvil_craft.wav",
	"sfx_metal_hit": "sfx_armor_equip_clink.wav",
	"sfx_anvil_dull_thud": "sfx_prop_woodbarrel_smash.wav",
	"sfx_whiff": "sfx_gs_swing_heavy1.wav",
	"sfx_hot_blade_water_hiss_steam": "sfx_water_fall_splash.wav",
	"sfx_enchanted_daab_chime": "sfx_forge_upgrade_chime.wav"
}
var _mg_audio_map: Dictionary = {}


func _ensure_mg_audio_map() -> void:
	if not _mg_audio_map.is_empty():
		return
	if FileAccess.file_exists(MINIGAME_AUDIO_MAP_PATH):
		var f := FileAccess.open(MINIGAME_AUDIO_MAP_PATH, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				_mg_audio_map = parsed


func play_minigame_bgm(minigame_id: String) -> void:
	_ensure_mg_audio_map()
	var sec: Dictionary = _mg_audio_map.get(minigame_id, {})
	var bgm_info: Dictionary = sec.get("bgm_loop", {})
	var sfx_id := str(bgm_info.get("id", ""))
	var fb_id := str(bgm_info.get("fallback", ""))
	var real_file: String = MINIGAME_SFX_REAL_MAP.get(sfx_id, MINIGAME_SFX_REAL_MAP.get(fb_id, "BGM_01_EP1_Explore.mp3"))
	play_bgm(real_file, -8.0)


func play_minigame_trigger(minigame_id: String, event_name: String) -> void:
	_ensure_mg_audio_map()
	var sec: Dictionary = _mg_audio_map.get(minigame_id, {})
	var triggers: Array = sec.get("triggers", [])
	var real_file := "sfx_twin_flurry_slash.wav"
	var pitch := 1.0
	for t in triggers:
		if str(t.get("event", "")) == event_name:
			var sfx_id := str(t.get("sfx_id", ""))
			var fb_id := str(t.get("fallback", ""))
			real_file = MINIGAME_SFX_REAL_MAP.get(sfx_id, MINIGAME_SFX_REAL_MAP.get(fb_id, "sfx_twin_flurry_slash.wav"))
			var pv := float(t.get("pitch_var", 0.0))
			if pv > 0.0:
				pitch = randf_range(1.0 - pv, 1.0 + pv)
			break
	play_sfx(real_file, -2.0, pitch)

