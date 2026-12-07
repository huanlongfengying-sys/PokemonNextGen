extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const D=preload("res://runtime/ecology/ecology_skill_coherent.gd")
func run()->void:
	var w:=fixture(); var at:=point(w)
	var a:=add_actor(w,at+Vector2i.UP,0.0); var b:=add_actor(w,at+Vector2i.DOWN,0.0)
	var c:=add_actor(w,at+Vector2i.UP+Vector2i.RIGHT,0.0); var d:=add_actor(w,at+Vector2i.DOWN+Vector2i.RIGHT,0.0)
	for row in [[a,c],[b,d]]:
		row[0].relationships[row[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		row[1].relationships[row[0].uid]=row[0].relationships[row[1].uid].duplicate(true)
	for v in [a,b,c,d]:
		var unit=w.individual.unit(v); unit.learn_move("SHADOWBALL"); unit.learn_move("GUST"); v.merge(unit.state,true)
	for j in range(2):
		var sign_now:=1 if j==0 else -1
		var p:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"coalesce":true,"couple":true,"vm":[{"op":"turn","degrees":sign_now*60},{"op":"wait","ticks":20},{"op":"anchor"}],"after_fusion":[{"op":"turn","degrees":-sign_now*60},{"op":"velocity","percent":100},{"op":"wait","ticks":10},{"op":"anchor"}],"delivery":{"mode":"pulse","count":3,"start":26,"interval":12,"detach":true},"multi":true,"payload":[{"kind":"damage","share":100}]}
		check(P.same_recipe(P.compile(P.graph_for(p)),p),"single carrier graph round trip")
		check(P.configure(w,[a,b][j],p),"independent learned source")
	for v in [c,d]: check(P.configure(w,v,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual target hold")
	check(Combat.start(w,a.uid,c.uid) and Combat.start(w,b.uid,d.uid),"two ordinary separate admitted spar sessions")
	var id1:=w.duel_of(a.uid); var id2:=w.duel_of(b.uid)
	if id1=="" or id2=="" or id1==id2: quit(1); return
	Combat.tick(w)
	var s:Dictionary=w.duels[id1]; var t:Dictionary=w.duels[id2]
	check(s.phase=="realtime" and t.phase=="realtime","two genuine realtime sessions")
	if s.phase!="realtime" or t.phase!="realtime": quit(1); return
	check(RT.arm(w,s,a,c) and RT.arm(w,t,b,d),"both native independent windups")
	var scene:Node=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=at; root.add_child(scene)
	await process_frame
	var copy:Model=null; var fused:=false; var detached:=false; var after_copy:Model=null
	for i in range(140):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if after_copy!=null: after_copy.advance_realtime(Motor.DT)
		var events:=w.events.filter(func(e):return e.kind=="skill_carrier_collision_fused")
		if not fused and not events.is_empty():
			fused=true; var event:Dictionary=events[0].data
			print("CROSS_SESSION_FUSION ",event.sources.map(func(x):return [x.paid.session,x.owner])," ",event.solution)
			check(event.sources.size()==2 and event.sources.any(func(x):return x.paid.session==id1) and event.sources.any(func(x):return x.paid.session==id2),"actual carrier combines distinct battle identities")
			copy=clone(w); check(copy!=null,"active cross-session fusion reload")
		if not detached and s.rt.get("fields",{}).size()==1 and t.rt.get("fields",{}).size()==1:
			detached=true
			var f:Dictionary=s.rt.fields.values()[0]
			var g:Dictionary=t.rt.fields.values()[0]
			check(f.attack.fusion_seeds.size()==1 and g.attack.fusion_seeds.size()==1 and s.rt.motors[a.uid].phase=="recovery" and t.rt.motors[b.uid].phase=="recovery","both real fused stationary sources detach and free caster motors")
			after_copy=clone(w); check(after_copy!=null,"actual detached fused state restores")
			scene.sync_realtime_actors()
			var rendered:=true
			for pair_now in [[s,f],[t,g]]:
				var session:Dictionary=pair_now[0]; var field:Dictionary=pair_now[1]
				var attack:Dictionary=field.attack
				var age:=int(session.rt.ticks)-int(attack.start)
				var state:=P.Delivery.resume_state(attack.fusion_seeds["0"],attack.program.carrier,age)
				var key:String=session.id+":"+str(int(attack.id))+":0"
				var expected:Vector2=state.point+Vector2(16,22)
				if not scene.field_views.has(key):
					rendered=false; continue
				var sprite:Sprite2D=scene.field_views[key]
				rendered=rendered and sprite.visible and sprite.texture!=null and sprite.position.distance_to(expected)<0.002
				var original:=P.VM.sample(attack.program.vm,attack.program.carrier,Motor.unpack(attack.origin),Motor.unpack(field.heading),age)
				rendered=rendered and expected.distance_to(original.point+Vector2(16,22))>10
			check(rendered,"native detached sprites use actual fused position instead of original trajectory")
			if DisplayServer.get_name()!="headless":
				await process_frame; await RenderingServer.frame_post_draw
				check(root.get_texture().get_image().save_png("res://.motion-unification/framework156/detached-live.png")==OK,"GPU actual detached fused carrier capture")
		var ends:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and e.data.rt.has("branch_rows"))
		if ends.size()==2: break
	check(fused and detached,"actual collision and native detached ownership transfer")
	var parts:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and e.data.rt.reason=="contact")
	print("SESSION_CONTACTS ",parts.map(func(e):return [e.uid,e.data.target,e.data.damage,e.data.session]))
	check(parts.size()==6 and parts.all(func(e):return (e.uid==a.uid and e.data.target==c.uid and e.data.session==id1) or (e.uid==b.uid and e.data.target==d.uid and e.data.session==id2)),"each source can only settle its own session and target")
	check(parts.all(func(e):return e.data.damage>0),"both original target HP actually changed")
	check(parts.filter(func(e):return e.data.rt.get("detached",false)).size()==4,"four later real fused pulse hits from detached owner")
	check(after_copy!=null and norm(after_copy.snapshot())==norm(w.snapshot()),"exact replay from detached fused save")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"cross-session continuation replay")
	scene.free()
	print("FRAMEWORK156_DETACH_VIEW_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
