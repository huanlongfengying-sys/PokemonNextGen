extends "res://tools/qa_building_components_dec10.gd"
const VERTICAL=["STAIRS","LADDER","RAMP","PLATFORM"]
func travel(g,a:Dictionary)->float:
	var w=g.ecology
	var high:=0.0
	for i in range(6000):
		if not a.has("rt_space"):break
		w.Motor.advance_space(w,a)
		high=maxf(high,w.Motor.point3(w,a).z)
		if i%120==0:
			g.native_avatar.sync_view(g)
			await process_frame
	g.native_avatar.sync_view(g)
	return high
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_STONE","ECO_CORD"]:bag.add(id,60)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for key in VERTICAL:
		var item:String="ECO_BUILD_"+str(key)
		check(B.TYPES.has(item) and B.texture(B.TYPES[item].art)!=null and g.PlayerUI.item_icon(item)!=null,"registered donor art "+str(key))
		g.player_survival.energy=100.0
		var recipe:String="build_"+str(key).to_lower()
		var before:Dictionary=E.counts(w).duplicate()
		var out:=E.complete(w,g.player_equipment,g.player_survival,recipe)
		check(out.ok and E.counts(w).get(item,0)==before.get(item,0)+1 and E.RECIPES[recipe]["in"].keys().all(func(id):return int(E.counts(w).get(id,0))==int(before.get(id,0))-int(E.RECIPES[recipe]["in"][id])),"paid craft "+str(key))
	var p:=site(g)
	check(p.x>=0,"clear site")
	if p.x<0:result();return
	var stairs:=install(g,"STAIRS",p,p+Vector2i.DOWN)
	var deck:=install(g,"PLATFORM",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var ramp:=install(g,"RAMP",p+Vector2i(2,0),p+Vector2i(2,1))
	var ladder:=install(g,"LADDER",p+Vector2i(3,0),p+Vector2i(3,1))
	check(not stairs.is_empty() and not deck.is_empty() and not ramp.is_empty() and not ladder.is_empty(),"placed four real structures")
	if stairs.is_empty() or deck.is_empty() or ramp.is_empty() or ladder.is_empty():result();return
	var start:=p+Vector2i.LEFT
	var end:=p+Vector2i(4,0)
	check(stand(g,start),"ground entry")
	var a:Dictionary=g.native_avatar.body(g)
	check(not a.is_empty(),"canonical human body")
	check(not w.walkable(p) and w.walkable(p+Vector2i.RIGHT),"stairs block ground while platform leaves lower level")
	var path:Dictionary=B.cross_paths(w,a,start,stairs.id,w.resources)
	check(path.has(end) and path[end].size()==4,"connected elevated graph reaches far landing")
	var origin:=Vector3(start.x*32,start.y*32,0)
	var destination:=Vector3(end.x*32,end.y*32,0)
	var route:Array=B.cross_route(w,a,origin,destination,stairs.id,w.resources)
	check(route.size()>=7 and float(route[1][2])>0.0 and float(route[1][0])>origin.x,"stairs rise along actual sloping segment")
	check(B.cross_route(w,a,origin,destination,deck.id,w.resources).is_empty(),"platform cannot invent ground access")
	var before_energy:float=a.energy
	check(menu(g,stairs,"resource_build_cross") and a.has("rt_space"),"actual menu queues elevated travel")
	if not a.has("rt_space"):result();return
	check(w.pos(a.rt_space.cell)==end,"far exit selected")
	check(w.Motor.valid_space(w,a,w.resources,w.water_cells),"native route validator")
	check(clone(w)!=null,"canonical restore of queued elevated job")
	for i in range(120):
		if not a.has("rt_space"):break
		w.Motor.advance_space(w,a)
	g.native_avatar.sync_view(g)
	check(a.has("rt_space") and w.Motor.point3(w,a).z>0.0,"body physically rises before logical arrival")
	check(not B.body_clear(w,w.pos(deck.cell)),"active elevated route reserves deck against demolition")
	check(clone(w)!=null,"canonical restore during elevated movement")
	var high:float=await travel(g,a)
	check(not a.has("rt_space") and w.pos(a.cell)==end and w.Motor.point3(w,a).z==0.0 and high>32.0,"continuous ascent deck and descent")
	check(a.energy<before_energy,"motion pays actor energy")
	check(not g.busy,"native avatar releases busy")
	await capture_day(g,"building_vertical_dec10")
	check(stand(g,end),"return entry")
	check(menu(g,ladder,"resource_build_cross") and a.has("rt_space"),"ladder admits hand and foot body")
	if a.has("rt_space"):
		check(is_equal_approx(float(a.rt_space.route[0][0]),float(a.rt_space.route[1][0])) and float(a.rt_space.route[1][2])>0.0,"ladder has real vertical rise")
		var return_high:float=await travel(g,a)
		check(w.pos(a.cell)==start and return_high>32.0 and not a.has("rt_space"),"reverse route exits on ground")
	check(stand(g,p+Vector2i(2,1)),"ramp side entry")
	check(menu(g,ramp,"resource_build_cross") and a.has("rt_space"),"ramp queues real sloped route")
	if a.has("rt_space"):
		check(float(a.rt_space.route[1][2])>0.0 and float(a.rt_space.route[1][1])<float(a.rt_space.route[0][1]),"ramp rises on a sloping segment")
		check(await travel(g,a)>32.0 and not a.has("rt_space"),"ramp completes physical traversal")
	check(stand(g,start),"upper floor entrance")
	check(menu(g,stairs,"resource_build_deck") and a.has("rt_space"),"actual climb to persistent upper floor")
	if a.has("rt_space"):
		await travel(g,a)
		check(a.attached==stairs.id and w.Motor.point3(w,a).z>32.0 and stairs.occupants.has(a.uid),"stable upstairs occupation")
		check(clone(w)!=null,"save restore upstairs standing")
		check(g.native_avatar.step_input(g,Vector2i.RIGHT),"upper level next tile input")
		if a.has("rt_space"):
			await travel(g,a)
			check(a.attached==deck.id and deck.occupants.has(a.uid),"platform receives upper resident")
			check(w.walkable(w.pos(deck.cell)),"ground stays walkable under occupied platform")
			check(clone(w)!=null,"save restore on occupied platform")
			await capture_day(g,"building_upper_floor_dec10")
			check(g.native_avatar.step_input(g,Vector2i.RIGHT),"walk from platform to ramp")
			await travel(g,a)
			check(g.native_avatar.step_input(g,Vector2i.DOWN),"descend ramp to ground")
			await travel(g,a)
			check(a.attached=="" and w.Motor.point3(w,a).z==0.0,"returns to ground from upper level")
	check(a.attached=="" and stand(g,p+Vector2i(1,1)),"lower level approach")
	if a.attached=="" and g.cell==p+Vector2i(1,1):
		check(g.native_avatar.step_input(g,Vector2i.UP),"physical lower floor entry")
		for i in range(6000):
			if not a.has("rt_walk"):break
			w.Motor.advance_walk(w,a)
			if i%120==0:await process_frame
		g.native_avatar.sync_view(g)
		check(w.pos(a.cell)==p+Vector2i.RIGHT and a.attached=="" and w.Motor.point3(w,a).z==0.0,"walk beneath deck without ascending")
	check(a.attached=="" and stand(g,p+Vector2i(1,1)) and B.operate(w,g.player_survival,deck,g.cell,"pack"),"remove unoccupied deck")
	check(not B.cross_paths(w,a,start,stairs.id,w.resources).has(end),"disconnected platform breaks far route")
	check(clone(w)!=null,"canonical restore after dismantle")
	root.remove_child(g);g.free();result()
