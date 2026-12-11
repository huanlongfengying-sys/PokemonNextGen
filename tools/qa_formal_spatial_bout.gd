extends SceneTree
const Trainer=preload("res://runtime/ecology/ecology_trainer.gd")
const Spatial=preload("res://runtime/ecology/ecology_combat_spatial.gd")
const World=preload("res://runtime/ecology/caterpie_world.gd")
var checks:=0
var failures:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures+=1
	print("PASS " if ok else "FAIL ",label)
func clone(w):
	var n:=World.new()
	n.configure_kanto_test_profile(true)
	n.spatial_motion_enabled=true; n.size_variation_enabled=true; n.realtime_combat_enabled=true; n.continuous_ground_enabled=true; n.continuous_space_enabled=true
	n.caves_enabled=true; n.rodent_family_enabled=true; n.bird_family_enabled=true; n.environment_enabled=true
	return n if n.restore(w.snapshot()) else null
func spawn_actor(w,kind:String,at:Vector2i)->Dictionary:
	var id:String=w.spawn(kind,at,"FEMALE",false,[],true)
	if id=="": return {}
	var a:Dictionary=w.animals[id]
	w.individual.update_level(a,80)
	a.size_value=0.5; a.activity="rest"; a.hunger=5.0; a.thirst=5.0; a.energy=98.0; a.stress=0.0; a.social=20.0; a.sleep_pressure=0.0
	return a
func pair(w,a:Dictionary,b:Dictionary)->void:
	for p in [a,b]:
		p.relationships[b.uid if p.uid==a.uid else a.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	Trainer.bind(w,a,Trainer.PLAYER,"POKEBALL",false)
	a.relationships[Trainer.PLAYER]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
func open_ground(game,w)->Vector2i:
	for y in range(game.cell.y-5,game.cell.y+6):
		for x in range(game.cell.x-5,game.cell.x+6):
			var p:=Vector2i(x,y)
			if w.distance(p,game.cell)<3 or w.distance(p,game.cell)>5: continue
			if [p,p+Vector2i.RIGHT,p+Vector2i.UP,p+Vector2i.RIGHT+Vector2i.UP,p+Vector2i.DOWN].all(func(q):return w.inside(q) and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and w.region_id(q)==w.region_id(game.cell) and w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(q.x*32.0,q.y*32.0,8)) and w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(q.x*32.0,q.y*32.0,44))): return p
	return Vector2i(-1,-1)
func water_cell(w)->Vector2i:
	for value in w.water_cells.values():
		var p:Vector2i=w.pos(value)
		if w.Entities.water_depth(w,p)>=3 and w.Entities.liquid_at(w,p): return p
	return Vector2i(-1,-1)
func takeoff(w,a:Dictionary,z:float)->bool:
	for i in range(100):
		var at:Vector3=w.Motor.point3(w,a)
		if at.z>=z-0.001: return true
		if not w.Motor.move_air(w,a,Vector3(at.x,at.y,minf(z,at.z+2))): return false
	return false
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game); await process_frame
	var w=game.ecology
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal current founder policy")
	check(w.trainers.has(Trainer.PLAYER) and Trainer.bag(w,Trainer.PLAYER)!=null and not Trainer.register(w,Trainer.PLAYER,10),"native trainer registration")
	var p:=open_ground(game,w); var wet:=water_cell(w)
	check(p.x>=0 and wet.x>=0,"native land and deep water")
	if p.x<0 or wet.x<0: quit(1); return
	var mode:String="range" if "range" in OS.get_cmdline_user_args() else "dive" if "dive" in OS.get_cmdline_user_args() else "jump"
	var a:=spawn_actor(w,"PIKACHU" if mode=="range" else "RATTATA",p); var b:=spawn_actor(w,"PIDGEY",p+Vector2i.RIGHT)
	var fish:=spawn_actor(w,"HORSEA",wet)
	check(not a.is_empty() and not b.is_empty() and not fish.is_empty(),"native physical species")
	if a.is_empty() or b.is_empty() or fish.is_empty(): quit(1); return
	if mode=="dive": pair(w,b,a)
	else: pair(w,a,b)
	var water=w.Realtime.AirSkill.Water
	var v:=Vector3(wet.x*32,wet.y*32,0)
	var dry:=Vector3(p.x*32,p.y*32,0)
	check(water.open_segment(w,v-Vector3(0,0,8),v+Vector3(0,0,16)),"liquid to air continuous path")
	check(water.open_segment(w,v+Vector3(0,0,16),v-Vector3(0,0,8)),"air to liquid continuous path")
	check(not water.open_segment(w,dry-Vector3(0,0,8),dry+Vector3(0,0,16)),"no projectile through dry ground")
	check(not water.open_segment(w,v-Vector3(0,0,300),v),"no projectile through pond floor")
	var s:Dictionary={"id":"test_geometry","spatial_bout":true,"airborne_combat":true}
	check(w.Motor.Jump.possible(w,s,fish),"aquatic physical surface jump allowed")
	var before:float=fish.energy
	check(w.Motor.Jump.begin(w,s,fish),"actual aquatic takeoff")
	var peak:=0.0
	for i in range(240):
		peak=maxf(peak,w.Motor.point3(w,fish).z)
		if not w.Motor.Jump.active(fish): break
		w.Motor.Jump.step(w,fish)
	check(peak>2 and not w.Motor.Jump.active(fish) and absf(w.Motor.point3(w,fish).z)<0.01 and fish.energy<before and w.Entities.liquid_at(w,w.pos(fish.cell)),"aquatic arc and real liquid landing costs")
	check(takeoff(w,b,36),"native flying target at altitude")
	check(w.Motor.Jump.possible(w,s,a),"ground attacker can jump in spatial bout")
	var origin:Vector3=w.Motor.point3(w,a)
	check(w.Motor.Jump.begin(w,s,a),"ground takeoff in spatial bout")
	var max_x:=0.0
	for i in range(180):
		if not w.Motor.Jump.active(a): break
		w.Motor.Jump.step(w,a,Vector2(-0.2,0))
		max_x=maxf(max_x,absf(w.Motor.point3(w,a).x-origin.x))
	check(max_x>0.2 and not w.Motor.Jump.active(a),"ballistic horizontal movement and landing")
	var gate:bool=w.Realtime.get_script_constant_map().get("SPATIAL_BOUT_READY",false)
	print("SPATIAL CORE CONNECTED ",gate)
	if gate:
		game.trainer_cursor=Trainer.team(w,Trainer.PLAYER).find(a.uid)
		game.ecology_view.selected=b.uid
		a.activity="rest"; b.activity="rest"
		if mode=="dive":
			var old:=a; a=b; b=old
			a.relationships[Trainer.PLAYER]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
			game.trainer_cursor=Trainer.team(w,Trainer.PLAYER).find(a.uid); game.ecology_view.selected=b.uid
		var move:String="THUNDERSHOCK" if mode=="range" else "TACKLE" if mode=="dive" else "QUICKATTACK"
		w.individual.unit(a).learn_move(move,0)
		w.individual.unit(b).learn_move("GROWL",0); b.moves=[w.Realtime.pp_entry(b,"GROWL").duplicate(true)]
		var started:Dictionary=game.trainer_battle_action("start","",b.uid)
		check(started.ok,"formal mixed battle")
		if not started.ok:
			print("START DIAG ",started," signal=",w.Realtime.Command.hear(w,Trainer.PLAYER,game.cell,a)," other=",w.Realtime.Command.source_at(w,game.cell,b)," pos=",w.Motor.point3(w,a)," ",w.Motor.point3(w,b)," cell=",game.cell)
			print("ACTORS ",a," ",b)
			print("ADMISSION ",w.Combat.can_continue(a,false,true)," ",w.Combat.can_continue(b,false,true)," ",w.Realtime.native_ready(a)," ",w.Realtime.native_ready(b)," ",w.Combat.Traits.willing(a,b,"social")," ",w.Combat.Traits.willing(b,a,"social")," ",w.Realtime.AirSkill.Water.open_segment(w,w.Motor.point3(w,a),w.Motor.point3(w,b)))
		if started.ok:
			var sid:String=w.duel_of(a.uid)
			check(w.duels[sid].get("spatial_bout",false),"same native spatial session")
			check(game.trainer_battle_action("move",move).ok,"existing move button interface")
			var launched:=false; var actual:=false; var airborne_hit:=false; var takeoff_event:=false
			for i in range(500):
				w.advance_realtime(w.Motor.DT)
				launched=w.events.any(func(e):return e.kind=="rt_move_released" and e.uid==a.uid and e.data.session==sid)
				actual=w.events.any(func(e):return e.kind=="battle_action" and e.uid==a.uid and e.data.session==sid and e.data.damage>0 and e.data.move==move)
				var hits:Array=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==a.uid and e.data.session==sid and e.data.damage>0 and e.data.move==move)
				airborne_hit=hits.any(func(e):return float(e.data.rt.get("target_z",0))>2 if mode=="range" else float(e.data.rt.get("source_z",0))>2 and (float(e.data.rt.get("target_z",0))>2 if mode=="jump" else absf(float(e.data.rt.get("target_z",0)))<0.01))
				takeoff_event=w.events.any(func(e):return e.kind=="combat_attack_takeoff" and e.uid==a.uid and e.data.session==sid)
				if actual or not w.duels.has(sid): break
			check(launched,"native paid attack in mixed battle")
			check(actual,"actual mixed hit")
			check(airborne_hit,"height-specific hit "+mode)
			if mode=="jump": check(takeoff_event,"autonomous attack takeoff")
			print("MODE EVENTS ",w.events.filter(func(e):return e.kind in ["combat_attack_takeoff","battle_action","rt_move_released"] and e.data.get("session","")==sid))
			check(clone(w)!=null,"mixed save roundtrip")
	else:
		print("BLOCKED mixed battle entry by shared source ownership; geometry QA only")
	game.queue_free(); await process_frame
	print("SPATIAL_BOUT_QA ",checks-failures,"/",checks," full=",gate)
	quit(0 if failures==0 else 1)
