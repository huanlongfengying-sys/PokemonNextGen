extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	for moving in [false,true]:
		var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
		for p in actors:
			var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); p.merge(u.state,true)
		var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"payload":[{"kind":"damage","share":50},{"kind":"bind","share":50,"technique":"STRINGSHOT"}],"delivery":{"mode":"attach","interval":12,"count":3},"multi":true}
		if moving: recipe.vm=[{"op":"track","rate":10}]
		check(P.compile(P.graph_for(recipe))==recipe and P.configure(w,a,recipe),"attach recipe "+str(moving))
		check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"opponent")
		if moving:
			b.nature="TIMID"; b.contest.smart=255; b.energy=98.0
			# The actual cognition motor is free to dodge after detecting intent.
			b.direction=4; a.direction=6
		var s:=start(w,a,b); check(not s.is_empty(),"actual spar")
		if s.is_empty(): continue
		if moving: check(RT.arm(w,s,a,b),"observed paid attack intent before target decision")
		var copy:Model=null; var attempted:=false; var terminal:Dictionary={}; var first_point:=Vector2.ZERO; var moved:=false; var visual:=false
		for i in range(1000):
			w.advance_realtime(Motor.DT)
			if copy!=null: copy.advance_realtime(Motor.DT)
			if not w.duels.has(s.id): break
			var m:Dictionary=s.rt.motors[a.uid]
			if m.attack.get("branch_rows",[]).size()>=1:
				var source:=P.Delivery.anchor(w,m,0)
				if not attempted:
					attempted=true; first_point=Motor.point(b); copy=clone(w)
					check(copy!=null,"physical attachment restores in flight")
				if not source.is_empty():
					var center:=P.Delivery.attached_center(source,Motor.point(b))
					var points:=RT.Carrier.visual_points(m,w)
					visual=visual or (points.size()==1 and points[0].distance_to(center)<0.001)
					moved=moved or Motor.point(b).distance_to(first_point)>0.1
			var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
			if not found.is_empty(): terminal=found[0].data; break
		check(not terminal.is_empty(),"terminal attachment result")
		if terminal.is_empty(): continue
		var part:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
		print("ATTACH moving=",moving," target_moved=",moved," parts=",part.size()," ",terminal)
		check(part.size()==3 and terminal.rt.branch_rows.size()==3 and terminal.rt.branch_rows.all(func(x):return x.effect not in ["miss","immune"]),"actual attached pulse hits")
		check(visual,"visual carrier follows actual attached point")
		if moving: check(moved,"target truly moves while attached")
		if part.size()==3:
			check(part[1].data.rt.carrier.attachment.serial==part[0].data.serial and part[2].data.rt.carrier.attachment.serial==part[0].data.serial,"actual original hit anchors later pulses")
			check(part[1].data.rt.tick-part[0].data.rt.tick==12 and part[2].data.rt.tick-part[1].data.rt.tick==12,"actual attachment interval")
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.get("carrier",{}).has("attachment"):
					e.data.rt.carrier.attachment.center[0]+=50; break
			check(not Model.new().restore(bad),"forged attached position refused")
		var fresh:=clone(w)
		if copy!=null and norm(copy.snapshot())!=norm(w.snapshot()):
			var f:=FileAccess.open("res://.motion-unification/skill096/original.json",FileAccess.WRITE); f.store_string(norm(w.snapshot())); f.close()
			f=FileAccess.open("res://.motion-unification/skill096/replay.json",FileAccess.WRITE); f.store_string(norm(copy.snapshot())); f.close()
		var snapshot:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
		print("ATTACH_REPLAY same=",copy!=null and norm(copy.snapshot())==norm(w.snapshot())," fresh=",fresh!=null," history=",P.Branch.valid_history(snapshot.duels,snapshot.events)," receipts=",Combat.valid_receipts(w,snapshot.events,snapshot.animals,snapshot.totals,int(snapshot.minute)))
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and fresh!=null,"deterministic attachment replay")
	print("SKILL096_ATTACH_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
