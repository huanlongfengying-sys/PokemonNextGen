extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"current formal roster")
	game.set_process(false)
	var targets:Dictionary={};var receipts:Dictionary={}
	for a in w.animals.values():
		if a.species_id not in ["SNORLAX","ONIX"]:continue
		var target:Dictionary=w.nearest(a,"seed",true)
		check(not target.is_empty(),a.species_id+" actual stocked reachable food")
		if target.is_empty():continue
		var r:Dictionary=w.resources[target.id];var site:Dictionary=w.Motor.Contact.food_site(w,a,r,target.goal)
		check(not site.is_empty() and w.distance(w.pos(r.cell),target.goal)>1,a.species_id+" actual mouth stand beyond old window")
		a.hunger=70.0;targets[a.uid]=a.species_id
	w.ecology_receipt.connect(func(e):
		if e.kind=="eat_seed" and targets.has(e.uid):
			receipts[e.uid]=e.duplicate(true)
	)
	var initial:int=w.minute
	while w.minute<initial+240 and receipts.size()<targets.size():
		w.advance_realtime(4.0)
	for uid in targets:
		var a:Dictionary=w.animals[uid];var e:Dictionary=receipts.get(uid,{})
		print("LARGE_FOOD ",a.species_id," hunger=",a.hunger," cell=",a.cell," event=",e)
		check(not e.is_empty() and int(e.get("data",{}).get("amount",0))>0 and a.hunger<70.0,targets[uid]+" real natural feeding with finite stock receipt")
		if not e.is_empty():
			check(e.data.has("stand") and e.data.has("contact") and w.resources.has(e.data.resource),"actual measured food contact")
	check(targets.size()==2,"both native bodies tested")
	check(w.Birds.valid_food_ledger(w,w.animals,w.totals),"native food ledger")
	check(clone(w)!=null,"in-memory post-feeding restore")
	root.remove_child(game);game.free();result()
