# FireForgeController.gd — MG_FORGE_FIRE (FIRE FORGE) 1:1 Master Spec
# 5-Stage Roadmap | 3-Strike Heat Timing Gauge (PERFECT 80ms / GOOD 180ms) + Water Quench
# Camera 1.0x Hearth / 1.18x Anvil Strike (+45ms Hitstop + 5px shake) / 1.12x Water Quench
# Economy: Atomic eventRefId via CORE08 Single Writer ONLY (never mutates Tamlueng/weapon tier locally)
extends Node2D
class_name FireForgeController

signal minigame_closed()

const MINIGAME_ID := "MG_FORGE_FIRE"
const STRIKE_COUNT := 3
const PERFECT_HALF_WINDOW := 0.08 # 16% center (80ms equivalent at 1.0s sweep)
const GOOD_HALF_WINDOW := 0.25  # 34% mid orange (180ms equivalent)
const HITSTOP_PERFECT_SEC := 0.045
const MICRO_SHAKE_PX := 5.0

var cam: Camera2D
var world: Node2D
var ui: CanvasLayer
var smith_sp: Sprite2D
var gauge_sp: Sprite2D
var lotus_sp: Sprite2D
var cursor_rect: ColorRect
var title_lbl: Label
var score_lbl: Label
var strike_btn: TextureButton
var quench_btn: TextureButton
var summary_panel: PanelContainer
var summary_lbl: Label

var atlas_smith: Dictionary = {}
var atlas_ui: Dictionary = {}
var tex_smith: Texture2D
var tex_ui: Texture2D

var phase: String = "STRIKE" # STRIKE, QUENCH, RESULT
var strike_idx: int = 0
var total_score: int = 0
var quenched: bool = false
var sweep_t: float = 0.0
var sweep_dir: float = 1.0
var cursor_norm: float = 0.5
var quench_timer: float = 1.5
var elapsed: float = 0.0
var target_zoom: float = 1.0
var hitstop_timer: float = 0.0
var shake_timer: float = 0.0
var run_seq: int = 0
var active_run_ref: String = ""
var selected_weapon: String = "WEP_H01_TRAINEE"


func _ready() -> void:
	_load_assets()
	_build_scene()
	_build_ui()
	start_forge()


func _load_assets() -> void:
	var f1 := FileAccess.open("res://assets/minigames/NPC_Blacksmith_Forge_Action_Sheet_atlas.json", FileAccess.READ)
	if f1:
		atlas_smith = JSON.parse_string(f1.get_as_text())
		f1.close()
	var f2 := FileAccess.open("res://assets/minigames/UI_11_FireForge_TimingGauge_Sheet_atlas.json", FileAccess.READ)
	if f2:
		atlas_ui = JSON.parse_string(f2.get_as_text())
		f2.close()
	tex_smith = load("res://assets/minigames/NPC_Blacksmith_Forge_Action_Sheet.png")
	tex_ui = load("res://assets/minigames/UI_11_FireForge_TimingGauge_Sheet.png")


func _build_scene() -> void:
	world = Node2D.new()
	add_child(world)

	var bg := Sprite2D.new()
	bg.texture = load("res://assets/bg/BG_01_CampTown_MainHub_Parallax.webp")
	bg.position = Vector2(640, 360)
	bg.scale = Vector2(1280.0 / float(bg.texture.get_width()), 720.0 / float(bg.texture.get_height()))
	bg.modulate = Color(0.75, 0.62, 0.52)
	world.add_child(bg)

	smith_sp = Sprite2D.new()
	smith_sp.texture = tex_smith
	smith_sp.region_enabled = true
	smith_sp.position = Vector2(640, 395)
	smith_sp.scale = Vector2(0.95, 0.95)
	smith_sp.z_index = 15
	world.add_child(smith_sp)

	cam = Camera2D.new()
	cam.position = Vector2(640, 360)
	cam.zoom = Vector2(1.0, 1.0)
	world.add_child(cam)
	cam.make_current()


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 15
	add_child(ui)

	title_lbl = Label.new()
	title_lbl.position = Vector2(220, 18)
	title_lbl.custom_minimum_size = Vector2(840, 38)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 22)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.52))
	ui.add_child(title_lbl)

	score_lbl = Label.new()
	score_lbl.position = Vector2(360, 56)
	score_lbl.custom_minimum_size = Vector2(560, 32)
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_lbl.add_theme_font_size_override("font_size", 18)
	ui.add_child(score_lbl)

	# Timing Gauge Container
	var gauge_holder := Control.new()
	gauge_holder.position = Vector2(306, 470)
	gauge_holder.size = Vector2(667, 150)
	ui.add_child(gauge_holder)

	var g_tex := AtlasTexture.new()
	g_tex.atlas = tex_ui
	var gf: Dictionary = atlas_ui.get("frames", {}).get("ui_forge_timing_gauge", {})
	if not gf.is_empty():
		g_tex.region = Rect2(gf["x"], gf["y"], gf["w"], gf["h"])

	var g_rect := TextureRect.new()
	g_rect.texture = g_tex
	g_rect.size = Vector2(667, 130)
	g_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	g_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gauge_holder.add_child(g_rect)

	# Heat bar visual + sweep cursor
	var bar_bg := ColorRect.new()
	bar_bg.position = Vector2(84, 52)
	bar_bg.size = Vector2(500, 22)
	bar_bg.color = Color(0.55, 0.12, 0.10, 0.85)
	gauge_holder.add_child(bar_bg)

	var good_zone := ColorRect.new()
	good_zone.position = Vector2(125, 0)
	good_zone.size = Vector2(250, 22)
	good_zone.color = Color(0.95, 0.52, 0.12, 0.90)
	bar_bg.add_child(good_zone)

	var perf_zone := ColorRect.new()
	perf_zone.position = Vector2(210, 0)
	perf_zone.size = Vector2(80, 22)
	perf_zone.color = Color(1.0, 0.88, 0.22, 0.98)
	bar_bg.add_child(perf_zone)

	cursor_rect = ColorRect.new()
	cursor_rect.position = Vector2(246, -6)
	cursor_rect.size = Vector2(8, 34)
	cursor_rect.color = Color.WHITE
	bar_bg.add_child(cursor_rect)

	# Hammer Strike & Water Quench Atlas Buttons
	strike_btn = _make_atlas_btn("ui_btn_hammer_strike", Vector2(1010, 500), Vector2(140, 140), _on_hammer_strike)
	quench_btn = _make_atlas_btn("ui_btn_water_quench", Vector2(130, 500), Vector2(140, 140), _on_water_quench)
	quench_btn.visible = false

	# Lotus Badge
	lotus_sp = Sprite2D.new()
	lotus_sp.texture = tex_ui
	lotus_sp.region_enabled = true
	var lf: Dictionary = atlas_ui.get("frames", {}).get("ui_badge_perfect_lotus", {})
	if not lf.is_empty():
		lotus_sp.region_rect = Rect2(lf["x"], lf["y"], lf["w"], lf["h"])
	lotus_sp.position = Vector2(640, 200)
	lotus_sp.scale = Vector2(0.55, 0.55)
	lotus_sp.visible = false
	ui.add_child(lotus_sp)

	var b_exit := Button.new()
	b_exit.text = "กลับค่ายทหารหลวง"
	b_exit.position = Vector2(24, 24)
	b_exit.pressed.connect(_exit_forge)
	ui.add_child(b_exit)

	summary_panel = PanelContainer.new()
	summary_panel.position = Vector2(330, 210)
	summary_panel.custom_minimum_size = Vector2(620, 240)
	summary_panel.visible = false
	ui.add_child(summary_panel)
	var sv := VBoxContainer.new()
	summary_panel.add_child(sv)
	summary_lbl = Label.new()
	summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary_lbl.add_theme_font_size_override("font_size", 20)
	sv.add_child(summary_lbl)
	var b_again := Button.new()
	b_again.text = "ตีดาบใหม่อีกครั้ง"
	b_again.pressed.connect(start_forge)
	sv.add_child(b_again)
	var b_camp := Button.new()
	b_camp.text = "กลับค่ายทหารหลวง"
	b_camp.pressed.connect(_exit_forge)
	sv.add_child(b_camp)


func _make_atlas_btn(frame_key: String, pos: Vector2, sz: Vector2, cb: Callable) -> TextureButton:
	var btn := TextureButton.new()
	var at := AtlasTexture.new()
	at.atlas = tex_ui
	var fd: Dictionary = atlas_ui.get("frames", {}).get(frame_key, {})
	if not fd.is_empty():
		at.region = Rect2(fd["x"], fd["y"], fd["w"], fd["h"])
	btn.texture_normal = at
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.position = pos
	btn.size = sz
	btn.pressed.connect(cb)
	ui.add_child(btn)
	return btn


func start_forge() -> void:
	run_seq += 1
	active_run_ref = "MG_FORGE_%d_%d" % [Time.get_ticks_msec(), run_seq]
	phase = "STRIKE"
	strike_idx = 0
	total_score = 0
	quenched = false
	elapsed = 0.0
	sweep_t = 0.0
	target_zoom = 1.0
	strike_btn.visible = true
	quench_btn.visible = false
	lotus_sp.visible = false
	summary_panel.visible = false
	_set_smith_frame("forge_raise_hammer")
	_refresh_labels()
	Stage1Audio.play_minigame_bgm(MINIGAME_ID)
	Stage1Audio.play_minigame_trigger(MINIGAME_ID, "bellows_heat_up")
	if ThaiLegendBridge:
		ThaiLegendBridge.emit_minigame_start(MINIGAME_ID, active_run_ref, {"weaponId": selected_weapon})


func _set_smith_frame(key: String) -> void:
	var fd: Dictionary = atlas_smith.get("frames", {}).get(key, {})
	if not fd.is_empty():
		smith_sp.region_rect = Rect2(fd["x"], fd["y"], fd["w"], fd["h"])


func _process(delta: float) -> void:
	if hitstop_timer > 0.0:
		hitstop_timer -= delta
		return
	elapsed += delta
	if shake_timer > 0.0:
		shake_timer -= delta
		cam.offset = Vector2(randf_range(-MICRO_SHAKE_PX, MICRO_SHAKE_PX), randf_range(-MICRO_SHAKE_PX, MICRO_SHAKE_PX))
	else:
		cam.offset = Vector2.ZERO
	cam.zoom = cam.zoom.lerp(Vector2(target_zoom, target_zoom), clampf(delta * 8.0, 0.0, 1.0))

	if phase == "STRIKE":
		sweep_t += delta * 1.45 * sweep_dir
		if sweep_t >= 1.0:
			sweep_t = 1.0
			sweep_dir = -1.0
		elif sweep_t <= 0.0:
			sweep_t = 0.0
			sweep_dir = 1.0
		cursor_norm = sweep_t
		cursor_rect.position.x = 500.0 * cursor_norm - 4.0
	elif phase == "QUENCH":
		quench_timer -= delta
		if quench_timer <= 0.0:
			_finish_forge()


func _on_hammer_strike() -> void:
	if phase != "STRIKE":
		return
	var dist := absf(cursor_norm - 0.5)
	_set_smith_frame("forge_slam_sparks")
	if dist <= PERFECT_HALF_WINDOW:
		total_score += 100
		target_zoom = 1.18
		hitstop_timer = HITSTOP_PERFECT_SEC
		shake_timer = 0.16
		lotus_sp.visible = true
		Stage1Audio.play_minigame_trigger(MINIGAME_ID, "hammer_perfect")
	elif dist <= GOOD_HALF_WINDOW:
		total_score += 60
		target_zoom = 1.10
		hitstop_timer = 0.025
		Stage1Audio.play_minigame_trigger(MINIGAME_ID, "hammer_good")
	else:
		Stage1Audio.play_minigame_trigger(MINIGAME_ID, "hammer_miss")

	strike_idx += 1
	_refresh_labels()
	if strike_idx >= STRIKE_COUNT:
		phase = "QUENCH"
		quench_timer = 1.5
		strike_btn.visible = false
		quench_btn.visible = true
		target_zoom = 1.12
		_refresh_labels()


func _on_water_quench() -> void:
	if phase != "QUENCH":
		return
	quenched = true
	quench_btn.visible = false
	_set_smith_frame("forge_quench_steam")
	Stage1Audio.play_minigame_trigger(MINIGAME_ID, "quench_water")
	_finish_forge()


func _finish_forge() -> void:
	phase = "RESULT"
	target_zoom = 1.0
	_set_smith_frame("forge_hold_enchanted_daab")
	var grade := "PERFECT" if (total_score >= 260 and quenched) else ("GOOD" if total_score >= 140 else "FAIL")
	if grade == "PERFECT":
		lotus_sp.visible = true
	Stage1Audio.play_minigame_trigger(MINIGAME_ID, "forge_complete_fanfare")
	summary_lbl.text = "ผลหลอมอาวุธ: %s (คะแนน %d / ชุบน้ำ: %s)\nส่งคำขออัปเกรด Atomic Receipt ผ่าน CORE08 แล้ว!" % [grade, total_score, "สำเร็จ" if quenched else "ไม่ทัน"]
	summary_panel.visible = true
	if ThaiLegendBridge:
		ThaiLegendBridge.emit_minigame_result(MINIGAME_ID, active_run_ref, total_score, elapsed, 0, {"weaponId": selected_weapon, "grade": grade, "quenched": quenched})


func _refresh_labels() -> void:
	title_lbl.text = "ตีดาบไฟอาคม (MG_FORGE_FIRE) — %s" % ("ตีค้อนจังหวะที่ %d/3" % mini(strike_idx + 1, STRIKE_COUNT) if phase == "STRIKE" else ("ชุบน้ำอาคมภายใน 1.5 วิ!" if phase == "QUENCH" else "สรุปผลหลอมศาสตรา"))
	score_lbl.text = "คะแนน: %d | PERFECT >= 260 + ชุบน้ำ" % total_score


func _exit_forge() -> void:
	minigame_closed.emit()
	queue_free()
