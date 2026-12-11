extends "res://tools/qa_ecology_scope1_profiles.gd"
const Recovery=preload("res://runtime/ecology/ecology_skill_recovery.gd")
func clone(w:Model)->Model:
	var copy:=fresh()
	return copy if copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func actor(w:Model,id:String,p:Vector2i)->Dictionary:
	var gender:="MALE"
	for g in ["MALE","FEMALE","GENDERLESS"]:
		if w.KantoRules.gender_valid(w.individual.catalog.get_record("species",id),g): gender=g; break
	var uid:=w.spawn(id,p,gender,false,[],true)
	if uid=="": return {}
	var a:Dictionary=w.animals[uid]
	a.moves=[]; a.size_value=0.5; a.energy=98.0; a.hunger=5.0; a.thirst=5.0; a.activity="rest"; a.stress=0.0; a.sleep_pressure=0.0; a.entertainment=25.0; a.social=25.0; a.nature="JOLLY"
	return a
func actors(w:Model,id:String)->Array:
	w.minute=1260 if id=="RATTATA" else 420
	var p:=point(w)
	var a:=actor(w,id,p); var b:=actor(w,id,p+Vector2i.RIGHT)
	if a.is_empty() or b.is_empty(): return []
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	return [a,b]
func actual(id:String,recipe:Dictionary,expected:Array)->void:
	var w:=fresh(); var pair0:=actors(w,id)
	check(pair0.size()==2,id+" actual actors")
	if pair0.size()!=2: return
	var a:Dictionary=pair0[0]; var b:Dictionary=pair0[1]
	var p:=P.compile(recipe)
	check(not p.is_empty() and P.configure(w,a,recipe,"grammar"),id+" accepts base-free recipe")
	var seed:Dictionary=Cap.candidates(b)[0]
	if seed.base==Cap.ID: seed.vm=[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]
	check(P.configure(w,b,Cap.invention(seed),"grammar"),id+" no-move opposing actor")
	var s:=start(w,a,b)
	check(not s.is_empty(),id+" actual accepted spar")
	if s.is_empty(): return
	var found:Dictionary={}; var copy:Model=null; var attempted:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not attempted and releases(w).any(func(e):return e.uid==a.uid):
			attempted=true; copy=clone(w)
		for e in results(w):
			if e.uid!=a.uid or e.data.move!=p.base: continue
			if expected.all(func(k):return e.data.rt.has(k)) and e.data.rt.get("reason")=="contact": found=e.data; break
		if not found.is_empty() or not w.duels.has(s.id): break
	check(not found.is_empty(),id+" actual contact with "+str(expected))
	if not found.is_empty():
		check(Stamina.valid_cost(found,p.base) and a.moves.is_empty() and b.moves.is_empty(),id+" actual paid effect with both move slots empty")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,id+" exact replay and result reload")
	else: print("RESULTS ",results(w))
func selfcare(id:String)->void:
	var w:=fresh(); w.minute=720 if id=="EXEGGCUTE" else 15
	var a:Dictionary={}
	if id in ["METAPOD","KAKUNA"]:
		for r in w.resources.values():
			if r.kind!="tree": continue
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var p:Vector2i=w.pos(r.cell)+d
				if not w.walkable(p): continue
				a=actor(w,id,p)
				if not a.is_empty() and w.attach(a,r.id): break
				if not a.is_empty(): w.animals.erase(a.uid)
				a={}
			if not a.is_empty(): break
		if not a.is_empty(): a.reserve=80.0
	elif id=="STARYU":
		for p in w.water_cells.values():
			a=actor(w,id,w.pos(p))
			if not a.is_empty(): break
	else: a=actor(w,id,point(w))
	check(not a.is_empty(),id+" actual self-maintenance actor")
	if a.is_empty(): return
	var seed:Dictionary={}
	for p in Cap.candidates(a):
		if p.base==Cap.HEAL: seed=p; break
	check(not seed.is_empty() and P.configure(w,a,Cap.invention(seed),"grammar"),id+" invent recovery without a learned move")
	Vitals.harm(w,a,45.0)
	var before:float=a.hp+a.hp_residual
	var energy:int=Stamina.state(a).value
	w.tick_animal(a)
	var receipts:Array=w.events.filter(func(e):return e.kind=="skill_selfcare" and e.uid==a.uid)
	check(receipts.size()==1 and a.hp+a.hp_residual>before and Stamina.state(a).value<energy and a.moves.is_empty(),id+" real scheduled self-healing with SP charge")
	if id in ["METAPOD","KAKUNA"]:
		check(a.reserve<74.0 and a.attached!="",id+" reserve consumed without locomotion")
	check(clone(w)!=null,id+" selfcare history restores")
func automatic()->void:
	var w:=fresh(); var pair0:=actors(w,"RATTATA")
	if pair0.size()!=2: check(false,"automatic actors"); return
	var a:Dictionary=pair0[0]; var b:Dictionary=pair0[1]
	var s:=start(w,a,b)
	check(not s.is_empty() and a.has("skill_research") and b.has("skill_research"),"ordinary accepted invitation bootstraps both empty-slot actors")
	if s.is_empty(): return
	for i in range(300):
		if not w.duels.has(s.id): break
		w.advance_realtime(Motor.DT)
	check(not releases(w).is_empty() and a.moves.is_empty() and b.moves.is_empty(),"normal autonomous trial releases without native move slots")
	check(clone(w)!=null,"ordinary automatic trial restores")
func run()->void:
	automatic()
	actual("CATERPIE",{"carrier":"net","mix":{"BUG":100},"payload":[{"kind":"damage","share":40},{"kind":"bind","technique":"CAPABILITY_BIND_FIBER","share":20},{"kind":"guard","technique":"CAPABILITY_GUARD","share":20},{"kind":"fortify","technique":"CAPABILITY_BOOST","share":20}]},["payload_bind","payload_guard","payload_fortify"])
	actual("CHARMANDER",{"carrier":"line","mix":{"FIRE":100},"payload":[{"kind":"damage","share":50},{"kind":"status","technique":"CAPABILITY_BURN","share":50}]},["payload_status"])
	actual("RATTATA",{"carrier":"part_contact","part":"mouth","mix":{"NORMAL":100}},[])
	for id in ["METAPOD","KAKUNA","EXEGGCUTE","STARYU"]: selfcare(id)
	print("SCOPE1_NATIVE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
