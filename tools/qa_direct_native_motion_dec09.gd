extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var R=w.Realtime;var C=R.Command;var P=R.Program
	var site:=Vector2i(-1,-1)
	for y in range(g.cell.y-10,g.cell.y+11):
		for x in range(g.cell.x-10,g.cell.x+11):
			var q:=Vector2i(x,y)
			if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.DOWN*2].all(func(z):return w.inside(z) and w.walkable(z) and w.SpatialMotion.player_clear(w,z,z) and w.region_id(q)==w.region_id(z)):
				site=q;break
		if site.x>=0:break
	check(site.x>=0,"real clear movement and combat lane")
	if site.x<0:result();return
	var aid:String=w.spawn("HUMAN",site,"MALE",false,[],true)
	var bid:String=w.spawn("CATERPIE",site+Vector2i.RIGHT,"FEMALE",false,[],true)
	check(aid!="" and bid!="","native actors")
	if aid=="" or bid=="":result();return
	var a:Dictionary=w.animals[aid];var b:Dictionary=w.animals[bid]
	for row in [a,b]:
		row.hunger=0.0;row.thirst=0.0;row.energy=100.0;row.sleep_pressure=0.0;row.stress=0.0;row.size_value=0.5
	w.individual.update_level(b,20);b.hp=w.Vitals.maximum(b)
	check(not C.direct_step(w,aid,Vector2i.DOWN),"unbound movement rejected")
	check(C.bind_direct(w,aid),"bind native actor")
	var old:Vector2=w.Motor.point(a);var energy:float=a.energy
	check(C.direct_step(w,aid,Vector2i.DOWN) and a.has("rt_walk"),"manual movement enters canonical walking motor")
	for i in range(240):
		w.Motor.advance_walk(w,a)
		if not a.has("rt_walk"):break
	check(w.Motor.point(a).distance_to(old+Vector2(0,32))<0.01 and a.energy<energy,"actual native walking consumes energy and arrives")
	check(C.recipe_for(w,a,"innate:hand:FIGHTING").get("base")=="CAPABILITY_PART_HAND" and C.recipe_for(w,a,"innate:foot:FIGHTING").get("base")=="CAPABILITY_PART_FOOT","anatomical innate strikes do not require fabricated research")
	check(C.recipe_for(w,b,"innate:hand:FIGHTING").is_empty() and C.recipe_for(w,a,"innate:hand:FIRE").is_empty(),"anatomy and energy constraints")
	var heavy:Dictionary=P.compile({"carrier":"part_contact","part":"hand","mix":{"FIGHTING":100},"output":150})
	check(not P.innate_strike(heavy),"augmented stage cannot use basic-strike bypass")
	check(C.start_direct(w,aid,bid),"native hostile session")
	var sid:String=w.duel_of(aid)
	if sid=="":result();return
	var s:Dictionary=w.duels[sid];var m:Dictionary=s.rt.motors[aid]
	check(C.direct_step(w,aid,Vector2i.DOWN),"combat movement queued")
	check(w.Combat.valid(w,w.duels,w.animals,w.minute,w.next_duel),"queued movement save validates")
	old=w.Motor.point(a);energy=a.energy
	for i in range(180):
		R.fixed_step(w)
		if not w.duels.has(sid) or not m.has("direct_motion"):break
	check(w.Motor.point(a).distance_to(old)>16.0 and a.energy<energy,"combat movement actually moves through native motor")
	if w.duels.has(sid):
		var accepted:Dictionary=C.issue_direct(w,aid,"move","innate:hand:FIGHTING",bid)
		check(accepted.ok,"native punch order")
		for i in range(480):
			R.fixed_step(w)
			if not w.duels.has(sid) or w.recent_events("rt_move_released").any(func(e):return e.uid==aid and e.data.move=="CAPABILITY_PART_HAND"):break
		var releases:Array=w.recent_events("rt_move_released").filter(func(e):return e.uid==aid and e.data.move=="CAPABILITY_PART_HAND")
		check(not releases.is_empty() and R.Stamina.valid_cost(releases[0].data,"CAPABILITY_PART_HAND"),"native punch spends real stamina")
		for i in range(180):
			if not w.duels.has(sid):break
			R.fixed_step(w)
			if w.recent_events("battle_action").any(func(e):return e.uid==aid and e.data.move=="CAPABILITY_PART_HAND"):break
		check(w.recent_events("battle_action").any(func(e):return e.uid==aid and e.data.move=="CAPABILITY_PART_HAND"),"native punch terminal receipt")
		check(not a.has("skill_research"),"basic physical action does not create research mastery")
	check(clone(w)!=null,"native motion and innate receipts restore")
	root.remove_child(g);g.free();result()
