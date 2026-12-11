extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const B=preload("res://runtime/ecology/ecology_berries.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const Store=preload("res://runtime/realtime_save.gd")
var failed:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("PAIR_CAVE ","PASS " if ok else "FAIL ",label)
func counts(w)->Dictionary:
	var n:Dictionary={}
	for r in w.resources.values():
		if B.is_plant(r) and not B.apricorn(B.id_of(r)) and r.environment.health>0:n[B.id_of(r)]=int(n.get(B.id_of(r),0))+1
	return n
func check_pairs(w,label:String)->void:
	var n:=counts(w)
	print("PAIR_COUNTS ",label," varieties=",n.size()," plants=",n.values().reduce(func(a,b):return a+b,0)," missing=",w.totals.get("berry_initial_missing")," new_seedlings=",w.totals.get("berry_initial_new_seedlings"))
	ck(n.size()==79 and n.values().all(func(v):return v==2),label+" exactly 158 initial plants")
func fruit_sum(rs:Dictionary)->int:
	var n:=0
	for r in rs.values():n+=int(r.get("environment",{}).get("products",{}).get("fruit",0))
	return n
func run()->void:
	var w:=S.model(S.Atlas.ANCHOR);w.setup()
	check_pairs(w,"fresh anchor")
	var n:=counts(w);B.install(w);ck(n==counts(w),"second install does not duplicate")
	var orig:Dictionary=w.snapshot()
	var copy:=S.model(S.Atlas.ANCHOR);ck(copy.restore(JSON.parse_string(JSON.stringify(orig))),"actual native snapshot restore");check_pairs(copy,"reloaded anchor");copy=null
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if not rows.is_empty():
		var s:Dictionary=rows[0].state
		var saved:=S.restore_native(s.regional_world.active,s.ecology,S.known_ids(s.ecology,s.regional_world.dormant))
		ck(saved!=null,"official existing save native restore")
		if saved!=null:
			check_pairs(saved,"official active map")
			ck(fruit_sum(saved.resources)==fruit_sum(s.ecology.resources),"existing fruit stock conserved")
			for a in saved.animals.values():
				if a.species_id=="ONIX":
					var dist:=999
					for gallery in saved.caves.values():
						if gallery.kind!="mountain" or not gallery.get("large_gallery_v1",false):continue
						for e in gallery.portals:dist=mini(dist,saved.distance(saved.pos(a.cell),C.pos(e.surface)))
					print("ONIX_SAVED ",JSON.stringify({"uid":a.uid,"cell":a.cell,"energy":a.energy,"hunger":a.hunger,"thirst":a.thirst,"distance":dist,"underground":a.get("underground",{})}))
			saved=null
	var remote:=S.model("0,0");remote.setup(int(S.Atlas.tile("0,0").seed));check_pairs(remote,"new regional map");remote=null
	var galleries:Array=w.caves.values().filter(func(c):return c.kind=="mountain" and c.get("large_gallery_v1",false))
	ck(galleries.size()>=8,"distributed mountain galleries")
	if galleries.is_empty():quit(1);return
	var c:Dictionary=galleries[0]
	var probe:Dictionary={"uid":"__qa_probe","species_id":"ONIX","is_egg":false,"size_value":1.0,"alive":true,"attached":""}
	ck(C.required_width(probe)>96 and c.portals[0].width==160 and C.floor_clear(c,probe,Vector2(C.pos(c.portals[0].inside))*32.0),"max Onix fits real widened entrance")
	var entry:int=-1;var start:=Vector2i(-1,-1)
	for i in range(c.portals.size()):
		var p:=C.pos(c.portals[i].surface)
		print("PORTAL ",i," surface=",p," clear=",w.SpatialMotion.landing_clear(w,probe,p))
		if not w.SpatialMotion.landing_clear(w,probe,p):continue
		for d in w.DIRS:
			var q:=p+d
			if w.SpatialMotion.landing_clear(w,probe,q):
				start=q;entry=i;break
		if entry>=0:break
	ck(entry>=0,"legal surface approach for max Onix")
	if entry<0:quit(1);return
	var uid:=w.spawn("ONIX",start,"MALE",false,[],true)
	ck(uid!="","native Onix fixture")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid];a.size_value=1.0;w.motion_grid.clear();w.motion_index_cache={}
	a.hunger=5.0;a.thirst=5.0;a.energy=60.0;a.sleep_pressure=80.0
	var before:float=a.energy
	w.shelter(a,"sleep")
	for i in range(480):
		if a.has("underground"):break
		w.advance_realtime(w.Motor.DT)
		if not w.FoodSearch.pending(a):w.shelter(a,"sleep")
	ck(a.has("underground") and a.energy<before,"native shelter job physically reaches entrance and enters with paid movement")
	if not a.has("underground"):
		print("ONIX_FAILED ",a.cell," ",a.get("rt_space",{})," ",a.get("rt_walk",{}))
		quit(1);return
	var old_cell:Array=a.underground.cell.duplicate()
	C.tick_actor(w,a)
	for i in range(480):
		if not a.underground.has("motion"):break
		w.advance_realtime(w.Motor.DT)
	ck(a.underground.cell!=old_cell and C.floor_clear(c,a,Vector2(C.pos(a.underground.cell))*32.0),"real interior movement away from mouth")
	w.minute+=65
	C.tick_actor(w,a)
	ck(a.has("underground"),"resident not expelled at 60 minutes")
	a.hunger=80.0
	C.tick_actor(w,a)
	# Large bodies are slow; the real 15+ tile return cannot be judged
	# after only 960 fixed physics frames. Native scheduler owns decisions.
	for i in range(4800):
		if not a.has("underground"):break
		w.advance_realtime(w.Motor.DT)
	ck(not a.has("underground"),"real hungry resident exits to forage")
	if a.has("underground"):
		var cave:Dictionary=w.caves[a.underground.cave]
		for e in cave.portals:
			var p:=C.pos(e.surface);var q:=C.pos(e.inside)
			var probe2:=a.duplicate(true);probe2.erase("underground");probe2.cell=e.surface.duplicate()
			print("EXIT_DIAG ",JSON.stringify({"u":a.underground,"activity":a.activity,"energy":a.energy,"hp":a.hp,"route":C.actor_path(w,cave,a,C.pos(a.underground.cell),q),"surface":e.surface,"walk":w.walkable(p),"landing":w.SpatialMotion.landing_clear(w,probe2,p),"blocked":w.ground_blockers(a.uid).has(w.key(p)),"player":w.player_obstacle}))
	var final:=S.model(S.Atlas.ANCHOR)
	ck(final.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"new cave and berry topology restore")
	print("PAIR_CAVE_RESULT ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
