extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func clone_rodent(w:Model)->Model:
	var c:=Model.new(); c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true; c.bird_family_enabled=true; c.rodent_family_enabled=true; c.caves_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true
	var snapshot:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	if c.restore(snapshot): return c
	print("RESTORE_DIAG combat=",Combat.valid(w,snapshot.duels,snapshot.animals,int(snapshot.minute),int(snapshot.next_duel))," receipts=",Combat.valid_receipts(w,snapshot.events,snapshot.animals,snapshot.totals,int(snapshot.minute))," combo=",RT.Combo.valid_history(snapshot.duels,snapshot.events)," research=",P.valid_research_receipts(snapshot.animals,snapshot.events))
	return null
func run()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.bird_family_enabled=true; w.rodent_family_enabled=true; w.caves_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
	w.setup(20261204); w.minute=1260 # nocturnal rodent eligibility
	var actors:Array=[]; var p:=point(w)
	for a in w.animals.values():
		if a.species_id!="RATTATA" or a.has("underground"): continue
		a.cell=w.xy(p+Vector2i.RIGHT*actors.size()); a.activity="rest"; a.hunger=5.0; a.thirst=5.0; a.energy=98.0; a.entertainment=45.0; a.social=25.0; a.stress=0.0; a.nature="JOLLY"
		var u=w.individual.unit(a); u.learn_move("TACKLE",0); u.learn_move("FURYSWIPES"); a.merge(u.state,true)
		actors.append(a)
	check(actors.size()==2,"real rodent bodies")
	if actors.size()!=2: quit(1); return
	var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	a.relationships[b.uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var recipe={"base":"FURYSWIPES","carrier":"part_contact","mix":{"NORMAL":100}}
	for actor in actors: check(P.configure(w,actor,recipe),"actual learned multi strike")
	check(clone_rodent(w)!=null,"baseline cohort restores")
	var s:=start(w,a,b); check(not s.is_empty(),"real combo spar")
	if s.is_empty(): quit(1); return
	var c:Model=null; var saved:=false
	for i in range(1200):
		w.advance_realtime(Motor.DT)
		if c!=null: c.advance_realtime(Motor.DT)
		elif not saved and hits(w).any(func(e):return e.data.move=="FURYSWIPES"):
			saved=true; c=clone_rodent(w)
		if results(w).any(func(e):return e.data.move=="FURYSWIPES" and e.data.effect=="combo") or not w.duels.has(s.id): break
	var actual:=results(w).filter(func(e):return e.data.move=="FURYSWIPES" and e.data.effect=="combo")
	check(not actual.is_empty(),"actual multi strike settlement")
	if not actual.is_empty():
		var d:Dictionary=actual[0].data; var uid:String=actual[0].uid
		check(d.rt.combo_hits.size()>=2,"multiple separately swept hits from one paid release")
		check(RT.Combo.actual_rows(w.events,d.rt.combo_hits,uid,d.target,s.id,int(d.rt.attack),d.move) and d.combo_damage==RT.Combo.total(d.rt.combo_hits),"every strike has actual HP receipt")
		check(releases(w).filter(func(e):return e.uid==uid and e.data.attack==d.rt.attack).size()==1 and Stamina.valid_cost(d,d.move),"one authoritative payment")
		check(c!=null,"mid-sequence reload")
		check(clone_rodent(w)!=null,"post combo reload")
		check(c!=null and norm(c.snapshot())==norm(w.snapshot()),"deterministic continuation")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.data.move=="FURYSWIPES" and e.data.effect=="combo": e.data.rt.combo_hits[0].amount+=1; break
		check(c!=null and not c.restore(bad),"forged multi damage rejected")
	print("COMBO052_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
