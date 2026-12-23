extends "res://tools/qa_cave_expeditions_dec13.gd"
const Special=preload("res://runtime/ecology/ecology_special_battle.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g);var c:Dictionary={}
	for site in w.caves.values():
		if X.mode(site)=="tera":c=site;break
	check(not c.is_empty(),"original Tera cave")
	if c.is_empty():result();return
	check(stand(g,w.pos(c.portals[0].surface)) and g.mountain_portal(),"native portal")
	if not a.has("underground"):result();return
	var explored:=true
	for target in c.expedition.goals:
		if not travel(g,c,w.pos(target)):explored=false;break
	check(explored and c.expedition.get("rewarded",false) and Special.has_orb(w,w.Trainer.PLAYER),"native crystal yields original orb")
	if not explored or not c.expedition.get("rewarded",false):result();return
	var crystal:Vector2i=w.pos(c.expedition.goals.back())
	# The isolated player stepping helper advances only that actor. Let the
	# real guardian finish its already reserved cave route, exactly as the
	# regular world motor does, before trying to share its passage.
	var guard:Dictionary=w.animals.get(c.expedition.guardian,{})
	for tick in range(16000):
		if guard.is_empty() or not guard.get("underground",{}).has("motion"):break
		w.advance_actor_motion(guard)
	if not guard.is_empty() and guard.has("underground"):w.Caves.update_expedition_guard(w,guard,c)
	var route:Array=w.Caves.actor_path(w,c,a,crystal,w.pos(c.portals[0].inside))
	if route.is_empty():print("RETREAT_DIAG ",c.id," guardian ",guard.get("underground",{})," arena ",c.expedition.get("boss_cave_arena",{})," player ",a.underground)
	check(route.size()>1,"real native retreat route")
	if route.size()<2:result();return
	# Isolated charge-state fixture only; acquisition and movement are real.
	a.tera_orb_spent=true
	var before:float=a.energy
	w.Caves.request_move(w,a,w.pos(route[1]))
	check(a.underground.has("motion"),"actual reserved retreat step")
	var rejected:Dictionary=Special.recharge(w,w.Trainer.PLAYER)
	check(not rejected.ok and not Special.charged(w,w.Trainer.PLAYER) and is_equal_approx(a.energy,before),"no recharge from stale crystal tile during motion")
	for tick in range(16000):
		if not a.underground.has("motion"):break
		w.Caves.advance(w,a)
	g.native_avatar.sync_view(g)
	check(w.pos(a.underground.cell)==w.pos(route[1]),"retreat completed normally")
	check(travel(g,c,crystal),"native return to crystal")
	var s:Dictionary=g.snapshot()
	check(g.apply_snapshot(JSON.parse_string(JSON.stringify(s))),"actual JSON round trip while orb spent")
	w=g.ecology;a=g.native_avatar.body(g);c=w.caves[c.id]
	check(not Special.charged(w,w.Trainer.PLAYER),"spent charge survives reload")
	before=a.energy
	var accepted:Dictionary=Special.recharge(w,w.Trainer.PLAYER)
	check(accepted.ok and Special.charged(w,w.Trainer.PLAYER) and is_equal_approx(before-a.energy,5.0),"real normalized crystal recharge consumes exactly five energy")
	before=a.energy
	check(not Special.recharge(w,w.Trainer.PLAYER).ok and is_equal_approx(before,a.energy),"no double recharge or extra debit")
	var final:Dictionary=g.snapshot()
	print("SAVE_DIAG actor_cell=",final.ecology.animals[final.native_player_uid].underground.cell," header=",final.cell," raw_equal=",final.ecology.animals[final.native_player_uid].underground.cell==final.cell)
	check(g.apply_snapshot(final),"final canonical snapshot")
	root.remove_child(g);g.free();result()
