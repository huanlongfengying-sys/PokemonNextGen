extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failed:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	game.set_process(false)
	var targets:Dictionary={};var receipts:Dictionary={}
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal founders")
	for a in w.animals.values():
		if a.species_id not in ["ONIX","SNORLAX"]:continue
		var context:Dictionary={}
		var goal:Dictionary=w.nearest(a,"water",true,context)
		print("WATER_GEOMETRY ",a.species_id," cell=",a.cell," margin=",w.Motor.Contact.shore_margin(a)," nearest=",goal)
		check(not goal.is_empty(),a.species_id+" reachable actual water")
		if goal.is_empty():continue
		var r:Dictionary=w.resources[goal.id]
		var site:Dictionary=w.Motor.Contact.water_site(w,a,goal.goal,w.water_cells)
		check(not site.is_empty() and site.water_id==r.id and w.resource_cell_contains(a,r,false,goal.goal),"real water owner and contact")
		var bank:Vector2i=Vector2i(roundi((site.edge.x-16.0)/32.0),roundi((site.edge.y-16.0)/32.0))
		print("WATER_STAND ",a.species_id," stand=",site.stand," edge=",site.edge," bank=",bank)
		a.thirst=75.0;targets[a.uid]=a.species_id
	w.ecology_receipt.connect(func(e):
		if e.kind=="drink" and targets.has(e.uid):receipts[e.uid]=e.duplicate(true)
	)
	var initial:int=w.minute
	while w.minute<initial+240 and receipts.size()<targets.size():w.advance_realtime(4.0)
	for uid in targets:
		var a:Dictionary=w.animals[uid];var e:Dictionary=receipts.get(uid,{})
		print("LARGE_WATER ",a.species_id," thirst=",a.thirst," event=",e)
		check(not e.is_empty() and a.thirst<75.0 and e.data.get("amount",0)>0,targets[uid]+" actual paid drinking")
		if not e.is_empty():check(e.data.has("contact") and e.data.has("stand"),"measured contact receipt")
	check(targets.size()==2,"both large bodies")
	check(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"water conserved")
	var s:Dictionary=game.snapshot()
	check(game.apply_snapshot(JSON.parse_string(JSON.stringify(s))),"full formal envelope roundtrip")
	root.remove_child(game);game.free()
	print("LARGE_WATER_QA ",checks-failed,"/",checks)
	quit(0 if failed==0 else 1)
