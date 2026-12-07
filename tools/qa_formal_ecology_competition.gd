extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const OUT="res://.motion-unification/competition-accept-20261206/"
var failures:Array[String]=[]
var seen:Dictionary={}
var counts:Dictionary={}
var cross:Dictionary={}
var pairs:Dictionary={}
var last_event:Dictionary={}
var warnings:Array=[]
var severe:=0
var last_minute:=-1
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func collect(w:Model)->void:
	if not last_event.is_empty() and not w.events.is_empty() and is_same(last_event,w.events.back()): return
	var first:=0
	if not last_event.is_empty():
		for i in range(w.events.size()-1,-1,-1):
			if is_same(last_event,w.events[i]): first=i+1; break
	for i in range(first,w.events.size()):
		var e:Dictionary=w.events[i]
		if not e.kind.begins_with("competition_") and not e.kind.begins_with("individual_range_"): continue
		counts[e.kind]=int(counts.get(e.kind,0))+1
		if e.kind.begins_with("competition_") and w.animals.has(e.uid) and w.animals.has(e.data.get("other","")):
			var a:Dictionary=w.animals[e.uid]; var b:Dictionary=w.animals[e.data.other]
			var key:String=a.species_id+"/"+b.species_id
			pairs[key]=true
			if not w.Profiles.same_family(a,b): cross[e.kind]=int(cross.get(e.kind,0))+1
			if e.kind=="competition_warning": warnings.append(e.duplicate(true))
		if e.kind=="competition_ended": print("NATURAL_CONTEST ",e)
	if not w.events.is_empty(): last_event=w.events.back()
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.input_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game); await process_frame
	var w:Model=game.ecology
	check(w.initialized and preload("res://tools/qa_formal_founder_policy.gd").valid(w) and w.map_width==384 and w.map_height==288,"unmodified formal founders and map")
	game.set_process(false)
	var start:=Time.get_ticks_msec()
	var goal:=120
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("minutes="): goal=int(arg.substr(8))
	while w.minute<goal and Time.get_ticks_msec()-start<90000:
		w.advance_realtime(0.5)
		collect(w)
		if not w.biology_pending() and w.minute!=last_minute:
			last_minute=w.minute
			for a in w.animals.values():
				if a.alive and not a.is_egg and (a.hunger>=95 or a.thirst>=95): severe+=5
			if w.minute%30==0: print("NATURAL_PROGRESS ",w.minute," ",counts," cross=",cross," severe=",severe)
	var homes:=0; var eligible:=0; var solitary_group:=0
	for a in w.animals.values():
		if not w.Profiles.solitary(a) or not w.Profiles.stage(a,"adult") or not w.Profiles.mobile(a): continue
		eligible+=1
		if a.has("ecology_home"): homes+=1
		if w.Tribes.group_of(w,a.uid)!="": solitary_group+=1
	check(w.minute>=goal,"bounded natural duration reached")
	check(homes>0 and solitary_group==0,"solitary founders use individual homes, not tribes")
	check(int(counts.get("competition_warning",0))>0 and int(counts.get("competition_yielded",0))+int(counts.get("competition_ended",0))>0,"natural warnings and actual resolution")
	check(severe==0,"no severe hunger or thirst during observed window")
	var copy:=Model.new()
	copy.configure_kanto_test_profile(true); copy.formal_predation_enabled=true; copy.environment_enabled=true; copy.caves_enabled=true; copy.rodent_family_enabled=true; copy.bird_family_enabled=true; copy.spatial_motion_enabled=true; copy.size_variation_enabled=true; copy.realtime_combat_enabled=true; copy.continuous_ground_enabled=true; copy.continuous_space_enabled=true
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"formal natural snapshot restore")
	print("NATURAL_RESULT ",JSON.stringify({"minutes":w.minute,"counts":counts,"cross_family":cross,"pairs":pairs.keys(),"homes":homes,"eligible_solitary":eligible,"solitary_group":solitary_group,"severe_actor_minutes":severe,"wall_ms":Time.get_ticks_msec()-start}))
	game.free(); await process_frame
	quit(0 if failures.is_empty() else 1)
