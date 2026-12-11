extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("COHORT_SOAK ","PASS " if ok else "FAIL ",label)
func measure(w,id:String,tier:int,minutes:int)->Dictionary:
	var base:=S.clock(w);var original:Array=w.animals.keys();var initial:int=w.animals.size()
	var events:Dictionary={};var death_causes:Dictionary={}
	w.ecology_receipt.connect(func(e):
		events[e.kind]=int(events.get(e.kind,0))+1
		if e.kind=="death":death_causes[e.data.cause]=int(death_causes.get(e.data.cause,0))+1)
	var start:=Time.get_ticks_usec();var end:=base+int(minutes/5)*480
	while S.clock(w)<end:
		var target:=S.remote_goal(S.clock(w),end)
		for i in range(32):
			if S.advance_remote_toward(w,target,0,tier):break
		if S.clock(w)!=target:break
		if w.minute%120==0:print("COHORT_SOAK_PROGRESS ",id," tier=",tier," minute=",w.minute," actor_ticks=",w.remote_cohort_actor_ticks)
	var elapsed:=Time.get_ticks_usec()-start
	var live:int=w.animals.values().filter(func(a):return a.alive).size()
	var severe:int=w.animals.values().filter(func(a):return a.alive and a.hunger>=95).size()
	var snapshot:Dictionary=w.snapshot()
	var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(snapshot)))
	ck(S.clock(w)==end and not w.biology_pending(),id+" clock tier "+str(tier))
	ck(original.all(func(uid):return w.animals.has(uid) or w.population_retired.has(uid)),id+" founder identities tier "+str(tier))
	ck(restored!=null,id+" native restore tier "+str(tier))
	ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells) and w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute) and w.Materials.valid_balance(w,w.animals,w.caves,w.totals),id+" native conservation tier "+str(tier))
	return {"region":id,"tier":tier,"minutes":w.minute,"initial":initial,"live":live,"severe":severe,"counts":events,"death_causes":death_causes,"cohort_actor_ticks":w.remote_cohort_actor_ticks,"cohort_edges":w.remote_cohort_edges,"cohort_meals":w.remote_cohort_meals,"cohort_encounters":w.remote_cohort_encounters,"cohort_kills":w.remote_cohort_kills,"cohort_pairs":w.remote_cohort_pairings,"wall_ms":elapsed/1000.0}
func run():
	var id:="8,3";var minutes:=360
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("region="):id=arg.trim_prefix("region=")
		if arg.begins_with("minutes="):minutes=int(arg.trim_prefix("minutes="))
	var original:=S.create_at_epoch(id,0)
	if original==null:quit(2);return
	var start:=original.snapshot()
	var coarse:=S.restore_native(id,JSON.parse_string(JSON.stringify(start)))
	if coarse==null:quit(2);return
	var groups:=C.prepare(coarse)
	var aquatic:=0
	for uid in groups.members:
		if coarse.Profiles.aquatic_resident(coarse.animals[uid]):aquatic+=1
	print("COHORT_SOAK_INITIAL ",JSON.stringify({"region":id,"members":groups.members.size(),"groups":groups.groups.size(),"aquatic":aquatic}))
	var a:=measure(original,id,1,minutes)
	var b:=measure(coarse,id,2,minutes)
	ck(int(b.cohort_actor_ticks)>0 and int(b.cohort_meals)>0,"cohort owner really evolves resource consumption")
	print("COHORT_SOAK_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"baseline":a,"cohort":b}))
	quit(0 if failures.is_empty() else 1)
