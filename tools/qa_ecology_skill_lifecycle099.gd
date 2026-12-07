extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var c:=add_actor(w,w.pos(a.cell)+Vector2i(2,0),0.0); var d:=add_actor(w,w.pos(a.cell)+Vector2i(1,1),0.0)
	actors.append_array([c,d])
	var ids:Array=[]
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"multi":true,"split":[{"angle":-5,"share":30,"vm":[{"op":"shape","form":"net"},{"op":"wait","ticks":8},{"op":"anchor"}],"delivery":{"mode":"pulse","count":3,"start":9,"interval":8},"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}]},{"angle":0,"share":40,"delivery":{"mode":"pierce","count":2},"payload":[{"kind":"damage","share":100}]},{"angle":45,"share":30,"vm":[{"op":"shape","form":"net"}],"delivery":{"mode":"attach","count":2,"interval":8},"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}]}]}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"damage","share":100}],"split":[{"angle":0,"share":50},{"angle":5,"share":50}],"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	for p in actors:
		ids.append(p.uid)
		var u=w.individual.unit(p)
		for move in ["SHADOWBALL","GUST","STRINGSHOT"]:
			if not u.state.moves.any(func(x):return x.id==move): u.learn_move(move)
		p.merge(u.state,true)
		for x in actors:
			if p.uid!=x.uid: p.relationships[x.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		check(P.configure(w,p,recipe if p.uid==a.uid else hold),"known recipe "+p.uid)
	check(P.compile(P.graph_for(recipe))==P.compile(recipe),"mixed policies canonical graph")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.UP; root.add_child(scene)
	await process_frame
	scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
	var ed=scene.skill_editor; ed.set_recipe(recipe); ed.open_delivery()
	check(ed.delivery_dialog.visible,"real delivery editor")
	ed.delivery_target.select(1); ed.load_delivery_target()
	check(norm(JSON.parse_string(ed.delivery_text.text))==norm(recipe.split[0].delivery),"actual per-branch policy editor")
	ed.delivery_text.text=JSON.stringify({"mode":"pulse","count":50,"start":1,"interval":1}); ed.refresh_delivery()
	check(ed.delivery_dialog.get_ok_button().disabled,"invalid trigger disabled")
	ed.delivery_text.text=JSON.stringify(recipe.split[0].delivery); ed.refresh_delivery(); ed.delivery_dialog.confirmed.emit(); ed.delivery_dialog.hide()
	check(P.same_recipe(ed.draft(),recipe),"all independent component policies survive editor")
	ed.hide()
	check(Combat.start_group(w,ids),"legal four actors")
	var id:=w.duel_of(a.uid)
	if id=="": scene.free(); quit(1); return
	var s:Dictionary=w.duels[id]
	for p in actors:
		var target:Dictionary=w.animals[s.rt.motors[p.uid].opponent]
		RT.face(p,Motor.point(target)-Motor.point(p)); check(RT.arm(w,s,p,target),"legal preparation")
	var copy:Model=null; var attempted:=false; var terminal:Dictionary={}; var shown:=false; var saved:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		if not w.duels.has(id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.attack.get("branch_rows",[]).size()>=2:
			attempted=true; copy=clone(w); check(copy!=null,"multiple heterogeneous live components restore")
		if m.attack.get("program",{}).get("split",[]).size()==3:
			var node:Node2D=scene.actors[a.uid]
			var sprite:Sprite2D=node.get_node("SkillNet")
			shown=shown or sprite.visible and sprite.texture!=null
			if DisplayServer.get_name()!="headless" and shown and not saved:
				await process_frame; await RenderingServer.frame_post_draw
				saved=root.get_texture().get_image().save_png("res://.motion-unification/skill099/mixed-live.png")==OK
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(not terminal.is_empty(),"one mixed paid cast terminates")
	if not terminal.is_empty():
		print("MIXED_LIFECYCLE ",terminal)
		var rows:Array=terminal.rt.branch_rows
		var counts:Dictionary={}; var shares:=0
		var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
		for e in parts:
			var bi:=int(e.data.rt.carrier.branch)
			counts[bi]=int(counts.get(bi,0))+1; shares+=int(e.data.rt.get("payload_budget",{}).get("share",0))
		check(counts.get(0,0)==3 and counts.get(1,0)==2 and counts.get(2,0)==2,"pulse, pierce, attach all execute in one cast")
		check(rows.all(func(x):return x.effect not in ["miss","immune"]) and shares==100,"all slots settle their actual effects with conserved 100% budget")
		check(releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1 and a.skill_research.trials==1,"one debit and research trial")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"mixed cast exact replay")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.get("branch_partial",false): e.data.rt.payload_budget.share+=1; break
		check(not Model.new().restore(bad),"forged subdivided budget refused")
	check(shown,"original effect sprite renders")
	if DisplayServer.get_name()!="headless": check(saved,"GPU mixed screenshot saved")
	scene.free()
	print("SKILL099_MIXED_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
