extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Ops=P.Operations
const Cohort=preload("res://runtime/ecology/ecology_cohort_conflict.gd")
func fresh()->Model:
	var w:=Model.new()
	w.configure_kanto_test_profile();w.environment_enabled=true;w.caves_enabled=true;w.bird_family_enabled=true;w.rodent_family_enabled=true
	w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.setup()
	return w
func fixture()->Model:
	var w:=fresh();w.animals.clear();w.tribes.clear();w.activities.clear();w.minute=420
	for r in w.resources.values():r.occupants.clear()
	return w
func clone(w:Model)->Model:
	var copy:=fresh()
	return copy if copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func create(w:Model,sp:String,p:Vector2i)->Dictionary:
	var gender:="FEMALE"
	for g in ["FEMALE","MALE","GENDERLESS"]:
		if w.KantoRules.gender_valid(w.individual.catalog.get_record("species",sp),g):gender=g;break
	var id:=w.spawn(sp,p,gender,false,[],true)
	if id=="":return {}
	var a:Dictionary=w.animals[id]
	a.age=4320;a.stage_age=4320;a.size_value=0.5;a.energy=98.0;a.hunger=5.0;a.thirst=5.0;a.stress=0.0;a.sleep_pressure=0.0;a.entertainment=35.0;a.social=30.0;a.activity="rest";a.nature="JOLLY";a.contest.smart=220
	return a
func link(w:Model,a:Dictionary,b:Dictionary):
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
func start(w:Model,a:Dictionary,b:Dictionary)->Dictionary:
	print("ADMISSION ",a.species_id," ",b.species_id," ",Combat.eligible(w,a,true)," ",Combat.eligible(w,b,true)," ",Combat.research_pair(a,b))
	if not Combat.start(w,a.uid,b.uid,true):return {}
	var id:=w.duel_of(a.uid)
	for i in range(10):
		w.advance_realtime(0.8)
		if not w.duels.has(id):break
		if w.duels[id].phase=="realtime":return w.duels[id]
	return {}
func run()->void:
	var w:=fixture();var p:=point(w)
	var a:=create(w,"CHARMANDER",p);var b:=create(w,"SQUIRTLE",p+Vector2i.RIGHT)
	check(not a.is_empty() and not b.is_empty(),"actual compatible species")
	if a.is_empty() or b.is_empty():quit(1);return
	link(w,a,b);w.individual.update_level(a,10);w.individual.update_level(b,18)
	a.direction=6;b.direction=4
	var base:=P.compile({"carrier":"part_contact","part":"body","mix":{"FIRE":100},"payload":[{"kind":"damage","share":70},{"kind":"status","technique":"CAPABILITY_BURN","share":30}]})
	var hard:=base.duplicate(true);hard.output=125;hard.brace=20;hard=P.compile(hard)
	check(not base.is_empty() and not hard.is_empty() and P.knows(w,a,hard),"generic fire body recipe accepted")
	if hard.is_empty():quit(1);return
	check(P.same_recipe(P.compile(P.invention_graph(hard)),hard),"canonical graph preserves paid stage modifiers")
	check(Stamina.stage_difficulty(hard)>0 and Stamina.price(hard.base,0,hard)>Stamina.price(base.base,0,base),"stronger stage automatically costs more")
	var excessive:=hard.duplicate(true);excessive.output=600;excessive.brace=60
	check(not P.stage_ready(w,a,excessive) and P.stage_ready(w,a,hard),"ordinary individual cannot execute excessive stage")
	var wrong:=hard.duplicate(true);wrong.mix={"ELECTRIC":100}
	check(not P.knows(w,a,wrong),"undeclared energy rejected")
	var low:=a.duplicate(true);low.energy=1.0
	check(not Stamina.available(low,hard.base,0,hard),"insufficient stamina refuses full release")
	check(P.configure(w,a,hard,"grammar"),"actual advanced recipe enters native research")
	var u=w.individual.unit(b);u.learn_move("TACKLE",0);b.merge(u.state,true)
	b.moves=b.moves.filter(func(x):return x.id=="TACKLE")
	var s:=start(w,a,b)
	check(not s.is_empty(),"accepted real combat")
	if s.is_empty():quit(1);return
	var saw_hit:=false;var released:=false;var braced_probe:=false;var actual_status:=false;var actual_damage:=false;var copy:Model=null
	for i in range(1300):
		if not w.duels.has(s.id):break
		var m:Dictionary=s.rt.motors[a.uid]
		if not released and m.get("attack",{}).get("program",{}).get("brace",0)>0:
			released=true
			check(Stamina.valid_cost(m.attack,hard.base),"actual launch paid full modified cost")
			braced_probe=RT.braced(w,a,m,1) and not RT.braced(w,a,m,int(w.Vitals.maximum(a)))
			copy=clone(w);check(copy!=null,"paid stage active snapshot restores")
		var context:=Ops.reaction_context(w,s,a,P)
		if not saw_hit and context.received_hit==1:
			saw_hit=true
			check(context.received_damage>0 and context.self_anger>0 and Ops.evaluate(w,s,a,P,{"op":"eq","metric":"received_hit","value":1}),"actual incoming hit enables reaction guard")
		w.advance_realtime(Motor.DT)
	if w.duels.has(s.id):
		for i in range(1500):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
			if not released and w.duels.has(s.id):
				var m:Dictionary=s.rt.motors[a.uid]
				if m.get("attack",{}).get("program",{}).get("brace",0)>0:
					released=true;braced_probe=RT.braced(w,a,m,1) and not RT.braced(w,a,m,int(w.Vitals.maximum(a)))
	for e in results(w):
		if e.uid!=a.uid or not e.data.get("program",{}).has("brace"):continue
		actual_status=actual_status or e.data.rt.has("payload_status")
		actual_damage=actual_damage or e.data.damage>0
		check(Stamina.valid_cost(e.data,hard.base),"terminal advanced receipt retains exact SP cost")
	check(released,"advanced stage really releases")
	check(braced_probe,"paid active phase resists small impact not knockout-size impact")
	check(actual_damage and actual_status,"real body contact dispatches damage and burn attempt")
	check(saw_hit,"actual received hit observed")
	print("STAGE_TRACE ",JSON.stringify(results(w).filter(func(e):return e.uid==a.uid)))
	check(clone(w)!=null,"actual advanced stage history restores")
	var w2:=fixture();var at:=point(w2);var x:=create(w2,"CATERPIE",at);var y:=create(w2,"CATERPIE",at+Vector2i.RIGHT)
	if x.is_empty() or y.is_empty():check(false,"sequence fixture");quit(1);return
	link(w2,x,y);w2.individual.update_level(x,20);w2.individual.update_level(y,24)
	x.iv.SPEED=31;x.ev.SPEED=252;y.iv.SPEED=0;y.ev.SPEED=0
	y.contest.smart=0;y.nature="BRAVE"
	var xu=w2.individual.unit(x);xu.learn_move("TACKLE",0);x.merge(xu.state,true)
	var yu=w2.individual.unit(y);yu.learn_move("HARDEN",0);y.merge(yu.state,true);y.moves=y.moves.filter(func(m):return m.id=="HARDEN")
	var recipe:=P.native_recipe(w2,"TACKLE")
	var plan:Dictionary={"mode":"sequence","steps":[]}
	for i in range(4):plan.steps.append({"when":"always","recipe":recipe})
	check(P.configure_chain(w2,x,plan),"four independently repeated legal action nodes")
	var s2:=start(w2,x,y)
	check(not s2.is_empty(),"four stage real spar")
	if not s2.is_empty():
		for i in range(3000):
			if not w2.duels.has(s2.id):break
			w2.advance_realtime(Motor.DT)
		var rs:=results(w2).filter(func(e):return e.uid==x.uid and e.data.has("chain"))
		print("SEQUENCE_DIAG ",JSON.stringify(w2.events.filter(func(e):return e.kind=="spar_finished").slice(-2)))
		var order:Array=rs.map(func(e):return e.data.chain.path[0])
		check(rs.size()>=4 and order.slice(0,4)==[0,1,2,3] and rs.slice(0,4).all(func(e):return Stamina.valid_cost(e.data,e.data.move)),"four independent actual paid terminal stages")
		print("STAGE_SEQUENCE ",order)
	# Isolated statistical executor fixture: use the same real legal recipe
	# with a new pair, not a fabricated mastery or realtime contact receipt.
	var w3:=fixture();var at3:=point(w3)
	var c:=create(w3,"CHARMANDER",at3);var d:=create(w3,"SQUIRTLE",at3+Vector2i.RIGHT)
	if c.is_empty() or d.is_empty():check(false,"statistical fixture");quit(1);return
	w3.individual.update_level(c,10);w3.individual.update_level(d,18)
	var before:=Stamina.units(c);var receipt_ok:=false;var status_ok:=false
	for i in range(12):
		# Reset stamina/cooldown only between independent isolated trials.
		c.energy=98.0;Stamina.advance_clock(c,600);d.status="NONE";d.status_turns=0
		before=Stamina.units(c)
		var dealt:=Cohort.attack(w3,c,d,hard,"cohort:qa_stage_%d"%i)
		var receipts:=w3.events.filter(func(e):return e.kind=="cohort_bout_action")
		if dealt<0 or receipts.is_empty():break
		var rr:Dictionary=receipts.back().data
		receipt_ok=Stamina.valid_cost(rr,hard.base) and before-Stamina.units(c)==rr.stamina_cost and w3.duels.is_empty()
		if rr.has("statistical_effects"):
			status_ok=P.Payload.valid_status_group(w3,rr.statistical_effects,hard,hard.payload,100,w3.individual.species(d).types,d.hp>0)
			break
	check(receipt_ok and status_ok,"statistical advanced stage uses paid cost and native status resolver without a duel")
	check(clone(w3)!=null,"statistical stage receipt restores")
	print("STAGE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
