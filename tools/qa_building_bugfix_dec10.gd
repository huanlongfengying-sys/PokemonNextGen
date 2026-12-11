extends "res://tools/qa_components24_dec10.gd"
const Remote=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_RAW_METAL","ECO_STONE","ECO_CORD","ECO_FIBER","ECO_WOOD","ORANBERRY"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["CONVEYOR","CONVEYOR","CONVEYOR","CONVEYOR","CHEST","CHEST","LEVER","DOOR","TRASH_BIN","HIVE_BOX"]:check(craft(g,k),"paid "+k)
	var p:=site(g)
	var east_in:=install(g,"CONVEYOR",p,p+Vector2i.UP)
	var east_out:=install(g,"CONVEYOR",p+Vector2i.RIGHT,p+Vector2i(1,-1))
	var east_chest:=install(g,"CHEST",p+Vector2i(2,0),p+Vector2i(2,-1))
	var west_chest:=install(g,"CHEST",p+Vector2i(0,2),p+Vector2i(0,3))
	var west_out:=install(g,"CONVEYOR",p+Vector2i(1,2),p+Vector2i(1,3))
	var west_in:=install(g,"CONVEYOR",p+Vector2i(2,2),p+Vector2i(2,3))
	if [east_in,east_out,east_chest,west_in,west_out,west_chest].any(func(r):return r.is_empty()):check(false,"mirrored setup");result();return
	for r in [west_in,west_out]:
		check(stand(g,w.pos(r.cell)+Vector2i.DOWN) and op(g,r,"configure:2"),"west direction")
	for r in [east_in,east_out,west_in,west_out]:
		var here:Vector2i=w.pos(r.cell)
		check(stand(g,here+Vector2i.UP) and put(g,r,"ECO_WOOD",1),"paid occupied belt")
	w.minute+=60
	B.facility_hourly(w)
	check(east_in.building.storage.get("ECO_WOOD",0)==1 and west_in.building.storage.get("ECO_WOOD",0)==1,"mirrored upstream holds")
	check(east_out.building.storage.is_empty() and west_out.building.storage.is_empty(),"mirrored downstream vacated")
	check(east_chest.building.storage.get("ECO_WOOD",0)==1 and west_chest.building.storage.get("ECO_WOOD",0)==1,"mirrored delivery")
	for i in range(2):w.minute+=60;B.facility_hourly(w)
	check(east_chest.building.storage.get("ECO_WOOD",0)==2 and west_chest.building.storage.get("ECO_WOOD",0)==2 and [east_in,east_out,west_in,west_out].all(func(r):return r.building.storage.is_empty()),"mirrored conservation")
	p=site(g)
	var lever:=install(g,"LEVER",p,p+Vector2i.DOWN)
	var door:=install(g,"DOOR",p+Vector2i.RIGHT,p+Vector2i(1,1))
	check(not lever.is_empty() and not door.is_empty(),"control setup")
	if not lever.is_empty() and not door.is_empty():
		var stale:=lever.duplicate(true);var stale_door:=door.duplicate(true)
		check(B.signal_value(w,lever) and not B.signal_value(w,stale),"detached signal rejected")
		check(not B.control(w,stale,"switch",false) and lever.building.enabled and not B.control(w,stale_door,"gate",true) and not door.building.open,"detached control rejected")
	p=site(g)
	var bin:=install(g,"TRASH_BIN",p,p+Vector2i.DOWN)
	if bin.is_empty():check(false,"compost setup");result();return
	check(put(g,bin,"ORANBERRY",6) and put(g,bin,"ECO_FIBER",9),"paid compost inputs")
	w.minute=360*int(w.minute/360)+360
	var saved:Dictionary=w.snapshot()
	var remote:=Remote.Ledger.new(saved,Remote.Atlas.ANCHOR)
	var remote_bin:Dictionary=saved.resources[bin.id]
	B.storage_hourly(w,bin);B.storage_hourly(w,bin)
	B.storage_hourly(remote,remote_bin);B.storage_hourly(remote,remote_bin)
	check(bin.building.storage.get("ECO_COMPOST",0)==1 and bin.building.storage.get("ECO_FIBER",0)==6 and bin.building.storage.get("ORANBERRY",0)==4,"one actual compost conversion per interval")
	check(remote_bin.building.storage==bin.building.storage and remote_bin.building.work_at==w.minute,"remote clock matches native")
	var stale_bin:=bin.duplicate(true)
	w.minute+=360
	B.storage_hourly(w,stale_bin)
	check(stale_bin.building.storage==bin.building.storage and stale_bin.building.work_at!=w.minute,"detached production rejected")
	var legacy:=bin.duplicate(true);legacy.building.erase("work_at")
	check(B.valid(w,legacy,w.minute),"old producer without timestamp remains compatible")
	var restored=clone(w)
	check(restored!=null,"canonical restore with production timestamp")
	if restored!=null:
		var b:Dictionary=restored.resources[bin.id]
		B.storage_hourly(restored,b);B.storage_hourly(restored,b)
		check(b.building.storage.get("ECO_COMPOST",0)==2 and b.building.storage.get("ECO_FIBER",0)==3,"restored next interval runs exactly once")
	result()
