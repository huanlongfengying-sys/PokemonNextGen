extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
var checks:=0
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("CHANNEL_QA ","PASS " if ok else "FAIL ",label)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	ck(w!=null and w.initialized and w.animals.size()==148,"formal 148 founders admitted")
	if w==null or not w.initialized:quit(1);return
	ck(w.water_cells.size()==7082,"exact original formal water area")
	ck(w.Entities.More.count(w,"aquatic")<=401,"no increase in food patch budget")
	ck(int(w.get_meta("fresh_water_channel_joins",0))>0,"fresh map generated real connecting channels")
	ck(w.Entities.Basins.valid(w,w.resources,w.water_cells,true),"one owner for each real connected water body")
	ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"water stock conserved")
	var best:Dictionary={}
	for basin in w.Entities.Basins.rows(w):
		if basin.environment.area>int(best.get("environment",{}).get("area",0)):best=basin
	var left:=Vector2i(9999,9999);var right:=Vector2i(-1,-1);var top:=left;var bottom:=right
	for key in best.environment.basin_cells:
		var p:Vector2i=w.pos(w.water_cells[key])
		if p.x<left.x:left=p
		if p.x>right.x:right=p
		if p.y<top.y:top=p
		if p.y>bottom.y:bottom=p
	var from:=left;var to:=right
	if bottom.y-top.y>right.x-left.x:from=top;to=bottom
	var routes:=Reach.water_routes(w,from,{},160,{"species_id":"MAGIKARP"})
	var path:=Reach.path_from(routes,from,to)
	ck(path.size()>40 and path.all(func(p):return w.Entities.liquid_at(w,p) and w.Entities.Basins.id_at(w,p)==best.id),"long physical swim route through joined pools")
	var moved:=false
	for i in range(1,maxi(1,path.size()-1)):
		if w.Entities.water_depth(w,path[i])<2 or w.Entities.water_depth(w,path[i+1])<2:continue
		var uid:String=w.spawn("MAGIKARP",path[i],"MALE",false,[],true)
		if uid=="":continue
		var a:Dictionary=w.animals[uid];var goal:Vector2i=path[i+1]
		if not w.Motor.queue_ground(w,a,goal,"swim"):continue
		for j in range(360):
			w.advance_realtime(w.Motor.DT)
			if w.pos(a.cell)==goal and not a.has("rt_walk"):moved=true;break
		print("CHANNEL_SWIM actor=",a.uid," from=",path[i]," goal=",goal," actual=",a.cell," point=",w.Motor.point(a)," job=",a.get("rt_walk",{})," moved=",moved)
		break
	ck(moved,"actual native continuous swimming on joined basin")
	var copy=S.restore_native(S.Atlas.ANCHOR,JSON.parse_string(JSON.stringify(w.snapshot())))
	ck(copy!=null,"native save restores after physical swim")
	if copy!=null:
		var same:bool=copy.water_cells.size()==w.water_cells.size() and w.water_cells.keys().all(func(k):return copy.water_cells.has(k) and copy.pos(copy.water_cells[k])==w.pos(w.water_cells[k]))
		ck(same and copy.Entities.Basins.valid(copy,copy.resources,copy.water_cells,true),"native save restoration preserves exact channel cells and basin ownership")
	print("CHANNEL_METRICS joins=",w.get_meta("fresh_water_channel_joins",0)," basins=",w.Entities.Basins.rows(w).size()," longest_route=",path.size()," water=",w.water_cells.size()," plants=",w.Entities.More.count(w,"aquatic"))
	root.remove_child(game);game.free();copy=null;w=null
	var regional=S.create_at_epoch("4,3",0)
	ck(regional!=null,"native regional generation succeeds")
	if regional!=null:
		ck(regional.Entities.Basins.valid(regional,regional.resources,regional.water_cells,true),"regional topology valid")
		ck(regional.Entities.Basins.conserved(regional,regional.resources,regional.animals,regional.caves,regional.totals,regional.water_cells),"regional water conserved")
	print("CHANNEL_RESULT ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
