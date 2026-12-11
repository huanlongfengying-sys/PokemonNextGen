extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	for actor in actors:
		var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");actor.merge(u.state,true)
	var p:=P.compile({"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"payload":[{"kind":"perception","technique":"CAPABILITY_DISTORT","share":50},{"kind":"perception","technique":"CAPABILITY_IMPRINT","share":50}]})
	check(not p.is_empty() and P.compile(P.graph_for(p))==p,"canonical combined sensory recipe")
	check(P.configure(w,a,p),"native sensory recipe")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"vm":[{"op":"anchor"}]}),"native opponent")
	var s:=start(w,a,b);check(not s.is_empty(),"actual practice")
	if s.is_empty():quit(1);return
	for i in range(350):
		if not w.duels.has(s.id) or b.has("sensory_imprint"):break
		w.advance_realtime(Motor.DT)
	check(b.has("sensory_imprint"),"paid contact creates persistent sensory record")
	if not b.has("sensory_imprint"):quit(1);return
	var record:Dictionary=b.sensory_imprint;var sense=w.Birds.Life.Perception
	check(record.until==record.started+250 and releases(w).any(func(e):return e.uid==a.uid and Stamina.valid_cost(e.data,p.base)),"native paid bounded duration")
	check(clone(w)!=null,"active sensory state restores")
	Combat.finish(w,s.id,"interrupted")
	check(not sense.imprint(w,b).is_empty() and RT.Cognition.perceived_point(w,b,a).distance_to(Motor.point3(w,a))>1.0,"cross-session perception")
	var cue:Dictionary=sense.phantom(w,b,"vision")
	check(not cue.is_empty() and cue.virtual and cue.uid=="","observer-specific false cue without body")
	check(sense.phantom(w,a,"vision").is_empty(),"unaffected observer")
	check(not sense.phantom(w,b,"hearing").is_empty() and not sense.phantom(w,b,"scent").is_empty(),"shared hearing and scent cue")
	check(not sense.phantom(w,b,"touch").is_empty() and not sense.phantom(w,b,"taste").is_empty() and sense.perceived_pain(w,b)>=50.0,"subjective body sensation")
	var reaction:float=RT.Cognition.reaction_seconds(w,b)
	var hp:int=b.hp;var n:int=w.animals.size()
	var restored:=clone(w);check(restored!=null,"post-battle imprint restores")
	if restored!=null:
		var bad:=w.snapshot();bad.animals[b.uid].sensory_imprint.until+=500
		check(not restored.restore(bad),"forged duration rejected")
		bad=w.snapshot();bad.animals[b.uid].erase("sensory_imprint")
		check(not restored.restore(bad),"erased paid imprint rejected")
	w.Defense.clear(w,b,"qa")
	check(w.Defense.tick(w,b),"original defensive decision responds to imaginary cue")
	check(b.hp==hp and w.animals.size()==n,"no fake injury or spawned actor")
	w.minute=int(record.until)
	check(sense.imprint(w,b).is_empty() and sense.phantom(w,b,"vision").is_empty(),"expiry uses existing ecology clock")
	check(RT.Cognition.reaction_seconds(w,b)<reaction,"subjective pain changes native reaction, expiry restores it")
	check(clone(w)!=null,"expired imprint snapshot restores")
	print("SENSORY_IMPRINT_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
