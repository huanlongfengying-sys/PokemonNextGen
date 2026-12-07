extends SceneTree
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)
	return ok
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	game.set_process(false)
	var a:Dictionary={}
	for actor in w.animals.values():
		if not w.Profiles.hunts(actor) or w.Profiles.aquatic_resident(actor) or w.Profiles.flies(actor) or not M.portable(w,actor):continue
		if not M.choose(w,actor).is_empty() and not w.nearest(actor,"water",true).is_empty():a=actor;break
	if not ck(not a.is_empty(),"real hunter with boundary and reachable freshwater"):quit(1);return
	var uid:String=a.uid
	a.hunger=80.0;a.energy=90.0;a.thirst=20.0
	a.forage_search={"history":[a.cell.duplicate(),a.cell.duplicate(),a.cell.duplicate()]}
	w.staggered_ticklist_enabled=false
	M.tick(w,a)
	if not ck(a.has("region_journey"),"native food shortage triggers migration"):quit(1);return
	# Controlled change of need; no movement, water or receipt is injected.
	w.Motor.cancel_navigation(a)
	a.thirst=92.0
	var before:float=a.thirst
	var reconsidered:Dictionary={}
	w.ecology_receipt.connect(func(e):
		if e.uid==uid and e.kind=="regional_migration_reconsidered":reconsidered.merge(e,true)
	)
	ck(not M.tick(w,a) and not a.has("region_journey") and reconsidered.get("data",{}).get("supply","")=="water","new urgent reachable water supersedes migration")
	ck(a.thirst==before,"cancelling journey does not grant water")
	var receipt:Dictionary={}
	w.ecology_receipt.connect(func(e):
		if e.uid==uid and e.kind=="drink":receipt.merge(e,true)
	)
	var start:int=w.minute
	while w.minute<start+240 and receipt.is_empty():w.advance_realtime(4.0)
	print("RECONSIDER_WATER ",a.species_id," thirst=",a.thirst," receipt=",receipt)
	ck(not receipt.is_empty() and a.thirst<before and receipt.data.get("amount",0)>0,"native scheduler consumes actual water")
	ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"water conservation")
	ck(game.apply_snapshot(JSON.parse_string(JSON.stringify(game.snapshot()))),"formal save after revised need")
	root.remove_child(game);game.free();print("MIGRATION_SUPPLY_QA ",checks-failed,"/",checks);quit(0 if failed==0 else 1)
