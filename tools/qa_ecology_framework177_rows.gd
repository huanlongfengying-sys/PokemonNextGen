extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const VM=P.VM
func run()->void:
	for base in ["BUGBITE","SHADOWBALL"]: exercise(base)
	check(not VM.Flow.matches({"op":"not","item":{"op":"eq","metric":"visible","value":1}},{}),"missing observation cannot authorize a negative condition")
	print("FRAMEWORK172_LIVE_QA " if "--single-rows" in OS.get_cmdline_user_args() else "FRAMEWORK177_ROWS_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func exercise(base:String)->void:
	var w:=fixture(); var ab:=pair(w,1.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var u=w.individual.unit(a); u.learn_move(base,0); u.learn_move("STRINGSHOT"); u.learn_move("WATERGUN"); u.learn_move("THUNDERSHOCK",1); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("STRINGSHOT",0); b.merge(u.state,true)
	var p:Dictionary={"base":base,"carrier":"part_contact" if base=="BUGBITE" else "ball","mix":{"BUG":40,"WATER":40,"ELECTRIC":20},"materialize":true,"vm":[{"op":"contact_off"},{"op":"anchor"},{"op":"await","when":{"op":"all","items":[{"op":"eq","metric":"self_bound","value":1},{"op":"gte","metric":"material_conductivity","value":75}]},"timeout":10,"then":[{"op":"resume"},{"op":"contact_on"},{"op":"track","rate":10}],"else":[{"op":"contact_off"}]}],"payload":[{"kind":"damage","share":20},{"kind":"damage","share":20,"when":{"op":"eq","metric":"self_bound","value":1}},{"kind":"damage","share":10,"when":{"op":"eq","metric":"self_bound","value":0}},{"kind":"bind","share":20,"technique":"STRINGSHOT","when":{"op":"gte","metric":"material_cohesion","value":75}},{"kind":"bind","share":30,"technique":"STRINGSHOT","when":{"op":"eq","metric":"self_bound","value":1}}]}
	var single:bool="--single-rows" in OS.get_cmdline_user_args()
	if single:p.payload=[{"kind":"damage","share":40},{"kind":"bind","share":60,"technique":"STRINGSHOT","when":{"op":"gte","metric":"material_cohesion","value":75}}]
	check(P.configure(w,a,p) and P.same_recipe(P.compile(P.graph_for(p)),p),base+" live sensor + material contact window recipe")
	check(P.configure(w,b,{"base":"STRINGSHOT","carrier":"net","mix":{"BUG":100},"delay":3}),base+" actual delayed binding partner")
	var s:=start(w,a,b)
	check(not s.is_empty(),base+" admitted battle")
	if s.is_empty(): return
	var copy:Model=null; var receipt:Dictionary={}; var active:=false
	for i in range(300):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not active and m.phase=="dash" and m.age>=2:
			active=true; copy=clone(w)
			check(copy!=null and results(w).filter(func(e):return e.uid==a.uid).is_empty(),base+" mid-window no early damage and save")
		var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.reason=="contact" and e.data.move==base)
		if not rows.is_empty(): receipt=rows[0].data; break
	check(not receipt.is_empty(),base+" actual contact after opponent binds source")
	if receipt.is_empty():
		print("DIAG ",base," releases=",releases(w)," results=",results(w))
		return
	var c:Dictionary=receipt.rt.get("body",receipt.rt.get("carrier",{})); var tr:Dictionary=c.get("trace",{})
	print("LIVE ",base," age=",c.age," samples=",tr.get("sensors",[])," damage=",receipt.damage)
	var samples:Array=tr.get("sensors",[])
	check(samples.size()==int(c.age) and samples[0].self_bound==0 and samples.back().self_bound==1,base+" actual observation changes while program executes")
	var incoming:=results(w).filter(func(e):return e.uid==b.uid and e.data.move=="STRINGSHOT" and e.data.rt.reason=="contact")
	check(not incoming.is_empty() and incoming[0].data.rt.tick<=receipt.rt.tick and receipt.damage>0 and receipt.rt.has("payload_bind") and Stamina.valid_cost(receipt,base),base+" native binding precedes material damage and new binding")
	if base=="SHADOWBALL":
		for e in w.events:
			if e.kind not in ["hit","battle_action"] or not e.data.has("rt"): continue
			var d:Dictionary=JSON.parse_string(JSON.stringify(e.data)); var aa:Dictionary=w.animals[d.attacker if e.kind=="hit" else e.uid]; var bb:Dictionary=w.animals[e.uid if e.kind=="hit" else d.target]; print("PROOF ",e.kind," ",d.move," valid= ",RT.valid_proof(w,d,aa,bb,e.kind=="hit" or d.get("effect")=="damage")," carrier ",d.rt.get("carrier",{})," branch ",RT.Carrier.branch_matches(d.rt.carrier,d.program) if d.rt.has("carrier") else false)
		var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot())); print("RECEIPTS ",Combat.valid_receipts(w,snap.events,snap.animals,snap.totals,int(snap.minute))," BRANCH ",P.Branch.valid_history(snap.duels,snap.events)," DUELS ",Combat.valid(w,snap.duels,snap.animals,int(snap.minute),int(snap.next_duel))," research ",P.valid_research_receipts(snap.animals,snap.events))
	if not single:
		var budget:Dictionary=receipt.rt.payload_budget
		check(budget.rows.size()==4 and P.Payload.aggregate_row(budget.rows,"damage").share==40 and P.Payload.aggregate_row(budget.rows,"bind").share==50,base+" same-kind conditional rows sum only matching shares")
		check(receipt.damage==floori(float(budget.potential)*0.4) and receipt.rt.payload_bind.duration==P.Payload.binding_duration(p,c,{"share":50},100),base+" one physical hit and one accumulated binding")
	var final_copy:=clone(w); print("REPLAY ",base," same=",copy!=null and norm(copy.snapshot())==norm(w.snapshot())," final=",final_copy!=null); if copy!=null and norm(copy.snapshot())!=norm(w.snapshot()):
		for k in w.snapshot():
			if norm(w.snapshot()[k])!=norm(copy.snapshot()[k]): print("DIFF ",k)
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and final_copy!=null,base+" exact sensor trace restore")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.uid==a.uid and e.kind in ["battle_action","hit"] and e.data.get("rt",{}).has("payload_budget"):
			var q:Dictionary=e.data.rt.get("body",e.data.rt.get("carrier",{}))
			for row in q.get("trace",{}).get("sensors",[]): row.self_bound=0
	check(not Model.new().restore(bad),base+" never-open contact trace cannot prove actual damage")
