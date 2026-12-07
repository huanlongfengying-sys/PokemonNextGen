extends SceneTree
var first:Dictionary={}
var feed:Dictionary={}
var mode:Dictionary={}
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	if not preload("res://tools/qa_formal_founder_policy.gd").valid(w):quit(1);return
	game.set_process(false)
	w.ecology_receipt.connect(func(e):
		if e.kind in ["eat_leaf","eat_seed","nectar","meat_eaten","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","drink","aquatic_grazed","feed_chick"]:
			var row:Dictionary=feed.get(e.uid,{})
			row[e.kind]=int(row.get(e.kind,0))+1;feed[e.uid]=row
		if e.kind in ["leisure_completed","game_completed"] and e.data.get("role","performer")!="watcher":mode[e.data.get("mode","")]=true
	)
	var t:=Time.get_ticks_msec();var previous:=-1
	while w.minute<1900 and Time.get_ticks_msec()-t<300000:
		w.advance_realtime(4.0)
		if previous!=w.minute and not w.biology_pending():
			previous=w.minute
			for a in w.animals.values():
				if not a.alive or a.is_egg or a.hunger<85 and a.thirst<85 or first.has(a.uid):continue
				first[a.uid]=w.minute
				print("NEED_FIRST ",JSON.stringify({"minute":w.minute,"uid":a.uid,"species":a.species_id,"cell":a.cell,"hunger":a.hunger,"thirst":a.thirst,"energy":a.energy,"activity":a.activity,"target":a.target,"navigation":a.get("rt_walk",a.get("rt_space",{})),"underground":a.get("underground",{}),"forage":a.get("forage_search",{}),"defense":a.get("defense",{}),"attached":a.attached,"food":feed.get(a.uid,{})}))
			if w.minute%120==0:
				print("NEED_PROGRESS ",w.minute," severe_candidates=",first.size()," modes=",mode.size())
				await process_frame
	for uid in first:
		var a:Dictionary=w.animals[uid]
		var p:Dictionary=w.Profiles.get_profile(a)
		var nearest:Dictionary=w.nearest(a,"water" if a.thirst>=a.hunger else "seed" if p.diet=="seed" else p.diet,true) if p.diet!="" and a.alive else {}
		print("NEED_FINAL ",JSON.stringify({"uid":uid,"species":a.species_id,"cell":a.cell,"hunger":a.hunger,"thirst":a.thirst,"energy":a.energy,"activity":a.activity,"target":a.target,"nearest":nearest,"navigation":a.get("rt_walk",a.get("rt_space",{})),"underground":a.get("underground",{}),"forage":a.get("forage_search",{}),"defense":a.get("defense",{}),"food":feed.get(uid,{})}))
	print("NEED_TRACE_END ",w.minute," candidates=",first.size())
	root.remove_child(game);game.free();quit(0 if w.minute>=1900 else 1)
