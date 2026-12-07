extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const F=preload("res://runtime/ecology/ecology_skill_world_fields.gd")
func run()->void:
	var product:="~grain=1+liquid=1"
	var w:=fixture(); var at:=point(w)
	var a:=add_actor(w,at+Vector2i.UP,0.0); var b:=add_actor(w,at+Vector2i.DOWN,0.0)
	var c:=add_actor(w,at+Vector2i.UP+Vector2i.RIGHT,0.0); var d:=add_actor(w,at+Vector2i.DOWN+Vector2i.RIGHT,0.0)
	var e:=add_actor(w,at+Vector2i.RIGHT*3,0.0);var f:=add_actor(w,at+Vector2i.RIGHT*2,0.0)
	for pair_now in [[a,c],[b,d],[e,f]]:
		pair_now[0].relationships[pair_now[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		pair_now[1].relationships[pair_now[0].uid]=pair_now[0].relationships[pair_now[1].uid].duplicate(true)
	for v in [a,b,c,d,e,f]:
		var unit=w.individual.unit(v); unit.learn_move("SHADOWBALL"); unit.learn_move("GUST"); v.merge(unit.state,true)
	var u=w.individual.unit(a); u.learn_move("WATERGUN",0); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("EARTHQUAKE",0); b.merge(u.state,true)
	u=w.individual.unit(e);u.learn_move("THUNDERSHOCK",0);e.merge(u.state,true)
	for j in range(3):
		var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":[{"WATER":100},{"GROUND":100},{"ELECTRIC":100}][j],"materialize":true,"structural":true,"vm":[{"op":"turn","degrees":[60,-60][j]}] if j<2 else [{"op":"velocity","percent":100}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":2,"interval":16,"count":4,"detach":true,"world":true,"drift":true,"fuse":true},"multi":true}
		check(P.same_recipe(P.compile(P.graph_for(p)),P.compile(p)) and P.configure(w,[a,b,e][j],p),"actual world fusion recipe")
	for v in [c,d,f]: check(P.configure(w,v,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual target hold")
	check(Combat.start(w,a.uid,c.uid) and Combat.start(w,b.uid,d.uid) and Combat.start(w,e.uid,f.uid),"three independent native sessions")
	var id1:=w.duel_of(a.uid); var id2:=w.duel_of(b.uid);var id3:=w.duel_of(e.uid)
	if id1=="" or id2=="" or id3=="": quit(1); return
	Combat.tick(w)
	var s:Dictionary=w.duels[id1]; var t:Dictionary=w.duels[id2]
	check(RT.arm(w,s,a,c) and RT.arm(w,t,b,d) and RT.arm(w,w.duels[id3],e,f),"native paid casts")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w;scene.save_enabled=false;scene.simulation_enabled=false;scene.player_cell=at;root.add_child(scene)
	await process_frame
	var second:="~charge=2+grain=1+liquid=1"
	var seen:=0;var copy:Model=null;var second_copy:Model=null;var first_frame:=-1
	for i in range(140):
		w.advance_realtime(Motor.DT)
		if copy!=null:copy.advance_realtime(Motor.DT)
		if second_copy!=null:second_copy.advance_realtime(Motor.DT)
		scene.sync_actors(false);scene.sync_realtime_actors();scene.animate_actors(Motor.DT)
		await process_frame
		var events:=w.events.filter(func(x):return x.kind=="world_field_fused")
		if seen>=2 and w.world_fields.is_empty():break
		if events.size()<=seen:continue
		var data:Dictionary=events.back().data
		seen=events.size()
		print("CHAIN_COLLISION ",seen," frame=",data.frame," sources=",data.sources.map(func(x):return x.field.id)," material=",data.solution.get("chemistry",{})," center=",data.solution.center)
		if seen==1:
			first_frame=int(data.frame)
			check(data.sources.size()==2 and data.solution.chemistry.sources.values().all(func(x):return x=={product:900}),"first real collision")
			copy=clone(w);check(copy!=null,"restore first collision")
		elif seen==2:
			check(data.frame>first_frame and data.sources.size()==3 and data.get("left_count",0)==2,"whole first shared entity physically collides with third source")
			var all:Dictionary=data.solution.chemistry.sources
			for source in data.sources:
				var row:=F.collision_row(source.field,source.motion,int(source.slot),int(data.frame))
				check(P.Payload.Chemistry.total(all[source.field.id])==row.units,"each original source conserved")
			check(all.values().any(func(x):return x.has(second)),"second generation from real later collision")
			var groups:=F.entity_groups(w)
			print("CHAIN_GROUPS ",groups," velocity=",data.solution.velocity)
			check(groups.size()==1 and groups[0].size()==3,"one shared trajectory remains")
			var view:Sprite2D=scene.field_views.get("world:"+str(groups[0][0])) if groups.size()==1 else null
			var fx=view.get_node_or_null("BattleVFX") if view!=null else null
			check(fx!=null and fx.active and fx.mode=="field","real GPU entity")
			if fx!=null:
				var texture_rows:Array=fx.streams.map(func(x):return x.texture if x.emitting else null)
				check(scene.animator.skill_atlas.frame("ELECTRIC",0) in texture_rows and scene.animator.skill_atlas.frame("GROUND",0) in texture_rows and scene.animator.skill_atlas.frame("WATER",0) in texture_rows,"three inherited channels simultaneously")
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png("res://.codex-maker/structural_second_generation.png")==OK,"GPU capture after second collision")
			second_copy=clone(w);check(second_copy!=null,"restore second collision")
		if seen>=2 and w.world_fields.is_empty():break
	check(seen==2,"exactly two consecutive physical collisions")
	check(copy!=null and second_copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and norm(second_copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact replay both stages through expiry")
	var bad:=w.snapshot()
	for row in bad.events:
		if row.kind=="world_field_fused" and row.data.sources.size()==3:row.data.solution.chemistry.sources.values()[0][second]=999999;break
	check(seen==2 and not Model.new().restore(bad),"forged second generation rejected")
	scene.free();await process_frame
	print("STRUCTURAL_CHAIN_GPU ",checks," failed=",failures);quit(0 if failures.is_empty() else 1)
