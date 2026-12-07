extends SceneTree
## Read-only diagnostic of actual natural session interruption. This does
## not alter probabilities, thresholds, collision volumes or rewards.
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Store=preload("res://runtime/realtime_save.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
var reasons:Dictionary={}
var samples:Dictionary={}
func _initialize()->void: call_deferred("run")
func count(d:Dictionary,k:String)->void: d[k]=int(d.get(k,0))+1
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].begins_with("qa_long_009_seed") or not args[0].is_valid_filename(): quit(2); return
	var candidates:=Store.new("res://"+args[0]+".json").candidates()
	if candidates.is_empty(): quit(2); return
	var state:Dictionary=candidates[0].state
	var w:=Model.new(); w.spatial_motion_enabled=true
	if not w.restore(state.world): quit(2); return
	for i in range(3*288):
		var before:Dictionary={}
		for s in w.activities.values():
			if s.mode not in ["chase","race"]: continue
			var g:Dictionary=s.get("game",{})
			var participants:Array=[]
			for uid in s.members:
				var a:Dictionary=w.animals[uid]
				participants.append({"uid":uid,"cell":a.cell.duplicate(),"band":a.get("flight_level",0),"hunger":a.hunger,"thirst":a.thirst,"energy":a.energy,"wait":a.get("space_wait",0)})
			before[s.id]={"mode":s.mode,"game":g.duplicate(true),"members":participants,"created":s.created}
		w.tick()
		for id in before:
			var old:Dictionary=before[id]
			if w.activities.has(id):
				var current:Dictionary=w.activities[id].get("game",{})
				if old.mode=="chase" and old.game.get("phase","")=="chase":
					count(samples,"chase_ticks")
					if int(current.get("round_steps",0))>int(old.game.get("round_steps",0)): count(samples,"chase_progress_ticks")
					else: count(samples,"chase_no_progress_ticks")
				continue
			var event_kinds:Array=[]
			for j in range(w.events.size()-1,-1,-1):
				var e:Dictionary=w.events[j]
				if e.minute!=w.minute: break
				if e.data.get("session","")!=id: continue
				var kind:String=e.kind
				if kind=="leisure_left": kind+=":"+str(e.data.get("reason",""))
				if kind not in event_kinds: event_kinds.append(kind)
			var phase:String=old.game.get("phase","unconfigured")
			var outcome:String="complete" if "game_completed" in event_kinds else "closed"
			count(reasons,old.mode+":"+phase+":"+outcome)
			print("SESSION_END ",JSON.stringify({"minute":w.minute,"session":id,"before":old,"receipts":event_kinds}))
	print("SPATIAL_SOCIAL_DIAGNOSIS ",JSON.stringify({"seed":state.seed,"tick":state.tick,"reasons":reasons,"samples":samples}))
	quit(0)
