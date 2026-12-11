extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;var P=w.Realtime.Program;var H=g.Human
	var p:Dictionary=P.compile({"carrier":"ball","mix":{"FIGHTING":100}})
	var psychic:Dictionary=P.compile({"carrier":"line","mix":{"PSYCHIC":100}})
	var heal:Dictionary=P.compile({"carrier":"self_heal","mix":{"GRASS":100}})
	var hand:Dictionary=H.basic(P,"hand","FIGHTING");var foot:Dictionary=H.basic(P,"foot","NORMAL")
	var mixed:Dictionary=P.compile({"carrier":"part_contact","part":"hand","mix":{"FIGHTING":50,"NORMAL":50}})
	var old:Dictionary=H.fresh();old.talents={"aura":5,"psychic":5,"viridian":5}
	old.skill_research={"recipe":p,"trials":0,"hits":0,"last_serial":0,"equipped":false}
	check(H.valid(P,old),"historical locked record still readable")
	g.player_skills=old
	check(g.activate_native_avatar(),"legacy history migrates without enabling powers")
	if not g.native_avatar.active():result();return
	var a:Dictionary=g.player_native_actor();var uid:String=a.uid
	check(P.records(a).has(P.recipe_key(p)) and a.human_mind.talents.aura==5,"old record and talent retained")
	check(P.Energy.elements(w,a)==["NORMAL","FIGHTING"],"human energy policy ignores previous supernatural unlocks")
	check(P.knows(w,a,hand) and P.knows(w,a,foot) and P.knows(w,a,mixed),"ordinary and fighting physical techniques remain legal")
	for q in [p,psychic,heal,P.compile({"carrier":"self_boost","mix":{"FIGHTING":100}}),P.compile({"carrier":"part_contact","part":"hand","mix":{"FIRE":100}})]:
		check(not q.is_empty() and not P.knows(w,a,q) and not P.configure(w,a,q),"native rejects locked "+str(q.get("carrier"))+" "+str(q.get("mix")))
	check(not g.native_avatar.attack(g,"","recipe") and not w.HumanNPC.train_talent(w,a,"psychic"),"manual selfcare and supernatural practice blocked")
	var shaped:Dictionary=hand.duplicate(true);shaped.formation={"compression":50,"spin":900}
	check(not H.physical_recipe(shaped),"attached energy sphere cannot bypass physical lock")
	var prior_mastery:Dictionary=a.get("energy_mastery",{}).duplicate(true)
	P.Energy.environment(w,a,"GRASS",10)
	check(a.get("energy_mastery",{})==prior_mastery,"environment cannot unlock forbidden energy")
	check(P.configure(w,a,mixed) and P.records(a).has(P.recipe_key(p)),"physical research preserves locked history")
	var plan:Dictionary={"mode":"sequence","steps":[{"when":"always","recipe":hand},{"when":"always","recipe":foot}]}
	check(P.configure_chain(w,a,plan),"physical chain remains legal")
	g.open_human_editor()
	check(is_instance_valid(g.human_editor) and g.human_editor.quick_options.all(func(q):return H.physical_recipe(q)),"editor only offers permitted physical recipes")
	g.human_editor.hide()
	var saved:Dictionary=g.snapshot()
	check(g.apply_snapshot(saved),"locked historical recipes survive full scene reload")
	w=g.ecology;a=g.player_native_actor()
	check(a.uid==uid and P.records(a).has(P.recipe_key(p)) and not P.knows(w,a,p),"same body and locked archive after reload")
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	for item in ["ORANBERRY","ECO_WOOD"]:check(bag.add(item,1),"fixture supply "+item)
	check(bag.add("ECO_FIBER",12),"finite sleeping bag materials")
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	w.minute=720;a.human_due=w.minute;a.hunger=55.0;a.thirst=0.0;a.energy=100.0;a.sleep_pressure=0.0
	a.human_mind.traits.curiosity=0.0;a.human_mind.traits.sociability=0.0;a.human_mind.aim="ECO_SLEEPING_BAG"
	g.native_avatar.publish(g);g.player_auto_toggle()
	check(g.auto_player.enabled and not w.Realtime.Command.directly_controlled(w,a),"surface autopilot hands control to native actor")
	w.tick();g.native_avatar.sync_view(g)
	check(w.HumanNPC.owner(a)==w.Trainer.PLAYER and w.recent_events("human_task_receipt").any(func(e):return e.uid==uid and e.data.task=="consume:ORANBERRY" and e.data.ok),"real ecology scheduler consumes player bag through NPC executor")
	check(g.player_intent.is_empty() and g.auto_player.active_intent.is_empty(),"no parallel player planner action")
	# After eating, this fixture supplies a normal ready-to-work state.
	a.hunger=0.0;a.thirst=0.0;a.energy=100.0;a.sleep_pressure=0.0;a.human_due=w.minute
	var crafted:=false
	for i in range(16):
		w.tick();g.native_avatar.sync_view(g)
		if g.Equipment.counts(w).get("ECO_SLEEPING_BAG",0)==1:crafted=true;break
	check(crafted and g.Equipment.counts(w).get("ECO_FIBER",0)==0 and g.Equipment.counts(w).get("ECO_WOOD",0)==0,"NPC executor crafts sleeping bag with timed finite materials")
	check(g.craft_job.is_empty() and w.recent_events("human_task_receipt").any(func(e):return e.uid==uid and e.data.task=="craft:sleeping_bag" and e.data.ok),"native job not legacy scene job")
	g.player_auto_manual()
	check(not g.auto_player.enabled and w.Realtime.Command.directly_controlled(w,a) and g.player_native_actor().uid==uid,"manual resumes identical actor")
	root.remove_child(g);g.free();result()
