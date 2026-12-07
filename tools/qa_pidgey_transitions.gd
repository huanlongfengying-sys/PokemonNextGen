extends "res://tools/qa_pidgey_family.gd"
func fixture()->Model:
	var w:=world(); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.minute=480
	for r in w.resources.values(): r.occupants.clear()
	return w
func open_point(w:Model)->Vector2i:
	for y in range(32,42):
		for x in range(6,26):
			var p:=Vector2i(x,y); var ok:=true
			for dx in range(-2,5):
				for dy in range(-2,3):
					if not w.walkable(p+Vector2i(dx,dy)): ok=false
			if ok: return p
	return Vector2i(-1,-1)
func growth()->void:
	var w:=fixture(); var p:=open_point(w)
	var uid:=w.spawn("PIDGEY",p,"FEMALE",false,[],true)
	check(uid!="","isolated actual bird placement")
	if uid=="": return
	var a:Dictionary=w.animals[uid]; a.size_value=0.0; a.age=1440; a.stage_age=1440; a.hunger=5; a.thirst=5; a.energy=98; a.activity="rest"
	var pid:int=a.personal_id; var iv:Dictionary=a.iv.duplicate(true)
	check(w.individual.update_level(a,17) and not Birds.tick(w,a) and a.species_id=="PIDGEY","native level 18 gate does not evolve early")
	check(w.individual.update_level(a,18) and Birds.tick(w,a) and a.species_id=="PIDGEOTTO","actual stage transition at level 18")
	a.activity="rest"; a.stage_age=1440
	check(w.individual.update_level(a,36) and Birds.tick(w,a) and a.species_id=="PIDGEOT","actual stage transition at level 36")
	check(a.uid==uid and a.personal_id==pid and a.iv==iv and clone(w)!=null,"both evolutions retain identity and restore")
func hunt()->void:
	var w:=fixture(); var p:=open_point(w)
	var pred:=w.spawn("PIDGEOT",p,"MALE",false,[],true)
	if pred=="": check(false,"predator placement"); return
	var a:Dictionary=w.animals[pred]; a.size_value=0.0; a.hunger=50; a.thirst=5; a.energy=98; a.activity="rest"
	var interval:int=w.Combat.spacing(a,{"species_id":"CATERPIE","size_value":0.0,"is_egg":false},Vector2i.RIGHT)
	var victim:=w.spawn("CATERPIE",p+Vector2i(interval,0),"FEMALE",false,[],true)
	if victim=="": check(false,"prey placement"); return
	var b:Dictionary=w.animals[victim]; b.size_value=0.0; b.activity="rest"; b.hunger=5; b.thirst=5; b.energy=98
	# Isolated initial condition: choose an actually clear legal interval after
	# the randomly sized founder placement has settled, before simulation.
	for d in w.DIRS:
		var q:=w.pos(a.cell)+d*w.Combat.spacing(a,b,d)
		if w.SpatialMotion.landing_clear(w,b,q): b.cell=w.xy(q); break
	for i in range(4): w.spawn("CATERPIE",p+Vector2i(10+i*2,5),"FEMALE",false,[],true)
	check(Birds.prey_count(w)==5,"real finite prey population permits a hunt")
	print("HUNT_SETUP ",a.cell," ",b.cell," interval=",interval," spacing=",w.Combat.legal_spacing(a,b,w.pos(b.cell)-w.pos(a.cell),true)," grounded=",w.Defense.grounded(a),"/",w.Defense.grounded(b)," moves=",a.moves); var hp:int=b.hp; var started:=Birds.hunt_tick(w,a)
	check(started and a.get("bird_hunt",{}).get("prey")==victim,"hungry bird selects actual nearby larva")
	var progressed:=false
	for i in range(90):
		w.advance_realtime(0.8)
		if w.events.any(func(e):return e.kind=="hunt_contact_started"): progressed=true
		if not a.has("bird_hunt"): break
	print("HUNT_OBSERVED ",JSON.stringify(w.events.filter(func(e):return str(e.kind).begins_with("hunt") or e.kind=="prey_consumed" or e.kind=="hit")))
	check(progressed,"grounded mixed species enter the same contact combat engine")
	check(w.events.any(func(e):return e.kind=="hit" and e.uid==victim and e.data.attacker==pred and e.data.get("rt",{}).get("reason")=="contact") and w.events.any(func(e):return e.kind=="prey_consumed" and e.uid==pred and e.data.prey==victim) and not b.alive and b.hp==0 and Birds.prey_count(w)==4,"real collision knockout and finite prey consumption, protected remainder")
	check(b.hp<=hp and clone(w)!=null,"post-hunt state and receipts restore")
func run()->void:
	growth(); hunt()
	print("PIDGEY_TRANSITIONS_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
