extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const P=preload("res://runtime/ecology/ecology_partner.gd")
const CP="res://qa_reports/partner_regional_checkpoint_dec12.json"
var input_path:String=CP
var output_path:String=CP
var run_ms:int=45000
var stop_on_reject:bool=false
var failure:Dictionary={}
var worlds:Dictionary={}
var first:Dictionary={}
var days:Array=[]
var base:int
var clock:int
var transfers:=0
var rejected:Dictionary={}
var expired:=0
var known:Dictionary={}
func _initialize()->void:call_deferred("run")
func setup(w):
	S.configure_remote_habitat(w)
	for k in ["persistent_motion_deadlines","mixed_motion_deadlines","local_rare_motion"]:w.set_meta(k,true)
func first_region(id:String):
	if id!=S.Atlas.ANCHOR:return S.create_at_epoch(id,clock)
	# The historical isolated sample began at 8,5, not at the formal
	# anchor. Only admit a previously unseen anchor, using the same native
	# founder installation as formal startup, never replacing a snapshot.
	for uid in known:
		if uid is String and uid.begins_with("wild:caterpie:") and S.Atlas.uid_origin(uid)==id:
			print("REGIONAL_ANCHOR_HISTORY_MISSING ",uid);return null
	var w=S.model(id)
	w.setup()
	if not w.initialized or not w.KantoTrialMap.install_founders(w):return null
	w.minute=int(clock/480)*5;w.rt_subtick=clock%480
	print("REGIONAL_FIRST_ANCHOR ",id," founders=",w.animals.size()," minute=",w.minute)
	return w
func all_states()->Dictionary:
	var out:Dictionary={}
	for id in worlds:out[id]=worlds[id].snapshot()
	return out
func save()->bool:
	var states:=all_states()
	var directory:=S.identity_directory(states)
	if not directory.get("ok",false):return false
	if not first.keys().all(func(uid):return directory.owners.has(uid)):return false
	# Restore each separately; avoid a second full live world set.
	for id in states:
		if S.restore_native(id,JSON.parse_string(JSON.stringify(states[id])),directory.known)==null:
			print("REGIONAL_RESTORE_FAILED ",id);return false
	var tmp:=FileAccess.open(output_path+".tmp",FileAccess.WRITE)
	if tmp==null:return false
	tmp.store_string(JSON.stringify({"states":states,"first":first,"base":base,"clock":clock,"daily":days,"transfers":transfers,"rejected":rejected,"expired":expired}))
	tmp.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(output_path+".tmp"),ProjectSettings.globalize_path(output_path))==OK
func sample()->Dictionary:
	var result:Dictionary={"day":int((clock-base)/(1440*96)),"clock":clock,"regions":worlds.size(),"living":0,"eggs":0,"births":0,"hatches":0,"deaths":0,"hidden":0,"rare":0,"shiny":0,"rare_parents":0,"founder_rare_alive":0,"death_causes":{},"pending_dead":0,"pending_live":0,"expired_live":0,"transfers":transfers,"rejected":rejected.duplicate(),"max_level":0,"due_eggs":0,"overdue_eggs":0,"egg_max_age":0,"egg_min_remaining":2147483647,"born_living":0,"born_hidden":0,"born_rare":0,"born_dead":0,"rare_dead":0,"hidden_dead":0,"migration_expiries_retained":0}
	for id in worlds:
		var w=worlds[id];var rows:Dictionary=w.animals.duplicate(false);w.HabitatOwner.snapshot_records(w,rows)
		result.births+=int(w.totals.births);result.hatches+=int(w.totals.hatches);result.deaths+=int(w.totals.deaths)
		result.migration_expiries_retained+=w.recent_events("regional_migration_expired").size()
		for a in rows.values():
			if a.species_id=="HUMAN":continue
			var spec:Dictionary=w.individual.species(a)
			var hidden:bool=a.ability in spec.get("hidden_abilities",[]) and a.ability not in spec.get("abilities",[])
			var rare:bool=hidden or a.shiny or not P.appraisal(w,a).is_empty()
			if not a.alive:
				var cause:String=a.get("meat",{}).get("cause","unknown")
				for e in a.memories:
					if e.kind=="death":cause=e.data.get("cause",cause)
				result.death_causes[cause]=int(result.death_causes.get(cause,0))+1
				result.born_dead+=int(not a.parents.is_empty());result.hidden_dead+=int(hidden);result.rare_dead+=int(rare)
				result.pending_dead+=int(a.has("region_journey"));continue
			if a.is_egg:
				var remaining:int=w.Reproduction.incubation(a)-int(a.stage_age)
				result.eggs+=1;result.due_eggs+=int(remaining<=0);result.overdue_eggs+=int(remaining<=-60)
				result.egg_max_age=maxi(result.egg_max_age,int(a.stage_age));result.egg_min_remaining=mini(result.egg_min_remaining,remaining)
				continue
			if not a.parents.is_empty():
				result.born_living+=1;result.born_hidden+=int(hidden);result.born_rare+=int(rare)
			result.living+=1;result.hidden+=int(hidden);result.rare+=int(rare);result.shiny+=int(a.shiny)
			result.rare_parents+=int(rare and not a.parents.is_empty());result.founder_rare_alive+=int(first.get(a.uid,false));result.max_level=maxi(result.max_level,int(a.level))
			if a.has("region_journey"):
				result.pending_live+=1;result.expired_live+=int(int(a.region_journey.until)<w.minute)
	return result
func dispatch()->bool:
	for id in worlds.keys():
		var w=worlds[id]
		var pending:Array=[]
		for a in w.animals.values():
			if a.has("region_journey") and T.M.ready(w,a):pending.append(a.uid)
		for uid in pending:
			w=worlds[id]
			if not w.animals.has(uid) or not T.M.ready(w,w.animals[uid]):continue
			var target:String=w.animals[uid].region_journey.to
			if not worlds.has(target):
				var dest=first_region(target)
				if dest==null:
					print("REGIONAL_REGION_CREATION_FAILED ",JSON.stringify({"from":id,"to":target,"uid":uid,"minute":w.minute}));return false
				setup(dest);worlds[target]=dest
				for a in dest.animals.values():known[a.uid]=true
			for table in [w.animals,w.habitat_records,w.population_retired,w.trainers]:known.merge(table,false)
			var tx:=T.prepare_scoped(w,worlds[target],id,target,uid,known,true)
			if not tx.ok:tx=T.prepare(w,worlds[target],id,target,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),known,true)
			if not tx.ok:tx=T.prepare(w,worlds[target],id,target,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),known)
			if not tx.ok:
				var reason:String=tx.get("reason","unknown")
				rejected[reason]=int(rejected.get(reason,0))+1
				print("REGIONAL_REJECT ",JSON.stringify({"minute":w.minute,"uid":uid,"from":id,"to":target,"reason":reason}))
				if stop_on_reject and reason in ["native_history_or_ownership","preflight_restore"]:
					failure={"minute":w.minute,"uid":uid,"from":id,"to":target,"reason":reason}
					var f:=FileAccess.open(output_path+".failure.json",FileAccess.WRITE)
					f.store_string(JSON.stringify({"source":w.snapshot(),"destination":worlds[target].snapshot(),"known":known,"failure":failure}))
					f.close()
					var raw:=FileAccess.open(output_path+".failure.var",FileAccess.WRITE)
					if raw!=null:
						raw.store_var({"source":w.snapshot(),"destination":worlds[target].snapshot(),"known":known,"failure":failure})
						raw.close()
					return false
				w.animals[uid].erase("region_journey");w.animals[uid].last_region_move=w.minute
				continue
			worlds[id]=tx.source;worlds[target]=tx.destination
			setup(tx.source);setup(tx.destination)
			transfers+=tx.uids.size()
			print("PARTNER_REGIONAL_TRANSFER ",id," -> ",target," ",tx.uids)
	return true
func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("input="):input_path=arg.trim_prefix("input=")
		if arg.begins_with("output="):output_path=arg.trim_prefix("output=")
		if arg.begins_with("ms="):run_ms=clampi(int(arg.trim_prefix("ms=")),1000,180000)
		if arg=="stop_on_reject":stop_on_reject=true
	if FileAccess.file_exists(input_path):
		var cp:Variant=JSON.parse_string(FileAccess.get_file_as_string(input_path))
		if not cp is Dictionary:quit(2);return
		var directory:=S.identity_directory(cp.states)
		if not directory.get("ok",false):quit(2);return
		known=directory.known;base=int(cp.base);clock=int(cp.clock);days=cp.daily;first=cp.first;transfers=int(cp.transfers);rejected=cp.rejected;expired=int(cp.expired)
		for id in cp.states:
			var w:=S.restore_native(id,cp.states[id],known)
			if w==null:quit(2);return
			worlds[id]=w;setup(w)
	else:
		var w:=S.create_at_epoch("8,5",360*96)
		if w==null:quit(2);return
		worlds["8,5"]=w;setup(w);base=S.clock(w);clock=base
		for a in w.animals.values():
			first[a.uid]=not P.appraisal(w,a).is_empty();known[a.uid]=true
		days.append(sample())
	var stop:=Time.get_ticks_msec()+run_ms
	var day:=int((clock-base)/(1440*96))
	while day<100 and Time.get_ticks_msec()<stop:
		clock=mini(base+1440*96*100,clock+480)
		for id in worlds.keys():
			var w=worlds[id]
			while not S.advance_remote_toward(w,clock,0,2):pass
		if not dispatch():quit(2);return
		var next:=int((clock-base)/(1440*96))
		if next>day:
			day=next;days.append(sample());print("PARTNER_REGIONAL_DAY ",JSON.stringify(days.back()))
		if clock%5760==0:await process_frame
	var row:=sample()
	var ok:=save()
	print("PARTNER_REGIONAL_PROGRESS ",JSON.stringify(row.merged({"checkpoint_restore":ok,"elapsed_minutes":int((clock-base)/96)})))
	quit(0 if ok else 2)
