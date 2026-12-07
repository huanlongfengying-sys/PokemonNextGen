extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Store=preload("res://runtime/realtime_save.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const UID="wild:caterpie:000025"
func _initialize()->void: call_deferred("run")
func run()->void:
	var entries:=Store.new("res://qa_long_008_seed1_d20_diagnosis.json").candidates()
	if entries.is_empty(): quit(2); return
	var w:=Model.new(); w.spatial_motion_enabled=true
	if not w.restore(entries[0].state.world): quit(2); return
	var trace:Array=[]
	var saved:=false
	for i in range(7*288):
		if w.animals.has(UID):
			var a:Dictionary=w.animals[UID]
			if a.alive and a.thirst>=85 and not saved:
				var f:=FileAccess.open("res://water_stuck_008.json",FileAccess.WRITE)
				f.store_string(JSON.stringify(w.snapshot())); f.close(); saved=true
			if a.alive and a.thirst>=75:
				trace.append({"minute":w.minute,"cell":a.cell.duplicate(),"band":a.get("flight_level",0),"air":Space.airborne(a),"thirst":a.thirst,"wait":a.get("space_wait",0),"target":a.target,"intent":a.get("space_destination",{}).duplicate(true),"action":a.activity})
				while trace.size()>55: trace.pop_front()
			if a.alive and a.thirst>=95:
				for row in trace: print("ROUTE ",JSON.stringify(row))
				var pos:=Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
				for b in w.animals.values():
					if b.uid==UID or not w.visible_body(b): continue
					var bp:=Space.location(w,b,w.pos(b.cell),int(b.get("flight_level",0)),Space.airborne(b))
					if bp.distance_to(pos)<260.0 or Space.projection(bp).distance_to(Space.projection(pos))<140.0:
						print("NEIGHBOUR ",JSON.stringify({"uid":b.uid,"position":str(bp),"cell":b.cell,"activity":b.activity,"destination":b.get("space_destination",{}),"attached":b.attached}))
				print("REPRODUCED minute=",w.minute)
				quit(); return
		w.tick()
	print("NOT_REPRODUCED checkpoint_saved=",saved," minute=",w.minute); quit(1)
