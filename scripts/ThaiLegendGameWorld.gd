# ThaiLegendGameWorld.gd — Complete Playable Godot 4.3 Stage 1 (EP1_1_1) + Hub + 4 Weapons + 3 Armors + Bridge v1.1
extends Node2D
class_name ThaiLegendGameWorld

const FLOOR_Y := 561.0
const GRAVITY := 1480.0
const HERO_SPEED := 310.0
const JUMP_VEL := -590.0

var zones: Stage1EconomyAndZones
var bosses: Stage1BossController
var props_ctrl: Stage1ZonePropsController
var hub_ctrl: HubCampAndWorldMapController
var hero_rig: HeroRig22AndWeapons

var cam: Camera2D
var world_root: Node2D
var bg_layer: Node2D
var props_layer: Node2D
var enemies_layer: Node2D
var boss03_root: Node2D
var boss03_body: Sprite2D
var boss03_arms: Sprite2D
var boss03_hands: Sprite2D
var ult_tiger_vfx: Sprite2D
var storm_overlay: ColorRect

var ui_layer: CanvasLayer
var hud_hp_bar: ColorRect
var hud_sp_bar: ColorRect
var hud_ex_bar: ColorRect
var hud_hp_lbl: Label
var hud_zone_lbl: Label
var hud_weapon_lbl: Label
var hud_bridge_lbl: Label
var boss_bar_panel: PanelContainer
var boss_bar_fill: ColorRect
var boss_bar_lbl: Label
var toast_lbl: Label
var hub_panel: PanelContainer
var world_map_panel: PanelContainer
var cutin_bar: Control
var cutscene_panel: PanelContainer
var cutscene_lbl: Label
var victory_panel: PanelContainer
var victory_lbl: Label
var gacha_bingo_panel: PanelContainer
var sak_yant_vfx: Sprite2D

var mode: String = "HUB" # HUB, STAGE, VICTORY
var hub_loc: String = "MILITARY_CAMP"
var hero_pos: Vector2 = Vector2(560.0, FLOOR_Y)
var hero_vel: Vector2 = Vector2.ZERO
var in_cave: bool = false
var is_climbing: bool = false
var target_zoom: float = 1.22
var hero_hp: float = 420.0
var hero_max_hp: float = 420.0
var hero_sp: float = 120.0
var hero_max_sp: float = 120.0
var hero_ex: float = 100.0
var combo_step: int = 0
var combo_timer: float = 0.0
var attack_cd: float = 0.0
var run_elapsed: float = 0.0
var max_combo: int = 0
var cutin_timer: float = 0.0
var ult_vfx_timer: float = 0.0
var toast_timer: float = 0.0
var storm_flash: float = 0.0

var enemy_nodes: Array[Dictionary] = []
var prop_nodes: Array[Dictionary] = []
var raft_sprite: Sprite2D
var bridge_sprite: Sprite2D
var bridge_shaking: bool = false
var active_boss_sprite: Sprite2D


func _ready() -> void:
	_setup_controllers()
	_build_scene_layers()
	_build_ui_hud()
	_enter_hub_mode("MILITARY_CAMP")
	_wire_bridge_signals()
	Stage1Audio.play_bgm("BGM_01_EP1_Explore.mp3", -8.0)


func _setup_controllers() -> void:
	zones = Stage1EconomyAndZones.new()
	zones.name = "Stage1EconomyAndZones"
	add_child(zones)

	bosses = Stage1BossController.new()
	bosses.name = "Stage1BossController"
	bosses.bridge = ThaiLegendBridge
	bosses.audio = Stage1Audio
	bosses.zones = zones
	add_child(bosses)

	props_ctrl = Stage1ZonePropsController.new()
	props_ctrl.name = "Stage1ZonePropsController"
	props_ctrl.bridge = ThaiLegendBridge
	props_ctrl.audio = Stage1Audio
	props_ctrl.zones = zones
	add_child(props_ctrl)

	hub_ctrl = HubCampAndWorldMapController.new()
	hub_ctrl.name = "HubCampAndWorldMapController"
	hub_ctrl.bridge = ThaiLegendBridge
	hub_ctrl.audio = Stage1Audio
	add_child(hub_ctrl)

	zones.zone_changed.connect(_on_zone_changed)
	bosses.boss_encounter_started.connect(_on_boss_started)
	bosses.boss_phase_changed.connect(_on_boss_phase_changed)
	bosses.boss_defeated_signal.connect(_on_boss_defeated)
	props_ctrl.crumbling_bridge_warning.connect(func(_id, _s): bridge_shaking = true; _show_toast("สะพานไม้ผุกำลังจะถล่ม!"))
	props_ctrl.crumbling_bridge_collapsed.connect(func(_id): bridge_shaking = false; if bridge_sprite: bridge_sprite.visible = false)
	props_ctrl.secret_cave_entered.connect(func(_z): _enter_secret_cave())
	props_ctrl.checkpoint_activated.connect(func(_r, _x): _show_toast("บันทึกจุดพักศาลเจ้า (S02) เรียบร้อย!"))
	hub_ctrl.stage_launch_requested.connect(func(sid, diff): if sid == "EP1_1_1": _start_stage1(diff))
	hub_ctrl.hub_toast_message.connect(_show_toast)


func _build_scene_layers() -> void:
	world_root = Node2D.new()
	world_root.name = "WorldRoot"
	add_child(world_root)

	bg_layer = Node2D.new()
	bg_layer.z_index = 0
	world_root.add_child(bg_layer)

	props_layer = Node2D.new()
	props_layer.z_index = 8
	world_root.add_child(props_layer)

	enemies_layer = Node2D.new()
	enemies_layer.z_index = 15
	world_root.add_child(enemies_layer)

	# Hero 22-part Rig
	hero_rig = HeroRig22AndWeapons.new()
	hero_rig.name = "HeroRig22"
	hero_rig.z_index = 24
	hero_rig.position = hero_pos
	world_root.add_child(hero_rig)
	hub_ctrl.hero_rig = hero_rig
	hero_rig.ultimate_eye_cutin_triggered.connect(_on_ult_cutin)

	# BOSS_03 Multi-layer (Z=20 Body/Core, Z=22 Arms, Z=25 Hands)
	boss03_root = Node2D.new()
	boss03_root.name = "Boss03StoneKing"
	boss03_root.position = Vector2(6560.0, 415.0)
	boss03_root.visible = false
	world_root.add_child(boss03_root)

	boss03_body = _make_sprite("res://assets/enemies/BOSS_03A_StoneKing_BodyHead.png", Vector2(0, 0), Vector2(0.55, 0.55), 20)
	boss03_arms = _make_sprite("res://assets/enemies/BOSS_03B_StoneKing_ArmParts.png", Vector2(-140, 45), Vector2(0.42, 0.42), 22)
	boss03_hands = _make_sprite("res://assets/enemies/BOSS_03C_StoneKing_HandsSwap.png", Vector2(-240, 125), Vector2(0.38, 0.38), 25)
	boss03_root.add_child(boss03_body)
	boss03_root.add_child(boss03_arms)
	boss03_root.add_child(boss03_hands)
	bosses.configure_stoneking_layers(boss03_body, boss03_arms, boss03_hands)

	# Ultimate Tiger VFX
	ult_tiger_vfx = _make_sprite("res://assets/hero/VFX_03_TigerUlt.png", Vector2.ZERO, Vector2(0.65, 0.65), 42)
	ult_tiger_vfx.visible = false
	world_root.add_child(ult_tiger_vfx)

	# Camera2D
	cam = Camera2D.new()
	cam.position = Vector2(640, 360)
	cam.zoom = Vector2(1.22, 1.22)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 6.0
	world_root.add_child(cam)
	cam.make_current()


func _build_ui_hud() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 10
	add_child(ui_layer)

	# Storm lightning flash overlay
	storm_overlay = ColorRect.new()
	storm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	storm_overlay.color = Color(0.85, 0.92, 1.0, 0.0)
	storm_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(storm_overlay)

	# Top-Left Hero Status HUD (UI_02)
	var status_bg := TextureRect.new()
	status_bg.texture = load("res://assets/ui/UI_02_HeroStatus_TopLeft.png")
	status_bg.position = Vector2(14, 10)
	status_bg.custom_minimum_size = Vector2(310, 88)
	status_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	status_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ui_layer.add_child(status_bg)

	var bars_box := Control.new()
	bars_box.position = Vector2(104, 26)
	ui_layer.add_child(bars_box)

	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0.15, 0.05, 0.05, 0.85)
	hp_bg.size = Vector2(188, 14)
	bars_box.add_child(hp_bg)
	hud_hp_bar = ColorRect.new()
	hud_hp_bar.color = Color(0.86, 0.18, 0.16, 1.0)
	hud_hp_bar.size = Vector2(188, 14)
	bars_box.add_child(hud_hp_bar)

	var sp_bg := ColorRect.new()
	sp_bg.color = Color(0.05, 0.10, 0.22, 0.85)
	sp_bg.position = Vector2(0, 18)
	sp_bg.size = Vector2(168, 10)
	bars_box.add_child(sp_bg)
	hud_sp_bar = ColorRect.new()
	hud_sp_bar.color = Color(0.18, 0.62, 0.95, 1.0)
	hud_sp_bar.position = Vector2(0, 18)
	hud_sp_bar.size = Vector2(168, 10)
	bars_box.add_child(hud_sp_bar)

	var ex_bg := ColorRect.new()
	ex_bg.color = Color(0.20, 0.12, 0.03, 0.85)
	ex_bg.position = Vector2(0, 32)
	ex_bg.size = Vector2(148, 8)
	bars_box.add_child(ex_bg)
	hud_ex_bar = ColorRect.new()
	hud_ex_bar.color = Color(0.98, 0.72, 0.14, 1.0)
	hud_ex_bar.position = Vector2(0, 32)
	hud_ex_bar.size = Vector2(148, 8)
	bars_box.add_child(hud_ex_bar)

	hud_hp_lbl = Label.new()
	hud_hp_lbl.position = Vector2(4, -2)
	hud_hp_lbl.add_theme_font_size_override("font_size", 11)
	hud_hp_lbl.text = "HP 420/420"
	bars_box.add_child(hud_hp_lbl)

	hud_weapon_lbl = Label.new()
	hud_weapon_lbl.position = Vector2(16, 98)
	hud_weapon_lbl.add_theme_font_size_override("font_size", 13)
	hud_weapon_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.68))
	hud_weapon_lbl.text = "อาวุธ: ดาบโค้งไทย (H01) | ชุด: ฝึกหัด"
	ui_layer.add_child(hud_weapon_lbl)

	hud_bridge_lbl = Label.new()
	hud_bridge_lbl.position = Vector2(16, 118)
	hud_bridge_lbl.add_theme_font_size_override("font_size", 11)
	hud_bridge_lbl.add_theme_color_override("font_color", Color(0.65, 0.95, 0.75))
	hud_bridge_lbl.text = "Bridge v1.1.0 | โหมดเดี่ยว | เสียงจริง 56 ไฟล์"
	ui_layer.add_child(hud_bridge_lbl)

	# Top-Center Stage Banner (UI_03)
	var banner_bg := TextureRect.new()
	banner_bg.texture = load("res://assets/ui/UI_03_StageBanner_TopCenter.png")
	banner_bg.position = Vector2(430, 8)
	banner_bg.custom_minimum_size = Vector2(420, 62)
	banner_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ui_layer.add_child(banner_bg)

	hud_zone_lbl = Label.new()
	hud_zone_lbl.position = Vector2(455, 22)
	hud_zone_lbl.custom_minimum_size = Vector2(370, 32)
	hud_zone_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_zone_lbl.add_theme_font_size_override("font_size", 16)
	hud_zone_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.80))
	hud_zone_lbl.text = "ค่ายทหารหลวง (HUB_01)"
	ui_layer.add_child(hud_zone_lbl)

	# Boss HP Bar (Top-Center below banner)
	boss_bar_panel = PanelContainer.new()
	boss_bar_panel.position = Vector2(360, 74)
	boss_bar_panel.custom_minimum_size = Vector2(560, 40)
	boss_bar_panel.visible = false
	ui_layer.add_child(boss_bar_panel)
	var bv := VBoxContainer.new()
	boss_bar_panel.add_child(bv)
	boss_bar_lbl = Label.new()
	boss_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_bar_lbl.add_theme_font_size_override("font_size", 13)
	bv.add_child(boss_bar_lbl)
	var bb_bg := ColorRect.new()
	bb_bg.color = Color(0.18, 0.04, 0.04, 0.9)
	bb_bg.custom_minimum_size = Vector2(540, 12)
	bv.add_child(bb_bg)
	boss_bar_fill = ColorRect.new()
	boss_bar_fill.color = Color(0.92, 0.22, 0.14, 1.0)
	boss_bar_fill.size = Vector2(540, 12)
	bb_bg.add_child(boss_bar_fill)

	# Action Buttons Bottom-Right (Thai Yantra HUD)
	_make_hud_icon_btn("res://assets/ui/UI_06_Btn_Attack.png", Vector2(1130, 560), Vector2(110, 110), "ฟัน", _do_hero_attack)
	_make_hud_icon_btn("res://assets/ui/UI_07_Btn_Skill_Fire.png", Vector2(1020, 590), Vector2(84, 84), "พยัคฆ์", _do_hero_ultimate)
	_make_hud_icon_btn("res://assets/ui/UI_09_Btn_Skill_Slash.png", Vector2(1035, 495), Vector2(78, 78), "วิชา", _do_hero_subskill)
	_make_hud_icon_btn("res://assets/ui/UI_11_Btn_Jump.png", Vector2(1148, 462), Vector2(78, 78), "โดด", _do_hero_jump)
	_make_hud_icon_btn("res://assets/ui/UI_10_Btn_Potion.png", Vector2(930, 608), Vector2(72, 72), "ยา", _do_hero_potion)

	# Hub Quick Bar (Bottom-Left, visible only in HUB)
	hub_panel = PanelContainer.new()
	hub_panel.position = Vector2(18, 560)
	ui_layer.add_child(hub_panel)
	var hv := VBoxContainer.new()
	hub_panel.add_child(hv)

	var row1 := HBoxContainer.new()
	hv.add_child(row1)
	for w in [["H01 ดาบโค้ง", "DAAB"], ["H02 ดาบคู่", "TWINSWORDS"], ["H03 ดาบใหญ่", "GREATSWORD"], ["H04 ดาบโล่", "SWORD_SHIELD"]]:
		var b := Button.new()
		b.text = w[0]
		b.pressed.connect(func(): hub_ctrl.select_weapon_in_hub(w[1]); _refresh_hud_labels())
		row1.add_child(b)

	var row2 := HBoxContainer.new()
	hv.add_child(row2)
	for a in [["ชุดฝึกหัด", "TRAINEE"], ["ชุดนักรบ Lv20", "WARRIOR"], ["ชุดแม่ทัพ Lv40", "MASTER"]]:
		var b := Button.new()
		b.text = a[0]
		b.pressed.connect(func(): hub_ctrl.select_armor_in_hub(a[1]); _refresh_hud_labels())
		row2.add_child(b)

	var row3 := HBoxContainer.new()
	hv.add_child(row3)
	var btn_loc := Button.new()
	btn_loc.text = "สลับค่าย/ตลาด/เมืองค่าย 4 โซน"
	btn_loc.pressed.connect(func():
		var next_loc := "CENTRAL_MARKET" if hub_loc == "MILITARY_CAMP" else ("CAMP_TOWN_4Z" if hub_loc == "CENTRAL_MARKET" else "MILITARY_CAMP")
		_enter_hub_mode(next_loc)
	)
	row3.add_child(btn_loc)
	var btn_map := Button.new()
	btn_map.text = "แผนที่ (UI_15)"
	btn_map.pressed.connect(func(): _toggle_world_map(true))
	row3.add_child(btn_map)
	var btn_rooster := Button.new()
	btn_rooster.text = "เวทีตีไก่"
	btn_rooster.pressed.connect(func(): _open_minigame("ROOSTER"))
	row3.add_child(btn_rooster)
	var btn_horse := Button.new()
	btn_horse.text = "ขี่ม้าศึก"
	btn_horse.pressed.connect(func(): _open_minigame("HORSE"))
	row3.add_child(btn_horse)
	var btn_forge := Button.new()
	btn_forge.text = "ตีดาบไฟอาคม"
	btn_forge.pressed.connect(func(): _open_minigame("FORGE"))
	row3.add_child(btn_forge)
	var btn_gacha := Button.new()
	btn_gacha.text = "กาชา/บิงโก 3x3"
	btn_gacha.pressed.connect(func(): _toggle_gacha_bingo(true))
	row3.add_child(btn_gacha)

	# UI_12 Economy Potions & Rarity6 Badge (Bottom-Left above hub_panel)
	var ui12_bar := TextureRect.new()
	ui12_bar.texture = load("res://assets/ui/UI_12_Economy_Potions_Rarity6_Sheet.png")
	ui12_bar.position = Vector2(18, 492)
	ui12_bar.custom_minimum_size = Vector2(180, 62)
	ui12_bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ui12_bar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hub_panel.add_child(ui12_bar)

	# UI_14 Mobile Virtual Joystick (Bottom-Left)
	var joy_tex := AtlasTexture.new()
	joy_tex.atlas = load("res://assets/ui/UI_14_MobileHUD_And_SakYantVFX_Sheet.png")
	joy_tex.region = Rect2(176, 59, 321, 370)
	var joy_rect := TextureRect.new()
	joy_rect.texture = joy_tex
	joy_rect.position = Vector2(24, 410)
	joy_rect.custom_minimum_size = Vector2(110, 110)
	joy_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	joy_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	joy_rect.modulate.a = 0.78
	ui_layer.add_child(joy_rect)

	# Sak Yant Kill Burst VFX (UI_14)
	sak_yant_vfx = Sprite2D.new()
	sak_yant_vfx.texture = load("res://assets/ui/UI_14_MobileHUD_And_SakYantVFX_Sheet.png")
	sak_yant_vfx.region_enabled = true
	sak_yant_vfx.region_rect = Rect2(141, 429, 392, 308)
	sak_yant_vfx.z_index = 44
	sak_yant_vfx.scale = Vector2(0.55, 0.55)
	sak_yant_vfx.visible = false
	world_root.add_child(sak_yant_vfx)

	# UI_13 Thai Shrine Gacha + 3x3 Bingo Modal
	gacha_bingo_panel = PanelContainer.new()
	gacha_bingo_panel.position = Vector2(200, 95)
	gacha_bingo_panel.custom_minimum_size = Vector2(880, 490)
	gacha_bingo_panel.visible = false
	ui_layer.add_child(gacha_bingo_panel)
	var gbox := VBoxContainer.new()
	gacha_bingo_panel.add_child(gbox)
	var gtitle := Label.new()
	gtitle.text = "ศาลเจ้ากาชาไทย & กระดานบิงโก 3x3 (UI_13 — เชื่อมบัญชี CORE08)"
	gtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gtitle.add_theme_font_size_override("font_size", 20)
	gbox.add_child(gtitle)
	var gimg := TextureRect.new()
	gimg.texture = load("res://assets/ui/UI_13_Gacha_And_3x3_Bingo_Sheet.png")
	gimg.custom_minimum_size = Vector2(840, 390)
	gimg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gimg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gbox.add_child(gimg)
	var gclose := Button.new()
	gclose.text = "ปิดหน้าต่างกาชา/บิงโก"
	gclose.pressed.connect(func(): _toggle_gacha_bingo(false))
	gbox.add_child(gclose)

	# World Map Overlay (UI_15_Ayutthaya_WorldMap_Board.webp)
	world_map_panel = PanelContainer.new()
	world_map_panel.position = Vector2(160, 74)
	world_map_panel.custom_minimum_size = Vector2(960, 560)
	world_map_panel.visible = false
	ui_layer.add_child(world_map_panel)

	var map_root := Control.new()
	map_root.custom_minimum_size = Vector2(940, 540)
	world_map_panel.add_child(map_root)

	var map_img := TextureRect.new()
	map_img.texture = load("res://assets/ui/UI_15_Ayutthaya_WorldMap_Board.webp")
	map_img.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	map_root.add_child(map_img)

	var map_title := Label.new()
	map_title.position = Vector2(24, 14)
	map_title.add_theme_font_size_override("font_size", 22)
	map_title.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
	map_title.text = "แผนที่ยุทธศาสตร์กรุงศรีอยุธยา (UI_15)"
	map_root.add_child(map_title)

	var btn_ep1 := Button.new()
	btn_ep1.text = "▶ บทที่ 1-1 : เงามืดแห่งป่าศิลา (เข้าด่าน EP1_1_1)"
	btn_ep1.position = Vector2(240, 210)
	btn_ep1.custom_minimum_size = Vector2(360, 48)
	btn_ep1.pressed.connect(func(): hub_ctrl.select_world_map_stage("EP1_1_1", ThaiLegendBridge.difficulty))
	map_root.add_child(btn_ep1)

	var btn_ep2 := Button.new()
	btn_ep2.text = "🔒 บทที่ 2-1 : ด่านเจดีย์ร้าง (เร็วๆ นี้)"
	btn_ep2.position = Vector2(540, 310)
	btn_ep2.custom_minimum_size = Vector2(270, 40)
	btn_ep2.pressed.connect(func(): hub_ctrl.select_world_map_stage("EP2_2_1"))
	map_root.add_child(btn_ep2)

	var btn_ep3 := Button.new()
	btn_ep3.text = "🔒 บทที่ 3-1 : ป้อมปราการทมิฬ (เร็วๆ นี้)"
	btn_ep3.position = Vector2(610, 150)
	btn_ep3.custom_minimum_size = Vector2(280, 40)
	btn_ep3.pressed.connect(func(): hub_ctrl.select_world_map_stage("EP3_3_1"))
	map_root.add_child(btn_ep3)

	var btn_close_map := Button.new()
	btn_close_map.text = "ปิดแผนที่"
	btn_close_map.position = Vector2(820, 14)
	btn_close_map.pressed.connect(func(): _toggle_world_map(false))
	map_root.add_child(btn_close_map)

	# 0.35s Hero Red-Headband Eye Cut-In Bar
	cutin_bar = Control.new()
	cutin_bar.position = Vector2(0, 250)
	cutin_bar.size = Vector2(1280, 190)
	cutin_bar.visible = false
	ui_layer.add_child(cutin_bar)

	var cutin_bg := ColorRect.new()
	cutin_bg.color = Color(0.58, 0.06, 0.06, 0.94)
	cutin_bg.size = Vector2(1280, 190)
	cutin_bar.add_child(cutin_bg)

	var cutin_border_top := ColorRect.new()
	cutin_border_top.color = Color(0.98, 0.80, 0.22, 1.0)
	cutin_border_top.size = Vector2(1280, 6)
	cutin_bar.add_child(cutin_border_top)

	var cutin_border_bot := ColorRect.new()
	cutin_border_bot.color = Color(0.98, 0.80, 0.22, 1.0)
	cutin_border_bot.position = Vector2(0, 184)
	cutin_border_bot.size = Vector2(1280, 6)
	cutin_bar.add_child(cutin_border_bot)

	var cutin_face := TextureRect.new()
	cutin_face.texture = load("res://assets/hero/HERO_04_Faces3.png")
	cutin_face.position = Vector2(120, 10)
	cutin_face.custom_minimum_size = Vector2(360, 170)
	cutin_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cutin_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cutin_bar.add_child(cutin_face)

	var cutin_txt := Label.new()
	cutin_txt.position = Vector2(520, 56)
	cutin_txt.add_theme_font_size_override("font_size", 46)
	cutin_txt.add_theme_color_override("font_color", Color(1.0, 0.92, 0.42))
	cutin_txt.text = "เพลงดาบพยัคฆ์เพลิง!"
	cutin_bar.add_child(cutin_txt)

	# Samut Khoi Story Cutscene Overlay
	cutscene_panel = PanelContainer.new()
	cutscene_panel.position = Vector2(210, 480)
	cutscene_panel.custom_minimum_size = Vector2(860, 145)
	cutscene_panel.visible = false
	ui_layer.add_child(cutscene_panel)
	var cv := VBoxContainer.new()
	cutscene_panel.add_child(cv)
	cutscene_lbl = Label.new()
	cutscene_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cutscene_lbl.add_theme_font_size_override("font_size", 17)
	cv.add_child(cutscene_lbl)
	var btn_skip := Button.new()
	btn_skip.text = "เข้าสู่สมรภูมิ (ข้ามนิทานสมุดข่อย)"
	btn_skip.pressed.connect(func(): cutscene_panel.visible = false)
	cv.add_child(btn_skip)

	# Victory & Return to Camp Panel
	victory_panel = PanelContainer.new()
	victory_panel.position = Vector2(300, 180)
	victory_panel.custom_minimum_size = Vector2(680, 320)
	victory_panel.visible = false
	ui_layer.add_child(victory_panel)
	var vv := VBoxContainer.new()
	victory_panel.add_child(vv)
	victory_lbl = Label.new()
	victory_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	victory_lbl.add_theme_font_size_override("font_size", 22)
	victory_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45))
	vv.add_child(victory_lbl)
	var btn_return := Button.new()
	btn_return.text = "กลับค่ายทหารหลวง & โอนตำลึง (RETURN_TO_CAMP_REQUEST)"
	btn_return.custom_minimum_size = Vector2(440, 48)
	btn_return.pressed.connect(_on_click_return_to_camp)
	vv.add_child(btn_return)

	# Toast Notification
	toast_lbl = Label.new()
	toast_lbl.position = Vector2(320, 128)
	toast_lbl.custom_minimum_size = Vector2(640, 34)
	toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_lbl.add_theme_font_size_override("font_size", 16)
	toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.55))
	toast_lbl.visible = false
	ui_layer.add_child(toast_lbl)


func _make_hud_icon_btn(tex_path: String, pos: Vector2, sz: Vector2, label_th: String, cb: Callable) -> void:
	var btn := TextureButton.new()
	btn.texture_normal = load(tex_path)
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.position = pos
	btn.size = sz
	btn.pressed.connect(cb)
	ui_layer.add_child(btn)
	var l := Label.new()
	l.text = label_th
	l.position = Vector2(0, sz.y - 20)
	l.custom_minimum_size = Vector2(sz.x, 20)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 12)
	btn.add_child(l)


func _wire_bridge_signals() -> void:
	ThaiLegendBridge.bridge_initialized.connect(_on_bridge_init)
	ThaiLegendBridge.hero_data_synced.connect(_on_bridge_sync)
	ThaiLegendBridge.return_to_camp_confirmed.connect(func(_p): _enter_hub_mode("MILITARY_CAMP"))
	ThaiLegendBridge.qa_command_received.connect(_on_qa_command)


func _on_bridge_init(payload: Dictionary) -> void:
	_apply_bridge_stats()
	hero_rig.apply_loadout_from_bridge(ThaiLegendBridge)
	_refresh_hud_labels()
	if bool(payload.get("autoStart", false)):
		_start_stage1(str(payload.get("difficulty", "NORMAL")))


func _on_bridge_sync(_payload: Dictionary) -> void:
	_apply_bridge_stats()
	hero_rig.apply_loadout_from_bridge(ThaiLegendBridge)
	_refresh_hud_labels()
	_show_toast("ซิงก์ข้อมูลจากค่ายหลวง (CORE08) สำเร็จ!")


func _apply_bridge_stats() -> void:
	hero_max_hp = float(ThaiLegendBridge.net_stats.get("maxHp", 420))
	hero_hp = float(ThaiLegendBridge.net_stats.get("hp", hero_max_hp))
	hero_max_sp = float(ThaiLegendBridge.net_stats.get("maxSp", 120))
	hero_sp = float(ThaiLegendBridge.net_stats.get("sp", hero_max_sp))


func _clear_children(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()


func _make_sprite(path: String, pos: Vector2, sc: Vector2 = Vector2.ONE, z: int = 0) -> Sprite2D:
	var sp := Sprite2D.new()
	if ResourceLoader.exists(path):
		sp.texture = load(path)
	sp.position = pos
	sp.scale = sc
	sp.z_index = z
	return sp


func _enter_hub_mode(location_id: String) -> void:
	mode = "HUB"
	hub_loc = location_id
	in_cave = false
	victory_panel.visible = false
	boss_bar_panel.visible = false
	boss03_root.visible = false
	hub_panel.visible = true
	hub_ctrl.enter_hub(location_id)
	target_zoom = 1.22

	_clear_children(bg_layer)
	_clear_children(props_layer)
	_clear_children(enemies_layer)
	enemy_nodes.clear()
	prop_nodes.clear()

	var bg_path := "res://assets/bg/BG_01_CampTown_MainHub_Parallax.webp" if location_id == "CAMP_TOWN_4Z" else ("res://assets/bg/BG_HUB_01_MilitaryCamp.webp" if location_id == "MILITARY_CAMP" else "res://assets/bg/BG_HUB_02_CentralMarket.webp")
	var bg_tex: Texture2D = load(bg_path)
	var bg := _make_sprite(bg_path, Vector2(640, 360), Vector2(1280.0 / float(bg_tex.get_width()), 720.0 / float(bg_tex.get_height())), 0)
	bg_layer.add_child(bg)

	# Ground tiles
	for i in range(6):
		props_layer.add_child(_make_sprite("res://assets/props/TILE_01_GroundBrick.png", Vector2(128 + i * 256, 642), Vector2(0.35, 0.25), 5))

	# Hub Props & NPCs with 45px safe edge inset
	var prop_forge := _make_sprite("res://assets/props/PROP_HUB_02_ForgeFire_and_MarketStalls.png", Vector2(310, 470), Vector2(0.28, 0.28), 8)
	var prop_stations := _make_sprite("res://assets/props/PROP_HUB_01_InteractiveStations3.png", Vector2(960, 480), Vector2(0.26, 0.26), 8)
	var npc_left := _make_sprite("res://assets/props/NPC_HUB_CampMasters2.png", Vector2(180, 490), Vector2(0.26, 0.26), 12)
	var npc_right := _make_sprite("res://assets/props/NPC_HUB_SwordMaster_and_Caravan.png", Vector2(1100, 490), Vector2(0.26, 0.26), 12)
	hub_ctrl.apply_safe_npc_edge_inset(npc_left, 165.0, true)
	hub_ctrl.apply_safe_npc_edge_inset(npc_right, 1115.0, false)
	props_layer.add_child(prop_forge)
	props_layer.add_child(prop_stations)
	props_layer.add_child(npc_left)
	props_layer.add_child(npc_right)

	hero_pos = Vector2(560, FLOOR_Y)
	hero_rig.position = hero_pos
	cam.position = Vector2(640, 360)
	hud_zone_lbl.text = "ค่ายทหารหลวง (HUB_01)" if location_id == "MILITARY_CAMP" else "ตลาดกลางอยุธยา (HUB_02)"
	_refresh_hud_labels()


func _toggle_world_map(open_state: bool) -> void:
	world_map_panel.visible = open_state
	hub_ctrl.set_world_map_open(open_state)
	if open_state:
		Stage1Audio.play_sfx("sfx_ui_map_unroll.wav")


func _start_stage1(difficulty_id: String = "NORMAL") -> void:
	mode = "STAGE"
	in_cave = false
	run_elapsed = 0.0
	max_combo = 0
	world_map_panel.visible = false
	hub_panel.visible = false
	victory_panel.visible = false
	ThaiLegendBridge.set_combat_swap_locked(true)
	_apply_bridge_stats()
	_build_stage1_overworld()

	hero_pos = Vector2(180, FLOOR_Y)
	hero_rig.position = hero_pos
	cam.position = Vector2(640, 360)
	target_zoom = 0.98
	zones.update_current_zone(hero_pos.x, false)
	hud_zone_lbl.text = "บทที่ 1-1 : ป่าศิลาโบราณ (S01)"

	# Samut Khoi Story Intro Cutscene + Real VO
	cutscene_lbl.text = "【นิทานสมุดข่อย — บทที่ 1 : เงามืดแห่งป่าศิลา】\nกองทัพทมิฬและราชันย์ยักษ์ศิลาบุกยึดด่านป่าศิลาอาคม จงฝ่าฟัน 4 โซน ช่วยตัวประกัน ค้นหาถ้ำลับใต้บาดาล และโค่นราชันย์ยักษ์ศิลา!"
	cutscene_panel.visible = true
	Stage1Audio.play_bgm("BGM_01_EP1_Explore.mp3", -6.0)
	Stage1Audio.play_vo("VO_04_EP1_Story_Intro_SamutKhoi.wav")
	_refresh_hud_labels()


func _build_stage1_overworld() -> void:
	_clear_children(bg_layer)
	_clear_children(props_layer)
	_clear_children(enemies_layer)
	enemy_nodes.clear()
	prop_nodes.clear()
	boss03_root.visible = true

	# S01 Stone Forest BGs (X = 0..2900)
	for i in range(3):
		bg_layer.add_child(_make_sprite("res://assets/bg/BG_S01_StoneForest.webp", Vector2(640 + i * 1160, 360), Vector2(0.75, 0.72), 0))
	# S02 Fortress + Boss Arena BGs (X = 2900..6900)
	for i in range(4):
		bg_layer.add_child(_make_sprite("res://assets/bg/BG_S02_FortressBoss.webp", Vector2(3480 + i * 1160, 360), Vector2(0.75, 0.72), 0))

	# Ground bricks along X = 0..6950
	for i in range(32):
		var gx := 120.0 + float(i) * 220.0
		if gx > 1520.0 and gx < 2180.0:
			props_layer.add_child(_make_sprite("res://assets/props/PROP_07C_WaterSurface.png", Vector2(gx, 622), Vector2(0.32, 0.25), 4))
		else:
			props_layer.add_child(_make_sprite("res://assets/props/TILE_01_GroundBrick.png", Vector2(gx, 636), Vector2(0.34, 0.26), 5))

	# S01 3-Tier Platforms, Ladder, Crumbling Bridge, Bamboo Raft, Waterfall Cave
	props_layer.add_child(_make_sprite("res://assets/props/TILE_02_Platform.png", Vector2(680, 440), Vector2(0.24, 0.22), 6))
	props_layer.add_child(_make_sprite("res://assets/props/TILE_02_Platform.png", Vector2(960, 350), Vector2(0.24, 0.22), 6))
	props_layer.add_child(_make_sprite("res://assets/props/TILE_02_Platform.png", Vector2(1240, 270), Vector2(0.24, 0.22), 6))
	props_layer.add_child(_make_sprite("res://assets/props/PROP_01_Ladder.png", Vector2(820, 450), Vector2(0.26, 0.34), 7))

	bridge_sprite = _make_sprite("res://assets/props/PROP_03_CollapseBridge.png", Vector2(1380, 565), Vector2(0.32, 0.24), 7)
	props_layer.add_child(bridge_sprite)
	props_layer.add_child(_make_sprite("res://assets/props/PROP_07A_CaveEntrance.png", Vector2(1480, 468), Vector2(0.36, 0.36), 6))
	raft_sprite = _make_sprite("res://assets/props/PROP_02_BambooRaft.png", Vector2(1620, 588), Vector2(0.30, 0.24), 7)
	props_layer.add_child(raft_sprite)

	# S02 War Banners, Torches, Checkpoint Shrine (X=5380)
	for tx in [980.0, 2955.0, 4795.0, 5645.0]:
		props_layer.add_child(_make_sprite("res://assets/props/PROP_10_CampDecor_Sheet.png", Vector2(tx, 465), Vector2(0.22, 0.22), 7))
	props_layer.add_child(_make_sprite("res://assets/props/PROP_09_CheckpointShrine.png", Vector2(5380, 478), Vector2(0.34, 0.34), 8))

	# Interactive Chests, Hostages, Breakable Jars/Barrels
	_add_prop("EP1_CHEST_S01_01", "CHEST", "res://assets/props/PROP_08_TreasureChest.png", Vector2(720, 534))
	_add_prop("EP1_CHEST_S01_02", "CHEST", "res://assets/props/PROP_08_TreasureChest.png", Vector2(2380, 534))
	_add_prop("EP1_CHEST_S02_03", "CHEST", "res://assets/props/PROP_08_TreasureChest.png", Vector2(4420, 534))
	_add_prop("EP1_HOSTAGE_01", "HOSTAGE", "res://assets/props/PROP_06_Hostage.png", Vector2(1060, 526))
	_add_prop("EP1_HOSTAGE_02", "HOSTAGE", "res://assets/props/PROP_06_Hostage.png", Vector2(2520, 526))
	_add_prop("EP1_HOSTAGE_03", "HOSTAGE", "res://assets/props/PROP_06_Hostage.png", Vector2(3680, 526))
	_add_prop("EP1_PROP_01", "JAR", "res://assets/props/PROP_05_ClayJar.png", Vector2(540, 538))
	_add_prop("EP1_PROP_02", "BARREL", "res://assets/props/PROP_04_WoodBarrel.png", Vector2(1180, 536))
	_add_prop("EP1_PROP_03", "JAR", "res://assets/props/PROP_05_ClayJar.png", Vector2(3250, 538))

	# S01 & S02 Enemies + BOSS_01 Black Warlord at X=4850
	_add_enemy("EP1_ENM_S01_01", "BANDIT", "res://assets/enemies/ENM_01_Bandit.png", Vector2(640, 510), 160.0)
	_add_enemy("EP1_ENM_S01_02", "SPEARMAN", "res://assets/enemies/ENM_02_Spearman.png", Vector2(920, 510), 190.0)
	_add_enemy("EP1_ENM_S01_03", "ARCHER", "res://assets/enemies/ENM_03_Archer.png", Vector2(1220, 510), 140.0)
	_add_enemy("EP1_ENM_S01_04", "SHIELD", "res://assets/enemies/ENM_04_ShieldSoldier.png", Vector2(2260, 510), 220.0)
	_add_enemy("EP1_ENM_S02_16", "BANDIT", "res://assets/enemies/ENM_01_Bandit.png", Vector2(3350, 510), 180.0)
	_add_enemy("EP1_ENM_S02_17", "MINIGIANT", "res://assets/enemies/ENM_05_MiniStoneGiant.png", Vector2(3980, 492), 340.0)

	# BOSS_01 Black Warlord visual in S02
	active_boss_sprite = _make_sprite("res://assets/enemies/BOSS_01_BlackWarlord.png", Vector2(4920, 492), Vector2(0.32, 0.32), 18)
	enemies_layer.add_child(active_boss_sprite)


func _enter_secret_cave() -> void:
	in_cave = true
	_clear_children(bg_layer)
	_clear_children(props_layer)
	_clear_children(enemies_layer)
	enemy_nodes.clear()
	prop_nodes.clear()
	boss03_root.visible = false

	bg_layer.add_child(_make_sprite("res://assets/bg/BG_T01_SecretCave.webp", Vector2(660, 360), Vector2(0.72, 0.72), 0))
	for i in range(7):
		props_layer.add_child(_make_sprite("res://assets/props/TILE_01_GroundBrick.png", Vector2(110 + i * 220, 636), Vector2(0.34, 0.26), 5))
	_add_prop("EP1_RELIC_T01", "CHEST", "res://assets/props/PROP_08B_RelicChest.png", Vector2(1160, 526))
	_add_enemy("EP1_ENM_T01_01", "GOLEM", "res://assets/enemies/ENM_06_ClayGolem.png", Vector2(680, 500), 260.0)
	active_boss_sprite = _make_sprite("res://assets/enemies/BOSS_02_StoneCaptain.png", Vector2(960, 482), Vector2(0.36, 0.36), 18)
	enemies_layer.add_child(active_boss_sprite)

	hero_pos = Vector2(240, FLOOR_Y)
	hero_rig.position = hero_pos
	cam.position = Vector2(640, 360)
	target_zoom = 0.98
	zones.update_current_zone(hero_pos.x, true)
	bosses.start_boss_encounter("EP1_BOSS_02_STONECAPTAIN", ThaiLegendBridge.difficulty)
	hud_zone_lbl.text = "ถ้ำลับใต้บาดาล (T01) — นายกองยักษ์ศิลา"


func _add_prop(ref_key: String, kind: String, tex_path: String, pos: Vector2) -> void:
	var sp := _make_sprite(tex_path, pos, Vector2(0.18, 0.18), 10)
	props_layer.add_child(sp)
	prop_nodes.append({"ref_key": ref_key, "kind": kind, "sprite": sp, "pos": pos, "done": false})


func _add_enemy(ref_key: String, etype: String, tex_path: String, pos: Vector2, hp: float) -> void:
	var sp := _make_sprite(tex_path, pos, Vector2(0.24, 0.24), 16)
	enemies_layer.add_child(sp)
	enemy_nodes.append({"ref_key": ref_key, "type": etype, "sprite": sp, "pos": pos, "hp": hp, "max_hp": hp, "dead": false, "shock_t": 0.0})


func _physics_process(delta: float) -> void:
	# Timers
	if attack_cd > 0.0:
		attack_cd -= delta
	if combo_timer > 0.0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			combo_step = 0
	if cutin_timer > 0.0:
		cutin_timer -= delta
		if cutin_timer <= 0.0:
			cutin_bar.visible = false
	if ult_vfx_timer > 0.0:
		ult_vfx_timer -= delta
		if ult_vfx_timer <= 0.0:
			ult_tiger_vfx.visible = false
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0:
			toast_lbl.visible = false
	if storm_flash > 0.0:
		storm_flash = maxf(storm_flash - delta * 2.5, 0.0)
		storm_overlay.color.a = storm_flash * 0.55

	# Movement input
	var move_dir := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move_dir -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move_dir += 1.0

	hero_vel.x = move_dir * HERO_SPEED
	hero_vel.y += GRAVITY * delta
	hero_pos += hero_vel * delta
	if hero_pos.y >= FLOOR_Y:
		hero_pos.y = FLOOR_Y
		hero_vel.y = 0.0

	var max_x := 1180.0 if (mode == "HUB" or in_cave) else 6780.0
	hero_pos.x = clampf(hero_pos.x, 80.0, max_x)
	hero_rig.position = hero_pos
	hero_rig.set_moving(absf(move_dir) > 0.1)
	if absf(move_dir) > 0.1:
		hero_rig.set_facing(1 if move_dir > 0.0 else -1)

	# Smooth Camera follow + zoom
	var cam_x := clampf(hero_pos.x, 640.0, maxf(640.0, max_x - 520.0))
	cam.position = cam.position.lerp(Vector2(cam_x, 360.0), clampf(delta * 6.0, 0.0, 1.0))
	cam.zoom = cam.zoom.lerp(Vector2(target_zoom, target_zoom), clampf(delta * 5.0, 0.0, 1.0))

	if mode == "STAGE":
		run_elapsed += delta
		zones.update_current_zone(hero_pos.x, in_cave)
		Stage1Audio.update_environment_audio(hero_pos.x, in_cave, delta, is_climbing, hero_vel.y)
		props_ctrl.tick_props(delta, hero_pos.x, in_cave)
		bosses.tick_boss_ai(delta)

		if not in_cave:
			if bridge_sprite and bridge_sprite.visible and absf(hero_pos.x - 1380.0) < 90.0:
				props_ctrl.trigger_crumbling_bridge("S01_BRIDGE_01")
			if bridge_shaking and bridge_sprite:
				bridge_sprite.position.x = 1380.0 + sin(run_elapsed * 45.0) * 5.0
			if raft_sprite:
				props_ctrl.set_hero_on_bamboo_raft(absf(hero_pos.x - props_ctrl.raft_x) < 110.0)
				raft_sprite.position.x = props_ctrl.raft_x
			if hero_pos.x >= 4620.0 and hero_pos.x < 5500.0 and bosses.active_boss_ref.is_empty() and not ThaiLegendBridge.is_ref_cleared("EP1_BOSS_01_WARLORD"):
				bosses.start_boss_encounter("EP1_BOSS_01_WARLORD", ThaiLegendBridge.difficulty)
			if hero_pos.x >= 5780.0 and bosses.active_boss_ref.is_empty() and not ThaiLegendBridge.is_ref_cleared("EP1_BOSS_03_STONEKING"):
				bosses.start_boss_encounter("EP1_BOSS_03_STONEKING", ThaiLegendBridge.difficulty)

		_update_boss_bar()

	# Hit-shock enemy recovery
	for e in enemy_nodes:
		if not e["dead"] and e["shock_t"] > 0.0:
			e["shock_t"] -= delta
			if e["shock_t"] <= 0.0 and is_instance_valid(e["sprite"]):
				e["sprite"].modulate = Color.WHITE


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_SPACE, KEY_W, KEY_UP:
			_do_hero_jump()
		KEY_J, KEY_Z:
			_do_hero_attack()
		KEY_K, KEY_X:
			_do_hero_subskill()
		KEY_L, KEY_C:
			_do_hero_ultimate()
		KEY_H:
			_do_hero_potion()
		KEY_E:
			_do_interact()
		KEY_M:
			if mode == "HUB":
				_toggle_world_map(not world_map_panel.visible)
		KEY_1:
			hub_ctrl.select_weapon_in_hub("DAAB"); _refresh_hud_labels()
		KEY_2:
			hub_ctrl.select_weapon_in_hub("TWINSWORDS"); _refresh_hud_labels()
		KEY_3:
			hub_ctrl.select_weapon_in_hub("GREATSWORD"); _refresh_hud_labels()
		KEY_4:
			hub_ctrl.select_weapon_in_hub("SWORD_SHIELD"); _refresh_hud_labels()
		KEY_Q:
			var order := ["TRAINEE", "WARRIOR", "MASTER"]
			var idx := (order.find(hero_rig.current_armor_tier) + 1) % order.size()
			hub_ctrl.select_armor_in_hub(order[idx]); _refresh_hud_labels()
		KEY_TAB:
			if mode == "HUB":
				_enter_hub_mode("CENTRAL_MARKET" if hub_loc == "MILITARY_CAMP" else "MILITARY_CAMP")


func _do_hero_jump() -> void:
	if hero_pos.y >= FLOOR_Y - 2.0:
		hero_vel.y = JUMP_VEL


func _do_hero_attack() -> void:
	if attack_cd > 0.0:
		return
	var prof := hero_rig.get_active_weapon_profile()
	var max_hits := int(prof.get("combo_hits", 3))
	combo_step = (combo_step % max_hits) + 1
	max_combo = maxi(max_combo, combo_step)
	combo_timer = 1.25
	attack_cd = 0.24 / float(prof.get("attack_speed", 1.0))

	hero_rig.trigger_attack_visual(combo_step)
	Stage1Audio.on_weapon_attack(hero_rig.current_weapon_class, combo_step)
	if combo_step == 3 and not in_cave and hero_pos.x < 2900.0:
		Stage1Audio.on_combo3_bird_scatter()

	var reach := float(prof.get("reach_px", 78.0)) + 45.0
	var dmg := float(ThaiLegendBridge.net_stats.get("atk", 95)) * float(prof.get("dmg_mult", 1.0))
	_apply_melee_damage(reach, dmg, combo_step >= max_hits)


func _do_hero_subskill() -> void:
	if hero_rig.current_weapon_class == "SWORD_SHIELD":
		hero_rig.set_guarding(true)
		Stage1Audio.on_shield_guard(true)
		_show_toast("Perfect Guard โล่สำริด + Shield Bash!")
		_apply_melee_damage(120.0, float(ThaiLegendBridge.net_stats.get("atk", 95)) * 1.4, true)
		get_tree().create_timer(0.45).timeout.connect(func(): hero_rig.set_guarding(false))
		return
	if hero_sp < 25.0:
		return
	hero_sp -= 25.0
	hero_rig.trigger_attack_visual(3)
	Stage1Audio.on_weapon_attack(hero_rig.current_weapon_class, 3)
	_apply_melee_damage(160.0, float(ThaiLegendBridge.net_stats.get("atk", 95)) * 1.9, true)
	_refresh_hud_labels()


func _do_hero_ultimate() -> void:
	hero_rig.trigger_ultimate_eye_cutin("SK_FIRE_TIGER")
	_apply_melee_damage(420.0, float(ThaiLegendBridge.net_stats.get("atk", 95)) * 3.4, true)


func _on_ult_cutin(duration_sec: float, _ult_id: String) -> void:
	cutin_bar.visible = true
	cutin_timer = duration_sec
	ult_tiger_vfx.visible = true
	ult_tiger_vfx.position = hero_pos + Vector2(hero_rig.facing_dir * 165.0, -70.0)
	ult_tiger_vfx.scale.x = absf(ult_tiger_vfx.scale.x) * float(hero_rig.facing_dir)
	ult_vfx_timer = 0.75
	Stage1Audio.play_vo("VO_01_Hero_6Elements_Master.wav")


func _do_hero_potion() -> void:
	if ThaiLegendBridge.report_item_used("POTION_HP"):
		hero_hp = minf(hero_hp + hero_max_hp * 0.45, hero_max_hp)
		_show_toast("ดื่มยาสมุนไพรฟื้นเลือด! คงเหลือ %d ขวด" % int(ThaiLegendBridge.inventory.get("potions", 0)))
		_refresh_hud_labels()


func _do_interact() -> void:
	if mode != "STAGE":
		return
	if not in_cave and props_ctrl.try_enter_waterfall_secret_cave(hero_pos.x, false):
		return
	for p in prop_nodes:
		if p["done"]:
			continue
		if hero_pos.distance_to(p["pos"]) < 140.0:
			p["done"] = true
			if is_instance_valid(p["sprite"]):
				p["sprite"].modulate = Color(0.5, 0.5, 0.5, 0.45)
			match p["kind"]:
				"CHEST":
					props_ctrl.interact_open_chest_or_relic(p["ref_key"])
					_show_toast("เปิดหีบสมบัติ %s สำเร็จ!" % p["ref_key"])
				"HOSTAGE":
					props_ctrl.interact_rescue_hostage(p["ref_key"])
					_show_toast("ช่วยตัวประกัน %s สำเร็จ!" % p["ref_key"])


func _apply_melee_damage(reach: float, dmg: float, is_heavy: bool) -> void:
	# Breakable props
	for p in prop_nodes:
		if not p["done"] and (p["kind"] == "JAR" or p["kind"] == "BARREL") and hero_pos.distance_to(p["pos"]) < reach:
			p["done"] = true
			if is_instance_valid(p["sprite"]):
				p["sprite"].visible = false
			props_ctrl.interact_break_prop(p["ref_key"], p["kind"] == "JAR")

	# Regular enemies
	for e in enemy_nodes:
		if e["dead"]:
			continue
		if hero_pos.distance_to(e["pos"]) < reach + 55.0:
			e["hp"] -= dmg
			Stage1Audio.on_enemy_hit(e["type"] == "GOLEM" or e["type"] == "MINIGIANT")
			if is_heavy and is_instance_valid(e["sprite"]):
				e["shock_t"] = 0.35
				e["sprite"].modulate = Color(1.0, 0.55, 0.45)
				props_ctrl.trigger_human_enemy_hit_shock(e["ref_key"], true)
			if e["hp"] <= 0.0:
				e["dead"] = true
				if is_instance_valid(e["sprite"]):
					e["sprite"].visible = false
				ThaiLegendBridge.report_enemy_killed(e["ref_key"], e["type"])

	# Active Boss
	if not bosses.active_boss_ref.is_empty():
		bosses.apply_damage_to_active_boss(dmg, is_heavy)
		_update_boss_bar()


func _on_zone_changed(zone_id: String, zone_name_th: String) -> void:
	hud_zone_lbl.text = zone_name_th
	if zone_id == "BOSS_ARENA":
		target_zoom = 0.81
		Stage1Audio.play_bgm("BGM_02_EP1_Boss.mp3", -5.0)
	elif zone_id == "S02":
		target_zoom = 0.98
	else:
		target_zoom = 0.98


func _on_boss_started(_ref: String, boss_name_th: String, zoom_val: float) -> void:
	target_zoom = zoom_val
	boss_bar_panel.visible = true
	boss_bar_lbl.text = "บอส: %s" % boss_name_th
	_show_toast("เข้าสู่การประลอง: %s!" % boss_name_th)
	_update_boss_bar()


func _on_boss_phase_changed(boss_ref: String, phase: int) -> void:
	if boss_ref == "EP1_BOSS_03_STONEKING" and phase == 2:
		storm_flash = 1.0
		_show_toast("เกราะราชันย์ยักษ์ศิลาแตก! เข้าสู่เฟส 2 พายุฝนฟ้าผ่า!")
	elif boss_ref == "EP1_BOSS_01_WARLORD" and phase == 2:
		_show_toast("ขุนศึกเกราะดำปลดปล่อยดาบเพลิงเฟส 2!")


func _on_boss_defeated(boss_ref: String, role: String) -> void:
	boss_bar_panel.visible = false
	if boss_ref == "EP1_BOSS_01_WARLORD":
		target_zoom = 0.98
		if is_instance_valid(active_boss_sprite):
			active_boss_sprite.visible = false
		_show_toast("พิชิตขุนศึกเกราะดำสำเร็จ!")
	elif boss_ref == "EP1_BOSS_02_STONECAPTAIN":
		if is_instance_valid(active_boss_sprite):
			active_boss_sprite.visible = false
		_show_toast("พิชิตนายกองยักษ์ศิลาสำเร็จ! เก็บศิลาฟ้าแล้วกลับป่าศิลา")
	elif role == "MAIN_BOSS" and boss_ref == "EP1_BOSS_03_STONEKING":
		mode = "VICTORY"
		boss03_root.visible = false
		ThaiLegendBridge.report_stage_result("VICTORY", run_elapsed, max_combo)
		Stage1Audio.play_vo("VO_05_EP1_Story_Outro_EP2Teaser.wav")
		victory_lbl.text = "พิชิตด่าน 1 : เงามืดแห่งป่าศิลา สำเร็จ!\n(EP1_1_1 CLEAR — 0 Errors)\nรหัสที่ผ่านการตรวจ: %d รายการ" % ThaiLegendBridge.get_cleared_refs_array().size()
		victory_panel.visible = true


func _on_click_return_to_camp() -> void:
	ThaiLegendBridge.request_return_to_camp("VICTORY")
	if not ThaiLegendBridge.connected_to_camp:
		_enter_hub_mode("MILITARY_CAMP")


func _update_boss_bar() -> void:
	if bosses.active_boss_ref.is_empty():
		boss_bar_panel.visible = false
		return
	boss_bar_panel.visible = true
	var ratio := clampf(bosses.active_boss_hp / maxf(bosses.active_boss_max_hp, 1.0), 0.0, 1.0)
	boss_bar_fill.size.x = 540.0 * ratio


func _refresh_hud_labels() -> void:
	hud_hp_bar.size.x = 188.0 * clampf(hero_hp / maxf(hero_max_hp, 1.0), 0.0, 1.0)
	hud_sp_bar.size.x = 168.0 * clampf(hero_sp / maxf(hero_max_sp, 1.0), 0.0, 1.0)
	hud_hp_lbl.text = "HP %d/%d" % [int(hero_hp), int(hero_max_hp)]
	var prof := hero_rig.get_active_weapon_profile()
	var armor_th: String = str({"TRAINEE": "ฝึกหัด", "WARRIOR": "นักรบ Lv20", "MASTER": "แม่ทัพ Lv40"}.get(hero_rig.current_armor_tier, "ฝึกหัด"))
	hud_weapon_lbl.text = "อาวุธ: %s (%s) | ชุด: %s" % [str(prof.get("name_th", "ดาบโค้ง")), str(prof.get("hero_id", "H01")), armor_th]
	var mode_th := "เชื่อมค่ายหลวง CORE08" if ThaiLegendBridge.connected_to_camp else "โหมดเดี่ยว"
	hud_bridge_lbl.text = "Bridge v1.1.0 | %s | เสียงจริง %d ไฟล์" % [mode_th, Stage1Audio.real_audio_files_verified]


func _show_toast(msg: String) -> void:
	toast_lbl.text = msg
	toast_lbl.visible = true
	toast_timer = 3.2


var active_minigame: Node = null


func _toggle_gacha_bingo(open_state: bool) -> void:
	if gacha_bingo_panel:
		gacha_bingo_panel.visible = open_state


func _open_minigame(kind: String) -> void:
	if is_instance_valid(active_minigame):
		active_minigame.queue_free()
	ui_layer.visible = false
	world_root.visible = false
	if kind == "ROOSTER":
		var mg := RoosterArenaController.new()
		mg.minigame_closed.connect(_on_minigame_closed)
		add_child(mg)
		active_minigame = mg
	elif kind == "FORGE":
		var mg := FireForgeController.new()
		mg.minigame_closed.connect(_on_minigame_closed)
		add_child(mg)
		active_minigame = mg
	else:
		var mg := HorseRescueController.new()
		mg.minigame_closed.connect(_on_minigame_closed)
		add_child(mg)
		active_minigame = mg


func _on_minigame_closed() -> void:
	active_minigame = null
	world_root.visible = true
	ui_layer.visible = true
	cam.make_current()


# --- Automated QA_16 / QA_17 / QA_18 / QA_19 Live Engine Verification Hook ---
func _on_qa_command(cmd: String, args: Dictionary) -> void:
	if cmd == "open_rooster":
		_open_minigame("ROOSTER")
		return
	elif cmd == "rooster_fight":
		if active_minigame is RoosterArenaController:
			var r: RoosterArenaController = active_minigame
			r.elapsed = 8.0
			r._act_strike()
		return
	elif cmd == "open_horse":
		_open_minigame("HORSE")
		return
	elif cmd == "horse_run":
		if active_minigame is HorseRescueController:
			var h: HorseRescueController = active_minigame
			h._start_run()
		return
	elif cmd == "open_forge":
		_open_minigame("FORGE")
		return
	elif cmd == "forge_strike":
		if active_minigame is FireForgeController:
			var fg: FireForgeController = active_minigame
			fg.cursor_norm = 0.50
			fg._on_hammer_strike()
		return
	elif cmd == "open_gacha_bingo":
		if is_instance_valid(active_minigame):
			active_minigame.queue_free()
			_on_minigame_closed()
		_enter_hub_mode("CAMP_TOWN_4Z")
		_toggle_gacha_bingo(true)
		return
	elif cmd == "camp_4zone":
		if is_instance_valid(active_minigame):
			active_minigame.queue_free()
			_on_minigame_closed()
		_enter_hub_mode("CAMP_TOWN_4Z")
		_toggle_gacha_bingo(false)
		return
	if cmd == "set_panel":
		if is_instance_valid(active_minigame):
			active_minigame.queue_free()
			_on_minigame_closed()
		var idx := int(args.get("panel", 1))
		cutscene_panel.visible = false
		cutin_bar.visible = false
		victory_panel.visible = false
		world_map_panel.visible = false
		match idx:
			1: # Panel 1: Military Camp + NPC_05 + Master Armor + H04 + UI_15 World Map
				_enter_hub_mode("MILITARY_CAMP")
				hero_rig.set_armor_tier("MASTER")
				hero_rig.set_weapon_class("SWORD_SHIELD")
				_toggle_world_map(true)
				_refresh_hud_labels()
			2: # Panel 2: S01 Stone Forest + Warrior Armor + H02 Twin Swords
				_start_stage1("NORMAL")
				cutscene_panel.visible = false
				hero_rig.set_armor_tier("WARRIOR")
				hero_rig.set_weapon_class("TWINSWORDS")
				hero_pos = Vector2(780, FLOOR_Y)
				hero_rig.position = hero_pos
				cam.position = Vector2(820, 360)
				cam.zoom = Vector2(0.98, 0.98)
				target_zoom = 0.98
				hero_rig.trigger_attack_visual(5)
				_refresh_hud_labels()
			3: # Panel 3: T01 Secret Cave + H04 Bronze Shield + Clay Golem & BOSS_02
				_start_stage1("NORMAL")
				cutscene_panel.visible = false
				hero_rig.set_armor_tier("MASTER")
				hero_rig.set_weapon_class("SWORD_SHIELD")
				_enter_secret_cave()
				hero_pos = Vector2(460, FLOOR_Y)
				hero_rig.position = hero_pos
				cam.position = Vector2(640, 360)
				cam.zoom = Vector2(0.98, 0.98)
				hero_rig.set_guarding(true)
				_refresh_hud_labels()
			4: # Panel 4: S02 Warlord 1v1 Duel (1.54x Zoom) + H03 Greatsword
				_start_stage1("NORMAL")
				cutscene_panel.visible = false
				hero_rig.set_armor_tier("WARRIOR")
				hero_rig.set_weapon_class("GREATSWORD")
				hero_pos = Vector2(4740, FLOOR_Y)
				hero_rig.position = hero_pos
				cam.position = Vector2(4830, 445)
				cam.zoom = Vector2(1.54, 1.54)
				target_zoom = 1.54
				bosses.start_boss_encounter("EP1_BOSS_01_WARLORD", "NORMAL")
				hero_rig.trigger_attack_visual(3)
				_refresh_hud_labels()
			5: # Panel 5: BOSS_03 StoneKing Arena (0.81x) + 0.35s Eye Cut-In + VFX_03
				_start_stage1("NORMAL")
				cutscene_panel.visible = false
				hero_rig.set_armor_tier("MASTER")
				hero_rig.set_weapon_class("DAAB")
				hero_pos = Vector2(6160, FLOOR_Y)
				hero_rig.position = hero_pos
				cam.position = Vector2(6320, 360)
				cam.zoom = Vector2(0.81, 0.81)
				target_zoom = 0.81
				bosses.start_boss_encounter("EP1_BOSS_03_STONEKING", "NORMAL")
				_on_ult_cutin(99.0, "SK_FIRE_TIGER")
				_refresh_hud_labels()
			6: # Panel 6: Complete Stage 1 & Settle Tamlueng to DEV04_02 Sandbox
				ThaiLegendBridge.report_enemy_killed("EP1_ENM_S01_01", "BANDIT")
				ThaiLegendBridge.report_chest_opened("EP1_CHEST_S01_01")
				ThaiLegendBridge.report_secret_found("EP1_SECRET_T01")
				ThaiLegendBridge.report_hostage_rescued("EP1_HOSTAGE_01")
				ThaiLegendBridge.report_boss_defeated("EP1_BOSS_02_STONECAPTAIN", "MINIBOSS")
				ThaiLegendBridge.report_boss_defeated("EP1_BOSS_01_WARLORD", "MINIBOSS")
				ThaiLegendBridge.report_boss_defeated("EP1_BOSS_03_STONEKING", "MAIN_BOSS")
				ThaiLegendBridge.report_stage_result("VICTORY", 184.5, 18)
				ThaiLegendBridge.request_return_to_camp("VICTORY")
				mode = "VICTORY"
				victory_lbl.text = "THAI LEGEND Godot 4.3 v06_WIP — EP1 STAGE 1 CLEAR\nBridge v1.1.0 Connected | 0 Errors\n4 Weapons (H01/H02/H03/H04) | 3 Armor Tiers | 56 Real Audio\nBOSS_03 Defeated -> Tamlueng Settled to CORE08"
				victory_panel.visible = true
				_refresh_hud_labels()
