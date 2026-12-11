extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_cohort_conflict.gd")
var checks:=0;var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("SIMPLE ","PASS " if ok else "FAIL ",label)
func config(w):
	w.set_meta("local_cohort_policy",true);w.set_meta("cohort_conflicts_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
func ready(w,a:Dictionary,b:Dictionary):
	for p in [a,b]:
		p.hunger=5.0;p.thirst=5.0;p.energy=98.0;p.sleep_pressure=0.0;p.stress=0.0;p.activity="rest";p.spar_retry=0;p.nature="TIMID"
		a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
func run():
	ck(C.hit_chance(100,50,100)<C.hit_chance(100,100,50),"speed advantage changes dodge probability")
	ck(C.hit_chance(70,50,50)<C.hit_chance(100,50,50),"skill accuracy retained")
	var region:="7,5";var w:=S.create_at_epoch(region,480*96)
	if w==null:quit(2);return
	config(w)
	var probe:Dictionary={"uid":"qa_probe","species_id":"PIDGEY","is_egg":false,"size_value":0.5,"attached":""}
	var site:=Vector2i(-1,-1)
	for y in range(8,w.map_height-8):
		for x in range(8,w.map_width-8):
			var p:=Vector2i(x,y);var q:=p+Vector2i(3,0)
			if not w.SpatialMotion.landing_clear(w,probe,p) or not w.SpatialMotion.landing_clear(w,probe,q):continue
			if not w.SpatialMotion.permits(w,probe,Vector3(p.x*32,p.y*32,0),Vector3(p.x*32,p.y*32,36)) or not w.SpatialMotion.permits(w,probe,Vector3(q.x*32,q.y*32,0),Vector3(q.x*32,q.y*32,36)):continue
			if w.animals.values().any(func(a):return w.distance(p,w.pos(a.cell))<10):continue
			site=p;break
		if site.x>=0:break
	ck(site.x>=0,"legal air encounter site")
	if site.x<0:quit(1);return
	var aid:=w.spawn("PIDGEY",site,"MALE",false,[],true);var bid:=w.spawn("PIDGEY",site+Vector2i(3,0),"FEMALE",false,[],true)
	if aid=="" or bid=="":quit(2);return
	var a:Dictionary=w.animals[aid];var b:Dictionary=w.animals[bid];ready(w,a,b)
	for v in [a,b]:
		var p:Vector2i=w.pos(v.cell);w.SpatialMotion.step(w,v,p,p,"fly",true,0)
		for j in range(180):
			if not v.has("rt_space"):break
			w.Motor.advance_space(w,v)
	ck(w.SpatialMotion.airborne(a) and w.SpatialMotion.airborne(b) and not a.has("rt_space") and not b.has("rt_space"),"native takeoff before statistical encounter")
	var start:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var original_a:Vector3=w.Motor.point3(w,a);var original_b:Vector3=w.Motor.point3(w,b)
	var energy:float=a.energy+b.energy
	ck(w.Combat.start_air(w,a,b,"spar"),"native air admission")
	ck(w.duels.is_empty() and w.events.any(func(e):return e.kind=="cohort_bout_finished" and e.data.get("medium")=="air"),"air event uses stats not real-time session")
	ck(w.Motor.point3(w,a)==original_a and w.Motor.point3(w,b)==original_b,"no speculative position changes")
	var actions:Array=w.events.filter(func(e):return e.kind=="cohort_bout_action" and e.data.get("model")=="statistical_exchange")
	ck(not actions.is_empty() and a.energy+b.energy<energy and actions.all(func(e):return w.Realtime.Stamina.valid_cost(e.data,e.data.move)),"real stamina spent on statistical skill power")
	ck(S.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"statistical air snapshot restores")
	var near:=S.restore_native(region,start)
	if near!=null:
		config(near);near.set_meta("lod_motion_focus",near.pos(near.animals[aid].cell))
		ck(near.Combat.start_air(near,near.animals[aid],near.animals[bid],"spar") and not near.duels.is_empty(),"visible air combat retains native solver")
	else:ck(false,"pre-encounter native restore")
	print("SIMPLE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"actions":actions.size()}))
	quit(0 if failures.is_empty() else 1)
