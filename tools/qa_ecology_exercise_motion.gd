extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func fixture()->Model:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.setup(); w.animals.clear(); w.activities.clear(); w.tribes.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	return w
func add(w:Model,mode:String)->Dictionary:
	for y in range(30,40):
		for x in range(8,24):
			var p:=Vector2i(x,y); var probe={"uid":"probe","species_id":"CATERPIE","size_value":0.5,"is_egg":false,"attached":""}
			if not Space.landing_clear(w,probe,p): continue
			var uid:=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
			if uid=="": continue
			var a:Dictionary=w.animals[uid]; a.size_value=0.5; a.hunger=0; a.thirst=0; a.energy=98; a.hp=Vitals.maximum(a); a.hp_residual=0.0; a.activity="rest"; a.direction=6
			if Leisure.start(w,a,mode): return a
			w.animals.erase(uid)
	return {}
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func position(w:Model,a:Dictionary)->Vector3: return Space.location(w,a,w.pos(a.cell),0,false)
func run_case(mode:String)->void:
	var w:=fixture(); var a:=add(w,mode); check(not a.is_empty(),mode+" actual accepted session")
	if a.is_empty(): return
	var id:String=a.leisure_id; var start:=position(w,a); var before:float=a.entertainment
	Leisure.tick(w)
	check(a.has("rt_space") and w.activities[id].members[a.uid].minutes==0 and a.entertainment==before,mode+" no reward before excursion")
	if not a.has("rt_space"): return
	var peak:=start; var legal:=true; var prev:=start
	for i in range(12): Motor.advance_space(w,a)
	check(a.has("rt_space") and position(w,a).distance_to(start)>0.01,mode+" actual intermediate position")
	var snap:=w.snapshot(); var c:=fixture(); var raw:Dictionary=JSON.parse_string(JSON.stringify(snap)); var restored:=c.restore(raw)
	if not restored:
		var converted:=c.individual.migrate(raw.animals[a.uid],false)
		print("RESTORE DEBUG ",mode," valid_space=",Motor.valid_space(c,converted,raw.resources)," valid_sessions=",Leisure.valid_sessions(c,raw.activities,{a.uid:converted},raw.resources,int(raw.minute),int(raw.next_activity))," job=",converted.get("rt_space",{})," cell=",converted.cell)
	else:
		for k in snap:
			if norm(snap[k])!=norm(c.snapshot()[k]): print("RESTORE DIFFERENCE ",k)
	check(restored and norm(c.snapshot())==norm(snap),mode+" exact mid-motion restore")
	var bad:=snap.duplicate(true); bad.animals[a.uid].rt_space.point[0]+=100
	check(not c.restore(bad),mode+" forged point refused")
	for i in range(1000):
		Motor.advance_space(w,a)
		var p:=position(w,a)
		if i>0 and (p.distance_to(prev)>Motor.TEST_MAX_PX*Motor.DT+0.01 or Space.collision_count(w,a,p,true)>0): legal=false
		if p.distance_to(start)>peak.distance_to(start): peak=p
		prev=p
		if not a.has("rt_space"): break
	check(legal and not a.has("rt_space") and position(w,a)==start and peak.distance_to(start)>3.0 and (peak.z>3.0 if mode=="hop" else peak.z==0.0),mode+" swept excursion and supported return")
	check(a.entertainment==before and w.activities[id].members[a.uid].exercise_done,mode+" completion evidence before credit")
	Leisure.tick(w)
	check(w.activities[id].members[a.uid].minutes==5 and a.entertainment>before and not w.activities[id].members[a.uid].has("exercise_done"),mode+" credit exactly once")
	var credited:float=a.entertainment
	Leisure.tick(w); check(a.has("rt_space") and a.entertainment==credited,mode+" next motion cannot reuse receipt")
	for i in range(12): Motor.advance_space(w,a)
	Leisure.remove(w,a); check(a.rt_space.returning,mode+" interrupt starts physical return")
	for i in range(1000):
		Motor.advance_space(w,a)
		if not a.has("rt_space"): break
	check(not a.has("rt_space") and position(w,a)==start and a.entertainment==credited and a.leisure_id=="",mode+" interrupted return without reward")
func run()->void:
	run_case("hop"); run_case("roll")
	print("EXERCISE_MOTION_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
