extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const F=preload("res://runtime/ecology/ecology_skill_world_fields.gd")
func clone(w:Model)->Model:
	var other:=Model.new(); other.spatial_motion_enabled=true; other.realtime_combat_enabled=true; other.continuous_ground_enabled=true
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func recipe()->Dictionary:
	return {"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"wait","ticks":7},{"op":"velocity","percent":25}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":7,"interval":8,"count":4,"detach":true,"world":true,"drift":true,"seek":8},"multi":true}
func train(w:Model,a:Dictionary,b:Dictionary)->void:
	w.minute=maxi(w.minute,maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0))))+5
	for p in [a,b]:
		w.Social.cancel(w,p); w.Leisure.remove(w,p,"hit"); w.Courtship.cancel(w,p); w.Defense.clear(w,p,"fixture"); w.detach(p)
		p.activity="rest"; p.energy=98.0; p.hunger=5.0; p.thirst=5.0; p.sleep_pressure=0.0; p.stress=0.0
		p.hp=RT.Vitals.maximum(p); p.hp_residual=0.0
		for k in ["rt_position","rt_walk","skill_clock","wound","bleeding"]: p.erase(k)
	a.cell=w.xy(point(w)); b.cell=w.xy(point(w)+Vector2i.RIGHT)
func await_field(w:Model,a:Dictionary,s:Dictionary)->String:
	for i in range(800):
		for k in w.world_fields:
			if w.world_fields[k].field.owner==a.uid: return k
		if not w.duels.has(s.id): break
		w.advance_realtime(Motor.DT)
	return ""
func drain(w:Model)->void:
	for i in range(300):
		if w.world_fields.is_empty(): return
		w.advance_realtime(Motor.DT)
func run()->void:
	var w:=fixture(); w.continuous_ground_enabled=true; var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for p in actors:
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); p.merge(u.state,true)
	var p:=recipe()
	check(P.configure(w,a,p),"world field learned recipe")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"actual opposing recipe")
	for round in range(3):
		if round>0: train(w,a,b)
		print("TRAIN_GATE ",Combat.eligible(w,a)," ",Combat.eligible(w,b)," ",a.get("attached")," ",b.get("attached"))
		var s:=start(w,a,b); check(not s.is_empty(),"actual training "+str(round))
		if s.is_empty(): quit(1); return
		var id:=await_field(w,a,s)
		check(id!="","paid field promoted "+str(round))
		if id=="": quit(1); return
		if round==0:
			var copy:=clone(w); check(copy!=null,"active world field restored")
			var bad:=w.snapshot(); bad.world_fields[id].field.center[0]+=100
			check(copy!=null and not copy.restore(bad),"forged field position refused")
			var invalid:=w.snapshot(); invalid.world_fields[id].last_frame-=1
			check(copy!=null and not copy.restore(invalid),"forged movement clock refused")
		Combat.finish(w,s.id,"interrupted")
		drain(w)
		check(w.world_fields.is_empty() and not w.events.any(func(e):return e.kind=="hit" and e.data.get("world_field",{}).get("id")==id),"friendly pulses expire without consent")
	check(a.skill_research.hits>=P.MASTERY_HITS and P.equip(w,a,true),"three real cast successes equip recipe")
	if not a.skill_research.equipped: quit(1); return
	train(w,a,b)
	var c:=add_actor(w,point(w)+Vector2i.RIGHT+Vector2i.DOWN,0.0)
	var ids:Array=[a.uid,b.uid,c.uid]
	check(w.hit(b,a,1,false,{"hostile":true}) and w.hit(c,b,1,false,{"hostile":true}),"real conflict evidence")
	check(RT.Group.start_hostile(w,ids),"original genuine hostile group")
	var sid:=w.duel_of(a.uid)
	if sid=="": quit(1); return
	var s:Dictionary=w.duels[sid]; var target:Dictionary=w.animals[s.rt.motors[a.uid].opponent]
	RT.face(a,Motor.point(target)-Motor.point(a)); check(RT.arm(w,s,a,target),"real paid preparation")
	var id:=await_field(w,a,s); check(id!="","hostile field transferred")
	if id=="": quit(1); return
	var desc:Dictionary=w.world_fields[id].field
	check(desc.targets==[b.uid],"original conflict edges preserved")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.UP; root.add_child(scene)
	await process_frame
	scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
	var key:="world:"+id
	var before:=Vector2.INF
	if scene.field_views.has(key): before=scene.field_views[key].position
	Combat.finish(w,sid,"interrupted")
	scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
	check(before!=Vector2.INF and scene.field_views.has(key) and scene.field_views[key].visible and scene.field_views[key].texture!=null and before.distance_to(scene.field_views[key].position)<0.001,"native field sprite remains after source battle")
	var route:=Motor.queue_ground(w,b,w.pos(b.cell)+Vector2i.UP,"crawl")
	check(route,"native opponent movement begins after original duel")
	var copy:=clone(w); check(copy!=null and w.duels.is_empty(),"field saved after source duel ended")
	if copy==null: quit(1); return
	var hp:=int(b.hp); var limit:=F.due_frame(desc,1)
	while F.frame(w)<=limit:
		w.advance_realtime(Motor.DT); copy.advance_realtime(Motor.DT)
	var hs:=w.events.filter(func(e):return e.kind=="hit" and e.data.get("world_field",{}).get("id")==id)
	print("WORLD_HITS ",hs," desc ",desc," target ",Motor.point3(w,b)," allowed ",F.allowed_at(w,desc,a,b)," pulses ",w.events.filter(func(e):return e.kind=="world_field_pulse" and e.data.id==id))
	check(hs.size()==1 and hs[0].data.session=="" and int(b.hp)<hp,"real HP damage outside ended hostile battle")
	check(norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"out-of-battle pulse replay")
	scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
	check(scene.field_views.has(key) and scene.field_views[key].position.distance_to(before)>2.0 and F.visible_state(w.world_fields[id]).point.distance_to(Motor.unpack3(desc.center))>2.0,"actual independent field and native sprite both move after caster battle ends")
	var motion:Array=w.world_fields[id].motion
	check(motion.size()>1 and motion.all(func(x):return x.get("uid",b.uid)==b.uid) and motion.filter(func(x):return not x.is_empty()).size()>1,"actual visible target observations outside duel")
	var samples:=motion.filter(func(x):return not x.is_empty())
	check(samples.size()>1 and samples[0].at!=samples.back().at,"native route changes independent target samples")
	var bad:=w.snapshot(); bad.world_fields[id].motion[0]={"uid":c.uid,"at":Motor.pack3(Motor.point3(w,c))}
	check(not copy.restore(bad),"forged unrelated seek target refused")
	check(RT.Group.start_hostile(w,ids),"new real hostile battle")
	var sid2:=w.duel_of(a.uid)
	var end:=F.due_frame(desc,2)
	while F.frame(w)<=end: w.advance_realtime(Motor.DT)
	hs=w.events.filter(func(e):return e.kind=="hit" and e.data.get("world_field",{}).get("id")==id)
	print("CROSS_HITS ",hs," target ",Motor.point3(w,b)," allowed ",F.allowed_at(w,desc,a,b)," pulses ",w.events.filter(func(e):return e.kind=="world_field_pulse" and e.data.id==id))
	check(sid2!="" and sid2!=sid and hs.any(func(e):return e.data.session==sid2),"same paid field hits in new actual duel")
	check(hs.all(func(e):return e.uid==b.uid),"neutral third party excluded")
	check(clone(w)!=null,"cross-duel field receipt restores")
	drain(w)
	check(not w.world_fields.has(id),"original field expires")
	scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
	check(not scene.field_views.has(key),"expired world field removes sprite")
	scene.free()
	check(releases(w).filter(func(e):return e.data.session==sid and int(e.data.attack)==int(desc.paid.attack)).size()==1,"original field paid once")
	print("SCOPE234_WORLD_SEEK ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
