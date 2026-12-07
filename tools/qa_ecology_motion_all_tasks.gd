extends "res://tools/qa_ecology_motion_sessions.gd"
func task_case(mode:String)->void:
	var w:=fixture(); w.minute=420; w.Habitat.hourly(w)
	var species:String="BUTTERFREE" if mode in w.Leisure.Tasks.WING else "CATERPIE"
	var target:String=w.Leisure.MODES[mode].resource
	var candidates:Array=[Vector2i(10,30),Vector2i(16,16),Vector2i(12,25),Vector2i(20,30)]
	if target!="":
		candidates.clear()
		for r in w.resources.values():
			if r.kind!=target or r.stock<1: continue
			for p in w.available_cells(r,false):
				if w.walkable(p) and p not in candidates: candidates.append(p)
	var reasons:Array=[]; var attempts:=0
	for p in candidates:
		if attempts>=12: break
		var a:=add(w,species,p)
		if a.is_empty(): continue
		a.entertainment=20
		var b:Dictionary={}
		var started:bool=w.Leisure.start(w,a,mode)
		if started:
			var s:Dictionary=w.activities[a.leisure_id]
			if mode in w.Leisure.Tasks.GROUP:
				for delta in [Vector2i(0,2),Vector2i(2,0),Vector2i(-2,0),Vector2i(0,-2),Vector2i(3,0)]:
					b=add(w,species,p+delta)
					if b.is_empty(): continue
					b.entertainment=20; bond(w,a,b)
					if w.Leisure.join(w,s,b,"performer",w.Leisure.slot_for(w,s,b)): break
					w.animals.erase(b.uid); a.relationships.erase(b.uid); b={}
				if b.is_empty(): started=false
			if started and w.Leisure.Tasks.configure(w,s):
				attempts+=1
				var before:float=a.entertainment; var state:String=w.Leisure.Tasks.tick(w,s,w.Leisure.MODES[mode])
				var no_credit:bool=state=="continue" and a.entertainment==before
				var legal:=true; var valid:=true; var saved:=false
				for i in range(36):
					if state!="continue": break
					if not saved and w.animals.values().any(func(v):return v.has("rt_walk") or v.has("rt_space")):
						saved=true; valid=clone(w)!=null
					legal=advance(w) and legal
					state=w.Leisure.Tasks.tick(w,s,w.Leisure.MODES[mode])
				if state=="complete" and legal and valid and no_credit and a.entertainment>before:
					check(true,mode+" legal real physical task completion")
					if mode=="dive_course":
						var down:int=0; var up:int=0
						for e in w.events:
							if e.kind!="continuous_space_arrived" or e.uid!=a.uid: continue
							if e.data.get("motion")=="dive" and float(e.data.from[2])>float(e.data.to[2]): down+=1
							if e.data.get("motion")=="pull_up" and float(e.data.from[2])<float(e.data.to[2]): up+=1
						check(down>=2 and up>=2,"dive course actually descends two bands and pulls up twice")
					if mode=="glide_course":
						var glides:int=0
						for e in w.events:
							if e.kind=="continuous_space_arrived" and e.uid==a.uid and e.data.get("motion")=="glide" and e.data.from[2]==e.data.to[2] and e.data.from[2]>0: glides+=1
						check(glides>=4,"glide course actually travels four elevated horizontal segments")
					for uid in s.members.keys(): w.Leisure.remove(w,w.animals[uid],"complete")
					check(w.resources.values().all(func(r):return r.get("carrier","")=="") and clone(w)!=null,mode+" final ownership and save")
					print("TASK_MOTION_OK ",mode," attempts=",attempts," travel_saved=",saved)
					return
				reasons.append({"state":state,"valid":valid,"legal":legal,"task":s.task.duplicate(true),"actors":[a.cell,a.activity,a.get("rt_walk",{}),a.get("rt_space",{})]})
		# Isolated retries use a fresh world; no resource/reward changes
		# carried across venue trials.
		w=fixture(); w.minute=420; w.Habitat.hourly(w)
	check(false,mode+" complete on legal venue")
	print("TASK_MOTION_FAIL ",mode," attempts=",attempts," details=",JSON.stringify(reasons.slice(0,2)))
func run()->void:
	var filter:=OS.get_cmdline_user_args()
	for mode in fixture().Leisure.Tasks.MODES:
		if filter.is_empty() or mode in filter: task_case(mode)
	print("ALL_TASK_MOTION_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
