extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Release=preload("res://runtime/ecology_release.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func fixture()->Model:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.setup(); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	return w
func clone(w:Model)->Model:
	var c:=Model.new(); c.spatial_motion_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true
	return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func location(w:Model,a:Dictionary)->Vector3:
	return Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
func add(w:Model,species:String,p:Vector2i)->Dictionary:
	var uid:=w.spawn(species,p,"FEMALE",false,[],true)
	if uid=="": return {}
	var a:Dictionary=w.animals[uid]; a.size_value=0.5; a.hunger=0; a.thirst=0; a.energy=98; a.hp=Vitals.maximum(a); a.hp_residual=0.0; a.nature="JOLLY"; a.iv.SPEED=31; a.ev.SPEED=252; a.activity="rest"
	return a
func finish(w:Model,a:Dictionary)->bool:
	var prev:=location(w,a); var count:=0; var legal:=true
	while a.has("rt_space") and count<4000:
		Motor.advance_space(w,a); count+=1
		var p:=location(w,a)
		if p.distance_to(prev)>Motor.TEST_MAX_PX*Motor.DT+0.01 or Space.collision_count(w,a,p,true)>0: legal=false
		prev=p
	print("SPACE_TRAVEL steps=",count," point=",prev," pending=",a.has("rt_space")," legal=",legal)
	return not a.has("rt_space") and legal
func climb_case()->void:
	var w:=fixture(); var a:Dictionary={}; var tree:Dictionary={}
	var probe:Dictionary={"uid":"probe","species_id":"CATERPIE","is_egg":false,"size_value":0.5,"attached":"","flight_level":0,"level":1,"reserve":0,"leaf_eaten":0}
	for r in w.resources.values():
		if r.kind!="tree": continue
		for p in w.available_cells(r,false):
			if not Space.landing_clear(w,probe,p) or not Space.branch_approach_available(w,probe,r,p): continue
			a=add(w,"CATERPIE",p)
			if a.is_empty(): continue
			if Space.branch_choice(w,a,r)>=0: tree=r; break
			w.animals.erase(a.uid); a={}
		if not tree.is_empty(): break
	check(not tree.is_empty(),"real tree with legal climb corridor")
	if tree.is_empty(): return
	var origin:=location(w,a); var stock:int=tree.stock; var goal:Vector2i=w.pos(a.cell)
	check(not w.attach(a,tree.id) and a.has("rt_space") and a.attached=="" and tree.occupants.is_empty(),"climb starts without early branch attachment")
	if not a.has("rt_space"): return
	var slot:int=a.rt_space.slot; var other:Dictionary=a.duplicate(true); other.uid="other"; other.erase("rt_space")
	check(not Space.branch_load_clear(w,other,tree,slot),"incoming branch reservation rejects competing occupant")
	check(a.rt_space.route.size()>=4,"climb follows ground, trunk and crown waypoints")
	for i in range(1000):
		Motor.advance_space(w,a)
		if location(w,a).z>=8: break
	var p:=location(w,a)
	check(p.z>origin.z and p.z<Motor.unpack3(a.rt_space.to).z and tree.stock==stock and a.attached=="","actual intermediate height with no early resource debit")
	var snap:=w.snapshot(); var c:=clone(w); check(c!=null and norm(c.snapshot())==norm(snap),"mid-climb save restores exact 3D progress")
	if c!=null:
		var bad:=snap.duplicate(true); bad.animals[a.uid].rt_space.point[0]+=90
		check(not c.restore(bad) and norm(c.snapshot())==norm(snap),"forged off-corridor point rejected")
		for i in range(20): Motor.advance_space(w,a); Motor.advance_space(c,c.animals[a.uid])
		check(norm(w.snapshot())==norm(c.snapshot()),"mid-climb continuation deterministic")
	check(finish(w,a) and a.attached==tree.id and a.uid in tree.occupants and location(w,a)==Space.branch_position(w,tree,slot),"actual branch arrival commits attachment exactly once")
	check(Space.descend_branch(w,a) and a.has("rt_space") and a.attached==tree.id,"descending retains occupied branch until arrival")
	check(finish(w,a) and a.attached=="" and a.uid not in tree.occupants and location(w,a).z==0.0,"continuous descent reaches ground and releases branch")
func flight_case()->void:
	var w:=fixture(); var a:Dictionary={}; var origin:=Vector2i(-1,-1); var dest:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"probe","species_id":"BUTTERFREE","is_egg":false,"size_value":0.5,"attached":""}
	for y in range(29,43):
		for x in range(6,25):
			var p:=Vector2i(x,y); var q:=p+Vector2i.RIGHT
			if not Space.landing_clear(w,probe,p) or not Space.landing_clear(w,probe,q): continue
			if not Space.permits(w,probe,Vector3(p.x*32,p.y*32,0),Vector3(p.x*32,p.y*32,36)) or not Space.permits(w,probe,Vector3(p.x*32,p.y*32,36),Vector3(q.x*32,q.y*32,36)): continue
			a=add(w,"BUTTERFREE",p); origin=p; dest=q; break
		if not a.is_empty(): break
	check(not a.is_empty(),"legal real flight corridor")
	if a.is_empty(): return
	Space.step(w,a,origin,origin,"fly",true,0)
	check(a.has("rt_space") and not Space.airborne(a) and location(w,a).z==0.0,"takeoff starts without committing airborne endpoint")
	if not a.has("rt_space"): return
	for i in range(30):
		Motor.advance_space(w,a)
		if location(w,a).z>=8.0: break
	check(a.has("rt_space") and location(w,a).z>0 and location(w,a).z<36,"actual continuous takeoff altitude")
	check(finish(w,a) and Space.airborne(a) and location(w,a).z==36.0,"takeoff commits only on actual arrival")
	Space.step(w,a,dest,dest,"fly",true,0)
	check(a.has("rt_space") and w.pos(a.cell)==origin,"horizontal flight queues before logical arrival")
	check(finish(w,a) and w.pos(a.cell)==dest and Space.airborne(a),"continuous horizontal flight arrives at intended point")
	check(not Space.arrive(w,a,dest) and a.has("rt_space") and Space.airborne(a),"landing not reported before actual descent")
	check(finish(w,a) and not Space.airborne(a) and location(w,a).z==0 and Space.arrive(w,a,dest),"continuous landing commits actual ground contact")
	check(clone(w)!=null,"landed world restores")
func return_case()->void:
	var w:=fixture(); var a:Dictionary={}; var p:=Vector2i(6,29); var q:=p+Vector2i.RIGHT
	var probe:Dictionary={"uid":"probe","species_id":"BUTTERFREE","is_egg":false,"size_value":0.0,"attached":""}
	for y in range(29,43):
		for x in range(6,25):
			p=Vector2i(x,y); q=p+Vector2i.RIGHT
			if not Space.landing_clear(w,probe,p) or not Space.landing_clear(w,probe,q): continue
			var f:=Vector3(p.x*32,p.y*32,36); var t:=Vector3(q.x*32,q.y*32,36)
			if not Space.permits(w,probe,f,t): continue
			w.player_obstacle=q
			var legal:=Space.permits(w,probe,f,f) and not Space.permits(w,probe,f,t)
			w.player_obstacle=Vector2i(-1,-1)
			if not legal: continue
			a=add(w,"BUTTERFREE",p); break
		if not a.is_empty(): break
	check(not a.is_empty(),"legal route with independently blocking destination")
	if a.is_empty(): return
	a.size_value=0.0; a.space_airborne=true; a.flight_level=0
	var f:=location(w,a)
	Space.step(w,a,q,q,"fly",true,0)
	check(a.has("rt_space"),"flight starts before temporary obstacle")
	if not a.has("rt_space"): return
	w.player_obstacle=q
	var reversing:=false; var moved:=false; var last:=f; var legal:=true
	for i in range(1200):
		Motor.advance_space(w,a); var now:=location(w,a)
		if now.distance_to(last)>Motor.TEST_MAX_PX*Motor.DT+0.01: legal=false
		if now.distance_to(f)>0.01: moved=true
		if a.get("rt_space",{}).get("returning",false): reversing=true
		last=now
		if not a.has("rt_space"): break
	check(reversing and moved and legal and not a.has("rt_space") and location(w,a).distance_to(f)<0.001 and w.pos(a.cell)==p and Space.airborne(a),"blocked flight returns along actual route without arrival or teleport")
func run()->void:
	climb_case(); flight_case(); return_case()
	print("CONTINUOUS_SPACE_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
