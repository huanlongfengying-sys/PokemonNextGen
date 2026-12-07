extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var unit=w.individual.unit(b); unit.learn_move("SHADOWBALL",0); b.merge(unit.state,true)
	var p:Dictionary={"carrier":"compound","mix":{"BUG":100},"coalesce":true,"couple":true,"split":[]}
	for side in [-1,1]:
		p.split.append({"carrier":"net","share":50,"angle":side*135,"materialize":true,"vm":[{"op":"wait","ticks":14},{"op":"turn","degrees":side*90}],"after_fusion":[{"op":"turn","degrees":90},{"op":"turn","degrees":90},{"op":"velocity","percent":100},{"op":"track","rate":10}]})
	check(P.same_recipe(P.invention_graph(p),P.compile(p)) and P.configure(w,a,p),"compound fusion admitted")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"normal opposing recipe")
	if not a.has("skill_research"): quit(1); return
	check(Combat.start(w,a.uid,b.uid),"real spar")
	var id:=w.duel_of(a.uid)
	if id=="": quit(1); return
	Combat.tick(w)
	var s:Dictionary=w.duels[id]
	check(s.phase=="realtime" and RT.arm(w,s,a,b),"native paid cast")
	var copy:Model=null; var fused:=false; var done:=false
	for i in range(160):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		var events:=w.events.filter(func(e):return e.kind=="skill_carrier_collision_fused" and e.uid==a.uid)
		if not fused and not events.is_empty():
			fused=true; var d:Dictionary=events[0].data; print("FUSION ",d)
			check(d.sources.size()==2 and d.sources.all(func(x):return x.owner==a.uid and x.paid.session==id),"two lanes of original cast physically merge")
			check(d.units==720 and d.sources[0].branch!=d.sources[1].branch,"one conserved paid cast")
			copy=clone(w); check(copy!=null,"fusion state restores")
		if results(w).any(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows")):
			done=true; break
	check(fused and done,"real fusion and terminal")
	var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("carrier",{}).get("native",{}).get("resume",{}).get("fusion",false))
	print("PARTS ",parts)
	check(not parts.is_empty() and parts.all(func(e):return e.data.damage>0),"native post-fusion HP damage")
	check(releases(w).filter(func(e):return e.uid==a.uid).size()==1,"one original payment")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact replay")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="skill_carrier_collision_fused" and e.uid==a.uid: e.data.units+=1; break
	check(fused and clone(w)!=null and not Model.new().restore(bad),"forged fusion budget rejected")
	print("SCOPE234_LANE_FUSION ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
