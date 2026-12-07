extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const F=preload("res://runtime/ecology/ecology_skill_world_fields.gd")
func run()->void:
	var smoke:bool=true
	var product:="smoke" if smoke else "steam"
	var texture_kind:="VFX_SMOKE" if smoke else "VFX_STEAM"
	var w:=fixture(); var at:=point(w)
	var a:=add_actor(w,at+Vector2i.UP,0.0); var b:=add_actor(w,at+Vector2i.DOWN,0.0)
	var c:=add_actor(w,at+Vector2i.UP+Vector2i.RIGHT,0.0); var d:=add_actor(w,at+Vector2i.DOWN+Vector2i.RIGHT,0.0)
	for pair_now in [[a,c],[b,d]]:
		pair_now[0].relationships[pair_now[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		pair_now[1].relationships[pair_now[0].uid]=pair_now[0].relationships[pair_now[1].uid].duplicate(true)
	for v in [a,b,c,d]:
		var unit=w.individual.unit(v); unit.learn_move("SHADOWBALL"); unit.learn_move("GUST"); v.merge(unit.state,true)
	var u=w.individual.unit(a); u.learn_move("EMBER",0); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("STRINGSHOT",0);u.learn_move("WATERGUN",1); b.merge(u.state,true)
	for j in range(2):
		var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"FIRE":100} if j==0 else {"BUG":50,"WATER":50},"vm":[{"op":"turn","degrees":60 if j==0 else -60}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":2,"interval":16,"count":4,"detach":true,"world":true,"drift":true,"fuse":true},"multi":true}
		check(P.same_recipe(P.compile(P.graph_for(p)),P.compile(p)) and P.configure(w,[a,b][j],p),"actual world fusion recipe")
	for v in [c,d]: check(P.configure(w,v,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual target hold")
	check(Combat.start(w,a.uid,c.uid) and Combat.start(w,b.uid,d.uid),"two independent native sessions")
	var id1:=w.duel_of(a.uid); var id2:=w.duel_of(b.uid)
	if id1=="" or id2=="": quit(1); return
	Combat.tick(w)
	var s:Dictionary=w.duels[id1]; var t:Dictionary=w.duels[id2]
	check(RT.arm(w,s,a,c) and RT.arm(w,t,b,d),"native paid casts")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=at; root.add_child(scene)
	await process_frame
	var copy:Model=null; var fused:=false; var both:=false; var common:=false; var captured:=false; var pulse_seen:=false
	for i in range(120):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		scene.sync_actors(false); scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		await process_frame
		if w.world_fields.size()>=2: both=true
		var events:=w.events.filter(func(e):return e.kind=="world_field_fused")
		if not fused and not events.is_empty():
			fused=true; var event:Dictionary=events[0].data; print("WORLD_FUSION ",event)
			check(both and event.sources.size()==2 and event.sources[0].field.paid.session!=event.sources[1].field.paid.session,"two actual detached sources fuse")
			check(event.solution.shape=="cloud" and event.solution.chemistry.reactions==[{"a":"heat","b":"liquid","product":"steam","pairs":450},{"a":"heat","b":"fiber","product":"smoke","pairs":450}],"conserved remaining heat and water form steam")
			check(event.solution.chemistry.sources.values().all(func(x):return x=={"steam":450,"smoke":450}),"both original owners retain remaining paid units")
			copy=clone(w); check(copy!=null,"active fusion restore")
		if fused and w.world_fields.size()==2:
			common=common or F.entity_groups(w).size()==1
			if common and not captured:
				var group:Array=F.entity_groups(w)[0]
				var view:Sprite2D=scene.field_views.get("world:"+str(group[0]))
				var fx=view.get_node_or_null("BattleVFX") if view!=null else null
				check(fx!=null and fx.active and fx.mode=="field" and fx.streams.size()==3,"one composed persistent world field at actual fusion")
				if fx!=null:
					var textures:Array=[fx.streams[0].texture,fx.streams[1].texture]
					check(fx.gas_cloud and not fx.halo.visible and fx.accent.visible and scene.animator.skill_atlas.frame("VFX_SMOKE",0) in textures and scene.animator.skill_atlas.frame("VFX_STEAM",0) in textures,"simultaneous black smoke and steam from actual paid mixture")
					check(fx.streams[0].emitting and fx.streams[1].emitting and not fx.streams[2].emitting and fx.streams[0].amount+fx.streams[1].amount<=16,"gas particles bounded, no blast")
					check(fx.art.material==null and fx.accent.material==null and fx.streams[0].gravity.y<0 and fx.streams[1].gravity.y<0,"non-additive cloud, upward motion")
				await RenderingServer.frame_post_draw
				captured=root.get_texture().get_image().save_png("res://.codex-maker/recursive-mixed-gas.png")==OK
				check(captured,"actual GPU fused field")
		if fused and not pulse_seen and w.events.any(func(e):return e.kind=="world_field_pulse"):
			for node in scene.actor_layer.get_children():
				if node.name.begins_with("ReceiptVFX") or (node.has_node("BattleVFX") and node.get_node("BattleVFX").mode=="release"):
					pulse_seen=true; break
		if fused and w.world_fields.is_empty(): break
	check(fused and common,"shared physical entity")
	var pulses:=w.events.filter(func(e):return e.kind=="world_field_pulse" and e.uid in [a.uid,b.uid])
	check(pulses.size()==6 and pulses.all(func(e):return e.data.target=="" or (e.uid==a.uid and e.data.target==c.uid) or (e.uid==b.uid and e.data.target==d.uid)),"original independent pulse timers and target permissions")
	check(releases(w).filter(func(e):return e.uid in [a.uid,b.uid] and e.data.program.get("delivery",{}).get("fuse",false)).size()==2,"exact original payments")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact replay after both sources expire")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="world_field_fused": e.data.solution.chemistry.sources.values()[0][product]+=1; break
	check(fused and not Model.new().restore(bad),"forged world fusion material rejected")
	check(captured and pulse_seen,"real receipt-driven pulse/fusion presentation")
	scene.free(); await process_frame
	print("RECURSIVE_MIXED_GPU ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
