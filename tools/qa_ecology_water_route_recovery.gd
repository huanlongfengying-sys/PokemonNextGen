extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const UID="wild:caterpie:000025"
func _initialize()->void: call_deferred("run")
func run()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true
	if not w.restore(JSON.parse_string(FileAccess.get_file_as_string("res://water_stuck_008.json"))):
		push_error("natural checkpoint restore failed"); quit(2); return
	var a:Dictionary=w.animals[UID]
	var severe:=0; var illegal:=0; var overlap_ticks:=0; var consumed:=false; var elapsed:=0
	for i in range(80):
		var old:Vector2i=w.pos(a.cell); var previous:float=a.thirst
		var origin:=Space.location(w,a,old,int(a.get("flight_level",0)),Space.airborne(a))
		w.tick(); a=w.animals[UID]; elapsed+=5
		if a.thirst>=95: severe+=5
		var dest:=Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
		if Space.collision_count(w,a,dest,true)>0: overlap_ticks+=1
		if origin!=dest:
			var seg:Dictionary=w.space_segments.get(UID,{})
			if seg.is_empty() or seg.from!=origin or seg.to!=dest or w.distance(old,w.pos(a.cell))>1: illegal+=1
		if a.thirst<previous-1.0:
			consumed=w.events.any(func(e):return e.uid==UID and e.kind=="drink" and int(e.minute)==w.minute and e.data.resource=="water:pond" and e.data.amount>0)
			if consumed: break
	print("WATER_RECOVERY elapsed=",elapsed," severe=",severe," illegal=",illegal," overlap_ticks=",overlap_ticks," consumed=",consumed," thirst=",a.thirst," replans=",w.totals.get("space_landing_replans",0))
	quit(0 if a.alive and consumed and severe==0 and illegal==0 and overlap_ticks==0 and w.totals.get("space_landing_replans",0)>0 else 1)
