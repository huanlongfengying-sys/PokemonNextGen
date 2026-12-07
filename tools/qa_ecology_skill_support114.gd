extends "res://tools/qa_ecology_skill_capability112.gd"
func run()->void:
	test_support("PIKACHU",Cap.BOOST,"self_boost","ELECTRIC")
	test_support("SPEAROW",Cap.HEAL,"self_heal","FLYING")
	print("SKILL114_SUPPORT_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_support(species:String,move:String,form:String,element:String)->void:
	var w:=new_model(); w.setup(20261203)
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var p:=point(w); var ids:Array=[w.spawn(species,p,"FEMALE",false,[],true),w.spawn(species,p+Vector2i(3 if species=="SPEAROW" else 1,0),"FEMALE",false,[],true)]
	check(not ids.has(""),move+" legal species fixture")
	if ids.has(""): return
	var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
	for actor in [a,b]:
		actor.size_value=0.5; actor.energy=98.0; actor.hunger=5.0; actor.thirst=5.0; actor.activity="rest"; actor.stress=0.0; actor.sleep_pressure=0.0; actor.entertainment=25.0; actor.social=25.0; actor.nature="JOLLY"
		actor.moves=actor.moves.filter(func(m):return not P.boost(m.id) and not P.recovery(m.id))
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var recipe:Dictionary={"base":move,"carrier":form,"mix":{element:100}}
	check(Cap.available_bases(a).has(move) and not w.individual.catalog.has_record("moves",move) and P.same_recipe(P.compile(P.graph_for(recipe)),recipe),"profile support opcode and graph "+move)
	check(P.configure(w,a,recipe) and not a.moves.any(func(m):return P.boost(m.id) or P.recovery(m.id)),move+" no learned support move")
	var bad:=recipe.duplicate(true); bad.mix={"FIRE":100}
	check(not P.knows(w,a,bad),move+" illegal energy rejected")
	var wrong:=a.duplicate(true); wrong.species_id="CATERPIE"
	check(not P.knows(w,wrong,recipe),move+" undeclared physiology refused")
	var hold:Dictionary=Cap.candidates(b)[0]
	if move==Cap.BOOST:
		hold.vm=[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]
	else:
		hold={"base":Cap.part_id("beak"),"carrier":"part_contact","mix":{"NORMAL":100}}
	check(P.configure(w,b,hold),move+" real opposing recipe")
	var moves:=norm(a.moves); var start_stats:Dictionary=w.individual.stats(a).duplicate()
	check(w.Combat.start(w,a.uid,b.uid),move+" real accepted spar")
	var id:=w.duel_of(a.uid)
	if id=="": return
	var copy:Model=null; var attempted:=false; var found:Dictionary={}
	for i in range(8000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
		var s:Dictionary=w.duels[id]
		if s.phase!="realtime": continue
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.attack.get("program",{}).get("base")==move:
			attempted=true; copy=clone(w); check(copy!=null,move+" paid active window restores")
		var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==move and e.data.effect==("heal" if move==Cap.HEAL else "defense"))
		if not rows.is_empty(): found=rows[0].data; break
	check(not found.is_empty(),move+" actual native support result")
	if found.is_empty():
		print("SUPPORT_DIAG ",w.duels.get(id,{})," HP ",a.hp," EVENTS ",w.events.slice(-12)); return
	print("SUPPORT_RECEIPT ",found)
	check(Stamina.valid_cost(found,move) and found.damage==0 and norm(a.moves)==moves,move+" canonical cost and unchanged move slots")
	if move==Cap.BOOST:
		var s:Dictionary=w.duels[id]; var m:Dictionary=s.rt.motors[a.uid]
		check(RT.Boost.active(s,m) and RT.Boost.stage(s,m,"SPEED")==1.0 and RT.effective_stat(w,a,"SPEED")==floorf(float(start_stats.SPEED)*1.5) and w.individual.stats(a)==start_stats,"real speed stage, base stats unchanged")
	else:
		var h:Dictionary=found.rt.heal
		check(h.after>h.before and absf(h.hunger_after-h.hunger_before-6.0)<0.000003 and absf(h.thirst_after-h.thirst_before-4.0)<0.000003 and RT.Recovery.valid(h,recipe),"actual HP restore consumes nutrition")
		check(hits(w).any(func(e):return e.uid==a.uid and e.data.attacker==b.uid and e.data.amount>0),"healing follows real opposing damage")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,move+" exact replay")
	var forged:=w.snapshot()
	for e in forged.events:
		if e.kind=="battle_action" and e.uid==a.uid and e.data.move==move and e.data.effect==found.effect:
			if move==Cap.HEAL: e.data.rt.heal.after+=1
			else: e.data.rt.boost.stages.SPEED=200
			break
	check(not new_model().restore(forged),move+" forged effect refused")
