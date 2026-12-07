extends "res://tools/qa_ecology_realtime_tackle.gd"
func run()->void:
	var w:=fixture(); var at:=point(w)
	var a:=add_actor(w,at,1.0); var b:=add_actor(w,at+Vector2i.RIGHT,0.0); var c:=add_actor(w,at+Vector2i(3,0),0.0)
	var u=w.individual.unit(a); u.learn_move("SHADOWBALL"); u.learn_move("BUGBITE",0); a.merge(u.state,true)
	check(RT.Program.configure(w,a,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100}}),"actual ranged recipe")
	check(a.relationships.is_empty() and b.relationships.is_empty(),"unrelated actors")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=at; root.add_child(scene)
	await process_frame
	scene.selected=a.uid
	var e:=InputEventKey.new(); e.keycode=KEY_G; e.pressed=true
	var before:=int(b.hp)+int(c.hp)
	scene._unhandled_key_input(e)
	check(w.rampage_ids.has(a.uid),"G key activates selected animal")
	check(w.rampage_ids.size()==1 and int(b.hp)+int(c.hp)==before and hits(w).is_empty(),"toggle alone does not damage anyone")
	var first:=""; var second:=""; var seen:Array=[]; var saved:=false; var actual:=false
	for i in range(2500):
		w.advance_realtime(Motor.DT)
		var starts:=w.events.filter(func(row):return row.kind=="rampage_bout_started" and row.uid==a.uid)
		for row in starts:
			if row.data.target not in seen: seen.append(row.data.target)
		if first=="" and not starts.is_empty():
			first=starts[0].data.session
			check(starts[0].data.target==b.uid and w.duels[first].rampage==a.uid,"nearest stranger enters real duel without consent")
		if not saved and not first.is_empty() and releases(w).any(func(row):return row.uid==a.uid and row.data.session==first):
			saved=true; check(clone(w)!=null,"active paid rampage battle reload")
		if hits(w).any(func(row):return row.data.attacker==a.uid and row.data.session==first): actual=true
		if seen.size()>=2: second=w.duel_of(a.uid); break
	check(actual and releases(w).any(func(row):return row.uid==a.uid and Stamina.valid_cost(row.data,row.data.move)),"actual paid collision causes damage")
	check(b.uid in seen and c.uid in seen and second!="" and second!=first,"naturally retargets another encountered creature")
	scene._unhandled_key_input(e)
	check(not w.rampage_ids.has(a.uid) and w.duel_of(a.uid)=="","G disables and ends only rampage duel")
	check(clone(w)!=null,"completed rampage receipts restore")
	scene.free()
	print("FRAMEWORK176_RAMPAGE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
