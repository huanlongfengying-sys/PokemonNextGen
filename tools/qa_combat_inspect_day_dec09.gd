extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
var checks:=0
var failures:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok: failures+=1
	print("PASS " if ok else "FAIL ",msg)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game); await process_frame
	var w=game.ecology; w.minute=720
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal world")
	var species:String="PIKACHU" if "ranged" in OS.get_cmdline_user_args() else "PINSIR"
	var p:=Vector2i(-1,-1)
	for y in range(game.cell.y-6,game.cell.y+7):
		for x in range(game.cell.x-6,game.cell.x+7):
			var t:=Vector2i(x,y)
			if w.distance(t,game.cell)<3 or w.distance(t,game.cell)>5: continue
			if [t,t+Vector2i.RIGHT,t+Vector2i.DOWN,t+Vector2i.RIGHT+Vector2i.DOWN,t+Vector2i(2,0),t+Vector2i(2,1)].all(func(z):return w.inside(z) and w.walkable(z) and w.SpatialMotion.player_clear(w,z,z) and w.region_id(z)==w.region_id(game.cell)): p=t; break
		if p.x>=0: break
	check(p.x>=0,"lawful terrain")
	if p.x<0: quit(1); return
	var aid:String=w.spawn(species,p,"FEMALE",false,[],true)
	var bid:String=w.spawn(species,p+Vector2i(2,0),"MALE",false,[],true)
	check(aid!="" and bid!="","unmodified species learnsets")
	if aid=="" or bid=="": quit(1); return
	var a:Dictionary=w.animals[aid]; var b:Dictionary=w.animals[bid]
	for v in [a,b]:
		v.size_value=0.5; v.activity="rest"; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.stress=0.0; v.sleep_pressure=0.0; v.social=30.0
		v.relationships[b.uid if v.uid==aid else aid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	print("LEARNSETS ",a.moves," ",b.moves," pos ",a.cell," ",b.cell)
	print("ADMISSION ",w.minute," active ",w.Climate.active(w,a)," ",w.Climate.active(w,b)," eligible ",w.Combat.eligible(w,a)," ",w.Combat.eligible(w,b)," willing ",w.Combat.Traits.willing(a,b,"social")," ",w.Combat.Traits.willing(b,a,"social")," venue ",w.Combat.venue(w,a,b)); check(w.Combat.start(w,aid,bid),"ordinary native wild spar")
	var sid:String=w.duel_of(aid)
	if sid=="": quit(1); return
	for i in range(400):
		if not w.duels.has(sid) or w.duels[sid].phase=="realtime": break
		w.Combat.tick(w); w.advance_realtime(0.1)
	check(w.duels.has(sid) and w.duels[sid].phase=="realtime","actual realtime venue")
	if not w.duels.has(sid) or w.duels[sid].phase!="realtime": quit(1); return
	var start_a:Vector2=w.Motor.point(a); var start_b:Vector2=w.Motor.point(b)
	var travel_a:=0.0; var travel_b:=0.0
	var last_a:=start_a; var last_b:=start_b
	var seen:Dictionary={}; var attacks:=0; var boosts:=0; var positive:=0
	for i in range(1500):
		w.advance_realtime(w.Motor.DT)
		if "trace" in OS.get_cmdline_user_args() and w.duels.has(sid) and i%60==0:
			var s:Dictionary=w.duels[sid]; var m:Dictionary=s.rt.motors[aid]; var n:Dictionary=s.rt.motors[bid]
			print("AI T ",i," phase ",m.phase," ",n.phase," age ",m.age," ",n.age," energy ",a.energy," ",b.energy," facing ",a.direction," ",b.direction," visible ",w.Realtime.Cognition.visible(w,a,b)," ",w.Realtime.Cognition.visible(w,b,a)," position ",w.Motor.point(a)," ",w.Motor.point(b)," threat ",m.get("threat",{})," / ",n.get("threat",{}))
		var pa:Vector2=w.Motor.point(a); var pb:Vector2=w.Motor.point(b)
		travel_a+=pa.distance_to(last_a); travel_b+=pb.distance_to(last_b)
		last_a=pa; last_b=pb
		if not w.duels.has(sid): break
	for e in w.events:
		if e.kind!="battle_action" or e.data.get("session")!=sid: continue
		var d:Dictionary=e.data
		seen[d.move]=int(seen.get(d.move,0))+1
		if d.damage>0: positive+=1
		if w.Realtime.Program.boost(d.move): boosts+=1
		if not w.Realtime.Program.boost(d.move) and w.individual.catalog.get_record("moves",d.move).get("base_damage",0)>0: attacks+=1
	print("END TRACE ",w.events.filter(func(e):return e.data.get("session","")==sid and e.kind in ["spar_finished","spar_cancelled","rt_evade_started","field_combat_end"]))
	print("BATTLE TRACE ",species," travel ",travel_a," ",travel_b," moves ",seen," damage receipts ",positive," HP ",a.hp," ",b.hp)
	check(travel_a>8 and travel_b>8,"both actual moving bodies, not nominal pixel jitter")
	check(attacks>=4 and positive>=3 or (a.hp==0 or b.hp==0) and positive>=1,"sustained offensive releases and damage, or actual KO")
	check(boosts<=attacks+1,"not trapped in self-boost loop")
	var n:=W.new()
	n.configure_kanto_test_profile(true)
	n.spatial_motion_enabled=true; n.size_variation_enabled=true; n.realtime_combat_enabled=true; n.continuous_ground_enabled=true; n.continuous_space_enabled=true
	n.caves_enabled=true; n.rodent_family_enabled=true; n.bird_family_enabled=true; n.environment_enabled=true
	check(n.restore(w.snapshot()),"native receipt and save restore")
	game.queue_free(); await process_frame
	print("COMBAT_AI_QA ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
