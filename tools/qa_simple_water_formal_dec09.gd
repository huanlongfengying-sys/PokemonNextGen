extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failures:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("WATER ","PASS " if ok else "FAIL ",label)
func config(w):
	w.set_meta("local_cohort_policy",true);w.set_meta("cohort_conflicts_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,480*96)
	if w==null:quit(2);return
	config(w);var water=w.Realtime.AirSkill.Water;var pair:Array=[]
	for v in w.water_cells.values():
		var p:Vector2i=w.pos(v)
		if w.Entities.water_depth(w,p)<3:continue
		if w.DIRS.any(func(d):return not w.water_cells.has(w.key(p+d))):continue
		for d in w.DIRS:
			var q:=p+d
			if w.Entities.water_depth(w,q)<3:continue
			if w.DIRS.any(func(d2):return not w.water_cells.has(w.key(q+d2))):continue
			if w.animals.values().any(func(a):return w.distance(p,w.pos(a.cell))<4):continue
			var species:=""
			for candidate in ["GOLDEEN","POLIWAG","HORSEA","STARYU","MAGIKARP"]:
				var probe:Dictionary={"species_id":candidate}
				if w.Profiles.aquatic_resident(probe) and w.Profiles.dive_depth(probe)>0 and w.Entities.Basins.supports(w,probe,p) and w.Entities.Basins.supports(w,probe,q):species=candidate;break
			if species=="":continue
			var aid:=w.spawn(species,p,"MALE",false,[],true);var bid:=w.spawn(species,q,"FEMALE",false,[],true)
			if aid=="" or bid=="":print("SPAWN_REJECT ",p," ",q);quit(2);return
			var a:Dictionary=w.animals[aid];var b:Dictionary=w.animals[bid]
			for v2 in [a,b]:
				v2.energy=98.0;v2.hunger=5.0;v2.thirst=5.0;v2.sleep_pressure=0.0;v2.stress=0.0;v2.activity="rest";v2.nature="TIMID";v2.spar_retry=0
				v2.relationships[bid if v2.uid==aid else aid]={"affinity":85,"trust":80,"contact_minutes":300,"last_contact":w.minute}
				w.individual.update_level(v2,15);var u=w.individual.unit(v2);u.learn_move("WATERGUN",0);v2.merge(u.state,true)
			if not w.Motor.queue_dive(w,a,p) or not w.Motor.queue_dive(w,b,q):print("DIVE_REJECT ",p," ",q," aquatic=",w.Profiles.aquatic_resident(a)," depth=",w.Profiles.dive_depth(a)," ground=",w.Defense.grounded(a)," route=",w.Motor.route3(w,a,Vector3(p.x*32,p.y*32,0),Vector3(p.x*32,p.y*32,0),"dive:%d:%d"%[p.x,p.y],"water_dive",w.resources));quit(2);return
			for i in range(120):
				w.Motor.advance_space(w,a);w.Motor.advance_space(w,b)
				if water.ready(a) and water.ready(b) and water.segment(w,w.Motor.point3(w,a),w.Motor.point3(w,b)):pair=[a,b];break
			break
		if not pair.is_empty():break
	ck(pair.size()==2,"actual formal aquatic dive encounter")
	if pair.size()!=2:quit(1);return
	var a:Dictionary=pair[0];var b:Dictionary=pair[1];var saved:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var near:=S.restore_native(id,saved)
	ck(near!=null,"pre-bout formal restore")
	var p0:Vector3=w.Motor.point3(w,a);var p1:Vector3=w.Motor.point3(w,b);var e:float=a.energy+b.energy
	var route0:Dictionary=a.rt_space.duplicate(true);var route1:Dictionary=b.rt_space.duplicate(true)
	ck(w.Combat.start_water(w,a,b),"native water entry")
	ck(w.duels.is_empty() and w.events.any(func(x):return x.kind=="cohort_bout_finished" and x.data.get("medium")=="water"),"statistical water event")
	var actions:Array=w.events.filter(func(x):return x.kind=="cohort_bout_action")
	ck(not actions.is_empty() and a.energy+b.energy<e and actions.all(func(x):return w.Realtime.Stamina.valid_cost(x.data,x.data.move)),"actual paid attacks")
	ck(w.Motor.point3(w,a)==p0 and w.Motor.point3(w,b)==p1 and a.rt_space==route0 and b.rt_space==route1,"unmodified actual dive path")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"post-bout formal restore")
	if near!=null:
		config(near);near.set_meta("lod_motion_focus",near.pos(a.cell))
		ck(near.Combat.start_water(near,near.animals[a.uid],near.animals[b.uid]) and not near.duels.is_empty(),"near water remains detailed")
	for v in [a,b]:
		for i in range(2400):
			if not v.has("rt_space"):break
			w.Motor.advance_space(w,v)
	ck(w.Motor.point3(w,a).z==0 and w.Motor.point3(w,b).z==0,"original dives resume to surface")
	print("WATER_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"actions":actions.size()}));quit(0 if failures.is_empty() else 1)
