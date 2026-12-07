extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var c:=add_actor(w,w.pos(a.cell)+Vector2i.DOWN,0.5); actors.append(c)
	var ids:Array=[]
	for p in actors:
		ids.append(p.uid)
		for q in actors:
			if p.uid!=q.uid: p.relationships[q.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	var u=w.individual.unit(a); u.learn_move("EARTHQUAKE"); a.merge(u.state,true)
	var recipe={"base":"EARTHQUAKE","carrier":"area","mix":{"GROUND":100}}
	check(P.configure(w,a,recipe),"learned area recipe")
	check(not Combat.start_group(w,[a.uid,b.uid,b.uid]),"duplicate actor denied")
	check(Combat.start_group(w,ids),"three eligible mutually willing actual actors")
	var id:String=w.duel_of(a.uid)
	if id=="": quit(1); return
	var s:Dictionary=w.duels[id]
	check(w.duel_of(b.uid)==id and w.duel_of(c.uid)==id and s.rt.motors.size()==3,"one shared session three motors")
	check(clone(w)!=null,"group admission restores")
	var extra:=add_actor(w,w.pos(a.cell)+Vector2i(2,0),0.5)
	check(not RT.Area.safe(w,s,a,recipe),"nonparticipant inside radius blocks release")
	w.animals.erase(extra.uid)
	var copy:Model=null; var saved:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saved and releases(w).any(func(e):return e.data.move=="EARTHQUAKE"):
			saved=true; copy=clone(w)
		if results(w).any(func(e):return e.uid==a.uid and e.data.effect=="area_multi") or not w.duels.has(id): break
	var rs:=results(w).filter(func(e):return e.uid==a.uid and e.data.effect=="area_multi")
	check(not rs.is_empty(),"actual group area resolves")
	if not rs.is_empty():
		var d:Dictionary=rs[0].data
		check(d.rt.area_hits.size()==2 and d.rt.area_hits[0].target!=d.rt.area_hits[1].target,"one wave removes HP from two actual distinct targets")
		check(RT.Group.actual_rows(w.events,d.rt.area_hits,a.uid,id,int(d.rt.attack),d.move) and RT.Group.total(d.rt.area_hits)==d.area_damage,"real hit receipts sum")
		check(releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==d.rt.attack).size()==1 and Stamina.valid_cost(d,d.move),"single payment for area")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact mid-wave resume")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.data.effect=="area_multi": e.data.rt.area_hits[0].amount+=1; break
		check(not Model.new().restore(bad),"forged group damage refused")
	for i in range(1600):
		if not w.duels.has(id): break
		w.advance_realtime(Motor.DT)
	check(not w.duels.has(id) and clone(w)!=null,"group closes and history restores")
	print("GROUP058_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)