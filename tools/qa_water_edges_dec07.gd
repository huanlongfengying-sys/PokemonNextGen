extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const C=preload("res://runtime/ecology/ecology_water_channels.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
var failed:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("WATER_EDGE ","PASS " if ok else "FAIL ",label)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	if w==null or not w.initialized:ck(false,"formal world");quit(1);return
	ck(w.water_cells.size()==7082 and w.Entities.More.count(w,"aquatic")<=401,"unchanged formal water and food budgets")
	var peer:String="";var dir:=Vector2i.ZERO;var target:=Vector2i(-1,-1);var fraction:float=-1.0
	for d in w.DIRS:
		var f:=C.border_fraction(S.Atlas.ANCHOR,d)
		if f<0:continue
		var p:=C.boundary(w,d,f)
		if not w.Entities.liquid_at(w,p):continue
		peer=S.Atlas.neighbor(S.Atlas.ANCHOR,d);dir=d;target=p;fraction=f;break
	ck(peer!="","actual formal freshwater outlet at a shared atlas boundary")
	if peer=="":print("EDGE_COUNT ",w.get_meta("fresh_water_outlets",0));quit(1);return
	ck(is_equal_approx(fraction,C.border_fraction(peer,-dir)),"symmetric outlet coordinates")
	var dest=S.create_at_epoch(peer,0)
	ck(dest!=null,"adjacent actual region generated")
	if dest==null:quit(1);return
	var arrival_cell:=C.boundary(dest,-dir,fraction)
	ck(dest.Entities.liquid_at(dest,arrival_cell) and dest.Entities.Basins.medium(dest,arrival_cell)=="fresh","matching freshwater entrance")
	var a:Dictionary={}
	for offset in [Vector2i.ZERO,Vector2i(dir.y,-dir.x),Vector2i(-dir.y,dir.x)]:
		var p:Vector2i=target-dir+Vector2i(offset)
		var uid:String=w.spawn("MAGIKARP",p,"MALE",false,[],true)
		if uid!="":a=w.animals[uid];break
	ck(not a.is_empty(),"native aquatic body inside channel")
	if a.is_empty():quit(1);return
	a.hunger=80.0;a.thirst=5.0;a.energy=95.0;a.activity="rest"
	var j:=M.choose(w,a)
	ck(not j.is_empty() and j.to==peer,"reachable actual freshwater exit selected")
	if j.is_empty():quit(1);return
	var goal:Vector2i=w.pos(j.goal);a.region_journey=j
	var route:=M.Reach.path_from(M.Reach.water_routes(w,w.pos(a.cell),w.ground_blockers(a.uid),64,a),w.pos(a.cell),goal)
	var steps:=0;var arrived:=false
	if not route.is_empty() and w.Motor.queue_ground(w,a,route[0],"swim"):
		for i in range(960):
			w.advance_realtime(w.Motor.DT);steps+=1
			if M.ready(w,a):arrived=true;break
	else:arrived=M.ready(w,a)
	ck(arrived,"physical native departure readiness")
	if not arrived:
		print("EDGE_DEPARTURE_DIAG ",a.cell," goal=",goal," job=",a.get("rt_walk",{})," journey=",a.get("region_journey",{}));quit(1);return
	while not S.advance_toward(dest,S.clock(w),0):pass
	ck(M.arrival(dest,a,dir,fraction,"marine").x<0,"cannot cross into wrong salinity")
	var res:=T.prepare(w,dest,S.Atlas.ANCHOR,peer,"wild",a.uid,Vector2i(-1,-1),game.cell)
	ck(res.get("ok",false),"canonical native cross-region ownership transfer")
	if res.get("ok",false):
		ck(not res.source.animals.has(a.uid) and res.destination.animals.has(a.uid),"single unchanged UID crosses only once")
		ck(res.destination.Entities.liquid_at(res.destination,res.destination.pos(res.destination.animals[a.uid].cell)),"migrant actually arrives in water")
	else:print("TRANSFER_FAILURE ",res.get("reason","unknown"))
	print("EDGE_RESULT ",checks," failed=",failed," peer=",peer," route_steps=",steps," outlet_fraction=",fraction)
	root.remove_child(game);game.free();quit(0 if failed.is_empty() else 1)
