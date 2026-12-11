extends "res://tools/qa_formal_wild_end.gd"
const N=preload("res://runtime/ecology/ecology_size.gd")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var grass:Dictionary={};var stand:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"qa_probe_k","species_id":"KANGASKHAN","is_egg":false,"size_value":1.0,"attached":""}
	for r in w.resources.values():
		if r.kind!="grass" or r.stock<=0:continue
		var q:Vector2i=w.pos(r.cell)
		if w.distance(q,game.cell)<3 or w.distance(q,game.cell)>40:continue
		for d in w.DIRS:
			var p:Vector2i=q+d
			if w.walkable(p) and w.SpatialMotion.landing_clear(w,probe,p) and w.Entities.graze_contact(w,probe,r,Vector2(p)*32.0):grass=r;stand=p;break
		if not grass.is_empty():break
	check(not grass.is_empty(),"legal adjacent grazing stand for large body")
	if grass.is_empty():result();return
	var uid:String=w.spawn("KANGASKHAN",stand,"FEMALE",false,[],true)
	check(uid!="","real large herbivore")
	if uid=="":result();return
	var a:Dictionary=w.animals[uid];a.size_value=1.0;a.hunger=70.0;a.energy=90.0;a.thirst=5.0
	var stock:int=grass.stock;var before:float=a.hunger
	check(w.Entities.work(w,a,grass,"graze") and grass.stock<stock and a.hunger<before,"adjacent actual edible biomass debit")
	check(not w.Entities.work(w,a,grass,"graze"),"no repeat feeding in same biological tick")
	var bad:Vector2=Vector2(w.pos(grass.cell)+Vector2i(4,4))*32.0
	check(not w.Entities.graze_contact(w,a,grass,bad),"no remote grass credit")
	var p:Vector2i=stand+Vector2i.RIGHT
	for d in w.DIRS:
		var q:Vector2i=stand+d
		if w.walkable(q) and w.SpatialMotion.landing_clear(w,{"uid":"qa_probe_h","species_id":"CHARMANDER","is_egg":false,"size_value":0.5,"attached":""},q):p=q;break
	var hid:String=w.spawn("CHARMANDER",p,"MALE",false,[],true)
	check(hid!="","real hungry hunter")
	if hid=="":result();return
	var h:Dictionary=w.animals[hid];h.size_value=0.5;h.hunger=65.0;h.thirst=0.0;h.energy=25.0;h.sleep_pressure=30.0;h.activity="rest"
	# Isolated fixture removes potential local interruptions, not resource
	# needs or energy costs. The actual biological owner must rest the hunter.
	var old:float=h.energy
	w.tick_animal(h)
	check(h.activity=="sleep" and h.energy>old and not h.has("bird_hunt"),"hungry hunter rests rather than spending last reserve")
	var steps:=0
	for i in range(45):
		if h.energy>=62:break
		w.minute+=5;w.tick_animal(h);steps+=1
		if h.has("rt_walk") or h.has("rt_space") or h.has("bird_hunt"):break
	check(h.energy>=60 and steps>0,"real recovery reaches usable hunt reserve")
	check(h.hunger>65.0,"recovery does not waive basal nutrition")
	check(w.Birds.hunt_ready(w,h),"recovered hunter can acquire real prey")
	print("FORAGE_REPAIR energy=",h.energy," hunger=",h.hunger," ticks=",steps)
	check(clone(w)!=null,"repaired states restore")
	root.remove_child(game);game.free();result()
