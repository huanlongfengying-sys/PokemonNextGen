extends "res://tools/qa_cave_tera_guard_native_dec14.gd"

func gate(ok:bool,label:String)->bool:
	check(ok,label);return ok

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	var player:Dictionary=game.native_avatar.body(game)
	var c:Dictionary=wide_tera(w)
	if not gate(not c.is_empty(),"actual wide cave"):root.remove_child(game);game.free();result();return
	if not gate(stand(game,w.pos(c.portals[0].surface)) and game.mountain_portal(),"native entry"):root.remove_child(game);game.free();result();return
	if not gate(travel(game,c,w.pos(c.expedition.goals[0])),"native paid waypoint"):root.remove_child(game);game.free();result();return
	var uid:String=c.expedition.guardian
	if not gate(w.animals.has(uid) and c.expedition.get("boss_venue","")=="interior","issued original interior chief"):root.remove_child(game);game.free();result();return
	var b:Dictionary=w.animals[uid]
	var arena:Dictionary=c.expedition.boss_cave_arena.duplicate(true)
	for i in range(16000):
		if not b.underground.has("motion"):break
		w.advance_actor_motion(b)
	var mouth:Vector2i=w.pos(c.portals[0].inside)
	w.Caves.request_move(w,b,mouth)
	for i in range(16000):
		if not b.underground.has("motion"):break
		w.advance_actor_motion(b)
	if not gate(w.pos(b.underground.cell)==mouth,"same chief moves to mouth physically"):root.remove_child(game);game.free();result();return
	if not gate(w.Caves.leave(w,b,0),"same chief physically exits"):root.remove_child(game);game.free();result();return
	check(c.expedition.guardian==uid and c.expedition.boss_venue=="surface" and not c.expedition.boss_arena_arrived and X.valid(c),"surface venue follows actual guardian")
	check(game.apply_snapshot(game.snapshot()),"surface transition snapshot reload")
	w=game.ecology;c=w.caves[c.id];b=w.animals[uid]
	check(w.Caves.enter(w,b,c.id,0),"same chief reenters real mouth")
	check(b.has("underground") and c.expedition.guardian==uid and c.expedition.boss_venue=="interior" and c.expedition.boss_cave_arena==arena and X.valid(c),"same saved arena reinstated without duplicate")
	check(game.apply_snapshot(game.snapshot()),"reentered chief snapshot reload")
	root.remove_child(game);game.free();result()
