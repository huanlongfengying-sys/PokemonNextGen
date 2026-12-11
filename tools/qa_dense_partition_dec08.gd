extends "res://tools/qa_perf_restore_speed_dec06.gd"
func report(w):
	var reasons:Dictionary={};var jobs:Dictionary={};var duel_types:Dictionary={};var near:=0;var far:=0;var admitted:=0
	for a in w.animals.values():
		if not a.alive or a.is_egg:continue
		if not w.RemoteCohorts.local_far(w,a):near+=1;continue
		far+=1
		if w.LiveArchive.can_archive(w,a):admitted+=1
		else:
			var k:String="other:"+str(a.activity)
			if w.duel_of(a.uid)!="":k="duel"
			elif w.motor_active(a):k="motor"
			elif a.has("underground"):k="cave"
			elif a.has("defense"):k="defense"
			elif a.has("bird_hunt"):k="hunt"
			elif a.hunger>=70 or a.thirst>=60:k="urgent"
			elif a.has("skill_research"):k="research"
			elif a.get("forage_search",{}).has("goal"):k="forage_goal"
			elif a.has("rt_position"):k="fractional"
			reasons[k]=int(reasons.get(k,0))+1
		if w.motor_active(a):
			var j:Dictionary=a.get("rt_walk",a.get("rt_space",{}));var k:String="coarse" if not j.is_empty() and w.Motor.lod_eligible(w,a,j,a.has("rt_space")) else "detail:"+str(a.activity)
			jobs[k]=int(jobs.get(k,0))+1
	for s in w.duels.values():
		var k:="ordinary"
		for t in ["research_pair","predator","defender","group","competition","airborne_combat","water_combat","cave","rampage"]:
			if s.has(t):k=t;break
		var all_far:bool=s.ids.all(func(uid):return w.animals.has(uid) and w.RemoteCohorts.local_far(w,w.animals[uid]))
		k+=(":far" if all_far else ":near");duel_types[k]=int(duel_types.get(k,0))+1
	print("PARTITION ",JSON.stringify({"minute":w.minute,"near":near,"far":far,"archivable":admitted,"persistent_groups":w.cohort_clock_groups.size(),"archived":w.cohort_clock_members.size(),"reasons":reasons,"far_motors":jobs,"duels":duel_types,"parked":w.persistent_parked.size(),"deadline_ticks":w.persistent_deadline_ticks,"cohort_bouts":w.get_meta("cohort_bouts",0),"hostile_bouts":w.get_meta("cohort_hostile_bouts",0),"focus":str(w.get_meta("lod_motion_focus",Vector2i(-1,-1))),"radius":w.get_meta("lod_motion_radius",0)}))
func dispatch(w)->int:
	report(w)
	return super.dispatch(w)
