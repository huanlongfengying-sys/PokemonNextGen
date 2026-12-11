extends "res://tools/qa_formal_buildings_dec09.gd"

func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology
	T.register(w,T.PLAYER,10)
	var item:="ECO_BUILD_FENCE"
	check(B.texture(B.TYPES[item].art)!=null and g.PlayerUI.item_icon(item)!=null,"original fence art and bag icon load")
	var bag=T.bag(w,T.PLAYER)
	bag.add("ECO_RAW_METAL",6)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var before:int=E.counts(w).get("ECO_RAW_METAL",0)
	var kits:int=E.counts(w).get(item,0)
	g.player_survival.energy=100.0
	var craft:=E.complete(w,g.player_equipment,g.player_survival,"build_fence")
	check(craft.ok and E.counts(w).get("ECO_RAW_METAL",0)==before-3 and E.counts(w).get(item,0)==kits+1,"finite fence recipe")
	var p:=site(g)
	check(p.x>=0,"clear site in formal world")
	if p.x<0:result();return
	var at:=p+Vector2i.DOWN
	check(stand(g,at) and g.activate_native_avatar(),"fixture stand becomes actual native player body")
	if not g.native_avatar.active():result();return
	g.input_enabled=true
	var a:Dictionary=g.player_native_actor()
	a.energy=100.0;g.native_avatar.publish(g)
	print("FENCE_DIAG ",g.cell," ",p," clear=",B.safe_cell(w,p,item)," ready=",g.trainer_input_ready()," kit=",E.counts(w).get(item,0)," biology=",w.biology_pending())
	g.begin_build(item);g.queue_build(p);g.pump_build();g.cancel_build()
	g.native_avatar.push_ui(g)
	check(w.resources.has(B.id_at(p)) and E.counts(w).get(item,0)==kits and is_equal_approx(float(a.energy),98.0),"native placement consumes kit and energy")
	var r:Dictionary=w.resources.get(B.id_at(p),{})
	check(B.is_building(r) and B.type_of(r)==item and B.valid(w,r,w.minute),"valid canonical structure")
	if r.is_empty():result();return
	check(not w.walkable(p) and w.ground_path.is_point_solid(p) and w.Entities.solid(r),"native solid geometry and path")
	check(B.trunk(r).z<B.TYPES["ECO_BUILD_WALL"].size.y/2.0 and not B.boundary(w,p) and not B.supporting_wall(w,p),"low fence is not a room boundary or roof support")
	check(not g.request_step(8,false),"physical player cannot walk through fence")
	check(g.ecology_view.plants.has(r.id),"native visual instance exists")
	await capture("basic_fence_dec10")
	check(B.operate(w,g.player_survival,r,at,"pack") and not w.resources.has(r.id) and w.walkable(p) and E.counts(w).get(item,0)==kits+1,"pack restores one kit and ground collision")
	result()
