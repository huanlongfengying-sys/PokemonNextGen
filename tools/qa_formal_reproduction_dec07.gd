extends "res://tools/qa_formal_wild_end.gd"
const R=preload("res://runtime/ecology/ecology_reproduction.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func parent(w,species:String,p:Vector2i,gender:String)->Dictionary:
	var id:String=w.spawn(species,p,gender,false,[],true)
	if id=="":return {}
	var a:Dictionary=w.animals[id]
	a.age=1440*20;a.stage_age=a.age;a.energy=98.0;a.hunger=2.0;a.thirst=2.0;a.sleep_pressure=0.0;a.stress=0.0;a.activity="rest";a.nectar_eaten=1000
	a.birth_aptitude={"learning":80,"energy":75,"reaction":65,"fertility":80}
	return a
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var families:Dictionary={}
	for a in w.animals.values():
		var f:String=w.PopulationLimit.family(w,a);families[f]=int(families.get(f,0))+1
	check(families.values().all(func(n):return n==2),"two initial founders only")
	check(w.PopulationLimit.room(w,"CATERPIE"),"existing two founders do not prevent birth")
	check(R.policy({"species_id":"CATERPIE"})[0]>=6 and R.policy({"species_id":"DRATINI"})[1]<=2,"fast prey vs rare clutch")
	check(R.policy({"species_id":"MEWTWO"})[5]==0,"undiscovered egg group blocked")
	var q:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind!="grass" or r.stock<=0:continue
		var at:Vector2i=w.pos(r.cell)
		if w.distance(at,game.cell)>40 or w.distance(at,game.cell)<5:continue
		if [at,at+Vector2i.RIGHT,at+Vector2i.DOWN,at+Vector2i.ONE].all(func(t):return w.walkable(t) and w.SpatialMotion.player_clear(w,t,t)):q=at;break
	check(q.x>=0,"actual birth habitat")
	if q.x<0:result();return
	var a:=parent(w,"BUTTERFREE",q,"FEMALE")
	var b:=parent(w,"BUTTERFREE",q+Vector2i.RIGHT,"MALE")
	check(not a.is_empty() and not b.is_empty(),"actual mature compatible parents")
	if a.is_empty() or b.is_empty():result();return
	# Explicit isolated fixture, not a naturally occurring relationship.
	a.relationships[b.uid]={"affinity":100,"trust":100,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var base:=R.probability(a,b)
	b.family_guardian=a.uid
	check(R.kinship(a,b)==0.0 and R.probability(a,b)==base,"adoption does not alter genetic fitness")
	# Evaluate pedigree probability on a detached copy, without inventing
	# parents in the authoritative world.
	var kin:=b.duplicate(true);kin.parents=[a.uid]
	check(R.kinship(a,kin)==0.25 and R.probability(a,kin)>0 and R.probability(a,kin)<base,"pedigree risk is biological, not a categorical ban")
	check(w.Courtship.ready(w,a) and w.Courtship.ready(w,b),"mature and nourished parents eligible")
	var egg_move:=""
	for move in w.individual.species({"species_id":"CATERPIE"}).get("egg_moves",[]):
		if w.individual.catalog.has_record("moves",move):egg_move=move;break
	check(egg_move!="","native egg move available")
	if egg_move!="":w.individual.unit(a).learn_move(egg_move,0)
	# Retry only after genuine attempt cooldown, recording failures too.
	var eggs:Array=[]
	for tries in range(6):
		if not w.Courtship.kanto_plan(w,a,b):break
		for step in range(24):
			w.minute+=5;w.Courtship.kanto_tick(w)
			for body in [a,b]:
				for j in range(600):
					if body.has("rt_walk"):w.Motor.advance_walk(w,body)
					elif body.has("rt_space"):w.Motor.advance_space(w,body)
					else:break
			if a.courtship.is_empty():break
		eggs=w.animals.values().filter(func(x):return x.is_egg and a.uid in x.parents and b.uid in x.parents)
		if not eggs.is_empty():break
		w.minute+=360
		a.hunger=2.0;b.hunger=2.0;a.energy=98.0;b.energy=98.0
	print("CLUTCH_DIAG ",JSON.stringify({"capacity":w.RegionalGeneration.capacity_report(w,"CATERPIE"),"eggs":eggs.size(),"events":w.recent_events("breeding_attempt"),"laid":w.recent_events("clutch_laid")}))
	check(eggs.size()>=6 and eggs.size()<=12,"real courtship produces fast prey clutch")
	if eggs.is_empty():result();return
	check(eggs.all(func(e):return e.incubation_minutes==720 and e.moves.is_empty() and e.birth_aptitude.size()==4 and e.ev.values().all(func(v):return v==0) and not e.has("skill_research")),"birth genetics without acquired training")
	check(eggs.all(func(e):return w.individual.valid_aptitude(e)),"valid heritable talents")
	check(eggs.any(func(e):return egg_move in e.get("inherited_moves",[])),"native inherited move latent in egg")
	check(not w.Courtship.ready(w,a),"species-specific post-clutch cooldown")
	var c=S.restore_native("3,3",JSON.parse_string(JSON.stringify(w.snapshot())))
	check(c!=null,"clutch and aptitude snapshot restore")
	var child:Dictionary=eggs[0]
	# No hatch before 720 minutes. Tick only the egg in this controlled
	# fixture; this is not a multi-day natural ecology acceptance.
	for i in range(143):
		w.minute+=5;w.tick_animal(child)
	check(child.is_egg and child.stage_age==715,"not hatched at 715 minutes")
	w.minute+=5;w.tick_animal(child)
	check(not child.is_egg and child.moves.any(func(m):return m.id==egg_move),"actual hatch at 720 with legal egg move")
	check(not child.is_egg and not w.Courtship.ready(w,child),"newly hatched larva cannot breed")
	check(child.ev.values().all(func(v):return v==0),"no inherited earned EV")
	check(S.restore_native("3,3",JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"hatched individual snapshot restore")
	var pika_a:Dictionary={"species_id":"PIKACHU","gender":"FEMALE","is_egg":false}
	var pika_b:Dictionary={"species_id":"PIKACHU","gender":"MALE","is_egg":false}
	check(w.KantoRules.offspring_supported(w.kanto_catalog,pika_a,pika_b)=="PIKACHU","in-scope Pikachu fallback, no unavailable Pichu")
	# Sparse native regional fixture, without fabricated food or
	# population admission bypass. The main map honestly refuses this
	# seed diet while its real food budget is insufficient.
	var rw=S.model("4,3")
	rw.setup(int(S.Atlas.tile("4,3").seed))
	rw.next_uid=S.Atlas.initial_uid("4,3")
	var rq:=Vector2i(-1,-1)
	for res in rw.resources.values():
		if res.kind!="seed" or res.stock<=0:continue
		var at:Vector2i=rw.pos(res.cell)
		if [at,at+Vector2i.RIGHT,at+Vector2i.DOWN].all(func(t):return rw.walkable(t)):rq=at;break
	check(rq.x>=0,"sparse real regional habitat")
	if rq.x<0:result();return
	var ra:=parent(rw,"EEVEE",rq,"FEMALE")
	var rb:=parent(rw,"EEVEE",rq+Vector2i.RIGHT,"MALE")
	check(not ra.is_empty() and not rb.is_empty(),"real rare pair")
	if ra.is_empty() or rb.is_empty():result();return
	for x in [ra,rb]:x.birth_aptitude.fertility=20
	ra.relationships[rb.uid]={"affinity":100,"trust":100,"contact_minutes":300,"last_contact":rw.minute};rb.relationships[ra.uid]=ra.relationships[rb.uid].duplicate(true)
	check(rw.RegionalGeneration.capacity_report(rw,"EEVEE").room,"rare clutch has actual sufficient regional food")
	var failures_seen:=0
	var rare:Array=[]
	for tries in range(12):
		if not rw.Courtship.kanto_plan(rw,ra,rb):break
		var attempts_before:int=rw.recent_events("breeding_attempt").size()
		for step in range(24):
			rw.minute+=5;rw.Courtship.kanto_tick(rw)
			for body in [ra,rb]:
				for j in range(600):
					if body.has("rt_walk"):rw.Motor.advance_walk(rw,body)
					elif body.has("rt_space"):rw.Motor.advance_space(rw,body)
					else:break
			if ra.courtship.is_empty():break
		rare=rw.animals.values().filter(func(x):return x.is_egg and ra.uid in x.parents and rb.uid in x.parents)
		var attempts:Array=rw.recent_events("breeding_attempt")
		if attempts.size()>attempts_before and not attempts.back().data.success:
			failures_seen+=1
			check(rare.is_empty() and not rw.Courtship.ready(rw,ra),"failed real courtship yields no egg and starts retry")
		if not rare.is_empty():break
		rw.minute+=360;ra.hunger=2.0;rb.hunger=2.0;ra.energy=98.0;rb.energy=98.0
	print("RARE_DIAG ",JSON.stringify({"capacity":rw.RegionalGeneration.capacity_report(rw,"EEVEE"),"eggs":rare.size(),"failed_attempts":failures_seen,"attempts":rw.recent_events("breeding_attempt")}))
	check(failures_seen>0,"real probabilistic failure witnessed")
	check(rare.size()>=1 and rare.size()<=2 and rare.all(func(e):return e.incubation_minutes==5760),"rare family real clutch 1-2, four-day incubation")
	var restored=S.model("4,3")
	check(restored.restore(JSON.parse_string(JSON.stringify(rw.snapshot()))),"rare clutch and failure history restore")
	print("REPRODUCTION_QA ",count-failed,"/",count," clutch=",eggs.size()," genes=",child.birth_aptitude," iv=",child.iv," moves=",child.moves)
	root.remove_child(game);game.free();result()
