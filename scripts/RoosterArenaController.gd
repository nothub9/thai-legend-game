# RoosterArenaController.gd — MG_COCKFIGHT_TRAIN (ROOSTER ARENA) 1:1 Master Spec
# 5-Stage Roadmap | 4 MASTER Roosters (random 2 matched) | 30s Timeline (0-3s 0.85x, 3-5s 1.0x, 5-25s 1.0x/1.25x + 40ms Hitstop + 4px shake, 25-30s 0.85x)
# Economy: 0 Silver / 0 EXP — Cosmetic & Score Only via CORE08 Bridge (MINIGAME_START / MINIGAME_RESULT)
extends Node2D
class_name RoosterArenaController

signal minigame_closed()

const MINIGAME_ID := "MG_COCKFIGHT_TRAIN"
const DURATION_SEC := 30.0
const HITSTOP_SEC := 0.040
const MICRO_SHAKE_PX := 4.0

const ROOSTER_ROSTER := [
	{"id": "phaya_ploeng", "frame": "ROOSTER_01_PHAYA_PHLOENG", "name_th": "พญาเพลิง", "palette": "Red-Gold", "personality": "Regal", "facing": 1},
	{"id": "dam_thamin", "frame": "ROOSTER_02_DAM_THAMIL", "name_th": "ดำทมิฬ", "palette": "Black-Navy", "personality": "Calm", "facing": -1},
	{"id": "khao_mongkhon", "frame": "ROOSTER_03_KHAO_MONGKHON", "name_th": "ขาวมงคล", "palette": "White-Gold", "personality": "Graceful", "facing": 1},
	{"id": "thong_phayak", "frame": "ROOSTER_04_THONG_PHAYAK", "name_th": "ทองพยัคฆ์", "palette": "Gold-Green", "personality": "Playful", "facing": -1},
]

var cam: Camera2D
var world: Node2D
var ui: CanvasLayer
var left_sp: Sprite2D
var right_sp: Sprite2D
var referee_sp: Sprite2D
var drummer_sp: Sprite2D
var crowd_sp: Sprite2D

var banner_lbl: Label
var timer_lbl: Label
var left_hp_bar: ColorRect
var right_hp_bar: ColorRect
var left_stam_bar: ColorRect
var right_stam_bar: ColorRect
var summary_panel: PanelContainer
var summary_lbl: Label

var atlas_4: Dictionary = {}
var atlas_npc: Dictionary = {}
var left_rooster: Dictionary = {}
var right_rooster: Dictionary = {}

var phase: String = "INTRO" # INTRO, REFEREE_SIGNAL, ACTIVE_FIGHT, RESULT
var elapsed: float = 0.0
var target_zoom: float = 0.85
var closeup_timer: float = 0.0
var hitstop_timer: float = 0.0
var shake_timer: float = 0.0

var left_pos: Vector2 = Vector2(460, 495)
var right_pos: Vector2 = Vector2(820, 495)
var left_vy: float = 0.0
var right_vy: float = 0.0
var left_hp: float = 100.0
var right_hp: float = 100.0
var left_stam: float = 100.0
var right_stam: float = 100.0
var player_score: int = 0
var ai_cd: float = 0.8
var run_seq: int = 0
var active_run_ref: String = ""


func _ready() -> void:
	_load_atlases()
	_build_arena()
	_build_ui()
	start_round()


func _load_atlases() -> void:
	var f1 := FileAccess.open("res://assets/minigames/ENM_Rooster_4Breeds_MASTER_Sheet_atlas.json", FileAccess.READ)
	if f1:
		atlas_4 = JSON.parse_string(f1.get_as_text())
		f1.close()
	var f2 := FileAccess.open("res://assets/minigames/NPC_Rooster_Referee_And_Crowd_Sheet_atlas.json", FileAccess.READ)
	if f2:
		atlas_npc = JSON.parse_string(f2.get_as_text())
		f2.close()


func _build_arena() -> void:
	world = Node2D.new()
	add_child(world)

	var bg := Sprite2D.new()
	bg.texture = load("res://assets/minigames/BG_Camp_Cockfight_Arena.webp")
	bg.position = Vector2(640, 360)
	bg.scale = Vector2(1280.0 / float(bg.texture.get_width()), 720.0 / float(bg.texture.get_height()))
	bg.z_index = 0
	world.add_child(bg)

	var npc_tex: Texture2D = load("res://assets/minigames/NPC_Rooster_Referee_And_Crowd_Sheet.png")
	crowd_sp = _make_atlas_sp(npc_tex, atlas_npc.get("frames", {}).get("NPC_VILLAGER_CROWD_3X", {}), Vector2(260, 410), Vector2(0.45, 0.45), 10)
	drummer_sp = _make_atlas_sp(npc_tex, atlas_npc.get("frames", {}).get("NPC_DRUMMER_GLONG_YAO", {}), Vector2(1020, 415), Vector2(0.45, 0.45), 10)
	referee_sp = _make_atlas_sp(npc_tex, atlas_npc.get("frames", {}).get("NPC_REFEREE_FLAG_UP", {}), Vector2(640, 370), Vector2(0.42, 0.42), 14)
	world.add_child(crowd_sp)
	world.add_child(drummer_sp)
	world.add_child(referee_sp)

	var r_tex: Texture2D = load("res://assets/minigames/ENM_Rooster_4Breeds_MASTER_Sheet.png")
	left_sp = Sprite2D.new()
	left_sp.texture = r_tex
	left_sp.region_enabled = true
	left_sp.z_index = 20
	left_sp.scale = Vector2(0.44, 0.44)
	world.add_child(left_sp)

	right_sp = Sprite2D.new()
	right_sp.texture = r_tex
	right_sp.region_enabled = true
	right_sp.z_index = 20
	right_sp.scale = Vector2(0.44, 0.44)
	world.add_child(right_sp)

	cam = Camera2D.new()
	cam.position = Vector2(640, 360)
	cam.zoom = Vector2(0.85, 0.85)
	world.add_child(cam)
	cam.make_current()


func _make_atlas_sp(tex: Texture2D, fd: Dictionary, pos: Vector2, sc: Vector2, z: int) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.position = pos
	sp.scale = sc
	sp.z_index = z
	if not fd.is_empty():
		sp.region_enabled = true
		sp.region_rect = Rect2(fd["x"], fd["y"], fd["w"], fd["h"])
	return sp


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 15
	add_child(ui)

	banner_lbl = Label.new()
	banner_lbl.position = Vector2(240, 16)
	banner_lbl.custom_minimum_size = Vector2(800, 40)
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_lbl.add_theme_font_size_override("font_size", 22)
	banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	ui.add_child(banner_lbl)

	timer_lbl = Label.new()
	timer_lbl.position = Vector2(560, 56)
	timer_lbl.custom_minimum_size = Vector2(160, 36)
	timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_lbl.add_theme_font_size_override("font_size", 24)
	ui.add_child(timer_lbl)

	left_hp_bar = _make_bar(Vector2(40, 52), Vector2(280, 16), Color(0.88, 0.22, 0.18))
	left_stam_bar = _make_bar(Vector2(40, 72), Vector2(240, 10), Color(0.22, 0.68, 0.96))
	right_hp_bar = _make_bar(Vector2(960, 52), Vector2(280, 16), Color(0.88, 0.22, 0.18))
	right_stam_bar = _make_bar(Vector2(1000, 72), Vector2(240, 10), Color(0.22, 0.68, 0.96))

	# 1-Finger Mobile Controls
	var row := HBoxContainer.new()
	row.position = Vector2(360, 640)
	ui.add_child(row)
	for btn_def in [["กระโดด (Jump)", _act_jump], ["หลบ (Dodge)", _act_dodge], ["ตีเดือย (Strike)", _act_strike], ["พองขน (Taunt)", _act_taunt], ["กลับค่าย", _act_exit]]:
		var b := Button.new()
		b.text = btn_def[0]
		b.custom_minimum_size = Vector2(115, 48)
		b.pressed.connect(btn_def[1])
		row.add_child(b)

	summary_panel = PanelContainer.new()
	summary_panel.position = Vector2(340, 210)
	summary_panel.custom_minimum_size = Vector2(600, 260)
	summary_panel.visible = false
	ui.add_child(summary_panel)
	var sv := VBoxContainer.new()
	summary_panel.add_child(sv)
	summary_lbl = Label.new()
	summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary_lbl.add_theme_font_size_override("font_size", 20)
	sv.add_child(summary_lbl)
	var b_again := Button.new()
	b_again.text = "ซ้อมรอบใหม่ (สุ่มคู่ไก่ชน)"
	b_again.pressed.connect(start_round)
	sv.add_child(b_again)
	var b_back := Button.new()
	b_back.text = "กลับค่ายทหารหลวง"
	b_back.pressed.connect(_act_exit)
	sv.add_child(b_back)


func _make_bar(pos: Vector2, sz: Vector2, col: Color) -> ColorRect:
	var bg := ColorRect.new()
	bg.position = pos
	bg.size = sz
	bg.color = Color(0.1, 0.08, 0.08, 0.85)
	ui.add_child(bg)
	var fill := ColorRect.new()
	fill.size = sz
	fill.color = col
	bg.add_child(fill)
	return fill


func start_round() -> void:
	run_seq += 1
	active_run_ref = "MG_ROOSTER_%d_%d" % [Time.get_ticks_msec(), run_seq]
	var pool := ROOSTER_ROSTER.duplicate()
	pool.shuffle()
	left_rooster = pool[0]
	right_rooster = pool[1]

	var frames: Dictionary = atlas_4.get("frames", {})
	if frames.has(left_rooster["frame"]):
		var f: Dictionary = frames[left_rooster["frame"]]
		left_sp.region_rect = Rect2(f["x"], f["y"], f["w"], f["h"])
		left_sp.scale.x = 0.44 if int(left_rooster["facing"]) > 0 else -0.44
	if frames.has(right_rooster["frame"]):
		var f: Dictionary = frames[right_rooster["frame"]]
		right_sp.region_rect = Rect2(f["x"], f["y"], f["w"], f["h"])
		right_sp.scale.x = 0.44 if int(right_rooster["facing"]) < 0 else -0.44

	phase = "INTRO"
	elapsed = 0.0
	left_hp = 100.0
	right_hp = 100.0
	left_stam = 100.0
	right_stam = 100.0
	left_pos = Vector2(460, 495)
	right_pos = Vector2(820, 495)
	player_score = 0
	target_zoom = 0.85
	summary_panel.visible = false
	banner_lbl.text = "เวทีตีไก่ฝึกซ้อม: %s VS %s (0 Silver / 0 EXP)" % [left_rooster["name_th"], right_rooster["name_th"]]

	Stage1Audio.play_minigame_bgm(MINIGAME_ID)
	Stage1Audio.play_minigame_trigger(MINIGAME_ID, "intro_banner")
	if ThaiLegendBridge:
		ThaiLegendBridge.emit_minigame_start(MINIGAME_ID, active_run_ref, {"leftBreed": left_rooster["id"], "rightBreed": right_rooster["id"]})


func _process(delta: float) -> void:
	if hitstop_timer > 0.0:
		hitstop_timer -= delta
		return

	elapsed += delta
	if closeup_timer > 0.0:
		closeup_timer -= delta
	if shake_timer > 0.0:
		shake_timer -= delta
		cam.offset = Vector2(randf_range(-MICRO_SHAKE_PX, MICRO_SHAKE_PX), randf_range(-MICRO_SHAKE_PX, MICRO_SHAKE_PX))
	else:
		cam.offset = Vector2.ZERO

	# 30s Timeline phases
	if elapsed < 3.0:
		phase = "INTRO"
		target_zoom = 0.85
	elif elapsed < 5.0:
		if phase != "REFEREE_SIGNAL":
			phase = "REFEREE_SIGNAL"
			Stage1Audio.play_sfx("sfx_thai_victory_fanfare_and_gong.wav", -6.0, 1.15)
		target_zoom = 1.0
	elif elapsed < DURATION_SEC and left_hp > 0.0 and right_hp > 0.0:
		phase = "ACTIVE_FIGHT"
		target_zoom = 1.25 if closeup_timer > 0.0 else 1.0
		_tick_fight(delta)
	elif phase != "RESULT":
		_finish_round()

	cam.zoom = cam.zoom.lerp(Vector2(target_zoom, target_zoom), clampf(delta * 8.0, 0.0, 1.0))
	left_sp.position = left_pos
	right_sp.position = right_pos
	left_hp_bar.size.x = 280.0 * clampf(left_hp / 100.0, 0.0, 1.0)
	right_hp_bar.size.x = 280.0 * clampf(right_hp / 100.0, 0.0, 1.0)
	left_stam_bar.size.x = 240.0 * clampf(left_stam / 100.0, 0.0, 1.0)
	right_stam_bar.size.x = 240.0 * clampf(right_stam / 100.0, 0.0, 1.0)
	timer_lbl.text = "%02ds" % maxi(0, int(ceil(DURATION_SEC - elapsed)))


func _tick_fight(delta: float) -> void:
	left_stam = minf(100.0, left_stam + delta * 14.0)
	right_stam = minf(100.0, right_stam + delta * 14.0)
	left_vy += 1200.0 * delta
	right_vy += 1200.0 * delta
	left_pos.y = minf(495.0, left_pos.y + left_vy * delta)
	right_pos.y = minf(495.0, right_pos.y + right_vy * delta)
	if left_pos.y >= 495.0: left_vy = 0.0
	if right_pos.y >= 495.0: right_vy = 0.0

	ai_cd -= delta
	if ai_cd <= 0.0:
		ai_cd = randf_range(0.7, 1.3)
		right_pos.x = lerpf(right_pos.x, left_pos.x + 115.0, 0.5)
		if absf(right_pos.x - left_pos.x) < 155.0:
			left_hp = maxf(0.0, left_hp - randf_range(6.0, 11.0))
			_trigger_clash()


func _trigger_clash() -> void:
	closeup_timer = 0.35
	hitstop_timer = HITSTOP_SEC
	shake_timer = 0.14
	Stage1Audio.play_sfx("sfx_hit_flesh_armor.wav", -2.0, 1.15)


func _act_jump() -> void:
	if phase == "ACTIVE_FIGHT" and left_pos.y >= 493.0:
		left_vy = -440.0


func _act_dodge() -> void:
	if phase == "ACTIVE_FIGHT" and left_stam >= 15.0:
		left_stam -= 15.0
		left_pos.x = maxf(340.0, left_pos.x - 85.0)


func _act_strike() -> void:
	if phase != "ACTIVE_FIGHT" or left_stam < 18.0:
		return
	left_stam -= 18.0
	left_pos.x = minf(right_pos.x - 80.0, left_pos.x + 95.0)
	var dmg := randf_range(12.0, 20.0)
	right_hp = maxf(0.0, right_hp - dmg)
	player_score += int(dmg * 10.0)
	_trigger_clash()


func _act_taunt() -> void:
	if phase == "ACTIVE_FIGHT":
		closeup_timer = 0.35
		left_stam = minf(100.0, left_stam + 20.0)
		player_score += 25


func _finish_round() -> void:
	phase = "RESULT"
	target_zoom = 0.85
	var won := left_hp >= right_hp
	var winner_th: String = str(left_rooster["name_th"] if won else right_rooster["name_th"])
	var cosmetic_id := "COS_ROOSTER_CREST_%s" % (left_rooster["id"].to_upper() if won else "TRAINEE")
	summary_lbl.text = "ผู้ชนะ: %s!\nคะแนน: %d | รางวัล: %s (Cosmetic & Score Only)\n0 Silver / 0 EXP (ไม่มีการพนัน)" % [winner_th, player_score, cosmetic_id]
	summary_panel.visible = true
	Stage1Audio.play_sfx("sfx_thai_victory_fanfare_and_gong.wav")

	if ThaiLegendBridge:
		ThaiLegendBridge.emit_minigame_result(MINIGAME_ID, active_run_ref, player_score, elapsed, 0, {"cosmeticReward": cosmetic_id, "silver": 0, "exp": 0})


func _act_exit() -> void:
	minigame_closed.emit()
	queue_free()
