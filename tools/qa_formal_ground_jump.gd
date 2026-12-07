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
func clone(w):
	var n:=World.new()
	n.configure_kanto_test_profile(true)
	n.spatial_motion_enabled=true; n.size_variation_enabled=true; n.realtime_combat_enabled=true; n.continuous_ground_enabled=true; n.continuous_space_enabled=true
	n.caves_enabled=true; n.rodent_family_enabled=true; n.bird_family_enabled=true; n.environment_enabled=true
	return n if n.restore(w.snapshot()) else null
func capture(game,w,a:Dictionary,name:String)->bool:
	if DisplayServer.get_name()=="headless": return false
	game.ecology_view.sync_actors(false)
	game.camera.force_update_scroll()
	await process_frame
	await RenderingServer.frame_post_draw
	if not game.ecology_view.actors.has(a.uid): return false
	var node:Node2D=game.ecology_view.actors[a.uid]
	var height:float=float(node.get_meta("physical_height",-999.0))
	var image:=root.get_texture().get_image()
	var dir:="res://.motion-unification/trainer-simple-dec06"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var rc:=image.save_png(dir+"/"+name+".png")
	print("VISUAL FRAME ",name," rendered_height=",height," native=",w.Motor.point3(w,a).z," size=",image.get_size()," rc=",rc)
	return rc==OK and absf(height-w.Motor.point3(w,a).z)<0.01
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game)
	await process_frame
	var w=game.ecology
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal world population")
	check(Trainer.register(w,Trainer.PLAYER,10),"native trainer")
	var at:=Vector2i(-1,-1)
	for y in range(game.cell.y-5,game.cell.y+6):
		for x in range(game.cell.x-5,game.cell.x+6):
			var p:=Vector2i(x,y)
			if w.distance(p,game.cell)<3 or w.distance(p,game.cell)>5: continue
			if [p,p+Vector2i.RIGHT,p+Vector2i.UP,p+Vector2i.RIGHT+Vector2i.UP,p+Vector2i.DOWN].all(func(q):return w.inside(q) and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and w.region_id(q)==w.region_id(game.cell) and w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(q.x*32.0,q.y*32.0,8))):
				at=p; break
		if at.x>=0: break
	check(at.x>=0,"real open ground")
	if at.x<0: quit(1); return
	var aid:String=w.spawn("RATTATA",at,"FEMALE",false,[],true)
	var bid:String=w.spawn("RATTATA",at+Vector2i.RIGHT,"MALE",false,[],true)
	check(aid!="" and bid!="","native ground pair")
	if aid=="" or bid=="": quit(1); return
	var a:Dictionary=w.animals[aid]; var b:Dictionary=w.animals[bid]
	for p in [a,b]:
		var tackle:Dictionary=w.Realtime.pp_entry(p,"TACKLE").duplicate(true)
		w.individual.update_level(p,100 if p.uid==aid and "clear" in OS.get_cmdline_user_args() else 45)
		p.moves=[tackle]; p.size_value=0.5; p.activity="rest"; p.hunger=5.0; p.thirst=5.0; p.energy=98.0; p.stress=0.0; p.social=20.0; p.sleep_pressure=0.0
		p.relationships[bid if p.uid==aid else aid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	Trainer.bind(w,a,Trainer.PLAYER,"POKEBALL",false)
	a.relationships[Trainer.PLAYER]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
	game.ecology_view.selected=bid
	check(game.trainer_battle_action("start","",bid).ok,"formal trainer battle")
	var sid:String=w.duel_of(aid)
	if sid=="": quit(1); return
	for i in range(12):
		w.Combat.tick(w)
		if w.duels.has(sid) and w.duels[sid].phase=="realtime": break
		w.advance_realtime(0.5)
	if not w.duels.has(sid) or w.duels[sid].phase!="realtime": check(false,"native real-time session"); quit(1); return
	var s:Dictionary=w.duels[sid]; var m:Dictionary=s.rt.motors[aid]
	if "clear" in OS.get_cmdline_user_args():
		var axis:Vector2=(w.Motor.point(b)-w.Motor.point(a)).normalized()
		for i in range(7):
			if not w.Motor.move(w,b,w.Motor.point(b)+axis*2.0): break
	var J=w.Motor.Jump
	check(J.possible(w,s,a),"anatomical and collision-based takeoff admitted")
	print("JUMP FIXTURE ",w.Motor.point3(w,a)," foe ",w.Motor.point3(w,b)," height ",J.height(w,a)," ext ",w.Realtime.BodySkill.Body.collision_volume(a)+w.Realtime.BodySkill.Body.collision_volume(b))
	var no_jump=clone(w) if "clear" in OS.get_cmdline_user_args() else null
	if no_jump!=null:
		no_jump.Realtime.Command.issue(no_jump,Trainer.PLAYER,game.cell,aid,"move","TACKLE",bid,{"op":"lte","metric":"target_distance","value":0})
	var hp0:int=a.hp
	var visual:bool="visual" in OS.get_cmdline_user_args()
	if visual: check(await capture(game,w,a,"ground_before"),"GPU ground frame")
	game.ecology_view.sync_actors(false); game.camera.force_update_scroll()
	var adaptive:bool="adaptive" in OS.get_cmdline_user_args()
	var handled:=false
	if adaptive:
		var ev:=InputEventKey.new(); ev.keycode=KEY_SPACE; ev.pressed=true
		handled=game.trainer_battle_key(ev)
	else:
		var node:Node2D=game.ecology_view.actors[bid]
		handled=game.trainer_context(node.get_global_transform_with_canvas()*Vector2(0,-8))
		for i in range(game.trainer_menu_rows.size()):
			if game.trainer_menu_rows[i].kind=="jump": game.trainer_menu.id_pressed.emit(i); break
		game.trainer_menu.hide()
	check(handled and m.get("trainer_order",{}).get("kind")==("evade" if adaptive else "jump"),"Space adaptive or context explicit vertical instruction")
	var peak_captured:=false
	var initial:Vector3=w.Motor.point3(w,a)
	var peak:=0.0; var ascended:=false; var landed:=false; var restored:=false; var copy=null; var checked_clear:=false; var checked_low:=false
	for i in range(240):
		w.advance_realtime(w.Motor.DT)
		if no_jump!=null: no_jump.advance_realtime(no_jump.Motor.DT)
		var p:Vector3=w.Motor.point3(w,a)
		peak=maxf(peak,p.z)
		if visual and not peak_captured and p.z>=40.0:
			peak_captured=true
			check(await capture(game,w,a,"ground_airborne"),"GPU rendered height equals physical jump")
		if J.active(a):
			ascended=true
			if copy==null and p.z>2:
				copy=clone(w)
				restored=copy!=null and copy.animals[aid].rt_jump==a.rt_jump and copy.animals[aid].rt_air==a.rt_air
			if p.z>0 and not checked_low:
				var near:float=w.Realtime.Carrier.live_fraction(w,a,Vector2(p.x-10,p.y),Vector2(p.x+10,p.y),Vector2(p.x,p.y),"line")
				if near>=0: checked_low=true
			if p.z>w.Realtime.BodySkill.Body.collision_volume(a).z+float(w.Realtime.Carrier.spec("line").width):
				checked_clear=w.Realtime.Carrier.live_fraction(w,a,Vector2(p.x-10,p.y),Vector2(p.x+10,p.y),Vector2(p.x,p.y),"line")<0
			if p.z>2 and not a.get("space_airborne",false) and i%10==0: print("JUMP STEP ",i," ",p," ",a.rt_jump)
		elif ascended and p.z==0:
			landed=true
			if not "clear" in OS.get_cmdline_user_args(): break
			if w.events.any(func(e):return e.kind=="battle_action" and e.uid==bid and e.data.get("session")==sid): break
		if i%20==0 and w.duels.has(sid): print("JUMP T ",i," ",m.phase," foe ",s.rt.motors[bid].phase," order ",m.get("trainer_order",{})," pos ",p)
	if "clear" in OS.get_cmdline_user_args():
		var actual=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==bid and e.data.get("session")==sid)
		var normal=no_jump.events.filter(func(e):return e.kind=="battle_action" and e.uid==bid and e.data.get("session")==sid) if no_jump!=null else []
		print("CLEAR CONTROL ",normal," actual ",actual," hp ",a.hp,"/",hp0)
		check(not normal.is_empty() and normal[0].data.damage>0,"same-state ground control is hit")
		check(not actual.is_empty() and actual[0].data.damage==0 and actual[0].data.rt.reason=="missed" and actual[0].data.rt.has("evade"),"actual enemy tackle misses with swept 3D evidence")
	else: check(a.hp<hp0,"late jump can still be hit")
	check(ascended and peak>2,"actual vertical takeoff not teleport")
	check(landed and not a.has("rt_air") and not a.has("rt_jump") and w.Motor.point3(w,a).z==0,"gravity lands on original physical ground")
	check(restored,"midair snapshot restores")
	check(w.events.filter(func(e):return e.kind=="rt_evade_started" and e.uid==aid and e.data.get("session")==sid and w.Realtime.Stamina.valid_cost(e.data,"EVADE")).size()==1,"one paid evade")
	check(w.events.any(func(e):return e.kind=="trainer_order_executed" and e.uid==aid and e.data.get("kind")==("evade" if adaptive else "jump")),"trainer jump executed receipt")
	check(checked_low and checked_clear,"low carrier may hit low jump; elevated body clears same carrier")
	check(not a.get("space_airborne",false),"not converted to flight")
	check(clone(w)!=null,"landed snapshot restores")
	if visual:
		check(peak_captured,"GPU apex captured")
		check(await capture(game,w,a,"ground_landed"),"GPU landed frame")
	print("JUMP PEAK ",peak," initial ",initial," pos ",w.Motor.point3(w,a))
	print("JUMP EVENTS ",w.events.filter(func(e):return e.kind in ["ground_jump_started","ground_jump_landed","rt_evade_completed","battle_action"] and (e.uid==aid or e.uid==bid)))
	game.queue_free()
	await process_frame
	print("GROUND_JUMP_QA ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
