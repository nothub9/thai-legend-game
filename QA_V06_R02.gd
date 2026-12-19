extends SceneTree
const Bridge=preload("res://scripts/ThaiLegendBridge.gd")
var checks:int=0
var fails:int=0
var events:Array=[]
var confirms:int=0
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails+=1
	print("PASS " if ok else "FAIL ",label)
func _initialize():
	call_deferred("run")
func run():
	var schema:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://SCHEMA_V11_REFERENCE.json"))
	for hero in ["H01","H02","H03","H04"]:
		var b=Bridge.new()
		var trace:Array=[]
		confirms=0
		b.outbound_event.connect(func(e):trace.append(e))
		b.return_to_camp_confirmed.connect(func(_e):confirms+=1)
		root.add_child(b)
		await process_frame
		var run_id:String="R02_"+hero
		var wc:String=schema.heroCatalog[hero].weaponClass
		var payload:Dictionary={"runSessionId":run_id,"connectedToCamp":true,"stageMode":"full","difficulty":"NORMAL","hero":{"id":hero},"inventory":{"potions":3,"manaElixirs":1},"weapon":{"id":"WEP_"+hero+"_TRAINEE","weaponClass":wc},"skills":{"subSkill":{"id":"SK_WIND_VORTEX"},"ultSkill":{"id":"SK_THUNDER_DRAGON"}}}
		b.handle_inbound_action("INIT_STAGE_RUN",payload)
		ck(b.hero_info.id==hero and b.weapon_data.weaponClass==wc,hero+" input identity")
		ck(b.skills_data==payload.skills,hero+" canonical skills")
		var size:int=trace.size()
		b.handle_inbound_action("INIT_STAGE_RUN",payload)
		ck(trace.size()==size,hero+" repeat INIT denied")
		ck(not b.report_item_used("UNKNOWN"),hero+" unknown item denied")
		ck(b.report_item_used("POTION_HP"),hero+" valid HP use")
		b.handle_inbound_action("SYNC_HERO_DATA",{"inventory":{"potions":3,"manaElixirs":1}})
		ck(b.inventory.potions==2,hero+" refill blocked")
		b.handle_inbound_action("SYNC_HERO_DATA",{"hero":{"id":"OTHER"}})
		ck(b.hero_info.id==hero,hero+" wrong hero denied")
		b.report_enemy_killed("EP1_ENM_S01_01","QA")
		b.report_checkpoint_reached()
		size=trace.size()
		b.report_checkpoint_reached()
		ck(trace.size()==size,hero+" duplicate checkpoint ignored")
		b.report_stage_result("DEFEAT",1.0,1)
		b.report_checkpoint_respawn()
		b.report_stage_result("DEFEAT",2.0,1)
		b.report_checkpoint_respawn()
		ck(b.inventory.potions==2,hero+" retry count unchanged")
		b.report_boss_defeated("EP1_BOSS_01_WARLORD","MINIBOSS")
		b.report_boss_defeated("EP1_BOSS_03_STONEKING","MAIN_BOSS")
		b.report_stage_result("VICTORY",3.0,2)
		b.request_return_to_camp()
		size=trace.size()
		b.request_return_to_camp()
		ck(trace.size()==size,hero+" duplicate exit ignored")
		ck(not b.report_item_used("POTION_HP"),hero+" pending return blocks use")
		b.handle_inbound_action("CONFIRM_RETURN_TO_CAMP",{"runSessionId":"OTHER","receipt":{"kind":"run"}})
		ck(confirms==0 and b.combat_swap_locked,hero+" wrong confirmation denied")
		b.handle_inbound_action("CONFIRM_RETURN_TO_CAMP",{"runSessionId":run_id})
		ck(confirms==0,hero+" missing receipt denied")
		b.handle_inbound_action("CONFIRM_RETURN_TO_CAMP",{"runSessionId":run_id,"receipt":{"kind":"run","outcome":"victory"}})
		ck(confirms==1 and not b.combat_swap_locked,hero+" scoped confirmation accepted")
		b.handle_inbound_action("CONFIRM_RETURN_TO_CAMP",{"runSessionId":run_id,"receipt":{"kind":"run"}})
		ck(confirms==1,hero+" duplicate confirmation ignored")
		b.handle_inbound_action("INIT_STAGE_RUN",payload)
		ck(trace.size()==size,hero+" completed run cannot reopen")
		for e in trace:
			ck(e.eventRefId=="%s:%s:%s"%[e.runSessionId,e.type,e.refKey],hero+" "+e.type+" identity")
		events.append({"hero":hero,"run":run_id,"events":trace})
		b.queue_free()
		await process_frame
	print("QA_EVENTS_JSON="+JSON.stringify(events))
	print("QA_V06_R02_RESULT="+JSON.stringify({"passed":checks-fails,"total":checks,"failed":fails}))
	quit(0 if fails==0 else 1)
