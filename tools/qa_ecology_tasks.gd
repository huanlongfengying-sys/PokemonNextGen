extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
const Tasks=preload("res://runtime/ecology/ecology_activity_tasks.gd")
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var completed:=0
	for mode in Tasks.MODES:
		var w:=Model.new(); w.setup()
		w.animals.clear()
		for r in w.resources.values(): r.occupants.clear()
		for i in range(84): w.tick()
		var species:String="BUTTERFREE" if mode in Tasks.WING else "CATERPIE"
		var target:String=Leisure.MODES[mode].resource
		var candidates:Array=[Vector2i(16,16)]
		if target!="":
			candidates.clear()
			for r in w.resources.values():
				if r.kind!=target or (target=="leaf" and r.stock<1): continue
				for p in w.available_cells(r,false):
					if w.walkable(p) and p not in candidates: candidates.append(p)
		var success:=false
		for p in candidates:
			w.animals.clear(); w.activities.clear()
			for r in w.resources.values(): r.occupants.clear()
			var id:=w.spawn(species,p,"FEMALE")
			var a:Dictionary=w.animals[id]; a.activity="rest"; a.energy=95; a.hunger=5; a.thirst=5; a.entertainment=40
			if not Leisure.start(w,a,mode): continue
			var session:Dictionary=w.activities[a.leisure_id]
			if mode in Tasks.GROUP:
				var other:=w.spawn(species,p,"MALE")
				var b:Dictionary=w.animals[other]; b.activity="rest"; b.energy=95; b.hunger=5; b.thirst=5; b.entertainment=40
				if not Leisure.join(w,session,b,"performer",Leisure.slot_for(w,session,b)): continue
			if not Tasks.configure(w,session): continue
			success=true
			var reward:float=a.entertainment
			var state:=Tasks.tick(w,session,Leisure.MODES[mode])
			check(state=="continue" and a.entertainment==reward,mode+" assembly has no reward")
			var valid:=true; var legal:=true; var phase_actions:Dictionary={}
			for i in range(36):
				var before:Dictionary={}
				for member in w.animals.values(): before[member.uid]=w.pos(member.cell)
				w.minute+=5
				state=Tasks.tick(w,session,Leisure.MODES[mode])
				for member in w.animals.values():
					if w.distance(before[member.uid],w.pos(member.cell))>1: legal=false
					if member.activity!="rest": phase_actions[member.activity]=true
				if state!="continue": break
				var clone:=Model.new()
				if not clone.restore(JSON.parse_string(JSON.stringify(w.snapshot()))): valid=false; break
			check(valid,mode+" in-flight save validates")
			check(legal,mode+" no multi-cell actor teleport")
			check(state=="complete" and a.entertainment>reward,mode+" completion and actual reward")
			check(phase_actions.keys().all(func(action):return action in Actions.action_ids()),mode+" every observed action has explicit clip")
			for uid in session.members.keys(): Leisure.remove(w,w.animals[uid],"complete")
			check(w.resources.values().all(func(r):return r.get("carrier","")==""),mode+" no lost carried object")
			if state=="complete" and valid and legal: completed+=1
			break
		check(success,mode+" legal venue exists")
	print("TASK_QA ",checks," completed=",completed," modes=",Leisure.MODES.size()," clips=",Actions.action_ids().size()," failed=",failures)
	quit(0 if failures.is_empty() else 1)
