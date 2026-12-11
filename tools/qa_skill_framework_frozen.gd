extends "res://tools/qa_ecology_skill_capability112.gd"
const LOCK="res://runtime/ecology/SKILL_FRAMEWORK_SCOPE_LOCK.json"
func cohort(species:String,group:bool=false)->Model:
	var w:=new_model()
	if species=="CHARMANDER":
		w.configure_kanto_test_profile(true); w.environment_enabled=true
	w.setup(20261203); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var pos:=point(w)
	var ids:Array=[w.spawn(species,pos,"FEMALE",false,[],true),w.spawn(species,pos+Vector2i.RIGHT,"FEMALE",false,[],true)]
	if group: ids.append(w.spawn(species,pos+Vector2i(2,0),"FEMALE",false,[],true))
	if ids.has(""): return null
	for uid in ids:
		var v:Dictionary=w.animals[uid]
		v.moves=[]; v.size_value=0.5; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.activity="rest"; v.stress=0.0; v.sleep_pressure=0.0; v.entertainment=25.0; v.social=25.0; v.nature="JOLLY"
		for other in ids:
			if other!=uid: v.relationships[other]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	return w
func clone(w:Model)->Model:
	var other:=new_model()
	if w.kanto_test_profile: other.configure_kanto_test_profile(w.expanded_formal_kanto)
	other.environment_enabled=w.environment_enabled
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func pair_from(w:Model)->Array:
	var ids:Array=w.animals.keys(); ids.sort()
	return [w.animals[ids[0]],w.animals[ids[1]]]
func run()->void:
	var lock:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(LOCK))
	var gate:Dictionary=lock.random_gate
	var unique:Dictionary={}; var selected:Array=[]; var operations:Dictionary={}; var carriers:Dictionary={}
	for index in range(gate.species.size()):
		var species:String=gate.species[index]
		var w:=cohort(species)
		check(w!=null,"fixture "+species)
		if w==null: continue
		var a:Dictionary=pair_from(w)[0]
		var initial:=norm(w.snapshot()); var rng:=RandomNumberGenerator.new(); rng.seed=int(gate.seeds[index])
		var valid:=0; var local:Dictionary={}; var blocks:Dictionary={}
		for i in range(int(gate.attempts_per_species)):
			var p:=P.GrammarResearch.build_any(rng,w,a,P,16,[])
			if p.is_empty(): continue
			# A nonempty production generator result must be legal.
			if not P.valid_program(p) or not P.knows(w,a,p) or not Cap.internal(p.base):
				check(false,"invalid emitted program "+species+" "+str(i)); print("CANDIDATE ",p); continue
			if not P.same_recipe(P.compile(p),p) or not P.same_recipe(P.invention_graph(p),p):
				check(false,"compiler or base-free graph roundtrip "+species+" "+str(i)); print("CANDIDATE ",p); continue
			valid+=1
			var key:=P.recipe_key(p); var block:=floori(float(i)/int(gate.block_size))
			if not local.has(key) and not blocks.has(block):
				selected.append({"species":species,"seed":gate.seeds[index],"attempt":i,"program":p})
				blocks[block]=true
			local[key]=true; unique[species+":"+key]=true
			carriers[p.carrier]=true
			for lane in p.get("split",[]) if p.carrier=="compound" else [p]:
				for op in P.VM.Flow.operations(lane.get("vm",[])): operations[op.op]=true
		check(valid>=int(gate.minimum_legal_per_species),"fixed legal candidate floor "+species)
		check(norm(w.snapshot())==initial,"generator leaves world unchanged "+species)
		print("RANDOM_GENERATION ",JSON.stringify({"species":species,"seed":gate.seeds[index],"attempts":gate.attempts_per_species,"legal":valid,"unique":local.size(),"selected":blocks.size()}))
	check(unique.size()>=int(gate.minimum_unique_total),"fixed unique program floor")
	check(selected.size()==int(gate.runtime_cases),"every fixed block supplies a runtime sample")
	print("RANDOM_COVERAGE ",JSON.stringify({"unique":unique.size(),"carriers":carriers.keys(),"ops":operations.keys(),"selected":selected.size()}))
	for entry in selected:
		execute_sample(entry,int(gate.runtime_ticks))
	print("FROZEN_RANDOM_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func execute_sample(entry:Dictionary,ticks:int)->void:
	var label:String=entry.species+"/"+str(entry.seed)+"/"+str(entry.attempt)
	var p:Dictionary=entry.program
	var group:bool=P.Delivery.group_required(p) or P.Delivery.spread(p)
	var w:=cohort(entry.species,group)
	if w==null: check(false,"runtime fixture "+label); return
	var ab:=pair_from(w); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	print("RANDOM_CASE ",label," ",JSON.stringify(p))
	if p.get("condition")=="bound":
		var row:Dictionary=w.individual.species(a)
		var prep:Array=row.tutor_moves.filter(func(x):return RT.Secondary.rule(x).get("effect")=="trap")
		prep.sort()
		check(not prep.is_empty(),"legal real setup for conditional sample "+label)
		if not prep.is_empty():
			var u=w.individual.unit(a)
			check(u.learn_move(prep[0]),"actual learned prerequisite "+label)
			a.merge(u.state,true)
	var roots:=Cap.candidates(b).filter(func(x):return x.carrier in Cap.FORMS)
	if roots.is_empty(): check(false,"no legal opponent "+label); return
	var hold:Dictionary=roots[0].duplicate(true); hold.vm=[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]
	if group:
		hold.multi=true
		hold.split=[{"angle":0,"share":50},{"angle":5,"share":50}]
	if not P.configure(w,a,p) or not P.configure(w,b,hold):
		check(false,"native configuration "+label); return
	var s:Dictionary={}
	if group:
		var ids:Array=w.animals.keys(); ids.sort()
		if P.configure(w,w.animals[ids[2]],hold) and Combat.start_group(w,ids): s=w.duels[w.duel_of(a.uid)]
	else: s=start(w,a,b)
	if s.is_empty(): check(false,"native venue "+label); return
	var copy:Model=null; var paid:Dictionary={}; var terminal:Dictionary={}
	for i in range(ticks):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if paid.is_empty():
			var r:=releases(w).filter(func(e):return e.uid==a.uid and P.same_recipe(e.data.get("program",{}),p))
			if not r.is_empty():
				paid=r[0].data; copy=clone(w)
		if not paid.is_empty():
			var done:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("attack",-1)==paid.attack and not e.data.rt.get("branch_partial",false))
			if not done.is_empty(): terminal=done[0].data; break
		if not w.duels.has(s.id): break
	check(not paid.is_empty() and Stamina.valid_cost(paid,p.base),"real paid release "+label)
	check(not terminal.is_empty() and Stamina.valid_cost(terminal,p.base),"real terminal receipt "+label)
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact active and completed replay "+label)
	if not paid.is_empty():
		var matching:=releases(w).filter(func(e):return e.uid==a.uid and e.data.session==paid.session and e.data.attack==paid.attack)
		check(matching.size()==1,"one debit "+label)
		var bad:=w.snapshot()
		for e in bad.events:
			if e.uid==a.uid and e.kind=="rt_move_released" and e.data.attack==paid.attack: e.data.stamina_cost+=1; break
		var verifier:=clone(w)
		check(verifier!=null and not verifier.restore(bad),"forged paid debit refused "+label)
	print("RANDOM_RESULT ",JSON.stringify({"label":label,"paid":not paid.is_empty(),"terminal":not terminal.is_empty(),"effect":terminal.get("effect",""),"damage":terminal.get("damage",0)}))
