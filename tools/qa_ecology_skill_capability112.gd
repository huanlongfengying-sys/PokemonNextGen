extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Cap=preload("res://runtime/ecology/ecology_skill_capabilities.gd")
func new_model()->Model:
	var w:=Model.new()
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
	return w
func clone(w:Model)->Model:
	var copy:=new_model()
	return copy if copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func run()->void:
	var w:=Model.new()
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.setup(20261203)
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var p:=point(w)
	var ids:Array=[w.spawn("PIKACHU",p,"FEMALE",false,[],true),w.spawn("PIKACHU",p+Vector2i.RIGHT,"FEMALE",false,[],true)]
	check(ids.all(func(x):return x!=""),"actual profile species fixture")
	if ids.has(""): quit(1); return
	var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
	for actor in [a,b]:
		actor.size_value=0.5; actor.energy=98.0; actor.hunger=5.0; actor.thirst=5.0; actor.activity="rest"; actor.stress=0.0; actor.sleep_pressure=0.0; actor.entertainment=25.0; actor.social=25.0; actor.nature="JOLLY"
		actor.moves=actor.moves.filter(func(m):return not P.ranged(m.id))
		check(not actor.moves.is_empty() and not actor.moves.any(func(m):return P.ranged(m.id)),"no learned ranged move in native slots")
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(Cap.ready(a) and not w.individual.catalog.has_record("moves",Cap.ID),"generic execution from profile, not fake catalog move")
	var seed:Dictionary=Cap.candidates(a)[0]
	check(seed.mix=={"ELECTRIC":100} and seed.carrier=="line" and P.candidates(w,a).any(func(x):return P.same_recipe(x,seed)),"profile automatically proposes native energy and declared form")
	var recipe:Dictionary=seed.duplicate(true); recipe.vm=[{"op":"while","limit":4,"when":{"op":"gte","metric":"target_distance","value":24},"body":[{"op":"velocity","percent":50},{"op":"wait","ticks":1}]}]
	check(P.same_recipe(P.compile(P.graph_for(recipe)),recipe) and P.knows(w,a,recipe),"profile-only original program compiles and is known")
	var wrong:=recipe.duplicate(true); wrong.mix={"FIRE":100}
	check(not P.knows(w,a,wrong),"undeclared energy refused")
	wrong=recipe.duplicate(true); wrong.carrier="ball"
	check(not P.knows(w,a,wrong),"undeclared starting technique refused")
	wrong=recipe.duplicate(true); wrong.vm=[{"op":"if","when":{"op":"gte","metric":"age","value":1},"then":[{"op":"shape","form":"ball"}],"else":[]}]
	check(not P.knows(w,a,wrong),"undeclared nested shape refused")
	var probe:=a.duplicate(true); probe.species_id="CATERPIE"
	check(not P.knows(w,probe,recipe),"species with no declared energy cannot borrow it")
	var moves:=norm(a.moves)
	check(P.configure(w,a,recipe) and norm(a.moves)==moves,"research creates no learned slot")
	var hold:Dictionary=seed.duplicate(true); hold.vm=[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]
	check(P.configure(w,b,hold),"opposing profile-only technique")
	var s:=start(w,a,b); check(not s.is_empty(),"actual accepted Pikachu spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var attempted:=false; var result:Dictionary={}
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.phase=="dash":
			attempted=true; copy=clone(w); check(copy!=null,"profile-only paid in-flight save")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==Cap.ID and e.data.damage>0)
		if not found.is_empty(): result=found[0].data; break
	check(not result.is_empty(),"actual innate electric carrier inflicts HP damage")
	if not result.is_empty():
		print("CAPABILITY_RECEIPT ",result)
		check(Stamina.valid_cost(result,Cap.ID) and result.stamina_cost==720 and result.program.mix=={"ELECTRIC":100},"generic one SP cost and electric damage proof")
		check(norm(a.moves)==moves and not result.rt.has("secondary") and not result.rt.has("status_effect"),"no native move copied or unlearned secondary")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"profile-only actual save replay")
		var forged:=w.snapshot()
		for e in forged.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.move==Cap.ID:
				e.data.program.mix={"FIRE":100}; break
		check(not new_model().restore(forged),"forged undeclared energy refused")
	print("SKILL112_CAPABILITY_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
