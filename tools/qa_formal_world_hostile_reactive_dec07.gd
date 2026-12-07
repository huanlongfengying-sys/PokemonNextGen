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

	var raw:Dictionary={"base":P.Capability.part_id("claw"),"carrier":"part_contact","mix":{"FLYING":100},"formation":{"compression":100,"spin":100,"release":8},"output":300,"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":9,"interval":4,"count":4,"detach":true,"world":true,"drift":true},"multi":true}
	raw.vm=[{"op":"remember","slot":"r0","value":{"metric":"visible"}},{"op":"track","rate":5},{"op":"wait","ticks":9},{"op":"velocity","percent":10},{"op":"remember","slot":"r1","value":{"metric":"target_hp"}}]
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

	for round in range(3):
		if round>0:rest(w,a,b,at)
		var sid:=begin(w,a,b)
		check(sid!="","native training round "+str(round))
		if sid=="":result();return
		var id:=await_field(w,a,sid)
		check(id!="","actual paid field "+str(round))
		if id=="":result();return
		Combat.finish(w,sid,"interrupted")
		drain(w)
	check(a.skill_research.hits>=3 and P.equip(w,a,true),"hostile recipe mastery earned via three real casts")
	if not a.skill_research.equipped:result();return
	rest(w,a,b,at)
	var c:=make_actor(w,at+Vector2i.RIGHT+Vector2i.DOWN)
	check(not c.is_empty(),"neutral third actor")
	if c.is_empty():result();return
	w.individual.update_level(c,80)
	check(w.hit(b,a,1,false,{"hostile":true}) and w.hit(c,b,1,false,{"hostile":true}),"actual conflict links")
	var ids:Array=[a.uid,b.uid,c.uid]
	check(RT.Group.start_hostile(w,ids),"genuine hostile group")
	var sid:String=w.duel_of(a.uid)
	if sid=="":result();return
	var session:Dictionary=w.duels[sid]
	var target:Dictionary=w.animals[session.rt.motors[a.uid].opponent]
	RT.face(a,w.Motor.point(target)-w.Motor.point(a))
	check(RT.arm(w,session,a,target),"arm earned recipe in hostile session")
	var id:=await_field(w,a,sid)
	check(id!="","hostile formation promoted")
	if id=="":result();return
	var desc:Dictionary=w.world_fields[id].field
	check(desc.hostile and desc.targets==[b.uid],"original hostility excludes neutral third")
	Combat.finish(w,sid,"interrupted")
	var hp:int=b.hp
	var limit:int=w.WorldFields.due_frame(desc,1)
	var copy=clone(w)
	check(copy!=null,"hostile independent flight restores")
	while w.WorldFields.frame(w)<=limit and w.world_fields.has(id):
		w.advance_realtime(w.Motor.DT)
		if copy!=null:copy.advance_realtime(w.Motor.DT)
	var hs:Array=w.events.filter(func(e):return e.kind=="hit" and e.data.get("world_field",{}).get("id")==id)
	print("HOSTILE_FIRST ",hs," pulses ",w.events.filter(func(e):return e.kind=="world_field_pulse" and e.data.id==id))
	check(hs.size()==1 and hs[0].data.session=="" and b.hp<hp,"real hostile damage outside original duel")
	if w.world_fields.has(id):
		check(w.world_fields[id].motion.any(func(x):return x.get("uid")==b.uid and x.sensors.visible==1),"actual authorized target observations")
	check(copy!=null and JSON.stringify(copy.snapshot(),"",true)==JSON.stringify(w.snapshot(),"",true),"exact restored hostile continuation")
	check(RT.Group.start_hostile(w,ids),"second actual hostile duel")
	var sid2:String=w.duel_of(a.uid)
	var end:int=w.WorldFields.due_frame(desc,2)
	while w.WorldFields.frame(w)<=end and w.world_fields.has(id):w.advance_realtime(w.Motor.DT)
	hs=w.events.filter(func(e):return e.kind=="hit" and e.data.get("world_field",{}).get("id")==id)
	print("HOSTILE_CROSS ",hs)
	check(sid2!="" and sid2!=sid and hs.any(func(e):return e.data.session==sid2),"original carrier hits during next actual duel")
	check(hs.all(func(e):return e.uid==b.uid),"neutral party never damaged by field")
	check(clone(w)!=null,"cross duel receipts restore")
	if w.duels.has(sid2):Combat.finish(w,sid2,"interrupted")
	drain(w)
	check(not w.world_fields.has(id) and clone(w)!=null,"paid carrier expires with valid history")
	root.remove_child(game);game.free();result()
func await_field(w,a:Dictionary,sid:String)->String:
	for i in range(1600):
		for k in w.world_fields:
			if w.world_fields[k].field.owner==a.uid:return k
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
	return ""
func drain(w)->void:
	for i in range(60):
		if w.world_fields.is_empty():return
		w.advance_realtime(w.Motor.DT)
