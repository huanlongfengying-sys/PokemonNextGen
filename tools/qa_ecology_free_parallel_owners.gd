extends "res://tools/qa_ecology_skill_autonomous122.gd"
const F=preload("res://runtime/ecology/ecology_skill_world_fields.gd")
func model()->Model:
	var w:=Model.new()
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
	return w
func clone(w:Model)->Model:
	var copy:=model()
	return copy if copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func reset_ready(w:Model,a:Dictionary,b:Dictionary)->void:
	rest_fixture(w,a,b)
	for v in [a,b]:
		v.hp=Vitals.maximum(v); v.hp_residual=0.0
func run()->void:
	var feedback_mode:bool="--feedback" in OS.get_cmdline_user_args()
	var w:=model(); w.setup(20261203); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var pos:=point(w)
	var a:Dictionary=w.animals[w.spawn("PIKACHU",pos,"FEMALE",false,[],true)]
	var b:Dictionary=w.animals[w.spawn("PIKACHU",pos+Vector2i.RIGHT,"FEMALE",false,[],true)]
	for v in [a,b]:
		v.size_value=0.5; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.activity="rest"; v.stress=0.0; v.sleep_pressure=0.0; v.entertainment=25.0; v.social=25.0; v.age=3000; v.nature="JOLLY"; v.activity_saturation.exercise=0.0
		var u=w.individual.unit(v); u.learn_move("GROWL",0); v.merge(u.state,true)
		v.moves=v.moves.filter(func(m):return not P.ranged(m.id) and not P.melee(m.id))
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var moves:=norm(a.moves)
	var field:Dictionary={"carrier":"line","mix":{"ELECTRIC":100},"vm":[{"op":"wait","ticks":6},{"op":"anchor"}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":7,"interval":100,"count":3,"detach":true,"world":true},"multi":true}
	if feedback_mode:
		field.vm.push_front({"op":"remember","slot":"r0","value":{"metric":"material_conductivity"}})
		field.payload[0].when={"op":"gte","metric":"r0","value":75}
	var body:Dictionary={"carrier":"part_contact","part":"tail","mix":{"ELECTRIC":100},"vm":[{"op":"parallel","lanes":[[{"op":"remember","slot":"r0","value":{"op":"min","left":{"metric":"self_hp"},"right":{"metric":"material_conductivity"}}},{"op":"motion","param":"velocity","value":{"metric":"r0"}}],[{"op":"if","when":{"op":"gte","left":{"metric":"self_energy"},"right":{"const":20}},"then":[{"op":"contact_on"}],"else":[{"op":"contact_off"}]}]]}],"payload":[{"kind":"damage","share":50},{"kind":"fortify","share":50,"technique":Cap.BOOST}]}
	var growl:=P.native_recipe(w,"GROWL")
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":growl},{"when":"always","recipe":growl}]}),"nonlethal learned partner")
	check(P.configure(w,a,field) and mastery(w,a,b) and P.equip(w,a,true),"base-free world field earns genuine mastery")
	if not a.get("skill_research",{}).get("equipped",false):
		print("FIELD ",a.get("skill_research",{}))
		for row in results(w).filter(func(e):return e.uid==a.uid).slice(0,5): print("FIELD RECEIPT ",row.data)
		quit(1); return
	reset_ready(w,a,b)
	check(P.configure(w,a,body) and mastery(w,a,b) and P.equip(w,a,true),"base-free compound body earns genuine mastery")
	if not a.get("skill_research",{}).get("equipped",false): print("BODY ",a.get("skill_research",{})); quit(1); return
	reset_ready(w,a,b)
	var plan:Dictionary={"mode":"sequence","steps":[{"when":"always","recipe":field},{"when":{"op":"lte","left":{"metric":"target_distance"},"right":{"op":"add","left":{"const":16},"right":{"metric":"self_energy"}}},"recipe":body}]}
	if feedback_mode:plan.steps[1].when={"op":"all","items":[{"op":"eq","metric":"last_spent","value":720},plan.steps[1].when]}
	check(P.configure_chain(w,a,plan) and a.skill_chain.steps[0].recipe.base==Cap.ID and a.skill_chain.steps[1].recipe.base==Cap.part_id("tail"),"public base-free multi-owner plan compiles to paid native leaves")
	var s:=start(w,a,b); check(not s.is_empty(),"real combined session")
	if s.is_empty(): quit(1); return
	if feedback_mode:
		var missing:=a.duplicate(true); missing.erase("skill_chain_progress")
		check(P.Operations.prior_action(w,missing,P).is_empty() and not P.Operations.evaluate(w,s,missing,P,{"op":"not","item":{"op":"eq","metric":"last_spent","value":0}}),"unknown prior receipt cannot authorize even negated guard")
	var id:=""; var copy:Model=null; var overlap:=false; var receipt:Dictionary={}
	for i in range(1200):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if id=="":
			for k in w.world_fields:
				if w.world_fields[k].field.paid.session==s.id and w.world_fields[k].field.owner==a.uid:
					id=k; copy=clone(w); check(copy!=null and a.skill_chain_progress.path==[0],"original field transfer and cursor restore"); break
		if id!="" and w.world_fields.has(id):
			var rel:=releases(w).filter(func(e):return e.uid==a.uid and e.data.session==s.id and e.data.move==Cap.part_id("tail"))
			if not rel.is_empty(): overlap=Stamina.valid_cost(rel[0].data,Cap.part_id("tail")) and rel[0].data.chain.path==[1]
			var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.session==s.id and e.data.move==Cap.part_id("tail") and e.data.rt.reason=="contact")
			if not rows.is_empty(): receipt=rows[0].data; break
		if not w.duels.has(s.id): break
	check(overlap and not receipt.is_empty(),"native body contact while independently paid field is active")
	check(not receipt.is_empty() and receipt.rt.has("payload_fortify") and receipt.damage>0,"body action also applies allocated energy fortification")
	check(id!="" and w.world_fields.has(id) and F.entity_budget(w,[id])>0,"independent field energy remains conserved")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null and norm(a.moves)==moves,"exact overlap replay without adding native moves")
	if feedback_mode:
		var feedback:=P.Operations.prior_action(w,a,P)
		check(not receipt.is_empty() and feedback.get("last_contact")==1 and feedback.get("last_damage")==receipt.damage and feedback.get("last_material_conductivity",0)>0,"actual body receipt exposes material and damage feedback to next decision")
	print("SCOPE2_CHAIN " if feedback_mode else "FREE_PARALLEL_OWNERS ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
