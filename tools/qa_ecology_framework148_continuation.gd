extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const D=preload("res://runtime/ecology/ecology_skill_coherent.gd")
func place(w:Model,a:Dictionary,pos:Vector2)->bool:
	for i in range(40):
		var old:=Motor.point(a)
		if old.distance_to(pos)<0.001: return true
		if not Motor.move(w,a,old.move_toward(pos,1.5)): return false
	return false
func run()->void:
	var w:=fixture(); var pos:=point(w)
	var a:=add_actor(w,pos+Vector2i.UP,0.0); var b:=add_actor(w,pos+Vector2i.DOWN,0.0); var c:=add_actor(w,pos+Vector2i(2,0),0.0)
	var actors:Array=[a,b,c]; var ids:Array=[a.uid,b.uid,c.uid]
	for v in actors:
		for other in actors:
			if v.uid!=other.uid: v.relationships[other.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); v.merge(u.state,true)
	var center:=Vector2(pos*32)
	var dy:=3.2*sin(deg_to_rad(60.0))*12.0
	check(place(w,a,center+Vector2(0,-dy)) and place(w,b,center+Vector2(0,dy)) and place(w,c,center+Vector2(dy/tan(deg_to_rad(30.0)),0)),"actual initial actor geometry through native motion")
	for j in range(2):
		var sign_now:int=1 if j==0 else -1
		var rows:Array=[]
		for k in range(2):
			rows.append({"angle":k*5,"share":50,"vm":[{"op":"turn","degrees":sign_now*30},{"op":"wait","ticks":12}],"after_fusion":[{"op":"wait","ticks":2},{"op":"turn","degrees":sign_now*45},{"op":"wait","ticks":3},{"op":"turn","degrees":-sign_now*90},{"op":"wait","ticks":3},{"op":"turn","degrees":sign_now*45},{"op":"velocity","percent":100},{"op":"track","rate":10}]})
		var p:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"coalesce":true,"couple":true,"split":rows,"multi":true,"payload":[{"kind":"damage","share":100}]}
		check(P.configure(w,actors[j],p),"learned independent cast "+str(j))
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"damage","share":100}],"split":[{"angle":0,"share":50},{"angle":5,"share":50}],"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	check(P.configure(w,c,hold),"target's actual hold recipe")
	check(Combat.start_group(w,ids),"actual mutually admitted group spar")
	var sid:=w.duel_of(a.uid)
	if sid=="": quit(1); return
	var s:Dictionary=w.duels[sid]
	for v in [a,b]: s.rt.motors[v.uid].opponent=c.uid
	for v in actors:
		var target:Dictionary=w.animals[s.rt.motors[v.uid].opponent]
		RT.face(v,Motor.point(target)-Motor.point(v))
		check(RT.arm(w,s,v,target),"ordinary paid windup "+v.uid)
	var scene:Node=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=pos; root.add_child(scene)
	await process_frame
	var copy:Model=null; var fused:=false; var moving:=false; var complete:=false
	var old_ref:WeakRef=null; var stages:Array=[]; var trace_seen:=false
	for i in range(160):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(sid): break
		var groups:=D.current_groups(w)
		if fused:
			var n:=groups.size()
			if stages.is_empty() or stages.back()!=n: stages.append(n)
			for g in groups:
				for row in g: trace_seen=trace_seen or row.get("resume",{}).get("trace",{}).get("targets",[]).size()>0
		for group in groups:
			var owners:Array=[]
			for row in group:
				if row.a.uid not in owners: owners.append(row.a.uid)
			if owners.size()==2:
				moving=moving or group[0].segment.from.distance_to(group[0].segment.to)>1.0
				if not fused:
					fused=true; print("FUSED ",D.keys(group)," ",group[0].segment)
					check(group.size()==4 and group.map(func(x):return x.units).reduce(func(x,y):return x+y,0)==2400,"four real components from two independently paid casters")
					var key:=D.runner_key(group)
					check(w.field_runners.has(key) and w.coherent_members.has(key) and w.coherent_members.size()==1,"one persistent GAS instance for merged moving carrier")
					if w.field_runners.has(key): old_ref=weakref(w.field_runners[key])
					var snap:=w.snapshot()
					var parsed:Dictionary=JSON.parse_string(JSON.stringify(snap))
					print("VALID_NATIVE ",Combat.valid(w,parsed.duels,parsed.animals,int(parsed.minute),int(parsed.next_duel))," DYNRAW ",D.valid_history(w,snap.events,snap.duels,snap.get("world_fields",{}))," DYNPARSED ",D.valid_history(w,parsed.events,parsed.duels,parsed.get("world_fields",{})))
					copy=clone(w); check(copy!=null,"mid-fusion paid source reload")
					scene.sync_realtime_actors()
					check(scene.field_views.has(key) and scene.field_views[key].visible and scene.field_views[key].texture!=null and scene.field_views[key].get_meta("coherent_sources").size()==4,"one native atlas sprite for four moving sources")
					check(scene.field_views.keys().filter(func(k):return k.begins_with("coherent:")).size()==1,"no duplicate fused sprites")
					if DisplayServer.get_name()!="headless":
						await process_frame; await RenderingServer.frame_post_draw
						var image:Image=root.get_texture().get_image()
						check(image.save_png("res://.motion-unification/framework148/continuation-live.png")==OK,"GPU rendered fused carrier capture")
		var ends:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and e.data.rt.has("branch_rows"))
		if ends.size()==2: complete=true; break
	check(fused and moving,"actual independent moving paths converge and travel together")
	print("POST_FUSION_STAGES ",stages)
	check(stages.size()>=3 and stages.slice(0,3)==[1,2,1] and trace_seen,"actual post-fusion VM splits and rejoins the paid sources")
	check(w.events.any(func(e):return e.kind=="skill_carrier_separated" and e.data.sources.all(func(x):return x.has("resume"))),"post-fusion separation has physical trace receipt")
	var merge:=w.events.filter(func(e):return e.kind=="skill_carrier_collision_fused" and e.data.units==2400)
	check(merge.size()==1 and merge[0].data.sources.any(func(x):return x.owner==a.uid) and merge[0].data.sources.any(func(x):return x.owner==b.uid),"actual cross-owner paid fusion receipt")
	var parts:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and e.data.rt.get("branch_partial",false))
	print("PARTS ",parts.map(func(e):return [e.uid,e.data.target,e.data.effect,e.data.damage,e.data.rt.payload_budget.share]))
	check(complete and parts.size()==4 and parts.all(func(e):return e.data.target==c.uid and e.data.damage>0),"each paid source causes actual native contact after convergence")
	check(releases(w).filter(func(e):return e.uid in [a.uid,b.uid]).size()==2,"exactly two SP debits")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"deterministic cross-owner source and contact replay")
	if not merge.is_empty():
		var v:=Motor.unpack3(merge[0].data.solution.velocity)
		check(absf(v.x-1.6)<0.01 and absf(v.y)<0.01,"actual source-weighted collision movement")
		var forged:=w.snapshot()
		for e in forged.events:
			if e.kind=="skill_carrier_collision_fused": e.data.solution.velocity[0]+=0.2; break
		check(not Model.new().restore(forged),"forged fusion movement refused")
	if not merge.is_empty():
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="skill_carrier_collision_fused" and e.data.units==2400:
				e.data.sources[0].paid.coherent_origin[1]+=1; break
		check(not Model.new().restore(bad),"forged convergence origin rejected")
	check(old_ref!=null and old_ref.get_ref()==null,"fused runner actually released on final contact")
	scene.sync_realtime_actors(); check(scene.field_views.keys().filter(func(k):return k.begins_with("coherent:")).is_empty(),"merged visual released on contact")
	scene.queue_free()
	print("FRAMEWORK148_CONTINUATION_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
