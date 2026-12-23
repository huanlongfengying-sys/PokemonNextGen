extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=P.Payload.Chemistry
func run()->void:
	var legacy:bool="--body-only" in OS.get_cmdline_user_args()
	var w:=fixture(); var ab:=pair(w,0.85,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var u=w.individual.unit(a); u.learn_move("BUGBITE",0); u.learn_move("STRINGSHOT"); u.learn_move("WATERGUN"); u.learn_move("THUNDERSHOCK",1); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("SHADOWBALL"); b.merge(u.state,true)
	var mix:Dictionary={"BUG":40,"WATER":40,"ELECTRIC":20}
	var materials:=C.compose(mix,840)
	var props:=C.Properties.properties(materials)
	print("MATERIAL ",materials," properties=",props)
	check(materials=={"wet_fiber":504,"charged_fiber":336} and C.total(materials)==840,"all real paid material units conserved in internal reactions")
	check(props.material_conductivity>=75 and props.material_moisture>=75 and props.material_cohesion>=75,"material holds multiple simultaneous physical properties")
	var p:Dictionary={"base":"BUGBITE","carrier":"part_contact","mix":mix,"materialize":true,"condition":{"op":"all","items":[{"op":"eq","metric":"visible","value":1},{"op":"lte","metric":"target_distance","value":64}]},"payload":[{"kind":"damage","share":40,"when":{"op":"gte","metric":"material_conductivity","value":75}},{"kind":"bind","share":60,"technique":"STRINGSHOT","when":{"op":"all","items":[{"op":"gte","metric":"material_moisture","value":75},{"op":"gte","metric":"material_cohesion","value":75}]}}]}
	p.vm=[{"op":"if","when":{"op":"gte","metric":"material_conductivity","value":75},"then":[{"op":"anchor"},{"op":"wait","ticks":2},{"op":"resume"},{"op":"velocity","percent":75},{"op":"track","rate":10}],"else":[{"op":"turn","degrees":90},{"op":"anchor"}]}]
	print("DIAG moves=",a.moves," types=",P.energy_types(w,a)," direct=",P.compile(p)," graph=",P.compile(P.graph_for(p))," knows=",P.knows(w,a,p)); check(P.same_recipe(p,P.compile(P.graph_for(p))) and P.knows(w,a,P.compile(p)),"single typed recipe composes anatomy, material, perception and effects")
	var invalid:=p.duplicate(true); invalid.payload[0].when.value=101
	check(P.compile(invalid).is_empty(),"impossible property threshold rejected")
	check(P.configure(w,a,p),"materialized body recipe admitted")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual target hold")
	print("reach=",RT.BodySkill.can_reach(a,b,"BUGBITE",p)); var s:=start(w,a,b); check(not s.is_empty(),"actual native body battle")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var receipt:Dictionary={}
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif releases(w).any(func(e):return e.uid==a.uid): copy=clone(w)
		var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_budget"))
		if not rows.is_empty(): receipt=rows[0].data; break
		if not w.duels.has(s.id): break
	print("CONTACT ",receipt)
	check(not receipt.is_empty() and receipt.damage>0 and receipt.rt.has("body") and receipt.rt.has("payload_bind") and Stamina.valid_cost(receipt,"BUGBITE"),"actual paid body contact applies both material-conditional effects")
	if not receipt.is_empty():
		var c:Dictionary=receipt.rt.body
		check(c.age>2 and c.trace.targets.size()==c.age,"actual timed local sweep with target observations")
		var duration:=P.Payload.binding_duration(p,receipt.rt.body,p.payload[1],100)
		check(duration>0 and duration<72 and receipt.rt.payload_bind.duration==duration,"material cohesion affects real holding duration")
		check(receipt.rt.payload_budget.rows.size()==2 and C.damage_recipe(p,receipt.rt.body).mix!=p.mix,"derived reaction properties and changed impact mix")
		var dry:=p.duplicate(true); dry.materialize=false
		dry.erase("materialize")
		check(P.Payload.active_rows(dry.payload,receipt.rt.body,receipt.rt,a,dry).is_empty(),"same contact with unreacted materials fails both property gates")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("payload_bind"): e.data.rt.payload_bind.duration+=1; break
		check(not Model.new().restore(bad),"forged material-dependent bind duration rejected")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"materialized body actual replay and restore")
	var rng:=RandomNumberGenerator.new(); rng.seed=167
	var generated:=0; var generated_body:=0; var sensors:=0; var combined:=0
	for i in range(160):
		var next:=P.GrammarResearch.build_any(rng,w,a,P,16,[])
		if not legacy and not next.is_empty() and (not P.VM.live_keys(next.get("vm",[])).is_empty() or not P.Payload.live_keys(next.get("payload",[])).is_empty()):
			sensors+=1
			if next.get("materialize",false) and next.has("vm"): combined+=1
			if not P.valid_program(next) or not P.knows(w,a,next): check(false,"illegal sensor grammar output")
		if next.get("carrier","")=="part_contact" and next.has("vm"):
			generated_body+=1
			if not P.valid_program(next) or not P.knows(w,a,next): check(false,"illegal generated anatomical program")
		if next.get("materialize",false):
			generated+=1
			if not P.valid_program(next) or not P.knows(w,a,next): check(false,"illegal material grammar output")
	check(generated>0,"generator autonomously constructs material-property programs")
	check(generated_body>0,"autonomous grammar generates anatomical instructions")
	if not legacy:check(sensors>0 and combined>0,"autonomous generator combines live sensing, material and motion")
	print("SENSOR_GENERATED ",sensors," combined=",combined)
	print("BODY_GENERATED ",generated_body)
	print("FRAMEWORK169_BODY_VM_QA " if legacy else "FRAMEWORK174_GENERATOR_QA ",checks," failed=",failures," generated=",generated)
	quit(0 if failures.is_empty() else 1)
