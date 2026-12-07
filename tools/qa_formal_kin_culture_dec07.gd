extends "res://tools/qa_ecology_culture_dec07.gd"
func rodent(w,p:Vector2i,gender:String)->Dictionary:
	var uid:String=w.spawn("RATTATA",p,gender,false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	w.individual.update_level(a,20)
	a.size_value=0.0;a.nature="JOLLY";a.age=4320;a.stage_age=4320;a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0;a.entertainment=0.0;a.social=25.0;a.stress=0.0;a.sleep_pressure=0.0
	var u=w.individual.unit(a);u.learn_move("TACKLE",0)
	return a
func demonstrate(w,a:Dictionary,b:Dictionary,at:Vector2i,p:Dictionary,rounds:int)->bool:
	var hits:=0
	for i in range(rounds):
		ready_pair(w,a,b,at)
		if a.skill_research.hits>=P.MASTERY_HITS:P.equip(w,a,true)
		var sid:=begin(w,a,b)
		if sid=="":print("KIN_GATE ",a.activity," ",b.activity," ",Combat.eligible(w,a,true)," ",Combat.eligible(w,b,true));return false
		for j in range(1600):
			w.advance_realtime(w.Motor.DT)
			if w.recent_events("battle_action").any(func(e):return e.uid==a.uid and e.data.session==sid and P.same_recipe(e.data.get("program",{}),p) and P.demonstrated_damage(e.data,b.uid)):
				hits+=1;break
			if not w.duels.has(sid):break
		if w.duels.has(sid):Combat.finish(w,sid,"interrupted")
	ready_pair(w,a,b,at)
	return hits==rounds
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var at:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind!="seed" or r.stock<10:continue
		var q:Vector2i=w.pos(r.cell)
		if w.distance(q,game.cell)<3 or w.distance(q,game.cell)>25:continue
		if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.ONE].all(func(t):return w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.region_id(t)==w.region_id(q)):at=q;break
	check(at.x>=0,"actual formal seed terrain")
	if at.x<0:result();return
	var a:=rodent(w,at,"FEMALE");var b:=rodent(w,at+Vector2i.RIGHT,"MALE")
	check(not a.is_empty() and not b.is_empty(),"real compatible parents")
	if a.is_empty() or b.is_empty():result();return
	var p:=P.compile({"base":P.Capability.part_id("claw"),"carrier":"part_contact","mix":{"NORMAL":100},"formation":{"compression":100,"spin":100}})
	check(not p.is_empty() and P.configure(w,a,p),"parent legal free-form technique")
	if not a.has("skill_research"):result();return
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(demonstrate(w,a,b,at,p,3) and a.skill_research.hits>=3 and P.equip(w,a,true),"parent earns mastery by three actual paid demonstrations")
	if not a.skill_research.equipped:result();return
	var group:String=w.Tribes.create(w,a,b)
	check(group!="","actual parent tribe")
	if group=="":result();return
	check(not w.PopulationLimit.room(w,"RATTATA"),"production single-family density blocks birth")
	# Explicit isolated fixture enables births, not a production policy edit.
	w.totals.population_density_full=true
	a.age=maxi(a.age,4320);b.age=maxi(b.age,4320)
	check(w.Courtship.ready(w,a) and w.Courtship.ready(w,b) and w.Courtship.kanto_plan(w,a,b),"native physical courtship scheduled")
	if a.courtship.is_empty():result();return
	for i in range(24):
		w.minute+=5;w.Courtship.kanto_tick(w)
		for x in [a,b]:
			for j in range(500):
				if not x.has("rt_walk"):break
				w.Motor.advance_walk(w,x)
		if a.courtship.is_empty():break
	var laid:Array=w.recent_events("egg_laid").filter(func(e):return e.data.parents==[a.uid,b.uid])
	check(laid.size()==1,"actual courtship produced one egg")
	if laid.is_empty():
		print("BIRTH_DIAG ",w.RegionalGeneration.capacity_report(w,"RATTATA")," ",w.recent_events("courtship_completed")," ",a.courtship," ",b.courtship);result();return
	var c:Dictionary=w.animals[laid[0].uid]
	check(c.is_egg and c.parents==[a.uid,b.uid] and not c.has("skill_research") and w.Tribes.group_of(w,c.uid)==group,"egg inherits lineage and membership only, no mastery")
	check(clone(w)!=null,"egg snapshot restores")
	for i in range(300):
		w.minute+=5;w.tick_animal(c)
		if not c.is_egg:break
	check(not c.is_egg and not c.has("skill_research") and w.recent_events("hatch").any(func(e):return e.uid==c.uid),"actual hatch after individual incubation ticks")
	if c.is_egg:result();return
	# Isolated training fixture: equal level and resting bodies; no move,
	# experience, research or relationship records are injected for child.
	w.individual.update_level(c,20)
	b.cell=w.xy(at+Vector2i(0,8))
	w.Motor.cancel_navigation(b)
	b.activity="rest"
	ready_pair(w,a,c,at)
	check(P.mentor_rank(w,c,a)==2 and not P.mentor_prospect(w,c,a) and P.mentor_offer(w,c).is_empty(),"biological kin alone grants neither trust nor technique")
	var completed:=0
	for round in range(26):
		ready_pair(w,a,c,at)
		for x in [a,c]:x.entertainment=0.0;x.social=0.0
		var previous:int=w.recent_events("play_completed").size()
		for j in range(8):
			w.minute+=5;w.Social.tick(w,true)
			if w.recent_events("play_completed").size()>previous and a.play_partner=="" and c.play_partner=="":break
		if c.relationships.get(a.uid,{}).get("trust",0)>=45:break
		completed+=1
	ready_pair(w,a,c,at)
	print("KIN_TRUST ",c.relationships.get(a.uid,{})," cycles=",completed)
	check(c.relationships.get(a.uid,{}).get("trust",0)>=45 and P.mentor_prospect(w,c,a),"actual social play earns parent teaching eligibility")
	check(not c.has("skill_research") and P.mentor_offer(w,c).is_empty(),"trust without actual battle demonstrations still cannot transfer")
	if not P.mentor_prospect(w,c,a):result();return
	check(demonstrate(w,a,c,at,p,2),"actual parent-to-child paid training sessions")
	var offer:=P.mentor_offer(w,c)
	check(not offer.is_empty() and offer.mentor==a.uid and offer.sessions.size()>=2,"actual parent offer witnessed twice")
	if offer.is_empty():result();return
	check(P.wants_research(w,c) and P.prepare_autonomous(w,c,a),"child autonomously selects parent technique")
	check(P.same_recipe(c.skill_research.recipe,p) and c.skill_research.hits==0 and not c.skill_research.equipped,"cultural transfer, not genetic mastery")
	check(clone(w)!=null,"parent-child learning and biological lineage restore")
	print("KIN_CULTURE_QA ",count-failed,"/",count)
	root.remove_child(game);game.free();result()
