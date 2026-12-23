extends "res://tools/qa_cave_expeditions_dec13.gd"
## Only Adventure stage supplies: actual cave motor, native bag, one-time
## award, denied full stock, formal journal. No Tera or fake battle fixture.
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var cave:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="adventure":cave=c;break
	check(not cave.is_empty() and not a.is_empty(),"canonical Adventure cave and original avatar")
	if cave.is_empty() or a.is_empty():root.remove_child(g);g.free();result();return
	check(stand(g,w.pos(cave.portals[0].surface)) and g.mountain_portal(),"real portal into original Adventure cave")
	var goals:Array=cave.expedition.goals.duplicate(true)
	var before=w.Trainer.bag(w,w.Trainer.PLAYER)
	var poke:int=before.quantity("POKEBALL")
	var potion:int=before.quantity("POTION")
	check(travel(g,cave,w.pos(goals[0])) and cave.expedition.stage==1,"first Adventure room reached with paid cave motor")
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	check(bag.quantity("POKEBALL")==poke+2 and bag.quantity("POTION")==potion+1,"first room delivers finite imported balls and potion to original bag")
	check(w.recent_events("cave_expedition_supply").any(func(e):return e.data.get("cave","")==cave.id and e.data.get("stage",0)==1),"first room receipt records real cave and cell")
	var once:Dictionary=bag.snapshot()
	for repeat in range(2):g.native_avatar.sync_view(g)
	check(once==w.Trainer.bag(w,w.Trainer.PLAYER).snapshot(),"revisiting same first room cannot duplicate finite stock")
	var super_before:int=bag.quantity("SUPERPOTION")
	check(bag.add("SUPERPOTION",999-super_before),"fixture fills existing native Super Potion stack for real backpressure")
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	check(travel(g,cave,w.pos(goals[1])) and cave.expedition.stage==1,"second real room refuses to advance while inventory cannot accept cache")
	check(w.Trainer.bag(w,w.Trainer.PLAYER).quantity("SUPERPOTION")==999,"denied supply does not consume or multiply existing stock")
	var cleaned=w.Trainer.bag(w,w.Trainer.PLAYER)
	check(cleaned.remove("SUPERPOTION",999-super_before),"free original bag capacity before reattempt")
	w.trainers[w.Trainer.PLAYER].bag=cleaned.snapshot()
	g.native_avatar.sync_view(g)
	check(cave.expedition.stage==2 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("SUPERPOTION")==super_before+1,"same actual floor awards exactly one reserved Super Potion")
	check(g.apply_snapshot(g.snapshot()),"original finite supply and paid stage persist through formal journal")
	w=g.ecology;a=g.native_avatar.body(g);cave=w.caves[cave.id]
	check(cave.expedition.stage==2 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("SUPERPOTION")==super_before+1,"restored cave and native bag retain stage-two supply once")
	var ultra:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ULTRABALL")
	check(travel(g,cave,w.pos(goals[2])) and cave.expedition.stage==3,"third Adventure chamber reached through native motor")
	check(w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ULTRABALL")==ultra+1,"third chamber awards finite original Ultra Ball")
	check(travel(g,cave,w.pos(goals[3])) and cave.expedition.rewarded,"fourth physical crystal grants original finite main cache")
	var receipts:Array=w.recent_events("cave_expedition_supply").filter(func(e):return e.data.get("cave","")==cave.id)
	check(receipts.size()==3 and X.valid(cave),"exactly three finite Adventure supply receipts and canonical cave consistency")
	var rewards:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	check(g.apply_snapshot(g.snapshot()),"all real supplies and consumed crystal survive formal restore")
	w=g.ecology;cave=w.caves[cave.id]
	check(cave.expedition.rewarded and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==rewards,"reloaded completed Adventure does not refill supplies")
	print("CAVE_ADVENTURE_SUPPLY ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
