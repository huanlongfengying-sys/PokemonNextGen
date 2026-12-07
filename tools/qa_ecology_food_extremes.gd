extends "res://tools/qa_ecology_unified_motion.gd"
func water_case(species:String,q:float)->void:
	var w:=fixture(); var a:Dictionary={}; var site:Dictionary={}
	var probe:Dictionary={"uid":"probe","species_id":species,"is_egg":false,"size_value":q,"attached":""}
	for p in w.resource_cells(probe,w.resources["water:pond"],true):
		var candidate:=Motor.Contact.water_site(w,probe,p,w.water_cells)
		if candidate.is_empty() or not Space.landing_clear(w,probe,p) or not Motor.clear(w,probe,Vector2(p)*32,candidate.stand): continue
		a=add(w,species,p)
		if a.is_empty(): continue
		a.size_value=q; site=candidate; break
	var label:="%s %.1f water"%[species,q]
	check(not a.is_empty(),label+" reachable contact")
	if a.is_empty(): return
	a.thirst=75
	var stock:int=w.resources["water:pond"].stock
	w.drink(a)
	check(w.resources["water:pond"].stock==stock or (Motor.point(a).distance_to(site.stand)<0.01 and a.thirst<75),label+" no pre-contact debit")
	for i in range(20):
		if w.resources["water:pond"].stock<stock: break
		if a.has("rt_space"):
			check(clone(w)!=null,label+" moving snapshot")
			finish(w,a)
		elif a.has("rt_walk"):
			for j in range(500):
				Motor.advance_walk(w,a)
				if not a.has("rt_walk"): break
		w.minute+=5; w.drink(a)
	check(w.resources["water:pond"].stock<stock and a.thirst<75 and Motor.point(a).distance_to(site.stand)<0.02,label+" exact stock debit and position")
func run()->void:
	for species in ["BUTTERFREE","PIDGEY","PIDGEOTTO","PIDGEOT"]:
		for q in [0.0,0.5,1.0]:
			food_case(species,"flower" if species=="BUTTERFREE" else "seed",q)
			water_case(species,q)
	print("FOOD_EXTREMES_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
