extends SceneTree
## Inspect actual natural populations from the existing journal,
## including all visible bodies, rather than a seeded stress array.
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Store=preload("res://runtime/realtime_save.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
var maxima:Dictionary={"body":0,"projection":0}
var affected:Dictionary={}
var samples:=0
func _initialize()->void: call_deferred("run")
func measure(w)->void:
	var bodies:Array=[]
	for a in w.animals.values():
		if w.visible_body(a):
			bodies.append({"a":a,"p":Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))})
	var n:=0; var v:=0
	for i in range(bodies.size()):
		for j in range(i):
			var a:Dictionary=bodies[i]; var b:Dictionary=bodies[j]
			var physical:bool=Space.overlaps(a.a,a.p,b.a,b.p)
			var projection:bool=Space.projected_overlap(a.a,a.p,b.a,b.p)
			n+=int(physical); v+=int(projection)
			if physical or projection:
				var key:String=str(a.a.uid)+"/"+str(b.a.uid)
				if not affected.has(key):
					affected[key]={"minute":w.minute,"first":a.a.activity,"second":b.a.activity,"physical":physical,"projection":projection}
	maxima.body=maxi(int(maxima.body),n); maxima.projection=maxi(int(maxima.projection),v); samples+=1
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].begins_with("qa_long_009_seed") or not args[0].is_valid_filename(): quit(2); return
	var store:=Store.new("res://"+args[0]+".json"); var entries:=store.candidates()
	if entries.is_empty(): quit(2); return
	var entry:Dictionary=entries[0].state
	var w:=Model.new(); w.spatial_motion_enabled=true
	if not w.restore(entry.world): quit(2); return
	measure(w)
	for tick in range(288):
		w.tick(); measure(w)
	print("NATURAL_SPACE_AUDIT ",JSON.stringify({"seed":entry.seed,"checkpoint_tick":entry.tick,"samples":samples,"maxima":maxima,"affected":affected}))
	quit(0 if affected.is_empty() else 1)
