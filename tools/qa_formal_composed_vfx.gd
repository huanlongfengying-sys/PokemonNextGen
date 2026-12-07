extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const FX=preload("res://runtime/ecology/ecology_battle_vfx.gd")
const OUT="res://.motion-unification/vfx-20261206/"
func capture(name:String)->bool:
	if DisplayServer.get_name()=="headless": return false
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png(OUT+name+".png")==OK
func has_fx(node:Node,stage:String)->bool:
	if node.name=="BattleVFX" and node.active and node.mode==stage: return true
	for child in node.get_children():
		if has_fx(child,stage): return true
	return false
func run()->void:
	if DisplayServer.get_name()=="headless": quit(2); return
	var game=load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false; game.input_enabled=false
	root.add_child(game); await process_frame
	var w:Model=game.ecology
	var plan:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_founder_plan.json"))
	var expected:=0
	for row in plan.founders:
		if row.species not in w.KantoTrialMap.RETIRED_SPECIES: expected+=1
	check(w.map_width==Model.FORMAL_KANTO_WIDTH and w.map_height==Model.FORMAL_KANTO_HEIGHT and w.animals.size()==expected,"actual formal entry with current founder contract")
	# Only the isolated in-memory scene is altered for a reproducible duel.
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var at:=point(w)
	check(w.inside(at),"legal open formal terrain")
	if not w.inside(at): game.free(); quit(1); return
	var a:=add_actor(w,at,0.5); var b:=add_actor(w,at+Vector2i.RIGHT,0.5)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	for v in [a,b]:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL",0); u.learn_move("EMBER"); u.learn_move("GUST"); v.merge(u.state,true)
	check(P.configure(w,a,{"base":"SHADOWBALL","carrier":"ball","mix":{"FIRE":70,"FLYING":30}}),"paid mixed projectile configuration")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"opposing real recipe")
	check(game.load_map(Model.region_id(at),at+Vector2i.DOWN*2,2),"real formal view on test terrain")
	await process_frame
	var view=game.ecology_view
	view.hud_canvas.hide()
	check(Combat.start(w,a.uid,b.uid),"native spar")
	Combat.tick(w)
	var id:=w.duel_of(a.uid)
	if id=="" or w.duels[id].phase!="realtime": game.free(); quit(1); return
	var s:Dictionary=w.duels[id]
	check(RT.arm(w,s,a,b),"native windup")
	var charge:=false; var flight:=false; var impact:=false
	for i in range(150):
		w.advance_realtime(Motor.DT)
		view.sync_actors(false); view.sync_realtime_actors(); view.animate_actors(Motor.DT)
		var na:Node=view.actors.get(a.uid); var nb:Node=view.actors.get(b.uid)
		if na==null or nb==null: continue
		if not charge and has_fx(na,"charge") and int(s.rt.motors[a.uid].age)>=10:
			charge=true; check(await capture("formal-charge"),"GPU native windup")
		if not flight and has_fx(na,"flight"):
			flight=true; check(await capture("formal-flight"),"GPU native mixed flight")
		if not impact and has_fx(nb,"impact") and hits(w).any(func(e):return e.uid==b.uid):
			impact=true; check(await capture("formal-impact"),"GPU native paid impact")
		await process_frame
		if charge and flight and impact: break
	check(charge and flight and impact,"all three lifecycle stages reached by actual gameplay")
	check(releases(w).any(func(e):return e.uid==a.uid and Stamina.valid_cost(e.data,e.data.move)) and hits(w).any(func(e):return e.uid==b.uid and e.data.amount>0),"native payment and HP receipt")
	var before:=norm(w.snapshot())
	for i in range(4): view.sync_realtime_actors(); view.animate_actors(Motor.DT); await process_frame
	check(norm(w.snapshot())==before,"render-only updates cannot alter authoritative state")
	check(FX.active_count<=FX.MAX_ACTIVE,"bounded live emitter budget")
	game.free(); await process_frame
	check(FX.active_count==0,"visual owner cleanup")
	print("FORMAL_COMPOSED_VFX ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
