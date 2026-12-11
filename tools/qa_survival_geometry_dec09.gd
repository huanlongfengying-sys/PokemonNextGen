extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize():call_deferred("run")
func run():
	var w:=S.create_at_epoch("8,5",360*96);var a:Dictionary={}
	for b in w.animals.values():
		if b.species_id=="VENONAT" and b.gender=="FEMALE":a=b;break
	a.cell=[147,31];a.hunger=85.0;a.thirst=25.0;a.energy=90.0;a.activity="rest";w.motion_grid.clear()
	var here:=w.pos(a.cell);var shape:Array=w.SpatialMotion.cached_shape(w,a);var mask:Dictionary=w.SpatialMotion.ground_mask(w,a,true)
	print("POSE ",JSON.stringify({"profile":w.Profiles.get_profile(a).diet,"shape":str(shape),"point":str(w.Motor.point3(w,a)),"hunger":a.hunger,"energy":a.energy,"body":a.get("body_temperature",0)}))
	for d in w.DIRS:
		var q:=here+d;var source:=w.resource_at(q);var from:=w.Motor.point3(w,a);var to:=Vector3(q.x*32,q.y*32,0)
		print("EDGE ",JSON.stringify({"q":w.xy(q),"resource":source,"walkable":w.walkable(q),"mask":mask.has(w.key(q)),"solid":w.SpatialMotion.solid_clear(w,a,from,to,shape),"permits":w.SpatialMotion.permits(w,a,from,to),"queued":w.Motor.queue_ground(w,a,q,"crawl"),"resource_kind":w.resources.get(source,{}).get("kind","")}))
		a.erase("rt_walk")
	var pick:Dictionary=w.nearest(a,"tree")
	print("NEAREST ",str(pick))
	var query:Dictionary={}
	w.FoodSearch.nutrition_job(w,a)
	print("JOB ",JSON.stringify({"target":a.target,"activity":a.activity,"walk":a.get("rt_walk",{}),"space":a.get("rt_space",{}),"search":a.get("forage_search",{}),"hunger":a.hunger}))
	var start:=S.clock(w)
	for i in range(24):
		while not S.advance_native_toward(w,start+(i+1)*480,0):pass
		print("STATE ",JSON.stringify({"minute":w.minute,"target":a.target,"activity":a.activity,"cell":a.cell,"walk":a.get("rt_walk",{}),"space":a.get("rt_space",{}),"search":a.get("forage_search",{}),"hunger":a.hunger,"energy":a.energy,"hp":a.hp,"events":w.events.filter(func(e):return e.uid==a.uid and e.minute>=w.minute-5)}))
	quit(0)
