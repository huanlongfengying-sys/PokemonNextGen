extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
	checks+=1;print("BALANCE_PASS " if ok else "BALANCE_FAIL ",label)
	if not ok:failures.append(label)
	return ok
func run():
	var id:="8,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	var sex:Dictionary={}
	for a in w.animals.values():
		if a.species_id=="CLEFAIRY":sex[a.gender]=true
	ck(sex.has("FEMALE") and sex.has("MALE"),"existing regional founder plan selects legal female and male")
	var patch:Dictionary={}
	for r in w.resources.values():
		if r.kind=="grass" and r.stock>=10 and w.walkable(w.pos(r.cell)) and not w.ground_blockers("").has(w.key(w.pos(r.cell))) and w.SpatialMotion.player_clear(w,w.pos(r.cell),w.pos(r.cell)):
			patch=r;break
	if not ck(not patch.is_empty(),"real stocked grass"):quit(1);return
	var uid:=w.spawn("DIGLETT",w.pos(patch.cell),"MALE",false,[],true)
	if not ck(uid!="","real surface diglett"):quit(1);return
	var a:Dictionary=w.animals[uid];a.hunger=65.0;a.energy=90.0;a.activity="rest"
	var s:Dictionary=w.snapshot();var before:int=patch.stock;var h:float=a.hunger
	ck(w.Entities.work(w,a,patch,"graze") and a.hunger<h and patch.stock<before,"native alternate plant intake spends real stock")
	var ledger:=C.Ledger.new(s,id);var b:Dictionary=s.animals[uid];var r:Dictionary=s.resources[patch.id]
	var old:=int(r.stock)
	ck(C.eat(s,b,{},C.index(s),ledger,patch.id) and r.stock<old and b.hunger<h,"archive alternate plant intake spends identical owner")
	ck(old-int(r.stock)==before-int(patch.stock) and absf(float(b.hunger)-float(a.hunger))<1.0,"near and far same food amount and nutrition")
	ck(C.Profiles.grass_nutrition({"species_id":"AERODACTYL"})==0.0 and C.Profiles.grass_nutrition({"species_id":"DIGLETT"})>0.0,"fallback is physiology restricted")
	# Existing soil transfer: exact total before and after subtract daily plant upkeep.
	var soil:Dictionary=w.Entities.soil_at(w,w.pos(patch.cell));var neighbor:=w.pos(patch.cell)+Vector2i.RIGHT
	var donor:Dictionary=w.Entities.soil_at(w,neighbor)
	if donor.is_empty():neighbor=w.pos(patch.cell)+Vector2i.LEFT;donor=w.Entities.soil_at(w,neighbor)
	if not donor.is_empty():
		soil.fertility=14;donor.fertility=50;soil.moisture=60;donor.moisture=60
		var old_transfer:int=w.totals.get("root_soil_transfer",0);var old_donor:int=donor.fertility
		w.minute=1440;w.Entities.plant_hourly_one(w,patch)
		ck(w.totals.get("root_soil_transfer",0)>old_transfer and soil.fertility>14 and donor.fertility<=old_donor,"roots use finite existing neighbor nutrients")
	# A genuine adjacent-sector pair. Reserve exactly 10 minutes each,
	# then a separate 10 minutes; no RNG override or egg injection.
	id="8,5";w=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	var chosen:="";var stands:Array=[]
	for sp in ["DIGLETT","CLEFAIRY","PIKACHU","EEVEE","PARAS","VENONAT","BULBASAUR","TANGELA","BUTTERFREE"]:
		var child:String=w.KantoRules.offspring_supported(w.kanto_catalog,{"species_id":sp,"gender":"FEMALE","is_egg":false},{"species_id":sp,"gender":"MALE","is_egg":false})
		if child=="":continue
		var capacity:Dictionary=w.RegionalGeneration.capacity_report(w,child)
		print("PAIR_CAPACITY ",sp," ",capacity.room," food=",capacity.sustainable_food," need=",capacity.food_need)
		if not capacity.room:continue
		var blocked:Dictionary=w.ground_blockers("")
		for venue in w.resources.values():
			if venue.kind not in ["grass","shrub","seed"] or venue.stock<=0:continue
			var q:Vector2i=w.pos(venue.cell);var options:Array=[]
			for dy in range(-5,6):
				for dx in range(-5,6):
					var x:=q+Vector2i(dx,dy)
					if absi(dx)+absi(dy)>5 or not w.walkable(x) or blocked.has(w.key(x)) or not w.SpatialMotion.player_clear(w,x,x):continue
					options.append(x)
			for x in options:
				for y in options:
					if C.sector(x)==C.sector(y) or w.distance(x,y)>8:continue
					var ar:=C.Reach.distances(w,x,12,{});var br:=C.Reach.distances(w,y,12,{})
					var common:Array=w.Courtship.kanto_sites(w,venue).filter(func(t):return ar.has(t) and br.has(t))
					if common.size()<2:continue
					chosen=sp;stands=[x,y];break
				if not stands.is_empty():break
			if not stands.is_empty():break
		if not stands.is_empty():break
	if not ck(not stands.is_empty(),"legal real food venue straddles sector partition"):quit(1);return
	var f:=w.spawn(chosen,stands[0],"FEMALE",false,[],true);var m:=w.spawn(chosen,stands[1],"MALE",false,[],true)
	if not ck(f!="" and m!="","native compatible founders across partition"):quit(1);return
	for actor in [w.animals[f],w.animals[m]]:
		actor.age=28800;actor.stage_age=28800;actor.energy=95.0;actor.hunger=2.0;actor.thirst=2.0;actor.sleep_pressure=0.0;actor.nectar_eaten=1000;actor.leaf_eaten=1000;actor.seed_eaten=1000;actor.activity="rest"
	w.animals[f].relationships[m]={"affinity":100,"trust":100,"contact_minutes":300,"last_contact":w.minute};w.animals[m].relationships[f]=w.animals[f].relationships[m].duplicate(true)
	s=w.snapshot();ledger=C.Ledger.new(s,id);var idx:=C.index(s);var budgets:Dictionary={f:10,m:10}
	var born:=C.breed(s,ledger,id,idx,20,budgets)
	var first:Dictionary=s.animals[f].get("cohort_pair",{})
	ck(born==0 and first.get("progress",0)==10 and first.get("partner","")==m and budgets[f]==0 and budgets[m]==0,"first paid ten-minute partial courtship crosses group boundary")
	if first.is_empty():print("PAIR_DIAG ",JSON.stringify({"chosen":chosen,"stands":stands,"ready":[w.Courtship.ready(ledger,s.animals[f]),w.Courtship.ready(ledger,s.animals[m])],"capacity":w.RegionalGeneration.capacity_report(ledger,chosen)}))
	s.rng_state=str(ledger.rng.state)
	var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(s)))
	ck(restored!=null,"partial encounter survives canonical native restore")
	if restored!=null:ck(restored.animals[f].get("cohort_pair",{}).get("progress",0)==10,"saved progress is not discarded or credited twice")
	var bad:Dictionary=s.duplicate(true);bad.animals[f].cohort_pair={"partner":m,"venue":"fake","progress":99,"last":s.minute}
	ck(S.restore_native(id,bad)==null,"forged reproductive labor rejected")
	s.minute+=20;ledger=C.Ledger.new(s,id);budgets={f:10,m:10};idx=C.index(s)
	born=C.breed(s,ledger,id,idx,20,budgets);s.rng_state=str(ledger.rng.state)
	var attempt:bool=s.events.any(func(e):return e.kind=="breeding_attempt" and e.uid in [f,m] and e.data.partner in [f,m])
	ck(attempt and not s.animals[f].has("cohort_pair") and not s.animals[m].has("cohort_pair") and budgets[f]==0 and budgets[m]==0,"second real ten minutes reaches original conception probability")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"completed encounter native restore")
	print("BALANCE_RULES_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"species":chosen,"births":born}))
	quit(0 if failures.is_empty() else 1)
