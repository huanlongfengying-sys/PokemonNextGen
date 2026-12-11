extends "res://tools/qa_bug100_batch15_dec10.gd"
const Sur=preload("res://runtime/ecology/ecology_player_survival.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_STONE","ECO_PLANK","ECO_CORD","ECO_WOOD","ECO_RAW_METAL","ORANBERRY","ECO_RATION"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var p:=site(g);var npc:=exact(w,"HUMAN",p+Vector2i.RIGHT)
	check(not npc.is_empty(),"independent native inventory owner")
	if not npc.is_empty():
		npc.hunger=90.0;npc.thirst=50.0
		var before:Dictionary=E.counts(w).duplicate()
		var berry:=Sur.eat(w,npc,"ORANBERRY",T.PLAYER)
		var ration:=E.use_item(w,npc,"ECO_RATION",T.PLAYER)
		mark(80,not berry and not ration and npc.hunger==90.0 and E.counts(w)==before,"native consumption cannot debit another trainer inventory")
		var own:=T.bag(w,H.owner(npc));own.add("ECO_RATION",1)
		w.trainers[H.owner(npc)].bag=own.snapshot()
		npc.hunger=90.0
		check(E.use_item(w,npc,"ECO_RATION",H.owner(npc)) and npc.hunger<90.0,"own native inventory consumption")
	var spring:Dictionary={}
	for r in w.resources.values():
		if r.kind=="spring" and r.stock>0:spring=r;break
	check(not spring.is_empty(),"generated finite spring")
	if not spring.is_empty():
		var source:Vector2i=w.pos(spring.cell)
		var q:=Vector2i(-1,-1)
		for d in w.DIRS:
			if w.walkable(source+d) and stand(g,source+d):q=source+d;break
		check(q.x>=0,"actual spring contact")
		if q.x>=0:
			var before:int=spring.stock
			var far:=site(g)
			check(stand(g,far) and w.distance(far,source)>1,"actual native player away from spring")
			a.thirst=90.0
			mark(81,not Sur.drink(w,a,q,source) and spring.stock==before and a.thirst==90.0,"stale caller location cannot collect distant spring")
			a.thirst=90.0
			check(stand(g,q) and Sur.drink(w,a,q,source) and spring.stock<before,"actual spring contact still drinks")
	p=site(g)
	check(craft(g,"ROAD") and craft(g,"PLATFORM"),"paid road and deck recipes")
	var road:=install(g,"ROAD",p,p+Vector2i.DOWN)
	var deck:=install(g,"PLATFORM",p,p+Vector2i.DOWN)
	check(not road.is_empty() and not deck.is_empty(),"real stacked road and deck")
	if not road.is_empty() and not deck.is_empty():
		a.cell=w.xy(p);a.erase("rt_position")
		check(is_equal_approx(H.boots_factor(w,a),0.75),"ground road movement benefit")
		a.attached=deck.id;deck.occupants.append(a.uid)
		mark(82,is_equal_approx(H.boots_factor(w,a),1.0),"upper floor not affected by lower road")
		a.attached="";deck.occupants.erase(a.uid)
	var seam:=Vector2i(-1,-1)
	for y in range(4,w.map_height-4):
		var left:=Vector2i(w.SEAM_X-1,y);var right:=left+Vector2i.RIGHT
		if w.walkable(left) and w.walkable(right) and w.resource_at(left)=="" and w.resource_at(right)=="" and B.safe_cell(w,left) and B.safe_cell(w,right) and w.Habitat.sight_clear(w,Vector3(left.x*32.0,left.y*32.0,16),Vector3(right.x*32.0,right.y*32.0,8)):
			seam=left;break
	check(seam.x>=0,"clear continuous world seam")
	if seam.x>=0:
		check(stand(g,seam),"native player at presentation seam")
		var target:=exact(w,"RATTATA",seam+Vector2i.RIGHT*2)
		if not target.is_empty() and w.SpatialMotion.landing_clear(w,target,seam+Vector2i.RIGHT*2):
			target.cell=w.xy(seam+Vector2i.RIGHT*2);target.erase("rt_position")
		check(not target.is_empty() and w.region_id(w.pos(target.cell))!=w.region_id(seam) and w.distance(w.pos(target.cell),seam)<=3,"native target across seam")
		if not target.is_empty() and w.region_id(w.pos(target.cell))!=w.region_id(seam) and w.distance(w.pos(target.cell),seam)<=3:
			mark(83,T.contact(w,T.PLAYER,seam,target,3) and g.player_contact_at(seam,target,3),"contact crosses presentation seam inside same world")
	result()
