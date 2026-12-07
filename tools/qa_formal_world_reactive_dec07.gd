extends "res://tools/qa_formal_research_flow_dec07.gd"
func make(w,p:Vector2i)->Dictionary:
	var uid:String=w.spawn("CHARIZARD",p,"FEMALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	w.individual.update_level(a,35)
	a.size_value=0.0;a.nature="JOLLY";a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0;a.entertainment=0.0;a.social=25.0;a.stress=0.0;a.sleep_pressure=0.0
	return a
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var at:=Vector2i(-1,-1)
	for y in range(game.cell.y-4,game.cell.y+5):
		for x in range(game.cell.x-4,game.cell.x+5):
			var q:=Vector2i(x,y)
			if w.distance(game.cell,q)<2 or w.distance(game.cell,q)>4:continue
			if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.RIGHT+Vector2i.DOWN].all(func(t):return w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.region_id(t)==w.region_id(game.cell)) and [q,q+Vector2i.RIGHT].all(func(t):return w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(t.x*32.0,t.y*32.0,8))):at=q;break
		if at.x>=0:break
	check(at.x>=0,"legal formal venue")
	if at.x<0:result();return
	var a:=make(w,at);var b:=make_actor(w,at+Vector2i.RIGHT)
	if "ko" not in OS.get_cmdline_user_args():w.individual.update_level(b,80)
	check(not a.is_empty() and not b.is_empty(),"native fire flying body and partner")
	if a.is_empty() or b.is_empty():result();return
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)

	var raw:Dictionary={"base":P.Capability.part_id("claw"),"carrier":"part_contact","mix":{"FLYING":100},"formation":{"compression":50,"spin":1800,"release":8},"output":300,"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":9,"interval":4,"count":4,"detach":true,"world":true,"drift":true},"multi":true}
	raw.vm=[{"op":"remember","slot":"r0","value":{"metric":"visible"}},{"op":"track","rate":5},{"op":"wait","ticks":9},{"op":"velocity","percent":25},{"op":"remember","slot":"r1","value":{"metric":"target_hp"}}]
	var p:=P.compile(raw)
	check(not p.is_empty() and P.knows(w,a,p),"legal persistent thrown formation")
	if p.is_empty():result();return
	check(P.same_recipe(P.invention_graph(p),p),"persistent recipe graph roundtrip")
	var bad:=p.duplicate(true);bad.delivery.start=8
	check(P.compile(bad).is_empty(),"reject transfer before detachment")
	bad=p.duplicate(true);bad.vm=[{"op":"reflect","count":1}]
	check(P.compile(bad).is_empty(),"reject unsupported attached ricochet")
	game.ecology_view.sync_actors(false);game.ecology_view.selected=a.uid;game.player_research_button.pressed.emit();await process_frame
	var ed=game.ecology_view.skill_editor
	check(is_instance_valid(ed) and ed.visible,"formal research editor")
	if not is_instance_valid(ed) or not ed.visible:result();return
	ed.advanced_switch.button_pressed=true;ed.set_recipe(p);ed.refresh()
	check(ed.world_throw.button_pressed and ed.draft()==p and not ed.get_ok_button().disabled,"world throw control exact")
	if DisplayServer.get_name()!="headless":
		await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.motion-unification/world-reactive-dec07/world-editor.png")
	ed.get_ok_button().pressed.emit();await process_frame
	check(a.get("skill_research",{}).get("recipe",{})==p,"submitted real persistent recipe")
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	check(P.configure(w,b,hold),"real partner")
	var sid:=""
	if Combat.start(w,a.uid,b.uid,true):
		sid=w.duel_of(a.uid)
		for i in range(400):
			Combat.tick(w)
			if not w.duels.has(sid):sid="";break
			if w.duels[sid].phase=="realtime":break
			w.advance_realtime(w.Motor.DT)
	check(sid!="","native spar starts")
	if sid=="":result();return
	var id:=""
	for i in range(1000):
		w.advance_realtime(w.Motor.DT)
		for k in w.world_fields:
			if w.world_fields[k].field.owner==a.uid:id=k;break
		if id!="" or not w.duels.has(sid):break
	check(id!="","paid rotating throw transferred to world owner")
	if id=="":result();return
	var desc:Dictionary=w.world_fields[id].field
	var receipt:Dictionary=desc.paid
	check(receipt.stamina_cost==2160 and RT.Stamina.valid_cost(receipt,p.base),"only original debit 36 SP")
	check(w.duels[sid].rt.motors[a.uid].attack.is_empty(),"no duplicate duel owner")
	var hits:Array=w.events.filter(func(e):return e.uid==a.uid and e.kind=="battle_action" and e.data.get("rt",{}).get("branch_partial",false))
	check(hits.size()==1 and hits[0].data.damage>0,"initial real contact earns practice")
	check(w.WorldFields.source_budget(w.world_fields[id])==1620,"remaining 75 percent budget conserved")
	check(clone(w)!=null,"active world throw restores")
	check(desc.get("formation_trace",{}).get("targets",[]).size()==9 and desc.formation_trace.sensors.size()==9,"immutable native sensor prefix carried into field")
	var snapshot:Dictionary=w.snapshot()
	snapshot.world_fields[id].field.formation_trace.sensors[0].visible=2
	var rejected=clone(w)
	check(rejected!=null and not rejected.restore(snapshot),"reject malformed inherited sensor reading")
	Combat.finish(w,sid,"interrupted")
	check(w.duels.is_empty() and w.world_fields.has(id),"field survives actual duel ending")
	var before:Vector3=w.WorldFields.visible_state(w.world_fields[id]).point
	var hp:int=b.hp
	var copy=clone(w)
	check(copy!=null,"post-duel world snapshot restores")
	if DisplayServer.get_name()!="headless":
		game.ecology_view.sync_field_views();await process_frame;await RenderingServer.frame_post_draw
		check(game.ecology_view.field_views.has("world:"+id),"actual field sprite exists after duel")
	for i in range(3):
		w.advance_realtime(w.Motor.DT)
		if copy!=null:copy.advance_realtime(w.Motor.DT)
	check(w.world_fields.has(id) and w.WorldFields.visible_state(w.world_fields[id]).point.distance_to(before)>0.1,"world carrier moves independently")
	if w.world_fields.has(id):
		var motion:Array=w.world_fields[id].motion
		check(motion.size()==3 and motion.all(func(x):return not x.has("uid") and x.sensors.target_hp==0 and x.sensors.visible==0),"friendly ended duel conceals target from tracking and sensors")
		check(clone(w)!=null,"live detached sensor motion snapshot")
	if DisplayServer.get_name()!="headless":
		game.ecology_view.sync_field_views();await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.motion-unification/world-reactive-dec07/world-flight.png")
	for i in range(60):
		if w.world_fields.is_empty():break
		w.advance_realtime(w.Motor.DT)
		if copy!=null:copy.advance_realtime(w.Motor.DT)
	check(w.world_fields.is_empty() and b.hp==hp,"friendly remaining energy expires without nonconsensual damage")
	check(copy!=null and clone(w)!=null,"ended carrier history restores")
	root.remove_child(game);game.free();result()
