extends "res://tools/qa_formal_wild_end.gd"

func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	check(g.native_avatar.active(),"production default has actual native body")
	if not g.native_avatar.active():result();return
	var w=g.ecology;var uid:String=g.native_avatar.uid;var a:Dictionary=w.animals[uid]
	check(is_same(g.player_native_actor(),a) and not g.sprite.visible and w.animals.values().filter(func(x):return x.get("player_avatar",false)).size()==1,"exactly one live body and native sprite")
	check(w.HumanNPC.owner(a)==w.Trainer.PLAYER and is_same(g.player_equipment,a.human_equipment),"canonical inventory and equipment")
	var P=w.Realtime.Program
	# A fully trained fixture tests the actual selfcare transaction, not natural learning.
	a.human_mind.talents["viridian"]=5
	var heal:Dictionary=P.compile({"carrier":"self_heal","mix":{"GRASS":100}})
	g.queue_human("recipe",heal);g.pump_human()
	check(P.same_recipe(a.get("skill_research",{}).get("recipe",{}),heal),"native self-heal configured")
	w.Vitals.change(a,-45.0);g.native_avatar.publish(g)
	var before:float=w.Vitals.percent(a);var energy:float=a.energy
	g.queue_human("heal",{});g.pump_human()
	check(w.Vitals.percent(a)>before and a.energy<energy and w.recent_events("skill_selfcare").any(func(e):return e.uid==uid),"UI heal pays native stamina and updates canonical health")
	check(not g.native_avatar.attack(g,"","recipe"),"immediate duplicate selfcare rejected")
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	check(bag.add("ECO_STONE_BLADE",1),"weapon fixture uses native inventory")
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot();a.human_equipment.wear["ECO_STONE_BLADE"]=60
	print("GEAR_DIAG ",a.human_equipment," bag=",g.Equipment.counts(w)," valid=",g.Equipment.valid(a.human_equipment,g.Equipment.counts(w))," pending=",w.biology_pending())
	check(g.Equipment.equip(w,a.human_equipment,"ECO_STONE_BLADE"),"actual tool equipped")
	var weapon_recipe:Dictionary=w.Realtime.Command.recipe_for(w,a,"weapon")
	check(not weapon_recipe.is_empty() and w.Realtime.BodySkill.tool_for(a,weapon_recipe)=="ECO_STONE_BLADE","weapon resolves to shared physical skill")
	var hand:Dictionary=g.Human.basic(P,"hand");var foot:Dictionary=g.Human.basic(P,"foot")
	var chain:Dictionary={"mode":"sequence","steps":[{"when":"always","recipe":hand},{"when":"always","recipe":foot}]}
	g.queue_human("chain",chain);g.pump_human()
	check(a.has("skill_chain"),"native skill chain configured")
	var saved:Dictionary=g.snapshot()
	check(saved.native_player_uid==uid and not saved.has("player_survival") and not saved.has("player_equipment"),"single canonical snapshot")
	check(g.apply_snapshot(saved),"native full restore including selfcare proof and equipment")
	w=g.ecology;a=w.animals.get(uid,{})
	check(not a.is_empty() and a.human_equipment.wear.get("ECO_STONE_BLADE",0)==60 and a.human_mind.talents.viridian==5,"restore preserves gear and learned talents")
	root.remove_child(g);g.free();await process_frame
	# The only deliberately legacy scene is an isolated migration fixture.
	g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	check(not g.native_avatar.active(),"legacy fixture only")
	g.player_survival.hp=67.5;g.player_survival.energy=82.0
	g.Autopilot.Brain.remember(g.auto_player.mind,"previous_work",true,g.region_active,g.ecology.minute)
	if not g.ecology.trainers.has(g.ecology.Trainer.PLAYER):g.ecology.Trainer.register(g.ecology,g.ecology.Trainer.PLAYER,g.ecology.Trainer.STARTER_BALLS)
	var legacy:Dictionary=g.snapshot();var identity:Dictionary=legacy.player_identity.duplicate(true)
	var previous_bag:Dictionary=legacy.ecology.trainers[g.ecology.Trainer.PLAYER].bag.duplicate(true)
	g.legacy_avatar_fixture=false
	check(g.apply_snapshot(legacy),"old surface journal automatically imports at normal entry")
	check(g.native_avatar.active(),"migration requires no player command")
	if g.native_avatar.active():
		w=g.ecology;a=g.player_native_actor()
		check(a.personal_id==identity.personal_id and absf(w.Vitals.percent(a)-67.5)<0.001 and absf(a.energy-82.0)<0.001 and a.human_mind.completed==1,"old identity health energy and memory conserved")
		check(w.trainers[w.Trainer.PLAYER].bag==previous_bag and g.cell==w.pos(legacy.cell),"old position and bag preserved")
	root.remove_child(g);g.free();result()
