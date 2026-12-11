extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("COHORT_DOMAIN ","PASS " if ok else "FAIL ",label)
func find_stands(w)->Array:
	for r in w.resources.values():
		if r.kind not in ["grass","seed","shrub"] or r.stock<=0:continue
		var p:Vector2i=w.pos(r.cell)
		if p.x%24<3 or p.x%24>20 or p.y%24<3 or p.y%24>20:continue
		var a:=p+Vector2i.LEFT;var b:=p+Vector2i.UP
		if w.walkable(a) and w.walkable(b) and not w.ground_blockers("").has(w.key(a)) and not w.ground_blockers("").has(w.key(b)):return [a,b]
	return []
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var q:=find_stands(w)
	if q.is_empty():quit(2);return
	var ai:=w.spawn("GROWLITHE",q[0],"MALE",false,[],true)
	var bi:=w.spawn("CATERPIE",q[1],"FEMALE",false,[],true)
	if ai=="" or bi=="":quit(2);return
	var a:Dictionary=w.animals[ai];var b:Dictionary=w.animals[bi]
	w.individual.update_level(a,25)
	a.hunger=90.0;a.thirst=5.0;a.energy=95.0;a.activity="rest"
	b.hunger=5.0;b.thirst=5.0;b.energy=90.0;b.activity="rest"
	w.minute=720
	while not w.optional_due(a,30):w.minute+=5
	w.remote_cohort_state=C.prepare(w)
	print("COHORT_ADMISSION ",JSON.stringify({"hunter":C.eligible(w,a),"prey":C.eligible(w,b),"hunter_diet":w.Profiles.get_profile(a).diet,"prey_diet":w.Profiles.get_profile(b).diet}))
	ck(C.eligible(w,a) and C.eligible(w,b),"predator and prey enter actual habitat cohort")
	if not w.remote_cohort_state.members.has(ai):quit(1);return
	var g:Dictionary=w.remote_cohort_state.groups[w.remote_cohort_state.members[ai]];var h:Dictionary=w.remote_cohort_state.habitats[g.habitat]
	var energy:float=a.energy;var hp:float=w.Vitals.percent(b)
	var result:=C.encounter(w,a,h,w.remote_cohort_state)
	ck(result and w.remote_cohort_encounters==1,"statistical encounter reaches real decision")
	ck(a.energy<energy and w.Vitals.percent(b)<hp,"actual attack costs stamina and injures prey")
	ck(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"actual carcass mass or failure conserved")
	var count:=w.remote_cohort_encounters
	C.encounter(w,a,h,w.remote_cohort_state)
	ck(w.remote_cohort_encounters==count,"same hunter cannot repeat paid encounter during cooldown")
	var mate_stands:=find_stands(w)
	if mate_stands.is_empty():quit(2);return
	# Select a genuinely supported plant-feeder in this habitat. No food
	# injection, population-cap override or conception RNG override.
	var mate_species:=""
	for species in ["PARAS","VENONAT","PIKACHU","PONYTA"]:
		var report:Dictionary=w.RegionalGeneration.capacity_report(w,species,mate_stands[0])
		print("PAIR_CAPACITY ",species," ",JSON.stringify(report))
		if report.room and float(report.food)>float(report.food_need)*1.5:mate_species=species;break
	if mate_species=="":quit(2);return
	var ma:=w.spawn(mate_species,mate_stands[0],"MALE",false,[],true)
	var fe:=w.spawn(mate_species,mate_stands[1],"FEMALE",false,[],true)
	if ma=="" or fe=="":quit(2);return
	for uid in [ma,fe]:
		var p:Dictionary=w.animals[uid];w.Reproduction.initialize_founder(p);p.hunger=10.0;p.thirst=5.0;p.energy=95.0;p.activity="rest";p.sleep_pressure=0.0
	w.minute=780;w.remote_cohort_state=C.prepare(w)
	C.reproduction(w,w.remote_cohort_state)
	var planned:Dictionary={}
	for p in w.animals.values():
		if not p.courtship.is_empty():planned[p.uid]=p.courtship.partner
	var birth_before:int=w.totals.births
	ck(w.remote_cohort_pairings>0 and w.animals[ma].courtship.get("partner","")==fe and w.animals[fe].courtship.get("partner","")==ma,"cohort demographic selection uses native mutual venue admission")
	var pair_events:Array=[]
	w.ecology_receipt.connect(func(e):
		if e.uid in [ma,fe]:pair_events.append(e.duplicate(true)))
	print("PAIR_START ",JSON.stringify([w.animals[ma].courtship,w.animals[fe].courtship,w.animals[ma].cell,w.animals[fe].cell]))
	var base:=S.clock(w);var goal:=base+2880
	for i in range(32):
		if S.advance_remote_toward(w,goal,0,2):break
	ck(S.clock(w)==goal,"real courtship interval proceeds through production scheduler")
	var attempt:bool=pair_events.any(func(e):return e.kind=="breeding_attempt")
	print("PAIR_DIAGNOSTIC ",JSON.stringify({"events":pair_events,"end_reasons":w.totals.get("courtship_end_reasons",{}),"a":w.animals[ma].courtship,"b":w.animals[fe].courtship,"a_cell":w.animals[ma].cell,"b_cell":w.animals[fe].cell,"a_activity":w.animals[ma].activity,"b_activity":w.animals[fe].activity,"a_hunger":w.animals[ma].hunger,"b_hunger":w.animals[fe].hunger,"a_hp":w.animals[ma].hp,"b_hp":w.animals[fe].hp}))
	var eggs:Array=w.animals.values().filter(func(p):return p.is_egg and ma in p.parents and fe in p.parents)
	ck(attempt,"actual pair reaches native probabilistic conception")
	var cohort_eggs:Array=w.animals.values().filter(func(p):return p.is_egg and p.parents.size()==2 and planned.get(p.parents[0],"")==p.parents[1])
	ck(not cohort_eggs.is_empty() and int(w.totals.births)>birth_before and cohort_eggs.all(func(p):return p.age>=0 and w.animals.has(p.parents[0]) and w.animals.has(p.parents[1])),"actual cohort pairings produce native eggs with real parents")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native validator accepts statistical encounter and reproduction state")
	print("COHORT_DOMAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"encounters":w.remote_cohort_encounters,"kills":w.remote_cohort_kills,"pairings":w.remote_cohort_pairings,"eggs":eggs.size(),"cohort_eggs":cohort_eggs.size(),"attempt":attempt}))
	quit(0 if failures.is_empty() else 1)
