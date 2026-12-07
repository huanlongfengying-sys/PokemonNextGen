extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
func _initialize()->void: call_deferred("run")
func configured()->Model:
	var w:=Model.new(); w.configure_kanto_test_profile(); w.environment_enabled=true; w.caves_enabled=true
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true
	return w
func run()->void:
	var w:=configured(); w.setup(37)
	var probe:Dictionary={"uid":"probe","species_id":"CATERPIE","is_egg":false,"size_value":0.5,"attached":""}
	var from:=Vector2i(-1,-1)
	for y in range(4,140):
		var p:=Vector2i(63,y); var q:=p+Vector2i.RIGHT
		if Space.landing_clear(w,probe,p) and Space.landing_clear(w,probe,q) and Motor.clear(w,probe,Vector2(p)*32.0,Vector2(q)*32.0): from=p; break
	if from.x<0: print("FAIL no legal actor seam"); quit(1); return
	var id:=w.spawn("CATERPIE",from,"FEMALE",false,[],true)
	if id=="": print("FAIL actor spawn"); quit(1); return
	var a:Dictionary=w.animals[id]; a.size_value=0.5; a.hunger=0; a.thirst=0; a.energy=98; a.activity="rest"
	var target:=from+Vector2i.RIGHT
	if w.pos(a.cell)!=from or not Motor.queue_ground(w,a,target,"crawl"):
		print("FAIL actor route"); quit(1); return
	w.advance_realtime(0.1)
	var mid:=w.snapshot()
	var replay:=configured()
	var restored:bool=replay.restore(JSON.parse_string(JSON.stringify(mid)))
	if not restored:
		print("FAIL actor midpoint reload"); quit(1); return
	var b:Dictionary=replay.animals[id]
	var steps:=0
	while b.has("rt_walk") and steps<1000:
		replay.advance_realtime(0.1); steps+=1
	var ok:bool=replay.pos(b.cell)==target and not b.has("rt_walk") and steps>0 and replay.animals.size()==1
	print("KANTO_ACTOR_SEAM ",JSON.stringify({"pass":ok,"from":replay.xy(from),"to":replay.xy(target),"steps_after_reload":steps,"region_crossings":replay.totals.get("region_crossings",0)}))
	quit(0 if ok else 1)
