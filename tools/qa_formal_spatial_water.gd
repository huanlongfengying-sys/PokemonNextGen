extends SceneTree
const Trainer=preload("res://runtime/ecology/ecology_trainer.gd")
const World=preload("res://runtime/ecology/caterpie_world.gd")
var checks:=0
var failures:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures+=1
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game); await process_frame
	var w=game.ecology
	check(w.trainers.has(Trainer.PLAYER) and Trainer.bag(w,Trainer.PLAYER)!=null and not Trainer.register(w,Trainer.PLAYER,10),"native trainer")
	var leap:bool="leap" in OS.get_cmdline_user_args()
	var p:=Vector2i(-1,-1); var q:=Vector2i(-1,-1); var bank:=Vector2i(-1,-1)
	var path:Array[Vector2i]=[]
	for value in w.water_cells.values():
		var t:Vector2i=w.pos(value)
		if w.Entities.water_depth(w,t)<2: continue
		for dir in w.DIRS:
			var n:Vector2i=t+dir
			if w.Entities.water_depth(w,n)<2 or w.region_id(t)!=w.region_id(n): continue
			for dy in range(-4,5):
				for dx in range(-4,5):
					var k:=t+Vector2i(dx,dy)
					if not w.inside(k) or not w.walkable(k) or w.region_id(k)!=w.region_id(t) or w.distance(k,t)>7 or w.distance(k,n)>7 or not w.SpatialMotion.player_clear(w,k,k): continue
					if not [t,n].all(func(z):return w.Habitat.sight_clear(w,Vector3(k.x*32.0,k.y*32.0,16),Vector3(z.x*32.0,z.y*32.0,0.1))): continue
					if w.region_id(k)!=game.map_id:continue
					var route:Array[Vector2i]=game.player_nav_route(k)
					if route.is_empty() and k!=game.cell:continue
					p=t; q=n; bank=k;path=route; break
				if bank.x>=0: break
			if bank.x>=0: break
		if bank.x>=0: break
	check(p.x>=0,"legal shore")
	if p.x<0: quit(1); return
	var human:Dictionary=game.native_avatar.body(game)
	for cell in path:
		if not game.native_avatar.step_input(game,cell-game.cell):break
		for tick in range(600):
			if not human.has("rt_walk") and not human.has("rt_space"):break
			if human.has("rt_walk"):w.Motor.advance_walk(w,human)
			elif human.has("rt_space"):w.Motor.advance_space(w,human)
		game.native_avatar.sync_view(game)
		if game.cell!=cell:break
	check(game.cell==bank and game.native_avatar.at_view(game,human,game.map_id,bank),"native trainer actually walks to shore")
	if game.cell!=bank:quit(1);return
	var aid:String=w.spawn("HORSEA",p,"FEMALE",false,[],true)
	var launch_cell:=Vector2i(-1,-1)
	for d in w.DIRS:
		var k:Vector2i=bank+d
		if w.walkable(k) and w.SpatialMotion.player_clear(w,k,k):launch_cell=k;break
	var bid:String=w.spawn("PIDGEY",launch_cell,"MALE",false,[],true)
	check(aid!="" and bid!="","native actors")
	if aid=="" or bid=="": quit(1); return
	var a:Dictionary=w.animals[aid]; var b:Dictionary=w.animals[bid]
	for actor in [a,b]:
		w.individual.update_level(actor,80)
		actor.size_value=0.5; actor.activity="rest"; actor.energy=98.0; actor.hunger=5.0; actor.thirst=5.0; actor.stress=0.0; actor.social=20.0; actor.sleep_pressure=0.0
		actor.relationships[bid if actor.uid==aid else aid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	Trainer.bind(w,a,Trainer.PLAYER,"POKEBALL",false)
	a.relationships[Trainer.PLAYER]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
	var move:String="TACKLE" if leap else "WATERGUN"
	w.individual.unit(a).learn_move(move,0)
	w.individual.unit(b).learn_move("GROWL",0); b.moves=[w.Realtime.pp_entry(b,"GROWL").duplicate(true)]
	for i in range(18):
		var at:Vector3=w.Motor.point3(w,b)
		if not w.Motor.move_air(w,b,at+Vector3(0,0,2)): break
	check(w.Motor.point3(w,b).z>=30,"bird really airborne")
	var overhead:=Vector3(q.x*32.0,q.y*32.0,36.0)
	for i in range(200):
		var at:Vector3=w.Motor.point3(w,b)
		if at.distance_to(overhead)<0.01: break
		if not w.Motor.move_air(w,b,at.move_toward(overhead,2.0)): break
	var flight_point:Vector3=w.Motor.point3(w,b)
	check(flight_point.z>=30 and w.Entities.liquid_at(w,w.pos(b.cell)) and Vector2(flight_point.x,flight_point.y).distance_to(Vector2(bank)*32)>16,"bird actually flies from shore above liquid")
	check(game.map_id==w.region_id(bank) and game.cell==bank and game.native_avatar.at_view(game,human,game.map_id,bank),"formal shore map")
	if leap:
		# A realistic attack needs room for the initial vertical arc.
		# Move the opponent sideways via native movement; no pose injection.
		for dir in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]:
			var target:=Vector3(p.x*32+dir.x*40,p.y*32+dir.y*40,36)
			for i in range(50):
				var at:Vector3=w.Motor.point3(w,b)
				if at.distance_to(target)<0.01: break
				if not w.Motor.move_air(w,b,at.move_toward(target,2.0)): break
			var pos:Vector3=w.Motor.point3(w,b)
			if Vector2(pos.x-p.x*32,pos.y-p.y*32).length()>=32 and Vector2(pos.x-p.x*32,pos.y-p.y*32).length()<=48 and w.Realtime.Command.source_at(w,game.cell,b).x>=0: break

	check(w.Motor.queue_dive(w,a,p),"real dive")
	var water=w.Realtime.AirSkill.Water
	for i in range(120):
		w.Motor.advance_space(w,a)
		if water.ready(a) and w.Motor.point3(w,a).z< -0.4: break
	check(water.ready(a),"fish actually submerged")
	a.activity="rest"; b.activity="rest"
	game.trainer_cursor=Trainer.team(w,Trainer.PLAYER).find(aid); game.ecology_view.selected=bid
	print("WET DIAG ",w.Motor.point3(w,a)," ",w.Motor.point3(w,b)," at ",q," signal ",w.Realtime.Command.hear(w,Trainer.PLAYER,game.cell,a)," other ",w.Realtime.Command.source_at(w,game.cell,b)," path ",water.open_segment(w,w.Motor.point3(w,a),w.Motor.point3(w,b)))
	var started:Dictionary=game.trainer_battle_action("start","",bid)
	check(started.ok,"mixed shoreline challenge")
	if not started.ok: quit(1); return
	var sid:String=w.duel_of(aid)
	check(game.trainer_battle_action("move",move).ok,"existing command menu")
	var hits:Array=[]
	var peak:=0.0
	for i in range(500):
		w.advance_realtime(w.Motor.DT)
		peak=maxf(peak,w.Motor.point3(w,a).z)
		hits=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==aid and e.data.session==sid and e.data.move==move and e.data.damage>0)
		if not hits.is_empty() or not w.duels.has(sid): break
	check(not hits.is_empty(),"paid actual damage")
	print("WET HIT ",hits," peak ",peak," fish ",w.Motor.point3(w,a))
	check(hits.any(func(e):return e.data.rt.source_z>2 and e.data.rt.target_z>2 if leap else e.data.rt.source_z<0 and e.data.rt.target_z>2),"real cross-height contact")
	if leap:
		check(w.events.any(func(e):return e.kind=="combat_surfaced" and e.uid==aid),"surface before leap")
		check(w.events.any(func(e):return e.kind=="combat_attack_takeoff" and e.uid==aid),"aquatic attack takeoff")
	var copy:=World.new()
	copy.configure_kanto_test_profile(true); copy.spatial_motion_enabled=true; copy.size_variation_enabled=true; copy.realtime_combat_enabled=true; copy.continuous_ground_enabled=true; copy.continuous_space_enabled=true; copy.caves_enabled=true; copy.rodent_family_enabled=true; copy.bird_family_enabled=true; copy.environment_enabled=true
	check(copy.restore(w.snapshot()),"native snapshot restore")
	if leap:
		for i in range(200):
			w.advance_realtime(w.Motor.DT)
			if not w.Motor.Jump.active(a) and w.Motor.point3(w,a).z==0: break
		check(w.Motor.point3(w,a).z==0 and w.Entities.liquid_at(w,w.pos(a.cell)),"liquid landing")
	game.queue_free(); await process_frame
	print("SPATIAL_WATER_QA ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
