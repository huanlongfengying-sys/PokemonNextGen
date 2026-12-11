extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
var checks:=0
var failed:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failed.append(label)
	print("COHORT_EVOLUTION ","PASS " if ok else "FAIL ",label)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var initial:=w.snapshot();var members:=C.prepare(w)
	ck(not members.members.is_empty() and not members.habitats.is_empty(),"live region has genuine habitat cohorts")
	var before_ids:=w.animals.keys();var start_age:Dictionary={}
	for uid in before_ids:start_age[uid]=w.animals[uid].age
	var start:=Time.get_ticks_usec();var goal:=S.clock(w)+2880
	for i in range(32):
		if S.advance_remote_toward(w,goal,0,2):break
	var elapsed:=Time.get_ticks_usec()-start
	ck(S.clock(w)==goal and w.minute==30 and not w.biology_pending(),"production remote scheduler advances thirty actual game minutes")
	ck(w.remote_cohort_actor_ticks>0,"cohort transaction actually replaces ordinary decisions")
	ck(w.remote_cohort_edges>0 or w.remote_cohort_meals>0,"real resource-directed travel or consumption")
	ck(before_ids.all(func(uid):return w.animals.has(uid) or w.population_retired.has(uid)),"existing identity preserved")
	ck(before_ids.all(func(uid):return not w.animals.has(uid) or not w.animals[uid].alive or w.animals[uid].age>=int(start_age[uid])+30),"existing biological clocks continue")
	ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells) and w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute) and w.Materials.valid_balance(w,w.animals,w.caves,w.totals),"native water meat and materials conserved")
	var copy:=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	ck(copy!=null,"native validation accepts evolved region on return")
	if copy!=null:
		var end:=S.clock(copy)+480
		for i in range(4):
			if S.advance_remote_toward(copy,end,0,2):break
		ck(S.clock(copy)==end and copy.remote_cohort_actor_ticks>0,"after reload cohort owner continues")
	print("COHORT_EVOLUTION_RESULT ",JSON.stringify({"checks":checks,"failures":failed,"initial_groups":members.groups.size(),"initial_members":members.members.size(),"population":w.animals.size(),"actor_ticks":w.remote_cohort_actor_ticks,"edges":w.remote_cohort_edges,"meals":w.remote_cohort_meals,"encounters":w.remote_cohort_encounters,"kills":w.remote_cohort_kills,"pairings":w.remote_cohort_pairings,"births":int(w.totals.births)-int(initial.totals.births),"deaths":int(w.totals.deaths)-int(initial.totals.deaths),"wall_ms":elapsed/1000.0}))
	for e in w.events:
		if e.kind=="death":print("COHORT_DEATH ",JSON.stringify(e))
	quit(0 if failed.is_empty() else 1)
