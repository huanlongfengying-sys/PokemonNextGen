extends SceneTree
const Trainer=preload("res://runtime/ecology/ecology_trainer.gd")
const Command=preload("res://runtime/ecology/ecology_trainer_command.gd")
const World=preload("res://runtime/ecology/caterpie_world.gd")
var checks:=0
var failures:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures+=1
	print("PASS " if ok else "FAIL ",label)
func healthy(w,a:Dictionary,b:Dictionary)->void:
	for p in [a,b]:
		p.activity="rest"; p.energy=98.0; p.hunger=5.0; p.thirst=5.0; p.stress=0.0; p.social=20.0; p.sleep_pressure=0.0; p.nature="JOLLY"
		p.relationships[b.uid if p.uid==a.uid else a.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
func own(w,a:Dictionary)->void:
	Trainer.bind(w,a,Trainer.PLAYER,"POKEBALL",false)
	a.relationships[Trainer.PLAYER]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
func clone(w):
	var n:=World.new()
	n.configure_kanto_test_profile(true)
	n.spatial_motion_enabled=true; n.size_variation_enabled=true; n.realtime_combat_enabled=true; n.continuous_ground_enabled=true; n.continuous_space_enabled=true
	n.caves_enabled=true; n.rodent_family_enabled=true; n.bird_family_enabled=true; n.environment_enabled=true
	return n if n.restore(w.snapshot()) else null
func released(w,sid:String,uid:String,move:String)->bool:
	return w.events.any(func(e):return e.kind=="rt_move_released" and e.uid==uid and e.data.session==sid and e.data.move==move and w.Realtime.Stamina.valid_cost(e.data,move))
func walk_cave(w,a:Dictionary,p:Vector2i)->bool:
	w.Caves.request_move(w,a,p)
	for i in range(2400):
		if not a.underground.has("motion"): break
		w.Caves.advance(w,a)
	a.activity="rest"
	return w.pos(a.underground.cell)==p
func cave(game,w)->void:
	var c:Dictionary=w.caves[w.Caves.MOUNTAIN_ID]
	var p:Vector2i=w.pos(c.portals[0].surface)
	var aid:String=w.spawn("RATTATA",p,"FEMALE")
	if aid=="": check(false,"cave native fixture spawn"); return
	var a:Dictionary=w.animals[aid]; a.size_value=0.5; a.activity="rest"; a.energy=98
	own(w,a)
	if not w.Caves.enter(w,a,c.id,0): check(false,"owned actor actual entrance"); return
	var x:=Vector2i(6,14); var y:=Vector2i(7,14); var player:=Vector2i(6,12)
	check(walk_cave(w,a,x),"owned actor walks inside real cave")
	var bid:String=w.spawn("RATTATA",p,"MALE")
	if bid=="": check(false,"opposing cave native fixture spawn"); return
	var b:Dictionary=w.animals[bid]; b.size_value=0.5; b.activity="rest"; b.energy=98
	check(w.Caves.enter(w,b,c.id,0) and walk_cave(w,b,y),"opponent actual entrance and native cave route")
	healthy(w,a,b)
	check(game.load_map(w.Caves.MOUNTAIN_MAP,player,2),"formal cave map and real player position")
	game.trainer_cursor=Trainer.team(w,Trainer.PLAYER).find(aid)
	check(not Command.hear(w,Trainer.PLAYER,Vector2i(0,0),a),"solid/foreign cave source rejected")
	var result:Dictionary=game.trainer_battle_action("start","",bid)
	check(result.ok,"formal cave trainer challenge")
	if not result.ok:
		print("CAVE DIAG ",Command.hear(w,Trainer.PLAYER,game.cell,a)," ",Command.source_at(w,game.cell,b)," ",a.underground," ",b.underground," ",w.cave_player); return
	var sid:String=w.duel_of(aid); var s:Dictionary=w.duels[sid]; var m:Dictionary=s.rt.motors[aid]
	check(game.trainer_battle_action("move","QUICKATTACK").ok,"cave specified native learned move")
	var copy=clone(w)
	check(copy!=null and copy.duels[sid].rt.motors[aid].trainer_order==m.trainer_order,"cave pending command restores")
	for i in range(240):
		w.advance_realtime(w.Motor.DT)
		if released(w,sid,aid,"QUICKATTACK") or not w.duels.has(sid): break
	check(released(w,sid,aid,"QUICKATTACK"),"cave actual paid release")
	if w.duels.has(sid):
		check(game.trainer_battle_action("tactic","defend").ok and m.trainer_tactic=="defend","cave defense tactic")
		check(game.trainer_battle_action("tactic","auto").ok,"cave autonomy toggle")
		check(game.trainer_battle_action("evade").ok,"cave emergency command received")
		for i in range(160):
			w.advance_realtime(w.Motor.DT)
			if not w.duels.has(sid): break
			if w.events.any(func(e):return e.uid==aid and e.kind=="trainer_order_executed" and e.data.get("kind")=="evade"): break
		check(w.events.any(func(e):return e.uid==aid and e.kind=="rt_evade_started" and e.data.session==sid and w.Realtime.Stamina.valid_cost(e.data,"EVADE")),"cave actual paid physical dodge")
	check(not w.Caves.combat_clear(w,a,w.Motor.point(a),Vector2(0,0)),"cave rock blocks movement")
	if w.duels.has(sid): w.Combat.finish(w,sid,"interrupted")
func water(game,w)->void:
	var p:=Vector2i(-1,-1); var q:=Vector2i(-1,-1); var bank:=Vector2i(-1,-1)
	# Native liquid, two legal dive origins and a reachable dry signalling cell.
	for value in w.water_cells.values():
		var t:Vector2i=w.pos(value)
		if w.Entities.water_depth(w,t)<2: continue
		for dir in w.DIRS:
			var n:Vector2i=t+dir
			if w.Entities.water_depth(w,n)<2 or w.region_id(t)!=w.region_id(n): continue
			for dy in range(-4,5):
				for dx in range(-4,5):
					var b:=t+Vector2i(dx,dy)
					if not w.inside(b) or not w.walkable(b) or w.region_id(b)!=w.region_id(t) or w.distance(b,t)>7 or w.distance(b,n)>7 or not w.SpatialMotion.player_clear(w,b,b): continue
					if not [t,n].all(func(z):return w.Habitat.sight_clear(w,Vector3(b.x*32.0,b.y*32.0,16),Vector3(z.x*32.0,z.y*32.0,0.1))): continue
					p=t; q=n; bank=b; break
				if bank.x>=0: break
			if bank.x>=0: break
		if bank.x>=0: break
	check(bank.x>=0,"reachable actual shoreline and connected water")
	if bank.x<0: return
	check(game.load_map(w.region_id(bank),bank,2),"formal surface bank")
	var aid:String=w.spawn("HORSEA",p,"FEMALE"); var bid:String=w.spawn("HORSEA",q,"MALE")
	check(aid!="" and bid!="","native aquatic actors")
	if aid=="" or bid=="": return
	var a:Dictionary=w.animals[aid]; var b:Dictionary=w.animals[bid]
	a.size_value=0.5; b.size_value=0.5; healthy(w,a,b); own(w,a)
	var Water=w.Realtime.AirSkill.Water
	check(w.Motor.queue_dive(w,a,p) and w.Motor.queue_dive(w,b,q),"native dive routes")
	for i in range(120):
		w.Motor.advance_space(w,a); w.Motor.advance_space(w,b)
		if Water.ready(a) and Water.ready(b) and w.Motor.point3(w,a).z< -0.4 and w.Motor.point3(w,b).z< -0.4: break
	check(Water.ready(a) and Water.ready(b),"both physically underwater")
	game.trainer_cursor=Trainer.team(w,Trainer.PLAYER).find(aid); game.ecology_view.selected=bid
	check(not Command.hear(w,Trainer.PLAYER,Vector2i(-1,-1),a),"unreachable water source rejected")
	var start:Dictionary=game.trainer_battle_action("start","",bid)
	check(start.ok,"formal shoreline challenges submerged opponent")
	if not start.ok:
		print("WATER DIAG ",Command.hear(w,Trainer.PLAYER,game.cell,a)," ",Command.source_at(w,game.cell,b)," ",w.Motor.point3(w,a)," ",w.Motor.point3(w,b)," bank ",bank," p ",p," q ",q); return
	var sid:String=w.duel_of(aid); var s:Dictionary=w.duels[sid]; var m:Dictionary=s.rt.motors[aid]
	if "water-evade" in OS.get_cmdline_user_args():
		var initial:Vector3=w.Motor.point3(w,a)
		print("WATER EV DIAG ",initial," ",w.Motor.point3(w,b)," route ",a.rt_space," cand ",Water.evade_direction(w,a,b,false)," up ",Water.route_step(w,a,Vector3.BACK,8)," down ",Water.route_step(w,a,Vector3.FORWARD,8))
		check(game.trainer_battle_action("evade").ok,"underwater emergency order accepted")
		var displacement:=0.0; var paid:=false
		for i in range(90):
			w.advance_realtime(w.Motor.DT)
			if not w.duels.has(sid): break
			displacement=maxf(displacement,w.Motor.point3(w,a).distance_to(initial))
			if i%5==0: print("WATER EV DIAG T ",i," ",m.phase," enemy ",s.rt.motors[bid].phase," threat ",m.get("threat",{})," order ",m.get("trainer_order",{}))
			paid=w.events.any(func(e):return e.kind=="rt_evade_started" and e.uid==aid and e.data.session==sid and w.Realtime.Stamina.valid_cost(e.data,"EVADE"))
			if paid and displacement>0.1: break
		check(paid and displacement>0.1,"actual paid underwater displacement")
		print("WATER EVADE DISPLACEMENT ",displacement," depth ",w.Motor.point3(w,a).z)
		check(clone(w)!=null,"underwater dodge snapshot restores")
		return
	check(game.trainer_battle_action("move","WATERGUN").ok,"underwater specified native learned move")
	var copy=clone(w)
	check(copy!=null and copy.duels[sid].rt.motors[aid].trainer_order==m.trainer_order,"underwater pending command restores")
	for i in range(90):
		w.advance_realtime(w.Motor.DT)
		if released(w,sid,aid,"WATERGUN") or not w.duels.has(sid): break
	check(released(w,sid,aid,"WATERGUN"),"underwater actual paid release")
	if w.duels.has(sid):
		check(game.trainer_battle_action("tactic","defend").ok,"underwater defensive tactic")
		check(game.trainer_battle_action("tactic","auto").ok,"underwater autonomy toggle")
		check(game.trainer_battle_action("stop").ok,"underwater stop command")
	for i in range(100):
		if not w.duels.has(sid): break
		w.advance_realtime(w.Motor.DT)
	check(w.events.any(func(e):return e.kind=="battle_action" and e.uid==aid and e.data.session==sid and e.data.move=="WATERGUN" and e.data.rt.get("water_combat",false)),"underwater native release settles")
	check(clone(w)!=null,"water combat result restore")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game)
	await process_frame
	var w=game.ecology
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal current founder policy retained")
	check(Trainer.register(w,Trainer.PLAYER,10),"native trainer registration")
	if "water" in OS.get_cmdline_user_args() or "water-evade" in OS.get_cmdline_user_args(): water(game,w)
	else: cave(game,w)
	game.queue_free()
	await process_frame
	print("MEDIUM_QA ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
