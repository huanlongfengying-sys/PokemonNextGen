extends "res://tools/qa_ecology_skill_autonomous108.gd"
const Cap=preload("res://runtime/ecology/ecology_skill_capabilities.gd")
func run()->void:
	topology_case()
	support_case()
	print("FRAMEWORK155_AUTONOMOUS_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func mastery(w,a:Dictionary,b:Dictionary)->bool:
	for n in range(4):
		if a.skill_research.hits>=P.MASTERY_HITS: return true
		if n>0:
			rest_fixture(w,a,b)
			# Isolated training fixture only. Reset readiness after a real
			# bout; never create a contact, trial or mastery receipt.
			a.hp=Vitals.maximum(a); b.hp=Vitals.maximum(b)
			a.hp_residual=0.0; b.hp_residual=0.0
		var s:=start(w,a,b)
		if s.is_empty(): return false
		complete(w,s,a)
	return a.skill_research.hits>=P.MASTERY_HITS
func innovate(w,a:Dictionary,b:Dictionary)->bool:
	rest_fixture(w,a,b)
	a.hp=Vitals.maximum(a); b.hp=Vitals.maximum(b); a.hp_residual=0.0; b.hp_residual=0.0
	if not P.prepare_autonomous(w,a): return false
	if a.skill_research.equipped:
		rest_fixture(w,a,b)
		return P.prepare_autonomous(w,a)
	return true
func topology_case()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); u.learn_move("GUST"); v.merge(u.state,true)
		v.age=3000; v.entertainment=25.0; v.activity_saturation.exercise=0.0
	var parent:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"split":[{"angle":-5,"share":50},{"angle":5,"share":50}],"multi":true,"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}]}
	check(P.configure(w,a,parent),"known split seed")
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")},{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")}]}),"actual nonlethal partner")
	check(mastery(w,a,b) and P.equip(w,a,true),"actual seed mastery")
	check(innovate(w,a,b) and a.skill_research.recipe.has("fork_after") and a.skill_research.hits==0 and not a.skill_research.equipped,"autonomous fork innovation with no inherited mastery")
	check(mastery(w,a,b) and P.equip(w,a,true),"actual fork mastery")
	check(innovate(w,a,b) and a.skill_research.recipe.has("merge_after") and a.skill_research.hits==0 and not a.skill_research.equipped,"autonomous convergent mutation")
	check(mastery(w,a,b),"actual merged technique mastery")
	var merges:=w.events.filter(func(e):return e.uid==a.uid and e.kind=="skill_merged")
	check(merges.size()>=P.MASTERY_HITS and P.equip(w,a,true) and clone(w)!=null,"real merge history, equipment and restore")
	check(innovate(w,a,b) and a.skill_research.recipe.get("coalesce",false) and not a.skill_research.recipe.has("fork_after") and not a.skill_research.recipe.has("merge_after") and a.skill_research.hits==0,"mastered legacy merge naturally proposes a fresh dynamic recipe")
	check(mastery(w,a,b),"actual dynamic recipe earns mastery")
	var dynamic:=w.events.filter(func(e):return e.uid==a.uid and e.kind=="skill_carrier_coalesced")
	check(not dynamic.is_empty() and P.equip(w,a,true) and clone(w)!=null,"actual dynamic source receipts and equipment restore")
	check(innovate(w,a,b) and a.skill_research.recipe.get("couple",false) and a.skill_research.hits==0 and not a.skill_research.equipped,"dynamic mastery offers independent collision fusion research, not free mastery")
func support_case()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.setup(20261203)
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear(); w.minute=420
	for r in w.resources.values(): r.occupants.clear()
	var p:=point(w)
	var ids:Array=[w.spawn("PIKACHU",p,"FEMALE",false,[],true),w.spawn("PIKACHU",p+Vector2i.RIGHT,"FEMALE",false,[],true)]
	check(not ids.has(""),"legal native profile pair")
	if ids.has(""): return
	var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
	for v in [a,b]:
		v.size_value=0.5; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.activity="rest"; v.stress=0.0; v.sleep_pressure=0.0; v.entertainment=25.0; v.social=25.0; v.age=3000; v.nature="JOLLY"; v.contest.smart=255; v.activity_saturation.exercise=0.0
		var u=w.individual.unit(v); u.learn_move("GROWL",0); v.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var seed:Dictionary={"base":Cap.part_id("tail"),"carrier":"part_contact","mix":{"ELECTRIC":100}}
	check(P.configure(w,a,seed),"profile tail seed configured")
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"GROWL")},{"when":"always","recipe":P.native_recipe(w,"GROWL")}]}),"nonlethal native partner")
	check(mastery(w,a,b) and P.equip(w,a,true),"actual tail seed mastery")
	check(innovate(w,a,b) and a.skill_research.recipe.get("payload",[]).any(func(x):return x.get("technique")==Cap.BOOST) and a.skill_research.hits==0 and not a.skill_research.equipped,"autonomous body and innate boost mutation")
	check(mastery(w,a,b),"actual mixed body mastery")
	var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_fortify"))
	check(not rows.is_empty() and rows.all(func(e):return e.data.damage>0 and e.data.move==seed.base and Stamina.valid_cost(e.data,seed.base)),"actual physical tail plus funded stat effect")
	var copy:=Model.new(); copy.spatial_motion_enabled=true; copy.size_variation_enabled=true; copy.realtime_combat_enabled=true; copy.continuous_ground_enabled=true; copy.continuous_space_enabled=true; copy.caves_enabled=true; copy.rodent_family_enabled=true; copy.bird_family_enabled=true
	check(P.equip(w,a,true) and copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"earned equipment and exact native-profile restore")
