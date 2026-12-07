extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Identical old read-only natural snapshot for a bounded A/B diagnosis.
## Never counts as a new-source 30/60/90 day acceptance checkpoint.
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Store=preload("res://runtime/realtime_save.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
var counts:Dictionary={}
var severe:=0
var invalid:=0
var physical_max:=0
var projection_max:=0
func _initialize()->void: call_deferred("run")
func add(key:String)->void: counts[key]=int(counts.get(key,0))+1
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or args[0] not in ["qa_long_009_seed1","qa_long_009_seed2"] or not args[1].is_valid_int(): quit(2); return
	var entries:=Store.new("res://"+args[0]+".json").candidates()
	if entries.is_empty(): quit(2); return
	var state:Dictionary=entries[0].state
	var w:=Model.new(); w.spatial_motion_enabled=true
	if not w.restore(state.world): quit(2); return
	var begin:=w.minute; var original:Dictionary=w.totals.duplicate(true); var t:=Time.get_ticks_usec()
	for k in range(int(args[1])*288):
		var previous:Dictionary={}
		for a in w.animals.values():
			if a.alive: previous[a.uid]={"cell":a.cell.duplicate(),"attached":a.attached,"species":a.species_id,"physical":Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))}
		w.tick()
		for a in w.animals.values():
			if not a.alive: continue
			if a.hunger>=95 or a.thirst>=95: severe+=5
			if not previous.has(a.uid): continue
			var old:Dictionary=previous[a.uid]
			if old.attached!="" and a.attached=="":
				var seg:Dictionary=w.space_segments.get(a.uid,{})
				var dest:=Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
				if seg.is_empty() or seg.from!=old.physical or seg.to!=dest or Vector2(dest.x-old.physical.x,dest.y-old.physical.y).length()>48.001: invalid+=1
			elif w.distance(w.pos(a.cell),w.pos(old.cell))>1: invalid+=1
			if old.species=="METAPOD" and a.cell!=old.cell: invalid+=1
		for i in range(w.events.size()-1,-1,-1):
			var e:Dictionary=w.events[i]
			if e.minute!=w.minute: break
			if e.kind in ["game_started","game_completed","game_cancelled","chase_round","spar_started","spar_finished","spar_cancelled"]:
				add(e.kind+":"+str(e.data.get("mode",e.data.get("result","")))+":"+str(w.animals[e.uid].species_id))
			if e.kind=="chase_round" and e.data.result=="tagged": add("tag_receipts")
		if k%12==0:
			for a in w.animals.values():
				if not w.visible_body(a): continue
				var p:=Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
				physical_max=maxi(physical_max,Space.collision_count(w,a,p,false))
				if not Space.projection_permits(a,p,p,stationary(w,a)): projection_max=1
	var live:=0; var healthy:=0.0
	for a in w.animals.values():
		if a.alive: live+=1; healthy+=float(Vitals.percent(a))
	var delta:Dictionary={}
	for key in ["spar_completed","spar_cancelled","battle_serial","births","hatches","evolutions","deaths","steps","region_crossings"]: delta[key]=int(w.totals.get(key,0))-int(original.get(key,0))
	for key in ["games_started","games_completed","games_cancelled"]:
		delta[key]={}
		for mode in ["chase","race","hide_seek"]: delta[key][mode]=int(w.totals.get(key,{}).get(mode,0))-int(original.get(key,{}).get(mode,0))
	print("COMPETITION_COMPARE ",JSON.stringify({"seed":state.seed,"from":begin,"to":w.minute,"delta":delta,"counts":counts,"live":live,"health":healthy/maxi(1,live),"severe_minutes":severe,"invalid":invalid,"physical_max":physical_max,"projection_violation":projection_max,"wall_ms":(Time.get_ticks_usec()-t)/1000.0}))
	quit(0 if invalid==0 else 1)
func stationary(w,a:Dictionary)->Array:
	var e:=Space.sweep_context(w,a)
	for item in e: item[1]=item[0]; item[2]=item[0]; item[5]=false
	return e
