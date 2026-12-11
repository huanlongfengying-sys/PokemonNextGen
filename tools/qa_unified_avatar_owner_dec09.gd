extends "res://tools/qa_formal_wild_end.gd"

func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology
	var old_mind:Dictionary=g.auto_player.mind.duplicate(true)
	g.Autopilot.Brain.remember(g.auto_player.mind,"test_prior_work",true,g.region_active,w.minute)
	g.player_survival.hp=80.0;g.player_survival.energy=90.0
	check(g.activate_native_avatar(),"legacy avatar admitted")
	if not g.native_avatar.active():result();return
	var uid:String=g.native_avatar.uid;var a:Dictionary=w.animals[uid]
	check(a.human_mind.traits==old_mind.traits and a.human_mind.memories.size()==1 and a.human_mind.completed==1,"migration preserves existing mind and receipts")
	check(is_same(g.auto_player.mind,a.human_mind) and is_same(g.player_equipment,a.human_equipment) and is_same(g.player_skills.talents,a.human_mind.talents),"shared mind equipment and talent ownership")
	var before:float=w.Vitals.percent(a)
	g.player_survival.hp+=5.0
	w.Vitals.change(a,-10.0)
	a.energy-=7.0;g.player_survival.energy-=3.0
	g.native_avatar.push_ui(g)
	check(absf(w.Vitals.percent(a)-(before-5.0))<0.001 and absf(a.energy-80.0)<0.001,"native damage and UI transactions compose without lost updates")
	g.player_skills.practice_wait=0
	g.queue_human("train",{"talent":"aura"});g.pump_human()
	check(a.human_mind.talents.get("aura",0)==1 and a.human_mind.study_due==w.minute+60 and absf(a.energy-60.0)<0.001,"manual training uses native owner and real cost")
	g.player_skills.practice_wait=0;g.native_avatar.push_ui(g)
	check(a.human_mind.study_due==w.minute+60,"legacy mirror cannot reset study deadline")
	g.queue_human("train",{"talent":"aura"});g.pump_human()
	check(a.human_mind.talents.aura==1 and absf(a.energy-60.0)<0.001,"canonical cooldown blocks duplicate training")
	var state:Dictionary=g.snapshot()
	check(state.native_player_uid==uid and ["player_identity","player_survival","player_skills","player_equipment","player_mind"].all(func(k):return not state.has(k)),"native snapshot has one mutable actor ledger")
	var saved_mind:Dictionary=a.human_mind.duplicate(true)
	var hp:float=w.Vitals.percent(a)
	check(g.apply_snapshot(state),"single-owner formal snapshot reload")
	w=g.ecology;a=w.animals.get(uid,{})
	check(not a.is_empty() and a.human_mind==saved_mind and absf(w.Vitals.percent(a)-hp)<0.001 and is_same(g.auto_player.mind,a.human_mind),"canonical brain and body survive whole-scene reload")
	# Old native envelopes may have stale compatibility mirrors. They cannot
	# overwrite a valid canonical actor after migration.
	var older:Dictionary=g.snapshot()
	older.player_survival=g.Survival.fresh();older.player_skills=g.Human.fresh();older.player_mind=g.Autopilot.Brain.fresh()
	older.player_equipment=g.Equipment.fresh()
	check(g.apply_snapshot(older),"old native envelope accepted without stale mirrors")
	w=g.ecology;a=w.animals.get(uid,{})
	check(not a.is_empty() and a.human_mind==saved_mind and absf(w.Vitals.percent(a)-hp)<0.001,"stale mirrors cannot overwrite canonical owner")
	root.remove_child(g);g.free();result()
