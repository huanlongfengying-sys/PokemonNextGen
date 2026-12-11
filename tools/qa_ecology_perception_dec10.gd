extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	for technique in ["CAPABILITY_DISTORT","CAPABILITY_OBSCURE"]:
		var w:=fixture();w.continuous_ground_enabled=true
		var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
		for actor in actors:
			var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");actor.merge(u.state,true)
		var raw:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"payload":[{"kind":"perception","technique":technique,"share":100}]}
		var p:=P.compile(raw)
		check(not p.is_empty() and P.compile(P.graph_for(p))==p,"generic effect compiles "+technique)
		var editor=load("res://runtime/ecology/ecology_skill_editor.gd").new()
		root.add_child(editor);await process_frame
		editor.open_for(w,a);editor.set_recipe(p);editor.refresh();editor.open_payload()
		var label:String=P.Operations.INNATE_EFFECTS[technique].label
		var buttons:Array=editor.payload_dialog.find_children("*","Button",true,false).filter(func(node):return node.text==label)
		check(buttons.size()==1,"registry creates actual localized editor control")
		if buttons.size()==1:
			buttons[0].pressed.emit()
			editor.payload_dialog.confirmed.emit()
			check(editor.draft()==p,"editor compiles same native perception recipe")
		editor.queue_free();await process_frame
		check(P.configure(w,a,p),"qualified effect configuration")
		check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"vm":[{"op":"anchor"}]}),"opponent native config")
		var s:=start(w,a,b);check(not s.is_empty(),"actual spar")
		if s.is_empty():continue
		var events:Array=[]
		for i in range(300):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
			events=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_perception"))
			if not events.is_empty():break
		check(not events.is_empty(),"paid real contact changes perception "+technique)
		if events.is_empty():continue
		var d:Dictionary=events[0].data
		check(Stamina.valid_cost(d,p.base) and d.damage==0,"no free damage, native paid receipt")
		var actual:=Motor.point3(w,a);var seen:=RT.Cognition.perceived_point(w,b,a)
		check(Motor.point3(w,a)==actual and RT.Cognition.perceived_point(w,a,b)==Motor.point3(w,b),"asymmetric perception, physical truth unchanged")
		if technique=="CAPABILITY_DISTORT":
			check(seen.distance_to(actual)>5.0,"observer sees displaced source")
		else:check(not RT.Cognition.visible(w,b,a),"observer cannot see masked source")
		var copy:=clone(w);check(copy!=null,"active sensory state restores")
		if copy!=null:
			for i in range(12):
				w.advance_realtime(Motor.DT);copy.advance_realtime(Motor.DT)
			check(norm(copy.snapshot())==norm(w.snapshot()),"deterministic sensory continuation")
			var directed:=false
			var masked_arm:=false
			var aa:Dictionary=copy.animals[a.uid];var bb:Dictionary=copy.animals[b.uid]
			for i in range(140):
				if not copy.duels.has(s.id):break
				var battle:Dictionary=copy.duels[s.id]
				var motor:Dictionary=battle.rt.motors[bb.uid]
				if RT.Cognition.perception(copy,bb,aa).is_empty():break
				if motor.phase=="ready":
					var actual_dir:Vector2=(Motor.point(aa)-Motor.point(bb)).normalized()
					var seen_dir:Vector2=(RT.Cognition.perceived_flat(copy,bb,aa)-Motor.point(bb)).normalized()
					if technique=="CAPABILITY_DISTORT" and RT.arm(copy,battle,bb,aa):
						var heading:=Motor.unpack(motor.heading)
						directed=heading.dot(seen_dir)>0.999 and heading.dot(actual_dir)<0.5
						break
					elif technique=="CAPABILITY_OBSCURE":
						masked_arm=not RT.arm(copy,battle,bb,aa)
						break
				copy.advance_realtime(Motor.DT)
			check(directed if technique=="CAPABILITY_DISTORT" else masked_arm,"native AI arms toward false point or refuses masked target")
		var bad:=w.snapshot()
		if bad.duels.has(s.id):
			bad.duels[s.id].rt.motors[b.uid].perception.turn=1
			check(not Model.new().restore(bad),"forged sensory transform rejected")
		if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
		check(RT.Cognition.perceived_point(w,b,a)==Motor.point3(w,a),"effect ends with session")
		check(clone(w)!=null,"historical effect restores")
	print("PERCEPTION_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
