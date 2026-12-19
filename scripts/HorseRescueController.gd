# HorseRescueController.gd — MG_HORSE_RESCUE (HORSE RUN V04) 1:1 Master Spec
# 5-Stage Roadmap | 6 MASTER Horses (90s-112.5s) | Auto-Run 6.0->9.0 m/s | 2-Tier High/Low Path
# Jump/Double-Jump/Duck/Slash Hostage Rescue | Camera 1.0x / 1.10x (35ms Hitstop) / 0.88x (+180px Lookahead)
# Daily Cap: 300 Silver / 300 EXP (max 3 reward runs/day via CORE08 Bridge; legacy 780 Silver fixture disabled)
extends Node2D
class_name HorseRescueController

signal minigame_closed()

const MINIGAME_ID := "MG_HORSE_RESCUE"
const PX_PER_METER := 52.0
const BASE_SPEED_MPS := 6.0
const MAX_SPEED_MULT := 1.5
const FLOOR_Y := 535.0
const UPPER_PATH_Y := 365.0
const HITSTOP_RESCUE_SEC := 0.035

const HORSE_ROSTER := [
	{"id": "chao_thongdee", "frame": "HORSE_01_CHAO_THONGDEE", "name_th": "เจ้าทองดี", "energy": 90.0, "trait": "Starter", "speed_b": 1.0, "jump_b": 1.0, "esave": 1.0},
	{"id": "chao_mekha", "frame": "HORSE_02_CHAO_MEKHA", "name_th": "เจ้าเมฆา", "energy": 96.0, "trait": "Jump +2%", "speed_b": 1.0, "jump_b": 1.02, "esave": 1.0},
	{"id": "chao_thamin", "frame": "HORSE_03_CHAO_THAMIL", "name_th": "เจ้าทมิฬ", "energy": 96.0, "trait": "Speed +2%", "speed_b": 1.02, "jump_b": 1.0, "esave": 1.0},
	{"id": "acha_rung", "frame": "HORSE_04_ACHA_RUNG", "name_th": "อาชารุ้ง", "energy": 102.0, "trait": "Magnet +12%", "speed_b": 1.0, "jump_b": 1.0, "esave": 1.0},
	{"id": "acha_wayu", "frame": "HORSE_05_ACHA_WAYU", "name_th": "อาชาวายุ", "energy": 102.0, "trait": "Speed +4%", "speed_b": 1.04, "jump_b": 1.0, "esave": 1.0},
	{"id": "acha_thewa", "frame": "HORSE_06_ACHA_THEWA", "name_th": "อาชาเทวะ", "energy": 112.5, "trait": "Energy Save 4% / Jump +3%", "speed_b": 1.0, "jump_b": 1.03, "esave": 0.96},
]

var cam: Camera2D
var world: Node2D
var ui: CanvasLayer
var bg_stable: Sprite2D
var bg_run_1: Sprite2D
var bg_run_2: Sprite2D
var rider_sp: Sprite2D
var obs_layer: Node2D

var stable_panel: PanelContainer
var hud_panel: Control
var energy_bar: ColorRect
var hud_lbl: Label
var summary_panel: PanelContainer
var summary_lbl: Label

var atlas_horses: Dictionary = {}
var atlas_gallop: Dictionary = {}
var atlas_obs: Dictionary = {}
var tex_gallop: Texture2D
var tex_obs: Texture2D

var state: String = "STABLE" # STABLE, RUNNING, SUMMARY
var selected_horse: Dictionary = HORSE_ROSTER[0]
var horse_pos: Vector2 = Vector2(260, FLOOR_Y)
var horse_vy: float = 0.0
var jump_count: int = 0
var is_ducking: bool = false
var slash_timer: float = 0.0
var hitstop_timer: float = 0.0
var speed_mult: float = 1.0
var energy: float = 90.0
var max_energy: float = 90.0
var distance_m: float = 0.0
var hostages_rescued: int = 0
var run_elapsed: float = 0.0
var spawn_timer: float = 1.0
var best_distance_m: float = 0.0
var total_rescued: int = 0
var run_seq: int = 0
var active_run_ref: String = ""
var entities: Array[Dictionary] = []


func _ready() -> void:
	_load_atlases()
	_build_world()
	_build_ui()
	_enter_stable()


func _load_atlases() -> void:
	for pair in [
		["res://assets/minigames/HERO_Horse_6Breeds_MASTER_Sheet_atlas.json", "h"],
		["res://assets/minigames/HERO_Warhorse_GallopSlash_Sheet_atlas.json", "g"],
		["res://assets/minigames/HERO_Warhorse_Duck_And_Obstacles_Sheet_atlas.json", "o"]
	]:
		var f := FileAccess.open(pair[0], FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if pair[1] == "h": atlas_horses = parsed
			elif pair[1] == "g": atlas_gallop = parsed
			else: atlas_obs = parsed
	tex_gallop = load("res://assets/minigames/HERO_Warhorse_GallopSlash_Sheet.png")
	tex_obs = load("res://assets/minigames/HERO_Warhorse_Duck_And_Obstacles_Sheet.png")


func _build_world() -> void:
	world = Node2D.new()
	add_child(world)

	bg_stable = Sprite2D.new()
	bg_stable.texture = load("res://assets/minigames/BG_Horse_Stable_Select.webp")
	bg_stable.position = Vector2(640, 360)
	bg_stable.scale = Vector2(1280.0 / float(bg_stable.texture.get_width()), 720.0 / float(bg_stable.texture.get_height()))
	world.add_child(bg_stable)

	var par_tex: Texture2D = load("res://assets/minigames/BG_Warhorse_Parallax.webp")
	bg_run_1 = Sprite2D.new()
	bg_run_1.texture = par_tex
	bg_run_1.position = Vector2(640, 360)
	bg_run_1.scale = Vector2(1280.0 / float(par_tex.get_width()), 720.0 / float(par_tex.get_height()))
	bg_run_1.visible = false
	world.add_child(bg_run_1)

	bg_run_2 = Sprite2D.new()
	bg_run_2.texture = par_tex
	bg_run_2.position = Vector2(1920, 360)
	bg_run_2.scale = bg_run_1.scale
	bg_run_2.visible = false
	world.add_child(bg_run_2)

	obs_layer = Node2D.new()
	obs_layer.z_index = 15
	world.add_child(obs_layer)

	rider_sp = Sprite2D.new()
	rider_sp.texture = tex_gallop
	rider_sp.region_enabled = true
	rider_sp.z_index = 30
	rider_sp.scale = Vector2(0.38, 0.38)
	world.add_child(rider_sp)

	cam = Camera2D.new()
	cam.position = Vector2(640, 360)
	cam.zoom = Vector2(1.0, 1.0)
	world.add_child(cam)
	cam.make_current()


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 15
	add_child(ui)

	# Stable Horse Selection (6 MASTER Horses)
	stable_panel = PanelContainer.new()
	stable_panel.position = Vector2(120, 80)
	stable_panel.custom_minimum_size = Vector2(1040, 560)
	ui.add_child(stable_panel)
	var sv := VBoxContainer.new()
	stable_panel.add_child(sv)
	var title := Label.new()
	title.text = "คอกม้าศึกอยุธยา — เลือกอาชาทั้ง 6 สาย (MG_HORSE_RESCUE | Daily Cap 300 Silver / 300 EXP)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 21)
	sv.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 3
	sv.add_child(grid)
	for h in HORSE_ROSTER:
		var b := Button.new()
		b.text = "%s\nพลังงาน %.1fs | %s" % [h["name_th"], h["energy"], h["trait"]]
		b.custom_minimum_size = Vector2(330, 88)
		b.pressed.connect(func(): selected_horse = h; _start_run())
		grid.add_child(b)

	var b_exit := Button.new()
	b_exit.text = "กลับค่ายทหารหลวง"
	b_exit.pressed.connect(_exit_minigame)
	sv.add_child(b_exit)

	# Running HUD
	hud_panel = Control.new()
	hud_panel.visible = false
	ui.add_child(hud_panel)

	var e_bg := ColorRect.new()
	e_bg.position = Vector2(32, 24)
	e_bg.size = Vector2(320, 18)
	e_bg.color = Color(0.12, 0.08, 0.06, 0.85)
	hud_panel.add_child(e_bg)
	energy_bar = ColorRect.new()
	energy_bar.size = Vector2(320, 18)
	energy_bar.color = Color(0.24, 0.82, 0.42)
	e_bg.add_child(energy_bar)

	hud_lbl = Label.new()
	hud_lbl.position = Vector2(32, 48)
	hud_lbl.add_theme_font_size_override("font_size", 18)
	hud_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.65))
	hud_panel.add_child(hud_lbl)

	var ctrl_row := HBoxContainer.new()
	ctrl_row.position = Vector2(420, 642)
	hud_panel.add_child(ctrl_row)
	for act in [["กระโดด / 2ชั้น", _act_jump], ["หมอบหลบ (Duck)", _act_duck], ["ฟันช่วยตัวประกัน", _act_slash], ["จบ/กลับคอกม้า", _enter_stable]]:
		var b := Button.new()
		b.text = act[0]
		b.custom_minimum_size = Vector2(140, 46)
		b.pressed.connect(act[1])
		ctrl_row.add_child(b)

	summary_panel = PanelContainer.new()
	summary_panel.position = Vector2(310, 190)
	summary_panel.custom_minimum_size = Vector2(660, 290)
	summary_panel.visible = false
	ui.add_child(summary_panel)
	var sumv := VBoxContainer.new()
	summary_panel.add_child(sumv)
	summary_lbl = Label.new()
	summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary_lbl.add_theme_font_size_override("font_size", 20)
	sumv.add_child(summary_lbl)
	var b_retry := Button.new()
	b_retry.text = "กลับคอกม้าเลือกอาชา"
	b_retry.pressed.connect(_enter_stable)
	sumv.add_child(b_retry)
	var b_camp := Button.new()
	b_camp.text = "กลับค่ายทหารหลวง"
	b_camp.pressed.connect(_exit_minigame)
	sumv.add_child(b_camp)


func _enter_stable() -> void:
	state = "STABLE"
	bg_stable.visible = true
	bg_run_1.visible = false
	bg_run_2.visible = false
	rider_sp.visible = false
	stable_panel.visible = true
	hud_panel.visible = false
	summary_panel.visible = false
	for c in obs_layer.get_children():
		c.queue_free()
	entities.clear()
	cam.zoom = Vector2(1.0, 1.0)
	cam.position = Vector2(640, 360)


func _start_run() -> void:
	run_seq += 1
	active_run_ref = "MG_HORSE_%d_%d" % [Time.get_ticks_msec(), run_seq]
	state = "RUNNING"
	bg_stable.visible = false
	bg_run_1.visible = true
	bg_run_2.visible = true
	rider_sp.visible = true
	stable_panel.visible = false
	hud_panel.visible = true
	summary_panel.visible = false

	max_energy = float(selected_horse["energy"])
	energy = max_energy
	distance_m = 0.0
	hostages_rescued = 0
	run_elapsed = 0.0
	speed_mult = 1.0
	horse_pos = Vector2(260, FLOOR_Y)
	horse_vy = 0.0
	jump_count = 0
	is_ducking = false
	cam.zoom = Vector2(1.10, 1.10)

	Stage1Audio.play_minigame_bgm(MINIGAME_ID)
	Stage1Audio.play_minigame_trigger(MINIGAME_ID, "stable_select_horse")
	if ThaiLegendBridge:
		ThaiLegendBridge.emit_minigame_start(MINIGAME_ID, active_run_ref, {"horseId": selected_horse["id"]})


func _process(delta: float) -> void:
	if state != "RUNNING":
		return
	if hitstop_timer > 0.0:
		hitstop_timer -= delta
		return

	run_elapsed += delta
	speed_mult = minf(MAX_SPEED_MULT, 1.0 + run_elapsed * 0.015) * float(selected_horse["speed_b"])
	var px_speed := BASE_SPEED_MPS * PX_PER_METER * speed_mult
	distance_m += (px_speed * delta) / PX_PER_METER
	energy = maxf(0.0, energy - delta * float(selected_horse["esave"]))

	# Parallax scroll
	for bg in [bg_run_1, bg_run_2]:
		bg.position.x -= px_speed * delta * 0.45
		if bg.position.x <= -640.0:
			bg.position.x += 2560.0

	# Camera smooth lerp from 1.10x (start) to 0.88x (+180px lookahead) as speed ramps
	var t_ramp := clampf((speed_mult - 1.0) / 0.5, 0.0, 1.0)
	var target_z := lerpf(1.10, 0.88, t_ramp)
	var look_x := lerpf(640.0, 640.0 + 180.0, t_ramp)
	cam.zoom = cam.zoom.lerp(Vector2(target_z, target_z), clampf(delta * 4.0, 0.0, 1.0))
	cam.position = cam.position.lerp(Vector2(look_x, 360.0), clampf(delta * 4.0, 0.0, 1.0))

	# Horse physics
	horse_vy += 1550.0 * delta
	horse_pos.y += horse_vy * delta
	if horse_pos.y >= FLOOR_Y:
		horse_pos.y = FLOOR_Y
		horse_vy = 0.0
		jump_count = 0
	rider_sp.position = horse_pos

	if slash_timer > 0.0:
		slash_timer -= delta
		_set_rider_frame(tex_gallop, atlas_gallop.get("frames", {}).get("slash_01", {}))
	elif is_ducking:
		_set_rider_frame(tex_obs, atlas_obs.get("frames", {}).get("HERO_WARHORSE_DUCK_POSE", {}))
	elif horse_pos.y < FLOOR_Y - 8.0:
		_set_rider_frame(tex_gallop, atlas_gallop.get("frames", {}).get("jump_01", {}))
	else:
		var gf := "gallop_01" if int(run_elapsed * 8.0) % 2 == 0 else "gallop_02"
		_set_rider_frame(tex_gallop, atlas_gallop.get("frames", {}).get(gf, {}))

	# Spawn 2-tier obstacles & hostages
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = randf_range(1.1, 1.8) / speed_mult
		_spawn_entity()

	for ent in entities:
		if ent["done"]:
			continue
		var sp: Sprite2D = ent["sprite"]
		sp.position.x -= px_speed * delta
		if absf(sp.position.x - horse_pos.x) < 72.0 and absf(sp.position.y - horse_pos.y) < 75.0:
			if ent["kind"] == "HOSTAGE":
				ent["done"] = true
				sp.visible = false
				hostages_rescued += 1
				slash_timer = 0.22
				hitstop_timer = HITSTOP_RESCUE_SEC
				Stage1Audio.play_sfx("sfx_twin_flurry_slash.wav")
			elif ent["kind"] == "BARRICADE" and horse_pos.y > FLOOR_Y - 60.0:
				ent["done"] = true
				energy = maxf(0.0, energy - 10.0)
				Stage1Audio.on_hero_hurt()
			elif ent["kind"] == "GATE_DUCK" and not is_ducking and horse_pos.y > UPPER_PATH_Y:
				ent["done"] = true
				energy = maxf(0.0, energy - 10.0)
				Stage1Audio.on_hero_hurt()

	energy_bar.size.x = 320.0 * clampf(energy / max_energy, 0.0, 1.0)
	hud_lbl.text = "%s | ระยะทาง: %d ม. | ช่วยตัวประกัน: %d | ความเร็ว: %.1fx" % [selected_horse["name_th"], int(distance_m), hostages_rescued, speed_mult]

	if energy <= 0.0:
		_finish_run()


func _set_rider_frame(tex: Texture2D, fd: Dictionary) -> void:
	if fd.is_empty():
		return
	rider_sp.texture = tex
	rider_sp.region_rect = Rect2(fd["x"], fd["y"], fd["w"], fd["h"])


func _spawn_entity() -> void:
	var roll := randi() % 3
	var frames: Dictionary = atlas_obs.get("frames", {})
	var sp := Sprite2D.new()
	sp.texture = tex_obs
	sp.region_enabled = true
	sp.scale = Vector2(0.32, 0.32)
	var kind := "HOSTAGE"
	var y := FLOOR_Y - 20.0
	if roll == 0:
		kind = "BARRICADE"
		var fd: Dictionary = frames.get("OBS_BAMBOO_BARRICADE_JUMP", {})
		if not fd.is_empty(): sp.region_rect = Rect2(fd["x"], fd["y"], fd["w"], fd["h"])
	elif roll == 1:
		kind = "GATE_DUCK"
		y = FLOOR_Y - 95.0
		var fd: Dictionary = frames.get("OBS_WOODEN_GATE_DUCK", {})
		if not fd.is_empty(): sp.region_rect = Rect2(fd["x"], fd["y"], fd["w"], fd["h"])
	else:
		kind = "HOSTAGE"
		y = UPPER_PATH_Y if randf() > 0.5 else FLOOR_Y - 25.0
		var fd: Dictionary = frames.get("NPC_HOSTAGE_VILLAGER_WAVE", {})
		if not fd.is_empty(): sp.region_rect = Rect2(fd["x"], fd["y"], fd["w"], fd["h"])
	sp.position = Vector2(1380.0, y)
	obs_layer.add_child(sp)
	entities.append({"kind": kind, "sprite": sp, "done": false})


func _act_jump() -> void:
	if state == "RUNNING" and jump_count < 2:
		is_ducking = false
		horse_vy = -590.0 * float(selected_horse["jump_b"])
		jump_count += 1


func _act_duck() -> void:
	if state == "RUNNING":
		is_ducking = true
		get_tree().create_timer(0.65).timeout.connect(func(): is_ducking = false)


func _act_slash() -> void:
	if state == "RUNNING":
		slash_timer = 0.25
		Stage1Audio.play_sfx("sfx_twin_flurry_slash.wav")


func _finish_run() -> void:
	state = "SUMMARY"
	best_distance_m = maxf(best_distance_m, distance_m)
	total_rescued += hostages_rescued
	var score := int(distance_m) + hostages_rescued * 120
	summary_lbl.text = "สรุปผลขี่ม้าศึก (%s)\nระยะทาง: %d ม. (สถิติสูงสุด: %d ม.)\nช่วยตัวประกัน: %d คน (สะสม: %d คน)\nส่งผลเข้า CORE08 Bridge (Daily Cap 300 Silver / 300 EXP)" % [selected_horse["name_th"], int(distance_m), int(best_distance_m), hostages_rescued, total_rescued]
	summary_panel.visible = true
	Stage1Audio.play_sfx("sfx_thai_victory_fanfare_and_gong.wav")

	if ThaiLegendBridge:
		ThaiLegendBridge.emit_minigame_result(MINIGAME_ID, active_run_ref, score, run_elapsed, hostages_rescued, {"horseId": selected_horse["id"], "distanceM": int(distance_m), "legacy780Disabled": true})


func _exit_minigame() -> void:
	minigame_closed.emit()
	queue_free()
