extends "res://tools/qa_ecology_realtime_tackle.gd"
func run()->void:
	var w:=fixture(); var p:=pair(w); var a:Dictionary=p[0]; var b:Dictionary=p[1]; var c:=add_actor(w,w.pos(a.cell)+Vector2i.DOWN,0.5)
	var ids:Array=[a.uid,b.uid,c.uid]
	check(not RT.Group.start_hostile(w,ids),"no manufactured conflict without hits")
	check(w.hit(a,b,1,false,{"hostile":true}) and w.hit(c,a,1,false,{"hostile":true}),"actual external hostile hits")
	check(RT.Group.try_conflict(w,a),"automatic connected conflict admission")
	var id:String=w.duel_of(a.uid)
	if id=="": quit(1); return
	var s:Dictionary=w.duels[id]
	check(s.get("hostile",false) and s.ids.size()==3 and not RT.Group.opposing(s,b.uid,c.uid),"only verified opponents, no arbitrary friend attack")
	check(clone(w)!=null,"active conflict restores")
	var bad:=w.snapshot(); bad.duels[id].conflict_edges[0].hit+=100
	check(not Model.new().restore(bad),"forged conflict provenance rejected")
	for i in range(1500):
		w.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
	var landed:=hits(w).filter(func(e):return e.data.session==id)
	check(not landed.is_empty(),"real physical conflict hits")
	check(landed.all(func(e):return RT.Group.opposing(s,e.data.attacker,e.uid)),"no hits against neutral participants")
	check(not w.duels.has(id) and clone(w)!=null,"conflict ends and historical provenance restores")
	print("HOSTILE066_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
