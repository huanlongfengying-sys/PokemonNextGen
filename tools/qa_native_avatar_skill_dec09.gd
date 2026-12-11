extends "res://tools/qa_human_combat_live_dec09.gd"
func run()->void:
	Engine.max_fps=60
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;var P=w.Realtime.Program;var H=g.Human
	var site:=Vector2i(-1,-1);var target:=Vector2i(-1,-1)
	for y in range(g.cell.y-8,g.cell.y+9):
		for x in range(g.cell.x-8,g.cell.x+9):
			var q:=Vector2i(x,y)
			for d in w.DIRS:
				if [q,q+d,q+d*2].all(func(z):return w.inside(z) and w.walkable(z) and w.SpatialMotion.player_clear(w,z,z) and w.region_id(z)==w.region_id(q)):
					site=q;target=q+d*2;break
			if site.x>=0:break
		if site.x>=0:break
	check(site.x>=0,"real clear skill lane")
	if site.x<0:result();return
	check(g.load_map(w.region_id(site),site,2),"formal map entry")
	# This is a valid legacy save fixture, not a claim of natural training.
	g.player_skills.talents.aura=5
	var p:Dictionary=P.compile({"carrier":"ball","mix":{"FIGHTING":100}})
	check(H.configure(P,g.player_skills,g.player_survival,p),"legacy recipe fixture")
	for i in range(P.MASTERY_HITS):H.record(P,g.player_skills,p,true)
	check(H.equip(P,g.player_skills) and H.valid(P,g.player_skills),"valid old mastered record fixture")
	var old:Dictionary=g.player_skills.duplicate(true)
	check(g.activate_native_avatar(),"admit native player with old learned skill")
	if not g.native_avatar.active():result();return
	var uid:String=g.native_avatar.uid;var a:Dictionary=w.animals[uid]
	check(a.skill_research.hits==old.skill_research.hits and a.skill_research.equipped and a.legacy_skill_import.state==old,"original mastery imported without new hits")
	check(clone(w)!=null,"imported native record accepted by world validator")
	var forged:Dictionary=a.duplicate(true);forged.legacy_skill_import.state.skill_research.hits=999
	check(not P.valid_actor(forged,int(w.totals.battle_serial),w.minute),"forged legacy mastery rejected")
	g.open_human_editor()
	check(is_instance_valid(g.human_editor) and is_same(g.human_editor.actor,a),"actual editor reads canonical body")
	g.human_editor.hide()
	var punch:Dictionary=H.basic(P,"hand")
	g.queue_human("recipe",punch);g.pump_human()
	check(P.same_recipe(a.skill_research.recipe,punch) and P.records(a).has(P.recipe_key(p)),"UI recipe changes native library, retains old mastery")
	g.queue_human("recipe",p);g.pump_human()
	check(a.skill_research.equipped and P.same_recipe(a.skill_research.recipe,p),"old recipe reselected")
	var bid:String=w.spawn("CATERPIE",target,"MALE",false,[],true)
	check(bid!="","native opponent admitted")
	if bid=="":result();return
	var b:Dictionary=w.animals[bid]
	w.individual.update_level(b,18);b.hp=w.Vitals.maximum(b);b.size_value=0.5;b.energy=100.0
	await process_frame
	check(order(g,bid,"recipe") and g.human_fight.active(),"actual right-click learned recipe uses native fight")
	var deadline:=Time.get_ticks_msec()+12000
	g.set_ecology_speed(1.0);g.ecology_clock_enabled=true
	while Time.get_ticks_msec()<deadline and not w.recent_events("battle_action").any(func(e):return e.uid==uid and e.data.move==p.base):await process_frame
	g.ecology_clock_enabled=false
	while w.biology_pending():w.advance_biology(0)
	var actions:Array=w.recent_events("battle_action").filter(func(e):return e.uid==uid and e.data.move==p.base)
	print("SKILL_DIAG actions=",actions," hp=",a.hp," energy=",a.energy," trials=",a.skill_research.trials," duels=",w.duel_of(uid)," events=",w.events.filter(func(e):return e.uid==uid and e.kind in ["actor_order","trainer_order_expired","trainer_order_cancelled","rt_move_released","battle_action","group_conflict_started","field_combat_retired","battle_end"]).map(func(e):return [e.kind,e.data]))
	check(not actions.is_empty() and a.skill_research.trials>old.skill_research.trials,"native learned cast paid and records actual new trial")
	check(w.recent_events("player_skill_result").is_empty(),"no legacy combat settlement")
	if g.human_fight.active():
		g.auto_player.enabled=true;g.native_avatar.sync_control(g)
		check(not w.Realtime.Command.directly_controlled(w,a),"autopilot battle control handed to native AI")
		g.auto_player.enabled=false;g.native_avatar.sync_control(g)
		check(w.Realtime.Command.directly_controlled(w,a),"manual control restored without replacing body")
	check(clone(w)!=null,"native receipts and legacy source survive restore")
	root.remove_child(g);g.free();result()
