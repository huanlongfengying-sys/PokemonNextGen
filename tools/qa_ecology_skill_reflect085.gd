extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
func run()->void:
	var mode:="base"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--case="):mode=arg.trim_prefix("--case=")
	if mode not in ["base","bounce","compound"]:quit(2);return
	var shape:="net" if mode=="compound" else "ball"
	var trace_key:="compound_traces" if mode=="compound" else "vm_traces"
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var chosen:=false
	for r in w.resources.values():
		if not w.Entities.solid(r): continue
		var wall:=w.pos(r.cell)
		for d in w.DIRS:
			var at:Vector2i=wall+d; var side:=Vector2i(-d.y,d.x); var other:=at+side
			if not w.walkable(at) or not w.walkable(other) or not w.SpatialMotion.landing_clear(w,a,at) or not w.SpatialMotion.landing_clear(w,b,other): continue
			if not C.terrain_clear(w,Vector2(at*32),Vector2(other*32),shape): continue
			if C.terrain_clear(w,Vector2(at*32),Vector2(wall*32),shape): continue
			a.cell=w.xy(at); b.cell=w.xy(other)
			var venue:=Combat.venue(w,a,b)
			if venue.size()==2 and venue[0]==a.cell and venue[1]==b.cell:
				chosen=true; break
		if chosen: break
	check(chosen,"natural solid geometry and legal spar venue")
	if not chosen: quit(1); return
	for v in actors:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL")
		if mode=="bounce":u.learn_move("STRINGSHOT");u.learn_move("GUST")
		v.merge(u.state,true)
	var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"turn","degrees":90},{"op":"reflect","count":1},{"op":"wait","ticks":12},{"op":"track","rate":10}]}
	if mode=="bounce":p.vm=[{"op":"turn","degrees":90},{"op":"reflect","count":1},{"op":"after_bounce","count":1},{"op":"shape","form":"line"},{"op":"track","rate":10}]
	elif mode=="compound":p={"carrier":"compound","mix":{"BUG":100},"split":[{"carrier":"net","angle":0,"share":50,"vm":p.vm},{"carrier":"part_contact","part":"mouth","angle":0,"share":50}]}
	check(P.configure(w,a,p),"reflection program admitted")
	var hold:Dictionary={"base":"SHADOWBALL","carrier":shape,"mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	check(P.configure(w,b,hold),"controlled opposing carrier")
	var s:=start(w,a,b); check(not s.is_empty(),"real spar")
	if s.is_empty(): quit(1); return
	var reflected:=false; var copy:Model=null; var replay:=false;var converted:=false
	for i in range(1100):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.phase=="dash" and m.attack.get(trace_key,{}).has("0") and not m.attack[trace_key]["0"].bounces.is_empty():
			if not reflected:
				reflected=true; copy=clone(w)
				check(copy!=null,"reflection state reloads")
				var child:=C.branch_attack(m.attack,0); var row:Dictionary=child.trace.bounces[0]
				var h:=Motor.unpack(m.heading); var n:=int(row.age)
				check(C.point(child,h,n).distance_to(C.point(child,h,n-1))<0.001,"actual collision halts step without crossing wall")
				print("TRACE ",child.trace," age=",m.age," shape=",C.VM.trace_shape(child.trace,int(m.age)))
				var prior:Dictionary={"targets":child.trace.targets,"bounces":[]}
				var before:=child.duplicate(false); before.trace=prior
				var f:=C.point(before,h,n-1); var t:=C.point(before,h,n)
				print("FACE ",C.box_face(f,t,Motor.unpack(row.cell)*32.0,Motor.unpack(row.extent))," row=",row," f=",f," t=",t)
				check(C.valid_trace(child,int(m.age),h),"real reflection geometry")
				if copy!=null:
					var forged:=w.snapshot(); forged.duels[s.id].rt.motors[a.uid].attack[trace_key]["0"].bounces[0].normal=[0,0]
					check(not copy.restore(forged),"forged reflection normal refused")
			elif copy!=null:
				replay=norm(copy.snapshot())==norm(w.snapshot())
				if mode=="bounce":converted=C.current_shape(C.branch_attack(m.attack,0),int(m.age))=="line"
				break
	check(reflected and w.events.any(func(e):return e.kind=="skill_reflected" and e.uid==a.uid),"actual terrain reflection event")
	check(replay,"post-reflection motion deterministic")
	if mode=="bounce":check(converted,"actual bounce triggers next shape instruction")
	print("SCOPE234_COMPOUND_REFLECT " if mode=="compound" else "REFLECT085_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
