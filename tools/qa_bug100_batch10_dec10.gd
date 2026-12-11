extends "res://tools/qa_components24_dec10.gd"
const H=preload("res://runtime/ecology/ecology_human_npc.gd")
func mark(id:int,ok:bool,msg:String)->void:check(ok,"BUG%03d "%id+msg)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_RAW_METAL","ECO_STONE","ECO_WOOD","ECO_CANTEEN_FULL","ECO_REFINED_METAL","ECO_CORD"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["TANK","TANK","CUTTER_MOUNT"]:check(craft(g,k),"paid "+k)
	var p:=site(g)
	var far:=install(g,"TANK",p,p+Vector2i.DOWN)
	var near:=install(g,"TANK",p+Vector2i(4,0),p+Vector2i(4,1))
	check(not far.is_empty() and not near.is_empty(),"two independent water tanks")
	if far.is_empty() or near.is_empty():result();return
	check(stand(g,p+Vector2i.DOWN) and op(g,far,"water_store"),"fund distant tank")
	check(stand(g,p+Vector2i(4,1)) and op(g,near,"water_store"),"fund adjacent tank")
	var here:=p+Vector2i(3,0)
	check(stand(g,here),"actor beside nearer tank")
	var ids:Array=w.indexed_resource_ids("structure",here,24)
	check(ids.find(far.id)>=0 and ids.find(far.id)<ids.find(near.id),"distant tank precedes near tank in index")
	a.thirst=40.0;a.energy=100.0
	var drank:=H.water_within(w,a,false,24)
	mark(54,drank and a.thirst==0.0 and not a.has("rt_walk") and B.network_water(w,near)==0 and B.network_water(w,far)==5,"use adjacent drink instead of walking away")
	# Two nearest standing positions are occupied, but the third is reachable.
	check(stand(g,p+Vector2i(2,2)),"approach start")
	var blockers:Array=[]
	for q in [p+Vector2i.RIGHT,p+Vector2i.DOWN]:
		var uid:String=w.spawn("RATTATA",q,"MALE",false,[],true)
		if uid!="":blockers.append(uid)
	check(blockers.size()==2 and w.ground_blockers(a.uid).has(w.key(p+Vector2i.RIGHT)) and w.ground_blockers(a.uid).has(w.key(p+Vector2i.DOWN)),"two actual occupied approach cells")
	var reachable:=false
	for q in [p+Vector2i.LEFT,p+Vector2i.UP]:
		if not w.route(w.pos(a.cell),q,false,w.ground_blockers(a.uid)).is_empty():reachable=true
	check(reachable,"alternate stand has native walking path")
	mark(55,reachable and H.approach_site(w,a,p) and a.has("rt_walk"),"approach checks reachable third and fourth sides")
	# A valid active player-avatar production reservation must be visible to residents.
	p=site(g)
	var mount:=install(g,"CUTTER_MOUNT",p,p+Vector2i.DOWN)
	var uid:String=w.spawn("HUMAN",p+Vector2i.RIGHT,"MALE",false,[],true)
	check(not mount.is_empty() and uid!="","paid station and independent resident")
	if not mount.is_empty() and uid!="":
		a.human_job={"recipe":"cut_plank","cell":a.cell.duplicate(),"started":w.minute,"due":w.minute+5,"station":mount.id}
		check(H.valid(w,a,w.trainers,w.minute),"valid native player reservation")
		mark(56,H.station_busy(w,w.animals[uid],mount.id),"resident cannot ignore active player-avatar station reservation")
		a.human_job={}
	result()
