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
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.setup(); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	return w
func add_actor(w:Model,p:Vector2i)->Dictionary:
	var id:=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
	var a:Dictionary=w.animals[id]; a.size_value=0.5; a.hunger=0; a.thirst=0; a.energy=98; a.hp=Vitals.maximum(a); a.hp_residual=0.0; a.activity="rest"; a.nature="JOLLY"
	return a
func find_pair(w:Model)->Array:
	var a:Dictionary={"uid":"probe","species_id":"CATERPIE","is_egg":false,"size_value":0.5,"attached":""}
	for y in range(28,42):
		for x in range(5,25):
			var p:=Vector2i(x,y); var q:=p+Vector2i.RIGHT
			if Space.landing_clear(w,a,p) and Space.landing_clear(w,a,q) and Motor.clear(w,a,Vector2(p)*32,Vector2(q)*32): return [p,q]
	return []
func copy_world(w:Model)->Model:
	var c:=Model.new(); c.spatial_motion_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true
	return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func speed_case(fast:bool)->int:
	var w:=fixture(); var pair:=find_pair(w); var a:=add_actor(w,pair[0]); a.iv.SPEED=31 if fast else 0; a.ev.SPEED=252 if fast else 0
	if not Motor.queue_ground(w,a,pair[1],"crawl"): return -1
	var count:=0
	while a.has("rt_walk") and count<1000:
		Motor.advance_walk(w,a); count+=1
	print("GROUND_SPEED stat=",w.individual.stats(a).SPEED," steps=",count," position=",Motor.point(a))
	return count if Motor.point(a).distance_to(Vector2(pair[1])*32)<0.001 else -1
func run()->void:
	var slow:=speed_case(false); var fast:=speed_case(true)
	check(fast>0 and slow>fast,"actual stat changes travel time over same real distance")
	var w:=fixture(); var pair:=find_pair(w); check(pair.size()==2,"legal real ground edge")
	if pair.is_empty(): quit(1); return
	var a:=add_actor(w,pair[0]); var origin:=Motor.point(a); var initial_energy:float=a.energy
	check(not w.approach(a,{"id":"","goal":pair[1]},"crawl") and a.has("rt_walk") and Motor.point(a)==origin,"approach queues intent without committing position")
	w.advance_realtime(0.1)
	check(Motor.point(a).distance_to(origin)>0.001 and Motor.point(a).distance_to(origin)<32 and a.energy<initial_energy,"actual sub-cell movement consumes actual travel energy")
	check(not w.approach(a,{"id":"","goal":pair[1]},"crawl") and not Space.arrive(w,a,pair[1]),"second scheduler cannot claim arrival while moving")
	var saved:=w.snapshot(); var c:=copy_world(w)
	check(c!=null and norm(c.snapshot())==norm(saved),"mid-route unified snapshot restores exact position and velocity")
	if c!=null:
		var bad:=saved.duplicate(true); bad.animals[a.uid].rt_walk.goal=[999,999]
		check(not c.restore(bad) and norm(c.snapshot())==norm(saved),"forged destination refused transactionally")
		w.advance_realtime(0.1); c.advance_realtime(0.1)
		if norm(w.snapshot())!=norm(c.snapshot()):
			var x:Dictionary=w.snapshot(); var y:Dictionary=c.snapshot()
			for k in x:
				if norm(x[k])!=norm(y[k]):
					if k=="animals":
						for uid in x.animals:
							for f in x.animals[uid]:
								if norm(x.animals[uid][f])!=norm(y.animals[uid].get(f)): print("DIFF ",uid," ",f," ",x.animals[uid][f]," / ",y.animals[uid].get(f))
					else: print("DIFF ",k," ",x[k]," / ",y[k])
		check(norm(w.snapshot())==norm(c.snapshot()),"fixed-step continuation deterministic")
	check(not Release.can_open({"ecology":saved},true,true,true,false),"candidate rollback blocked")
	var old:=Model.new(); old.spatial_motion_enabled=true; old.realtime_combat_enabled=true
	check(not old.restore(saved),"old model cannot reinterpret active walking save")
	var p:=Motor.point(a); w.player_obstacle=pair[1]
	for i in range(1000):
		if not a.has("rt_walk"): break
		Motor.advance_walk(w,a)
	print("GROUND_BLOCK origin=",p," end=",Motor.point(a)," goal=",pair[1]," queued=",a.has("rt_walk"))
	check(not a.has("rt_walk") and Motor.point(a).distance_to(Vector2(pair[1])*32)>1 and Motor.point(a).distance_to(p)<32,"new obstacle interrupts without teleport or claiming arrival")
	w=fixture(); var found:=false
	var probe:Dictionary={"uid":"probe","species_id":"CATERPIE","is_egg":false,"size_value":0.5,"attached":""}
	for bank in w.banks:
		for d in w.DIRS:
			var q:Vector2i=bank+d
			if q in w.banks or not w.walkable(q) or not Space.landing_clear(w,probe,q) or not Motor.clear(w,probe,Vector2(q)*32,Vector2(bank)*32): continue
			a=add_actor(w,q); a.thirst=65; a.iv.SPEED=31; a.ev.SPEED=252
			var t:=w.nearest(a,"water")
			if not t.is_empty() and w.distance(q,t.goal)==1: found=true; break
			w.animals.erase(a.uid)
		if found: break
	check(found,"reachable real bank from adjacent dry tile")
	if found:
		var water:Dictionary=w.resources["water:pond"]; var stock:int=water.stock; var thirst:float=a.thirst
		w.drink(a)
		check(a.has("rt_walk") and water.stock==stock and a.thirst==thirst,"no water consumption before actual arrival")
		var reached:=false; var legal:=true; var prev:=Motor.point(a); var ticks:=0
		while ticks<1200 and int(w.totals.water_drunk)==0:
			w.advance_realtime(Motor.DT); ticks+=1
			var now:=Motor.point(a)
			if prev.distance_to(now)>Motor.TEST_MAX_PX*Motor.DT+0.01: legal=false
			if not a.has("rt_walk") and w.pos(a.cell) in w.banks and not a.has("rt_position"): reached=true
			prev=now
		check(reached and legal and int(w.totals.water_drunk)>0 and int(water.stock)==stock+int(w.totals.get("water_growth",0))-int(w.totals.water_drunk),"actual bank arrival permits one real conserved water debit")
		check(a.thirst<thirst,"actual drinking relieves thirst")
		print("GROUND_DRINK ticks=",ticks," consumed=",w.totals.water_drunk," position=",Motor.point(a)," thirst=",a.thirst)
	print("CONTINUOUS_GROUND_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
