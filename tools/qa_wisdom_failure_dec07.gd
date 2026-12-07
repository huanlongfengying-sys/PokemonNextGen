extends "res://tools/qa_ecology_skill_autonomous108.gd"
func practice(w,a:Dictionary,b:Dictionary,limit:int,success:bool=false,reverse:bool=false)->void:
	for round in range(12):
		if round>0:
			rest_fixture(w,b,a) if reverse else rest_fixture(w,a,b)
			for actor in [a,b]:
				actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
		var s:=start(w,b,a) if reverse else start(w,a,b)
		if s.is_empty():print("START_FAIL ",Combat.eligible(w,a)," ",Combat.eligible(w,b));break
		for i in range(1600):
			w.advance_realtime(Motor.DT)
			if not w.duels.has(s.id) or (a.skill_research.hits>=P.MASTERY_HITS if success else a.skill_research.trials>=limit):break
		if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
		if (a.skill_research.hits>=P.MASTERY_HITS if success else a.skill_research.trials>=limit):break
func immune_case()->void:
	var w:=Model.new();w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.caves_enabled=true;w.bird_family_enabled=true;w.rodent_family_enabled=true;w.setup(20261204);w.animals.clear();w.tribes.clear();w.activities.clear();w.minute=420
	for resource in w.resources.values():resource.occupants.clear()
	var at:=point(w)
	var ids:Array=[w.spawn("RATTATA",at,"FEMALE",false,[],true),w.spawn("RATTATA",at+Vector2i.RIGHT,"FEMALE",false,[],true)]
	check(not ids.has(""),"native normal-type opponents")
	if ids.has(""):return
	var a:Dictionary=w.animals[ids[0]];var b:Dictionary=w.animals[ids[1]]
	for x in [a,b]:
		x.size_value=0.0;x.nature="JOLLY";x.contest.smart=255;x.social=25.0
		var u=w.individual.unit(x);u.learn_move("SHADOWBALL",0);u.learn_move("GROWL",1);x.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	rest_fixture(w,a,b)
	var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100}}
	var growl:=P.native_recipe(w,"GROWL")
	check(P.configure(w,a,p,"grammar") and P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":growl},{"when":"always","recipe":growl}]}),"legal ghost experiment and nonlethal partner")
	if not a.has("skill_research"):return
	practice(w,a,b,12)
	var r:=P.Wisdom.lookup(a,p,b.uid)
	print("IMMUNE_MEMORY ",r)
	check(int(r.get("immune",0))>=2 and a.skill_research.trials>=12 and a.skill_research.hits==0,"actual paid immune contacts")
	rest_fixture(w,a,b)
	var successor:=P.Wisdom.repair(w,a,b,P,P.records(a),true)
	check(not successor.is_empty() and successor.mix!=p.mix and P.knows(w,a,successor),"immunity suggests known different energy")
	if successor.is_empty():return
	check(P.prepare_autonomous(w,a,b) and P.same_recipe(a.skill_research.recipe,successor) and a.skill_research.hits==0,"scheduler selects untrained immunity successor")
	practice(w,a,b,3,true)
	print("IMMUNE_SUCCESSOR ",a.skill_research)
	check(a.skill_research.hits>=3,"successor really earns damaging contact")
	var copy:=Model.new();copy.spatial_motion_enabled=true;copy.size_variation_enabled=true;copy.realtime_combat_enabled=true;copy.caves_enabled=true;copy.bird_family_enabled=true;copy.rodent_family_enabled=true
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"immunity history restores")
func guard_case()->void:
	var w:=fixture();var ab:=pair(w,0.0,0.0);var a:Dictionary=ab[1];var b:Dictionary=ab[0]
	var u=w.individual.unit(b);u.learn_move("SHADOWBALL");u.learn_move("PROTECT");b.merge(u.state,true)
	u=w.individual.unit(a);u.learn_move("GUST");a.merge(u.state,true)
	var p:Dictionary={"base":"GUST","carrier":"line","mix":{"FLYING":100},"delay":20}
	var shield:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"payload":[{"kind":"guard","share":100,"technique":"PROTECT"}]}
	check(P.configure(w,a,p,"grammar") and P.configure(w,b,shield),"native funded guard and delayed attack")
	if not a.has("skill_research") or not b.has("skill_research"):return
	for round in range(12):
		if round>0:
			rest_fixture(w,b,a)
			for actor in [a,b]:
				actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
				actor.entertainment=45.0
			if b.skill_research.hits>=3 and not b.skill_research.equipped:P.equip(w,b,true)
		var prev:int=a.skill_research.trials
		var s:=start(w,b,a)
		if s.is_empty():print("GUARD_START_FAIL ",round);break
		for i in range(600):
			w.advance_realtime(Motor.DT)
			if not w.duels.has(s.id) or a.skill_research.trials>prev:break
		if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
		print("GUARD_ROUND ",round," ",P.Wisdom.lookup(a,p,b.uid))
		if a.skill_research.hits>=3:break
	var r:=P.Wisdom.lookup(a,p,b.uid)
	print("GUARD_MEMORY ",r," research ",a.skill_research)
	check(int(r.get("shield",0))>=2,"actual shield interceptions distinguished from terrain")
	check(clone(w)!=null,"guard memory snapshot")
	if a.skill_research.trials<12 or a.skill_research.hits>=3:
		check(false,"guard experiment reached repeated-failure threshold");return
	rest_fixture(w,a,b)
	var successor:=P.Wisdom.repair(w,a,b,P,P.records(a),true)
	check(not successor.is_empty() and not successor.has("delay"),"guard timing adaptation removes delay")
	if successor.is_empty():return
	check(P.prepare_autonomous(w,a,b) and P.same_recipe(a.skill_research.recipe,successor) and a.skill_research.hits==0,"autonomous timing repair with zero mastery")
	practice(w,a,b,3,true)
	print("GUARD_SUCCESSOR ",a.skill_research)
	check(a.skill_research.hits>=3,"guard timing successor actual hits")
	check(clone(w)!=null,"guard successor reload")
func run()->void:
	immune_case();guard_case()
	print("WISDOM_FAILURE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
