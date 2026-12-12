extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
const Use=preload("res://runtime/pokemon_item_use.gd")
const Items=preload("res://runtime/ecology/ecology_skill_items.gd")
func make(species:String,item:String)->Array:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var p:=point(w);var id:=w.spawn(species,p,"FEMALE",false,[],true)
	var other:=w.spawn(species,p+Vector2i(2,0),"FEMALE",false,[],true)
	if id=="" or other=="":return []
	var a:Dictionary=w.animals[id];var b:Dictionary=w.animals[other]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		if actor.level<20:
			w.individual.add_experience(actor,w.individual.Individual.exp_at(20,str(w.individual.species(actor).growth_rate))-int(actor.exp))
		actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	for t in [420,720,1260]:
		if Combat.Climate.active(w,a,t) and Combat.Climate.active(w,b,t):w.minute=t;break
	a.held_item=item
	var s:=start(w,a,b)
	if s.is_empty():return []
	return [w,a,b,s]
func restore_kanto(w:Model)->Model:
	var other:=Model.new();other.spatial_motion_enabled=true;other.realtime_combat_enabled=true;other.continuous_ground_enabled=true;other.individual.load_kanto()
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func run():
	for row in [["BULBASAUR","BLACKSLUDGE","heal"],["PIKACHU","BLACKSLUDGE","harm"],["PIKACHU","FLAMEORB","BURN"],["PIKACHU","TOXICORB","TOXIC"],["CHARMANDER","FLAMEORB","immune"],["BULBASAUR","TOXICORB","immune"],["PIKACHU","LEFTOVERS","heal"]]:
		var f:=make(row[0],row[1]);check(not f.is_empty(),"real battle "+str(row))
		if f.is_empty():continue
		var w:Model=f[0];var a:Dictionary=f[1];var s:Dictionary=f[3]
		Vitals.harm(w,a,20.0)
		a.status="NONE";a.status_turns=0
		w.minute-=w.minute%15
		var before:float=float(a.hp)+a.hp_residual
		Items.tick(w,a)
		var actual:float=float(a.hp)+a.hp_residual
		var cap:=Vitals.maximum(a)
		var events:=w.recent_events("skill_item_reacted").filter(func(e):return e.uid==a.uid and e.data.item==row[1])
		var statuses:=w.recent_events("skill_item_status").filter(func(e):return e.uid==a.uid and e.data.item==row[1])
		var ok:=false
		match row[2]:
			"heal":ok=events.size()==1 and is_equal_approx(actual,minf(cap,before+maxi(1,floori(cap/16.0)))) and a.held_item==row[1]
			"harm":ok=events.size()==1 and is_equal_approx(actual,maxf(0,before-maxi(1,floori(cap/8.0)))) and a.held_item==row[1]
			"immune":ok=statuses.is_empty() and a.status=="NONE" and actual==before
			_:ok=statuses.size()==1 and a.status==row[2] and a.status_turns==RT.StatusSkill.DURATIONS[row[2]] and a.held_item==row[1]
		check(ok,"exact periodic effect "+str(row))
		check(Items.valid_history(w,w.animals,w.events),"same rule validates receipt "+row[1])
		var copy:=restore_kanto(w)
		check(copy!=null,"native save roundtrip "+str(row))
		if not events.is_empty() or not statuses.is_empty():
			var forged:=w.events.duplicate(true)
			for e in forged:
				if e.uid!=a.uid:continue
				if e.kind=="skill_item_reacted":e.data.amount+=1;break
				if e.kind=="skill_item_status":e.data.turns+=1;break
			check(not Items.valid_history(w,w.animals,forged),"forged periodic receipt rejected "+row[1])
	# Data-only passive and shared recovery parameters.
	var f:=make("PIKACHU","ORANBERRY")
	if not f.is_empty():
		var w:Model=f[0];var a:Dictionary=f[1];var s:Dictionary=f[3]
		var cap:=Vitals.maximum(a)
		check(Items.berry_heal("ORANBERRY",cap)==Use.heal_amount(Use.effect_step("ORANBERRY","heal"),cap) and Items.cures("PECHABERRY","TOXIC") and not Items.cures("PECHABERRY","BURN"),"field and held item effects use same definition")
		# Pure rule boundary: a transformed/ability-derived real actor
		# is checked by the same generic predicate as receipt validation.
		check(not Items.reaction_matches(Items.reaction_rule("BLACKSLUDGE","periodic_harm"),["NORMAL"],"MAGICGUARD"),"indirect immunity rule")
		check(Items.reaction_matches(Items.reaction_rule("BLACKSLUDGE","periodic"),["POISON"],"STATIC"),"type condition")
	var clock_fixture:=make("PIKACHU","FLAMEORB")
	check(not clock_fixture.is_empty(),"real biology scheduling fixture")
	if not clock_fixture.is_empty():
		var w:Model=clock_fixture[0];var a:Dictionary=clock_fixture[1]
		w.minute+=10-w.minute%15
		var previous:=w.minute
		w.tick()
		check(w.minute==previous+5 and not w.biology_pending() and w.recent_events("skill_item_status").any(func(e):return e.uid==a.uid and e.data.item=="FLAMEORB"),"actual biological transaction calls the generic periodic item trigger")
	print("ITEM_TRIGGER_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"held_rules":Use.held_rules.size()}))
	quit(0 if failures.is_empty() else 1)

