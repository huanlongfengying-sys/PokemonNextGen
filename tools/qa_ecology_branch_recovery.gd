extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true
	var ok:=w.restore(JSON.parse_string(FileAccess.get_file_as_string("res://branch_stuck_007.json")))
	if not ok: push_error("Natural checkpoint restore failed"); quit(1); return
	var uid:="wild:caterpie:000005"
	var tree:String=w.animals[uid].attached
	var actors:Array=w.resources[tree].occupants.duplicate()
	var departed:Dictionary={}; var consumed:Dictionary={}; var invalid:=0
	for i in range(72):
		var previous:Dictionary={}
		for id in actors:
			var a:Dictionary=w.animals[id]
			previous[id]={"attached":a.attached,"origin":Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a)),"hunger":a.hunger,"thirst":a.thirst}
		w.tick()
		for id in actors:
			var a:Dictionary=w.animals[id]; var old:Dictionary=previous[id]
			if old.attached==tree and a.attached!=tree:
				var segment:Dictionary=w.space_segments.get(id,{})
				var dest:=Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
				var origin:Vector3=old.origin
				if segment.is_empty() or segment.from!=origin or segment.to!=dest or origin.distance_to(dest)>112.001 or Vector2(dest.x-origin.x,dest.y-origin.y).length()>48.001: invalid+=1
				if not departed.has(id): departed[id]=i+1
				print("EXIT uid=",id," actual segment=",segment," cell=",a.cell)
			if a.hunger<float(old.hunger)-1.0 or a.thirst<float(old.thirst)-1.0: consumed[id]=true
		if departed.size()==actors.size() and consumed.size()==actors.size(): break
	var alive:bool=actors.all(func(id):return w.animals[id].alive)
	print("RECOVERY actors=",actors," departed=",departed," consumed=",consumed," invalid=",invalid)
	quit(0 if departed.size()==actors.size() and consumed.size()==actors.size() and invalid==0 and alive else 1)
