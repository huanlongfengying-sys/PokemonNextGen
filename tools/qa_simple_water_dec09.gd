extends "res://tools/qa_environment046.gd"
const Water=preload("res://runtime/ecology/ecology_skill_water.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var w:=fixture();var a:Dictionary={};var b:Dictionary={};var found:=false
	for p0 in w.banks:
		var p:Vector2i=p0
		for d in w.DIRS:
			var q:=p+d*2
			if E.water_depth(w,q)<2 or E.water_depth(w,p+d)<1:continue
			for offset in [Vector2i(-d.y,d.x),Vector2i(d.y,-d.x)]:
				var p2:Vector2i=p+offset;var q2:Vector2i=p2+d*2
				if not w.walkable(p2) or E.water_depth(w,q2)<2 or E.water_depth(w,p2+d)<1:continue
				w=fixture();a=animal(w,"SQUIRTLE",p);b=animal(w,"SQUIRTLE",p2)
				if a.is_empty() or b.is_empty():continue
				for actor in [a,b]:
					actor.stress=0.0;actor.sleep_pressure=0.0;actor.nature="TIMID";actor.relationships[a.uid if actor.uid==b.uid else b.uid]={"affinity":85,"trust":80,"contact_minutes":300,"last_contact":w.minute}
				if not w.Motor.queue_dive(w,a,q) or not w.Motor.queue_dive(w,b,q2):continue
				for i in range(2400):
					if not a.has("rt_space") or not b.has("rt_space"):break
					w.Motor.advance_space(w,a);w.Motor.advance_space(w,b)
					if Water.ready(a) and Water.ready(b) and Water.segment(w,w.Motor.point3(w,a),w.Motor.point3(w,b)):
						found=true;break
				if found:break
			if found:break
		if found:break
	check(found,"native submerged paths with actual liquid contact")
	if not found:quit(1);return
	var near:=clone(w);check(near!=null,"pre-bout snapshot restores")
	w.set_meta("local_cohort_policy",true);w.set_meta("cohort_conflicts_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var p0:=w.Motor.point3(w,a);var p1:=w.Motor.point3(w,b);var energy:float=a.energy+b.energy
	var route0:Dictionary=a.rt_space.duplicate(true);var route1:Dictionary=b.rt_space.duplicate(true)
	check(w.Combat.start_water(w,a,b),"actual native water admission")
	check(w.duels.is_empty() and w.events.any(func(e):return e.kind=="cohort_bout_finished" and e.data.get("medium")=="water"),"water uses statistical owner")
	var actions:Array=w.events.filter(func(e):return e.kind=="cohort_bout_action")
	check(not actions.is_empty() and a.energy+b.energy<energy and actions.all(func(e):return w.Realtime.Stamina.valid_cost(e.data,e.data.move)),"paid statistical attacks")
	check(w.Motor.point3(w,a)==p0 and w.Motor.point3(w,b)==p1 and a.rt_space==route0 and b.rt_space==route1,"original dive routes not replaced")
	check(clone(w)!=null,"post-bout native restore")
	if near!=null:
		near.set_meta("local_cohort_policy",true);near.set_meta("cohort_conflicts_enabled",true);near.set_meta("lod_motion_focus",near.pos(near.animals[a.uid].cell))
		check(near.Combat.start_water(near,near.animals[a.uid],near.animals[b.uid]) and not near.duels.is_empty(),"visible underwater battle retains detailed engine")
	check(settle(w,a) and settle(w,b) and w.Motor.point3(w,a).z==0 and w.Motor.point3(w,b).z==0,"dive resumes and resurfaces")
	print("SIMPLE_WATER_RESULT checks=",checks," failed=",failed," actions=",actions.size())
	quit(1 if failed else 0)
