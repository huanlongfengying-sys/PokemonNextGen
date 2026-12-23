extends SceneTree
var failures:Array=[]
func ck(ok:bool,k:String):
	print("CHECK ",k," ",ok)
	if not ok:failures.append(k)
func fixture_position(g,p:Vector2i)->void:
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	a.cell=w.xy(p);a.erase("rt_position");w.motion_grid.clear();w.motion_index_cache={}
	g.cell=p
func _initialize():call_deferred("run")
func run():
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var f=g.fieldwork;var h:Dictionary=g.native_avatar.body(g)
	print("READY ",h.get("uid")," ",w.trainers.keys()," ",g.cell," ",h.get("level"))
	var event:=InputEventKey.new();event.pressed=true;event.keycode=KEY_F
	g.get_viewport().push_input(event,true)
	await process_frame
	ck(is_instance_valid(g.trainer_menu) and g.trainer_menu.visible,"F menu")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/fieldwork_view12d.png")
	if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
	ck(not f.rows.is_empty(),"opening lead")
	if not f.rows.is_empty():
		g.trainer_context_selected(0)
		print("NAV ",g.player_nav_goal," ",g.player_nav_path.size()," ",g.ecology_view.interaction_notice)
		ck(g.player_nav_goal.x>=0 or f.rows[0].distance<=2,"reachable lead")
		g.player_nav_cancel()
	print("SCAN ",f.scan(w,g.cell))
	var pool:Array=[]
	for a in w.animals.values():
		if f.wild(a) and a.attached=="" and not a.has("rt_air") and not a.get("space_airborne",false) and w.duel_of(a.uid)=="":pool.append(a)
	var b:Dictionary=pool[0];var c:Dictionary=pool[1]
	var original:Dictionary=g.snapshot()
	var at:Vector2i=g.cell
	var p:=Vector2i.ZERO
	for a in pool:
		p=w.pos(a.cell)
		if g.player_contact_at(p,a,1):
			b=a;break
	fixture_position(g,p)
	if b.uid==c.uid:c=pool[2]
	var hp=b.hp
	b.hp=1;b.wound=5.0;b.bleeding=2.0
	var r:Dictionary={"kind":"aid","id":b.uid,"p":p,"token":""}
	ck(f.scan(w,p).any(func(x):return x.kind=="aid"),"injury detection")
	# Established relationship is necessary for a successful treatment.
	w.Relations.interaction(b,w.Trainer.PLAYER,"aid",1,w.minute)
	w.Defense.clear(w,b,"fixture")
	var energy=h.energy;var xp=h.exp
	print("HEAL ",f.resolve(g,r))
	ck(b.hp>1 and b.bleeding==0 and h.energy<energy and f.state.repute==1 and h.exp>xp,"heal xp cost")
	energy=h.energy
	f.resolve(g,r);ck(h.energy==energy,"repeat blocked")
	b.hp=hp;b.hp_residual=0.0
	r.kind="hunt";r.token=c.uid
	f.resolve(g,r);ck(h.energy==energy,"stale hunt")
	b.bird_hunt={"prey":c.uid,"started":w.minute,"caught":false,"last_seen":c.cell.duplicate()}
	print("HUNT ",f.resolve(g,r))
	ck(not b.has("bird_hunt") and f.state.repute==3,"intervention")
	var tree:Dictionary={"id":"test:branch","kind":"tree","cell":w.xy(p),"environment":{"products":{"branch":1}}}
	tree.nest=w.Nests.make(tree,w.minute)
	w.resources[tree.id]=tree
	r={"kind":"nest","id":tree.id,"p":p,"token":tree.nest.id}
	print("NEST ",f.resolve(g,r))
	ck(tree.nest.materials==1 and tree.environment.products.branch==0 and f.rank(1)==1,"nest and rank")
	w.resources.erase(tree.id)
	var mud:Dictionary={"id":"test:mud","kind":"mud","cell":w.xy(p),"environment":{"track":{"minute":w.minute,"species":b.species_id,"direction":2}}}
	w.resources[mud.id]=mud
	r={"kind":"trail","id":mud.id,"p":p,"token":str(w.minute)}
	print("TRACK ",f.resolve(g,r))
	ck(f.state.known.has("trail"),"track")
	w.resources.erase(mud.id)
	fixture_position(g,at)
	var built:=false
	for row in f.scan(w,g.cell):
		if row.token!="build":continue
		fixture_position(g,row.p+Vector2i.LEFT)
		var stock:int=w.resources[row.id].stock
		print("BUILT ",f.resolve(g,row))
		built=w.resources[row.id].has("nest") and w.resources[row.id].stock==stock-4
		fixture_position(g,at);break
	ck(built,"local building")
	var earned:Dictionary=f.state.duplicate(true)
	var actual:Dictionary=g.snapshot()
	ck(g.apply_snapshot(actual),"live snapshot")
	original.fieldwork=earned
	ck(g.apply_snapshot(original) and g.fieldwork.state==earned,"load progress")
	ck(g.snapshot().get("fieldwork")==earned,"save progress")
	original.erase("fieldwork")
	ck(g.apply_snapshot(original) and g.fieldwork.state.repute==0,"legacy")
	w=g.ecology;f=g.fieldwork
	var thrown:=false
	for prey in w.animals.values():
		if not f.wild(prey):continue
		fixture_position(g,w.pos(prey.cell))
		if w.Trainer.capture_reason(w,w.Trainer.PLAYER,g.cell,prey)!="":continue
		for hunter in w.animals.values():
			if not f.wild(hunter) or hunter.uid==prey.uid or hunter.has("bird_hunt") or hunter.attached!="":continue
			hunter.cell=prey.cell.duplicate()
			hunter.erase("rt_position");hunter.erase("rt_air");hunter.erase("rt_space")
			if not g.player_contact_at(g.cell,hunter,3):continue
			hunter.bird_hunt={"prey":prey.uid,"started":w.minute,"caught":false,"last_seen":prey.cell.duplicate()}
			f.owner=w.get_instance_id()
			f.rows=[{"id":hunter.uid,"kind":"hunt","p":g.cell,"token":prey.uid}]
			f.choose(g,0,true)
			print("THROW ",g.ecology_view.interaction_notice," ",g.player_intent)
			thrown=not hunter.has("bird_hunt") and f.state.repute==0 and (g.trainer_ball_flight!=null or w.Trainer.bag(w,w.Trainer.PLAYER).quantity("POKEBALL")<10)
			break
		break
	ck(thrown,"contest throw")
	print("FIELD_RESULT ",failures)
	root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
