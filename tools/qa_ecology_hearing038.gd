extends "res://tools/qa_ecology_realtime_tackle.gd"
const Cognition=preload("res://runtime/ecology/ecology_combat_cognition.gd")
func put(a:Dictionary,p:Vector2)->void:
	a.cell=[roundi(p.x/32.0),roundi(p.y/32.0)]
	a.rt_position=Motor.pack(p)
func fixed_step_case()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0)
	var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var s:=start(w,a,b)
	if s.is_empty(): check(false,"fixed step session"); return
	var em:Dictionary=s.rt.motors[a.uid]; var re:Dictionary=s.rt.motors[b.uid]
	em.phase="ready"; re.phase="ready"; a.direction=6
	if not RT.arm(w,s,a,b): check(false,"fixed step arm"); return
	# Controlled geometry before simulation resumes; no runtime teleport.
	put(b,Motor.point(a)+Vector2(42,0)); b.direction=6
	var restored:Model=null; var consistent:=true; var heard:=false; var turned:=false
	for i in range(100):
		w.advance_realtime(Motor.DT)
		if restored!=null:
			restored.advance_realtime(Motor.DT)
			consistent=consistent and norm(restored.snapshot())==norm(w.snapshot())
		if re.has("auditory") and not heard:
			heard=true
			restored=clone(w)
			check(restored!=null and norm(restored.snapshot())==norm(w.snapshot()),"fixed-step pending sound survives JSON reload")
			if restored!=null:
				var forged:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
				forged.duels[s.id].rt.motors[b.uid].auditory.bearing=3
				check(not restored.restore(forged) and norm(restored.snapshot())==norm(w.snapshot()),"invalid saved bearing rejected transactionally")
		if re.get("auditory",{}).get("turned",false): turned=true
		if not w.duels.has(s.id): break
	check(heard,"actual fixed-step release generates rear hearing")
	check(turned,"actual fixed-step reaction turns toward sound")
	check(restored!=null and consistent,"auditory continuation deterministic")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0)
	var source:Dictionary=actors[0]; var listener:Dictionary=actors[1]
	var s:=start(w,source,listener)
	check(not s.is_empty(),"real duel started")
	if s.is_empty(): quit(1); return
	var emitter:Dictionary=s.rt.motors[source.uid]
	var receiver:Dictionary=s.rt.motors[listener.uid]
	emitter.phase="ready"; receiver.phase="ready"; source.direction=6
	check(RT.arm(w,s,source,listener),"actual attack armed")
	var before:=Stamina.units(source)
	check(Cognition.heard_bearing(w,s,listener,source,emitter)==0,"silent windup emits no cue")
	check(RT.launch(w,s,source,emitter) and Stamina.units(source)<before,"actual paid release")
	var at:=Motor.point(source)
	put(listener,at+Vector2(48,0)); listener.direction=6
	check(not Cognition.visible(w,listener,source),"rear source initially invisible")
	check(Cognition.heard_bearing(w,s,listener,source,emitter)==4,"rear sound bearing points left")
	Cognition.observe(w,s,listener,source)
	var cue:Dictionary=receiver.get("auditory",{})
	check(not cue.is_empty() and not receiver.has("threat") and listener.direction==6,"sound records direction without vision or instant reaction")
	if cue.is_empty(): quit(1); return
	check(cue.size()==6 and not cue.has("origin") and not cue.has("heading"),"no exact enemy coordinates or attack heading in sound cue")
	check(Cognition.valid_threat(receiver,int(s.rt.ticks)),"auditory state validates")
	var bad:=receiver.duplicate(true); bad.auditory.bearing=3
	check(not Cognition.valid_threat(bad,int(s.rt.ticks)),"forged noncardinal bearing rejected")
	bad=receiver.duplicate(true); bad.auditory.turned=true
	check(not Cognition.valid_threat(bad,int(s.rt.ticks)),"forged early turn rejected")
	s.rt.ticks=int(cue.react)-1
	Cognition.observe(w,s,listener,source)
	check(listener.direction==6 and not cue.turned,"reaction latency enforced")
	s.rt.ticks=int(cue.react)
	Cognition.observe(w,s,listener,source)
	check(listener.direction==4 and cue.turned and not receiver.has("threat"),"turns to investigate before visual identification")
	Cognition.observe(w,s,listener,source)
	check(Cognition.visible(w,listener,source) and receiver.has("threat"),"subsequent actual sight identifies cue")
	s.rt.ticks=int(emitter.attack.start)
	put(listener,at+Vector2(160,0))
	check(Cognition.heard_bearing(w,s,listener,source,emitter)==0,"outside sound radius")
	put(listener,at+Vector2(48,0))
	s.rt.ticks=int(emitter.attack.start)+Cognition.SOUND_TICKS+1
	check(Cognition.heard_bearing(w,s,listener,source,emitter)==0,"sound expires")
	s.rt.ticks=int(emitter.attack.start)
	listener.underground={"cave":"nonexistent","cell":[1,1]}
	check(Cognition.heard_bearing(w,s,listener,source,emitter)==0,"no cross-layer hearing")
	listener.erase("underground")
	var fake:=emitter.duplicate(true); fake.attack={}
	check(Cognition.heard_bearing(w,s,listener,source,fake)==0,"unpaid animation cannot emit authoritative cue")
	var found:=false
	for r in w.resources.values():
		if r.kind!="tree": continue
		var root:=Vector2(w.pos(r.cell))*32.0
		if not w.walkable(w.pos(r.cell)+Vector2i.LEFT) or not w.walkable(w.pos(r.cell)+Vector2i.RIGHT): continue
		put(source,root+Vector2(-24,0)); put(listener,root+Vector2(24,0)); listener.direction=4
		if Cognition.visible(w,listener,source): continue
		found=true
		check(Cognition.heard_bearing(w,s,listener,source,emitter)==4,"near real tree occlusion attenuates but does not erase sound")
		put(source,root+Vector2(-40,0)); put(listener,root+Vector2(40,0))
		check(not Cognition.visible(w,listener,source) and Cognition.heard_bearing(w,s,listener,source,emitter)==0,"far real tree occlusion blocks sound")
		break
	check(found,"actual intervening tree located")
	fixed_step_case()
	print("HEARING038 ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)