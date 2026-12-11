extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var R=w.Realtime;var C=R.Command;var P=R.Program
	var id:Dictionary=g.player_identity
	var player:Dictionary=g.player_native_actor()
	check(g.PlayerIdentity.valid(g.player_identity) and w.individual.stats(player)==w.individual.stats(g.player_identity),"legacy player uses canonical validated species identity and stats")
	var snap:Dictionary=g.snapshot()
	var broken:Dictionary=snap.player_identity.duplicate(true);broken.iv.ATTACK=999
	check(not g.PlayerIdentity.valid(broken),"invalid native identity rejected")
	var prior:Dictionary=g.player_identity.duplicate(true)
	var old:float=g.player_survival.hp
	g.player_survival.hp=43.25
	check(absf(w.Vitals.percent(g.player_native_actor())-43.25)<0.001,"percent adapter preserves fractional native HP")
	g.player_survival.hp=old
	var a:Dictionary={};var b:Dictionary={}
	var site:=Vector2i(-1,-1)
	for y in range(g.cell.y-10,g.cell.y+11):
		for x in range(g.cell.x-10,g.cell.x+11):
			var q:=Vector2i(x,y)
			if w.walkable(q) and w.walkable(q+Vector2i.RIGHT) and w.SpatialMotion.player_clear(w,q,q) and w.SpatialMotion.player_clear(w,q+Vector2i.RIGHT,q+Vector2i.RIGHT) and w.region_id(q)==w.region_id(q+Vector2i.RIGHT):
				site=q;break
		if site.x>=0:break
	check(site.x>=0,"real adjacent clear native ground")
	if site.x<0:result();return
	var aid:String=w.spawn("HUMAN",site,"MALE",false,[],true)
	var bid:String=w.spawn("CATERPIE",site+Vector2i.RIGHT,"FEMALE",false,[],true)
	check(aid!="" and bid!="","native individual actors")
	if aid=="" or bid=="":result();return
	a=w.animals[aid];b=w.animals[bid]
	for row in [a,b]:
		row.hunger=0.0;row.thirst=0.0;row.energy=100.0;row.sleep_pressure=0.0;row.stress=0.0;row.size_value=0.5
	w.individual.update_level(b,20);b.hp=w.Vitals.maximum(b)
	# Same random draw, same shared damage function; no separate human formula.
	var p:Dictionary=g.Human.basic(P)
	var seed:int=w.rng.state
	var expected:int=R.damage(w,g.player_native_actor(),b,p)
	w.rng.state=seed
	check(g.human_fight.damage(g,b,p,true)==expected,"legacy player damage identical to native damage for same canonical attributes")
	check(not C.start_direct(w,aid,bid) and not C.issue_direct(w,aid,"move","TACKLE",bid).ok,"unbound actor cannot receive direct orders")
	check(C.bind_direct(w,aid) and C.start_direct(w,aid,bid),"manual intent starts native hostile session without capture")
	var sid:String=w.duel_of(aid)
	check(sid!="" and w.duels[sid].get("hostile",false) and w.duels[sid].rt.motors.has(aid),"native session owns both participants")
	if sid=="":result();return
	check(not w.HabitatOwner.eligible(w,a,{}) and not w.LiveArchive.can_archive(w,a),"controlled body protected from archive")
	check(not C.issue_direct(w,aid,"move","FIREBLAST",bid).ok,"cannot order unlearned skill")
	check(C.issue_direct(w,aid,"move","TACKLE",bid).ok,"native manual attack order accepted")
	check(w.Combat.valid(w,w.duels,w.animals,w.minute,w.next_duel),"native session and direct order validate")
	var previous_hp:int=b.hp
	var e_before:float=a.energy
	for i in range(360):
		R.fixed_step(w)
		if w.recent_events("hit").any(func(e):return e.uid==bid and e.data.attacker==aid):break
	var hit:Array=w.recent_events("hit").filter(func(e):return e.uid==bid and e.data.attacker==aid)
	var releases:Array=w.recent_events("rt_move_released").filter(func(e):return e.uid==aid)
	check(not releases.is_empty() and R.Stamina.valid_cost(releases[0].data,"TACKLE") and a.energy<e_before,"native motor alone pays manual attack")
	check(not hit.is_empty() and b.hp<previous_hp,"native motor sweeps and hits actual target")
	check(w.recent_events("player_skill_result").is_empty(),"no human-specific executor used for native controlled entity")
	check(C.bind_direct(w,""),"release direct control without changing custody")
	check(a.custody=="wild" and b.custody=="wild","control mode independent of ownership")
	check(clone(w)!=null,"native fight and receipts restore")
	var final:Dictionary=g.snapshot()
	check(final.player_identity==prior,"canonical player identity stable across combat")
	check(g.apply_snapshot(final) and g.player_identity==prior,"full formal save restores native identity")
	root.remove_child(g);g.free();result()
