extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize(): call_deferred("run")
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func make_world(seed:int,full:bool)->Model:
	var w:=Model.new()
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=full; w.continuous_ground_enabled=full; w.continuous_space_enabled=full; w.environment_enabled=true; w.bird_family_enabled=true
	w.setup(seed)
	for a in w.animals.values(): w.detach(a)
	w.animals.clear()
	w.events.clear()
	# Explicit founding population, not inserted eggs, age, affinity or resources.
	for row in [["BEEDRILL",Vector2i(23,20),"FEMALE"],["BEEDRILL",Vector2i(25,20),"MALE"],["SPEAROW",Vector2i(33,22),"FEMALE"],["SPEAROW",Vector2i(35,22),"MALE"]]:
		var id:=w.spawn(row[0],row[1],row[2],false,[],true)
		if id=="": return null
	return w
func run():
	var full:bool="continuous" in OS.get_cmdline_user_args(); var days:=8; var seed:=20261205
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("days="): days=clampi(int(arg.substr(5)),1,90)
		if arg.begins_with("seed="): seed=int(arg.substr(5))
	var w:=make_world(seed,full)
	if w==null: quit(2); return
	var found:Dictionary={}; var births:Dictionary={}; var hatches:Dictionary={}; var evolved:Dictionary={}; var severe:=0; var bad:=0; var began:=Time.get_ticks_msec()
	for a in w.animals.values(): found[a.uid]=true
	var last:Dictionary={}; var last_trace:=-1; var balances:=0
	for i in range(days*288):
		if full:
			for sub in range(w.realtime_clock_steps()/48): w.advance_realtime(0.8)
		else: w.tick()
		if not w.Waste.valid(w.animals,w.soil,w.totals,true): balances+=1; bad+=1
		for e in w.events:
			if e.kind=="egg_lay_blocked" and int(e.minute)>last_trace:
				print("LAY_BLOCK ",e); last_trace=int(e.minute)
		for a in w.animals.values():
			var identity:=norm([a.uid,a.parents,a.personal_id,a.iv,a.gender,a.nature,a.shiny])
			if last.has(a.uid) and last[a.uid]!=identity: bad+=1
			last[a.uid]=identity
			if a.alive and not a.is_egg and (a.hunger>=95 or a.thirst>=95): severe+=5
			if a.uid not in found:
				if a.parents.size()!=2 or not w.animals.has(a.parents[0]) or not w.animals.has(a.parents[1]): bad+=1; continue
				var mother:Dictionary=w.animals[a.parents[0]]; var father:Dictionary=w.animals[a.parents[1]]
				var family:String=w.Profiles.get_profile(a).tribe_family
				if not w.Profiles.same_family(mother,father) or not w.Profiles.same_family(a,mother): bad+=1
				if a.uid not in births:
					births[a.uid]=family
					if not a.is_egg: bad+=1
					var iv_count:=0
					for k in a.iv:
						if a.iv[k] in [mother.iv[k],father.iv[k]]: iv_count+=1
					if iv_count<3: bad+=1
				if not a.is_egg: hatches[a.uid]=family
				if a.species_id!=w.Profiles.offspring(mother): evolved[a.uid]=a.species_id
		if bad>0 or severe>0:
			print("ACCEPT082_GATE_FAILED minute=",w.minute," bad=",bad," severe=",severe," balances=",balances)
			var dump:=FileAccess.open("res://.motion-unification/accept082/breed-failure-"+str(seed)+("-full" if full else "-coarse")+".json",FileAccess.WRITE); dump.store_string(JSON.stringify(w.snapshot())); dump.close()
			quit(1); return
		if (i+1)%288==0:
			var c:=Model.new(); c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=full; c.continuous_ground_enabled=full; c.continuous_space_enabled=full; c.environment_enabled=true; c.bird_family_enabled=true
			if not c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))):
				bad+=1; var f:=FileAccess.open("res://.motion-unification/cap077-breed-rejected.json",FileAccess.WRITE); f.store_string(JSON.stringify(w.snapshot())); f.close(); print("RESTORE_FAILED ",w.minute); quit(1); return
			if norm(c.snapshot())!=norm(w.snapshot()): bad+=1
			var states:Array=[]
			for a in w.animals.values(): states.append([a.species_id,a.gender,a.level,a.activity,a.hunger,a.thirst,a.energy,a.get("nectar_eaten",0),a.get("seed_eaten",0),a.alive,a.is_egg])
			print("BREED_DAY ",(i+1)/288," balance_errors=",balances," waste_generated=",w.totals.get("residue_generated",0)," mineralized=",w.totals.get("residue_mineralized",0)," births=",births," hatches=",hatches," evolved=",evolved," severe=",severe," bad=",bad," court=",w.totals.get("courtship_planned",0),"/",w.totals.get("courtship_end_reasons",{})," states=",states)
	print("BREED_FINAL ",{"seed":seed,"days":days,"continuous":full,"births":births,"hatches":hatches,"evolved":evolved,"severe":severe,"bad":bad,"wall_ms":Time.get_ticks_msec()-began})
	quit(0 if bad==0 and severe==0 and "weedle" in births.values() and "spearow" in births.values() and "weedle" in hatches.values() and "spearow" in hatches.values() else 1)
