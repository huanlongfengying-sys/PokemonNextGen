extends "res://tools/qa_ecology_unified_motion.gd"
func no_supply()->void:
	var w:=fixture(); w.minute=420
	var a:=add(w,"PIDGEOTTO",Vector2i(54,20))
	for r in w.resources.values():
		if r.kind=="water": r.stock=0
	a.energy=5.0; a.thirst=90.0
	var at:=location(w,a); var old:float=a.thirst; var sp:float=a.energy; var hp:int=a.hp; var consumed:int=w.totals.water_drunk
	check(not w.urgent_ground_supply(a,"water") and location(w,a)==at and a.thirst==old and a.energy==sp and a.hp==hp and w.totals.water_drunk==consumed,"no available water cannot create a drink, movement or free HP/SP")
	w.tick_animal(a)
	check(a.activity=="sleep" and a.energy>sp and a.energy<sp+1.5 and not a.has("rt_walk") and not a.has("rt_space"),"unreachable supply falls back to actual rest, not forbidden takeoff")
func hunger_case()->void:
	var w:=fixture(); w.minute=420
	var a:Dictionary={}; var chosen:Dictionary={}
	for r in w.resources.values():
		if r.kind!="seed": continue
		for g in w.resource_cells({"species_id":"PIDGEOTTO","size_value":0.5,"uid":"probe","attached":"","is_egg":false},r,false):
			if not w.walkable(g): continue
			var site:=Motor.Contact.food_site(w,{"species_id":"PIDGEOTTO","size_value":0.5,"uid":"probe","attached":"","is_egg":false},r,g)
			if site.is_empty(): continue
			var near:Vector2i=g+Vector2i.LEFT
			if not w.walkable(near): continue
			a=add(w,"PIDGEOTTO",near)
			if a.is_empty(): continue
			chosen=r; break
		if not a.is_empty(): break
	check(not a.is_empty(),"exhausted seed eater has real adjacent supply")
	if a.is_empty(): return
	a.hunger=86.0; a.thirst=20.0; a.energy=5.0
	var hp:int=a.hp; var consumed:int=w.totals.get("seed_eaten",0)
	var moved:=false; var grounded:=true; var minimum:=hp; var origin:=location(w,a)
	for i in range(24):
		for sub in range(int(w.realtime_clock_steps()/48)): w.advance_realtime(0.8)
		moved=moved or location(w,a).distance_to(origin)>1
		grounded=grounded and location(w,a).z<=0.001
		minimum=mini(minimum,int(a.hp))
		if int(w.totals.get("seed_eaten",0))>consumed: break
	check(moved and grounded and int(w.totals.get("seed_eaten",0))>consumed and a.hunger<86.0 and minimum==hp,"low-SP bird actually walks and eats seed before HP damage")
	check(clone(w)!=null,"grounded urgent hunger recovery is save-valid")
func run()->void:
	no_supply()
	hunger_case()
	print("SURVIVAL039 ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)