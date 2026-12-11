extends "res://tools/qa_habitat_migration_dec09.gd"
func run():
	# Clefairy is nocturnal. The dormant scheduler must be tested at its
	# real active phase, not artificially bypass its sleep schedule.
	var id:="8,5";var w:=S.create_at_epoch(id,1260*96)
	if w==null:quit(2);return
	var venue:Dictionary={};var stands:Array=[];var blocked:Dictionary=w.ground_blockers("")
	for r in w.resources.values():
		if r.kind not in ["grass","shrub","seed"] or r.stock<=0:continue
		var options:=w.Courtship.kanto_sites(w,r).filter(func(q):return not blocked.has(w.key(q)) and w.SpatialMotion.player_clear(w,q,q))
		if options.size()<2:continue
		venue=r;stands=options;break
	ck(not venue.is_empty(),"actual legal breeding venue")
	if venue.is_empty():quit(1);return
	var f:=w.spawn("CLEFAIRY",stands[0],"FEMALE",false,[],true)
	var m:=w.spawn("CLEFAIRY",stands[1],"MALE",false,[],true)
	ck(f!="" and m!="","two canonical legal parents")
	if f=="" or m=="":quit(1);return
	var a:Dictionary=w.animals[f];var b:Dictionary=w.animals[m]
	for x in [a,b]:
		x.age=w.Reproduction.ready_age(x);x.stage_age=x.age
		x.hunger=2.0;x.thirst=2.0;x.energy=98.0;x.sleep_pressure=0.0;x.stress=0.0;x.activity="rest";x.hp=w.Vitals.maximum(x)
	a.relationships[m]={"affinity":100,"trust":100,"contact_minutes":300,"last_contact":w.minute}
	b.relationships[f]=a.relationships[m].duplicate(true)
	ck(w.Courtship.ready(w,a) and w.Reproduction.ready(w,a) and int(a.leaf_eaten)==0,"mature nourished parents need no lifetime food quota")
	var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id)
	ck(w.Reproduction.ready(l,s.animals[f])==w.Reproduction.ready(w,a),"same biology in both execution tiers")
	var probe:Dictionary=a.duplicate(true)
	probe.hunger=95.0;probe.thirst=61.0
	ck(not w.Reproduction.ready(w,probe) and not w.FoodSearch.water_first(w,probe) and not C.FoodSearch.water_first(l,probe),"starvation takes priority in both tiers")
	probe.hunger=60.0;probe.thirst=95.0
	ck(not w.Reproduction.ready(w,probe) and w.FoodSearch.water_first(w,probe) and C.FoodSearch.water_first(l,probe),"dehydration takes priority in both tiers")
	probe=a.duplicate(true);probe.age=1
	ck(not w.Reproduction.ready(w,probe),"immature body cannot reproduce")
	probe=a.duplicate(true);probe.last_breed=w.minute
	ck(not w.Reproduction.ready(w,probe),"actual clutch cooldown remains")
	# Isolate the rejected forecast without touching actual resource stocks.
	# The cache contains a pessimistic forecast only, never the world ledger.
	for owner in [w,l]:
		var g=w.RegionalGeneration
		g.begin_capacity_scope(owner)
		var forecast:Dictionary=g.capacity_sources(owner).duplicate(true)
		forecast.water={"fresh":0.0,"marine":0.0}
		owner.set_meta("capacity_sources",forecast)
		ck(not g.capacity_report(owner,"CLEFAIRY").room,"forecast explicitly rejects candidate")
	var budgets:Dictionary={f:10,m:10}
	var idx:=C.index(s)
	var n:=C.breed(s,l,id,idx,20,budgets)
	ck(n==0 and s.animals[f].get("cohort_pair",{}).get("progress",0)==10 and budgets[f]==0 and budgets[m]==0,"forecast cannot veto first paid dormant courtship")
	l.minute+=20;s.minute=l.minute;budgets={f:10,m:10}
	n=C.breed(s,l,id,C.index(s),20,budgets)
	ck(s.events.any(func(e):return e.kind=="breeding_attempt" and e.uid in [f,m] and e.data.partner in [f,m]),"dormant pair reaches actual conception roll despite forecast")
	w.RegionalGeneration.end_capacity_scope(l)
	ck(w.Courtship.kanto_plan(w,a,b),"native courtship plans actual route")
	for i in range(40):
		w.minute+=5;w.Courtship.kanto_tick(w)
		for actor in [a,b]:
			for j in range(600):
				if actor.has("rt_walk"):w.Motor.advance_walk(w,actor)
				elif actor.has("rt_space"):w.Motor.advance_space(w,actor)
				else:break
		if a.courtship.is_empty():break
	ck(w.recent_events("breeding_attempt").any(func(e):return e.uid in [f,m] and e.data.partner in [f,m]),"native pair reaches actual conception roll despite forecast")
	w.RegionalGeneration.end_capacity_scope(w)
	var eggs:Array=w.animals.values().filter(func(x):return x.is_egg and f in x.parents and m in x.parents)
	ck(eggs.size()<=int(w.Reproduction.policy(a)[1]),"native clutch obeys species biology and actual placement")
	print("UNIFIED_BIRTH_NEEDS ",JSON.stringify({"checks":checks,"failures":failures,"near_eggs":eggs.size(),"far_eggs":n,"near_attempts":w.recent_events("breeding_attempt")}))
	quit(0 if failures.is_empty() else 1)
