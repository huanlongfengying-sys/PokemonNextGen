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
	var u=w.individual.unit(a); u.learn_move("EMBER"); a.merge(u.state,true)
	var recipe={"base":"EMBER","carrier":"ball","mix":{"FIRE":100}}
	check(P.configure(w,a,recipe),"learned projectile recipe")
	check(not Combat.start_group(w,[a.uid,b.uid,b.uid]),"duplicate actor denied")
	check(Combat.start_group(w,ids),"three eligible mutually willing actual actors")
	var id:String=w.duel_of(a.uid)
	if id=="": quit(1); return
	var s:Dictionary=w.duels[id]
	check(w.duel_of(b.uid)==id and w.duel_of(c.uid)==id and s.rt.motors.size()==3,"one shared session three motors")
	check(clone(w)!=null,"group admission restores")
	var copy:Model=null; var saved:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saved and releases(w).any(func(e):return e.data.move=="EMBER"):
			saved=true; copy=clone(w)
		if results(w).any(func(e):return e.uid==a.uid and e.data.move=="EMBER" and e.data.effect=="damage") or not w.duels.has(id): break
	var rs:=results(w).filter(func(e):return e.uid==a.uid and e.data.move=="EMBER" and e.data.effect=="damage" and e.data.damage>0)
	check(not rs.is_empty(),"real projectile damages group participant")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact mid-projectile resume")
	for i in range(1600):
		if not w.duels.has(id): break
		w.advance_realtime(Motor.DT)
	check(not w.duels.has(id) and clone(w)!=null,"group closes and history restores")
	print("CAP076_GROUP_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)