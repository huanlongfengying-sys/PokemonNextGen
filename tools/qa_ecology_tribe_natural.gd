extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Store=preload("res://runtime/realtime_save.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true
	var entries:=Store.new("res://qa_long_009_seed1.json").candidates()
	if entries.is_empty() or not w.restore(entries[0].state.world): quit(2); return
	var start:=w.minute; var counts:Dictionary={}; var maximum:=0; var groups:=0; var leaders:=0; var severe:=0; var invalid:=0; var actual_meeting:=0
	var gatherings:Dictionary={}; var observed:Dictionary={}; var duties:Dictionary={}; var travelled:Dictionary={}; var finished_with_travel:=0
	for i in range(576):
		var previous:Dictionary={}
		for g in w.tribes.values():
			var m:Dictionary=g.get("mission",{})
			if not m.is_empty(): previous[g.id]={"leader":m.leader,"cell":w.animals[m.leader].cell.duplicate(),"started":m.started}
		w.tick()
		for id in previous:
			var old:Dictionary=previous[id]
			if w.animals[old.leader].cell!=old.cell: travelled[id+":"+str(int(old.started))]=true
		for a in w.animals.values():
			if a.alive and (a.hunger>=95 or a.thirst>=95): severe+=5
		if not w.Tribes.valid(w.tribes,w.animals,w.minute,w.next_tribe): invalid+=1
		groups=maxi(groups,w.tribes.size())
		var n:=0
		for g in w.tribes.values():
			maximum=maxi(maximum,g.members.size())
			if g.leader!="": n+=1
		leaders=maxi(leaders,n)
		for e in w.events:
			if e.minute!=w.minute: continue
			if e.kind.begins_with("tribe_"):
				counts[e.kind]=int(counts.get(e.kind,0))+1
				if e.kind=="tribe_gathering": gatherings[e.data.session]=true
				if e.kind in ["tribe_mission_started","tribe_mission_finished","tribe_mission_cancelled"]:
					var key:String=e.kind+":"+str(e.data.kind); duties[key]=int(duties.get(key,0))+1
					if e.kind=="tribe_mission_finished" and previous.has(e.data.tribe) and travelled.has(e.data.tribe+":"+str(int(previous[e.data.tribe].started))): finished_with_travel+=1
			if e.kind=="social_contact_started" and gatherings.has(e.data.session) and not observed.has(e.data.session):
				observed[e.data.session]=true; actual_meeting+=1
	print("TRIBE_NATURAL ",JSON.stringify({"from":start,"to":w.minute,"counts":counts,"duties":duties,"finished_with_travel":finished_with_travel,"max_members":maximum,"max_groups":groups,"max_leaders":leaders,"actual_meetings":actual_meeting,"invalid":invalid,"severe_minutes":severe}))
	quit(0 if invalid==0 and leaders>0 and groups>0 and severe==0 else 1)
