extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const R=preload("res://runtime/ecology/ecology_rodents.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
func move_to(w,a:Dictionary,p:Vector2i)->bool:
	for i in range(100):
		if C.pos(a.underground.cell)==p and not a.underground.has("motion"): return true
		C.request_move(w,a,p)
		for f in range(120): C.advance(w,a)
	return false
func _initialize()->void:
	var w:=W.new(); w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
	w.setup(20261204)
	var c:Dictionary=w.caves["burrow:0001"]
	var female:Dictionary={}; var male:Dictionary={}
	for a in w.animals.values():
		if a.species_id!="RATTATA": continue
		if a.gender=="FEMALE": female=a
		else: male=a
	check(not female.is_empty() and not male.is_empty(),"actual native male and female")
	if female.is_empty() or male.is_empty(): quit(1); return
	# Controlled adult starting conditions, never manufacture a birth/feeding receipt.
	w.minute=1440
	for a in [female,male]:
		a.age=1440; a.stage_age=1440; a.hunger=0.0; a.thirst=0.0; a.energy=100.0; a.stress=0.0; a.social=0.0; a.cleanliness=100.0
		for k in a.contest: a.contest[k]=200
		a.cell=c.portals[0].surface.duplicate()
		check(C.enter(w,a,c.id,0),"parent enters actual mouth")
		check(move_to(w,a,Vector2i(11,7) if a.uid==female.uid else Vector2i(12,7)),"parent traverses nursery route")
	c.owner=female.uid
	for i in range(4):
		w.minute+=5
		R.mate_tick(w,female,c)
	var egg:Dictionary={}
	for a in w.animals.values():
		if a.is_egg and a.parents.has(female.uid) and a.parents.has(male.uid): egg=a; break
	check(not egg.is_empty(),"actual mutual courtship produces inherited Rattata egg")
	if egg.is_empty(): quit(1); return
	check(egg.species_id=="RATTATA" and egg.underground.cave==c.id and C.tile(c,C.pos(egg.underground.cell)).room=="nursery","egg in physical nursery, both parent UIDs retained")
	check(not R.mate_tick(w,female,c),"breeding cooldown prevents duplicate egg")
	# Advance the egg's own real biological hatch routine for its required age.
	for i in range(int(w.RULES.egg_minutes)/5):
		w.minute+=5; egg.age+=5; egg.stage_age+=5; C.tick_actor(w,egg)
	check(not egg.is_egg and R.dependent(egg),"egg hatches in place and needs parental care")
	# Actual source transfer: walk to an exit, collect at real seed source, return.
	var start:=C.pos(c.portals[0].inside)
	check(move_to(w,female,start) and C.leave(w,female,0),"mother exits along floor graph")
	var source:Dictionary={}
	for r in w.resources.values():
		if r.kind=="seed" and r.stock>=3: source=r; break
	check(not source.is_empty(),"actual seed source")
	if source.is_empty(): quit(1); return
	var site:Vector2i=w.resource_cells(female,source,false)[0]
	female.cell=w.xy(site) # isolated starting pose at resource; no artificial supply
	var before:int=source.stock; egg.hunger=60.0
	check(C.collect_supply(w,female,{"id":source.id,"goal":site},egg.uid) and source.stock==before-3,"three real seed units removed from source for child")
	female.cell=c.portals[0].surface.duplicate()
	check(C.enter(w,female,c.id,0),"carrier returns through actual mouth")
	var prior:float=egg.hunger
	for i in range(100):
		if not female.has("cave_food"): break
		R.deliver(w,female,egg,c)
	check(not female.has("cave_food") and egg.hunger<prior and egg.rodent_feeds==1,"actual adjacent feed consumes carried food once")
	check(not R.deliver(w,female,egg,c) and egg.rodent_feeds==1,"no repeated feeding after pack consumed")
	var restored:=W.new(); restored.caves_enabled=true; restored.rodent_family_enabled=true; restored.bird_family_enabled=true
	check(restored.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"family/egg/food ledger full save restores")
	print("RODENT_FAMILY_QA ",checks," failed=",failures)
	quit(1 if failures else 0)
