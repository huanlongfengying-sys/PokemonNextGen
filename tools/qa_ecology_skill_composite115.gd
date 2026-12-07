extends "res://tools/qa_ecology_skill_capability112.gd"
func run()->void:
	test_combo("PIKACHU",Cap.BOOST,"fortify","ELECTRIC")
	test_combo("SPEAROW",Cap.HEAL,"heal","FLYING")
	print("SKILL115_COMPOSITE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_combo(species:String,technique:String,kind:String,element:String)->void:
	var w:=new_model(); w.setup(20261203); w.minute=420
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	var p:=point(w); var ids:Array=[w.spawn(species,p,"FEMALE",false,[],true),w.spawn(species,p+Vector2i(3 if species=="SPEAROW" else 1,0),"FEMALE",false,[],true)]
	check(not ids.has(""),kind+" legal species fixture")
	if ids.has(""): return
	var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
	for actor in [a,b]:
		actor.size_value=0.5; actor.energy=98.0; actor.hunger=5.0; actor.thirst=5.0; actor.activity="rest"; actor.stress=0.0; actor.sleep_pressure=0.0; actor.entertainment=25.0; actor.social=25.0; actor.nature="JOLLY"
		actor.moves=actor.moves.filter(func(m):return not P.boost(m.id) and not P.recovery(m.id) and not P.ranged(m.id))
		if species=="SPEAROW":
			var u=w.individual.unit(actor); u.learn_move("GUST"); actor.merge(u.state,true)
		elif actor.moves.is_empty():
			var u=w.individual.unit(actor); u.learn_move("GROWL"); actor.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var base:String=Cap.ID if species=="PIKACHU" else "GUST"
	var recipe:Dictionary={"base":base,"carrier":"line","mix":{element:100},"payload":[{"kind":"damage","share":50},{"kind":kind,"share":50,"technique":technique}]}
	check(P.same_recipe(P.compile(P.graph_for(recipe)),recipe) and P.configure(w,a,recipe),kind+" composed profile support without learned support move")
	var probe:=a.duplicate(true); probe.species_id="CATERPIE"
	check(not P.Payload.profile_rows_valid(w.Profiles.get_profile(probe),recipe),kind+" undeclared support rejected independently")
	var hold:Dictionary={"base":base,"carrier":"line","mix":{element:100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	check(P.configure(w,b,hold),kind+" paid opposing hold")
	var moves:=norm(a.moves)
	check(w.Combat.start(w,a.uid,b.uid),kind+" real spar")
	var id:=w.duel_of(a.uid)
	if id=="": return
	var copy:Model=null; var attempted:=false; var found:Dictionary={}; var injured:=false
	for i in range(8500):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
		var s:Dictionary=w.duels[id]
		if s.phase!="realtime": continue
		# Same isolated health fixture as the original native support QA:
		# actual payment/contact/healing must still occur through the engine.
		if kind=="heal" and not injured:
			injured=true; a.hp=ceili(float(Vitals.maximum(a))*0.60); a.hp_residual=0.0
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.attack.get("program",{}).get("base")==base:
			attempted=true; copy=clone(w); check(copy!=null,kind+" paid active save")
		var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==base and e.data.rt.has("payload_"+kind))
		if not rows.is_empty(): found=rows[0].data; break
	check(not found.is_empty(),kind+" actual mixed contact")
	if found.is_empty():
		print("COMPOSITE_DIAG ",w.events.slice(-10)); return
	print("COMPOSITE_RECEIPT ",found)
	check(found.damage>0 and Stamina.valid_cost(found,base) and found.rt.payload_budget.rows.size()==2 and releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==found.rt.attack).size()==1,kind+" one paid attack and real damage")
	check(norm(a.moves)==moves and not a.moves.any(func(m):return P.boost(m.id) or P.recovery(m.id)),kind+" no support move slot")
	if kind=="fortify":
		var s:Dictionary=w.duels[id]; var m:Dictionary=s.rt.motors[a.uid]
		check(found.rt.payload_fortify.stages.SPEED==50 and found.rt.payload_fortify.scale==5000 and RT.Boost.stage(s,m,"SPEED")==0.5,"real proportional speed boost")
	else:
		var h:Dictionary=found.rt.payload_heal
		check(absf(h.after-h.before-float(h.cap)*0.125)<0.000003 and absf(h.hunger_after-h.hunger_before-3.0)<0.000003 and absf(h.thirst_after-h.thirst_before-2.0)<0.000003,"real proportional healing and nutrition")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,kind+" exact mixed replay")
	var forged:=w.snapshot()
	for e in forged.events:
		if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("payload_"+kind):
			if kind=="heal": e.data.rt.payload_heal.after+=1
			else: e.data.rt.payload_fortify.stages.SPEED=100
			break
	check(not new_model().restore(forged),kind+" forged extra allocation refused")
