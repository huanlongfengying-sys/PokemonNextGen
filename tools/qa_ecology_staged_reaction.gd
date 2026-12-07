extends "res://tools/qa_ecology_framework140_world_components.gd"
const C=P.Payload.Chemistry
const MIX={"BUG":40,"WATER":40,"ELECTRIC":20}
func run()->void:
	var p:Dictionary={"base":"BUGBITE","carrier":"part_contact","mix":MIX,"materialize":true,"reaction_interval":2,"payload":[{"kind":"damage","share":100}]}
	var stages:=C.stages(p,840)
	print("REACTION_STAGES ",stages)
	check(stages.size()==3 and stages.all(func(m):return C.total(m)==840),"three chemical stages conserve all paid material units")
	check(stages[1].has("wet_fiber") and stages[2].has("charged_fiber"),"reaction product participates in next stage")
	var a0:=C.properties(p,{},0); var a1:=C.properties(p,{},2); var a2:=C.properties(p,{},4)
	check(a0.material_conductivity<a1.material_conductivity and a1.material_conductivity<a2.material_conductivity,"conductivity evolves before and after second reaction")
	check(C.damage_recipe(p,{"age":1}).mix!=C.damage_recipe(p,{"age":5}).mix,"same paid release changes impact mix")
	var wide:Dictionary=p.duplicate(true); wide.mix={"FIRE":20,"WATER":20,"ICE":20,"ELECTRIC":20,"BUG":20}
	check(P.same_recipe(wide,P.graph_for(wide)),"five-way energy mixture survives public graph roundtrip")
	wide.mix={}
	for t in P.TYPES: wide.mix[t]=5
	wide.mix.BUG=15
	check(wide.mix.size()==18 and P.same_recipe(wide,P.graph_for(wide)),"all eighteen distinct energy types compile and graph roundtrip")
	for base in ["BUGBITE","SHADOWBALL"]: exercise(base)
	field_case()
	print("STAGED_REACTION_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func teach(w:Model,a:Dictionary,base:String)->void:
	var u=w.individual.unit(a); u.learn_move(base,0); u.learn_move("STRINGSHOT"); u.learn_move("WATERGUN"); u.learn_move("THUNDERSHOCK",1); a.merge(u.state,true)
func exercise(base:String)->void:
	var w:=fixture(); var ab:=pair(w,0.85,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	teach(w,a,base)
	if base=="SHADOWBALL":
		var rng:=RandomNumberGenerator.new(); rng.seed=721
		var wide_count:=0
		for i in range(100):
			var generated:=P.GrammarResearch.build(rng,w,a,P,10,[],base)
			if not generated.is_empty() and generated.mix.size()>3 and P.knows(w,a,generated): wide_count+=1
		print("WIDE_GENERATED ",wide_count)
		check(wide_count>0,"autonomous generator produces legal four-plus element recipes")
	var u=w.individual.unit(b); u.learn_move("SHADOWBALL"); b.merge(u.state,true)
	var p:Dictionary={"base":base,"carrier":"part_contact" if base=="BUGBITE" else "ball","mix":MIX,"materialize":true,"reaction_interval":2,"payload":[{"kind":"damage","share":40,"when":{"op":"gte","metric":"material_conductivity","value":75}},{"kind":"bind","share":60,"technique":"STRINGSHOT","when":{"op":"gte","metric":"material_cohesion","value":75}}],"vm":[{"op":"contact_off"},{"op":"anchor"},{"op":"await","when":{"op":"all","items":[{"op":"gte","metric":"material_conductivity","value":75},{"op":"gte","metric":"self_hp","value":70}]},"timeout":8,"then":[{"op":"motion","param":"velocity","value":{"metric":"material_conductivity"}},{"op":"resume"},{"op":"contact_on"},{"op":"track","rate":10}],"else":[{"op":"contact_off"}]}]}
	check(P.same_recipe(p,P.graph_for(p)) and P.knows(w,a,P.compile(p)),base+" compiled timed chemistry plus live sensor and body/carrier motion")
	check(P.configure(w,a,p) and P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),base+" native research and opponent")
	var s:=start(w,a,b); check(not s.is_empty(),base+" real fight admitted")
	if s.is_empty(): return
	var copy:Model=null; var receipt:Dictionary={}; var attempted:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		if not attempted and s.rt.motors[a.uid].phase=="dash":
			attempted=true; copy=clone(w); check(copy!=null,base+" active cast restore before reaction")
		var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_budget"))
		if not rows.is_empty(): receipt=rows[0].data; break
	check(not receipt.is_empty() and receipt.damage>0 and receipt.rt.has("payload_bind") and Stamina.valid_cost(receipt,base),base+" real contact uses evolved material properties")
	if not receipt.is_empty():
		var c:Dictionary=receipt.rt.get("body",receipt.rt.get("carrier",{})); print("CONTACT ",base," age=",c.age," materials=",C.contact_material(p,{},C.contact_tick(c))," damage=",receipt.damage)
		check(c.age>=5 and C.properties(p,{},C.contact_tick(c)).material_conductivity>=75,base+" contact only after sequential reactions")
		check(receipt.rt.payload_bind.duration==P.Payload.binding_duration(p,c,p.payload[1],100),base+" same stage controls binding strength")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("payload_bind"): e.data.rt.payload_bind.duration+=1; break
		check(not Model.new().restore(bad),base+" rejects forged stage effect")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,base+" exact stage replay and final restore")
func field_case()->void:
	var w:=fixture(); w.rng.seed=20261205; var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	teach(w,a,"SHADOWBALL")
	var u=w.individual.unit(b); u.learn_move("SHADOWBALL"); b.merge(u.state,true)
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"world field native partner")
	var p:=recipe([{"kind":"damage","share":100,"when":{"op":"gte","metric":"material_conductivity","value":75}}],2,8,MIX)
	p.materialize=true; p.reaction_interval=5
	check(P.knows(w,a,P.compile(p)),"timed material world field legal")
	var v:=collect(w,a,b,p); check(not v.is_empty(),"paid world field persists across material stages")
	if v.is_empty(): return
	var early:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_budget"))
	var late:Array=v.pulses.filter(func(e):return e.data.has("effects"))
	print("FIELD_STAGE ",early," ",late)
	check(not early.is_empty() and early[0].data.rt.payload_budget.rows.is_empty() and not late.is_empty() and late[0].data.effects.payload_budget.rows.size()==1 and late[0].data.damage>0,"same source rejects early pulse then reacts and damages later")
	check(v.replay and v.restore,"timed field exact replay and restore")
