extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const OUT="res://.motion-unification/water-replan-dec09/"
var worlds:Dictionary={}
var days:int=maxi(2,int(OS.get_environment("HABITAT_QA_DAYS")))
var founders:Dictionary={}
var tracked:Dictionary={}
var transfers:=0
var rejected:=0
var severe:=0
var observed:=0
var rows:Array=[]
var reversals:=0
var premature:=0
var deaths_seen:Dictionary={}
var death_causes:Dictionary={}
var survey_depth:Dictionary={}
func _initialize():call_deferred("run")
func configure(w):
	for k in ["habitat_owner_enabled","local_cohort_policy","remote_cohort_enabled","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled","persistent_motion_deadlines","mixed_motion_deadlines","local_rare_motion"]:w.set_meta(k,true)
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("lod_motion_stride",6);w.cohort_focus_changed()
func known()->Dictionary:
	var result:Dictionary={}
	for w in worlds.values():
		for table in [w.animals,w.habitat_records,w.population_retired,w.trainers]:
			for uid in table:result[uid]=true
	return result
func commit_departures(goal:int)->bool:
	# Same production transfer contract, no test-only teleport. New regions
	# are discovered on the actual departure clock, just like the worker.
	for id in worlds.keys():
		var w=worlds[id]
		var pending:Array=[]
		for uid in w.animals:
			if w.animals[uid].has("region_journey") and T.M.ready(w,w.animals[uid]):pending.append(uid)
		for uid in pending:
			w=worlds[id]
			if not w.animals.has(uid) or not T.M.ready(w,w.animals[uid]):continue
			var target:String=w.animals[uid].region_journey.to
			if not worlds.has(target):
				var dest:=S.create_at_epoch(target,goal)
				if dest==null:print("MULTI_BLOCKER no native discovery ",target);return false
				worlds[target]=dest;configure(dest)
			var tx:=T.prepare(w,worlds[target],id,target,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),known(),true)
			if not tx.ok:tx=T.prepare(w,worlds[target],id,target,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),known())
			if not tx.ok:
				rejected+=1
				w.animals[uid].erase("region_journey");w.animals[uid].last_region_move=w.minute
				print("MULTI_REJECT ",JSON.stringify({"uid":uid,"from":id,"to":target,"reason":tx.reason,"minute":w.minute}))
				continue
			for moved_uid in tx.uids:
				var old:Dictionary=w.animals[moved_uid];var arrival:Dictionary=old.get("regional_arrival",{})
				var reverse:bool=arrival.get("from","")==target and w.minute-int(arrival.get("minute",-100000))<1440
				var short:bool=reverse and int(survey_depth.get(moved_uid,{}).get("depth",0))<T.M.ARRIVAL_SURVEY_RADIUS
				reversals+=int(reverse);premature+=int(short and old.hunger<95 and old.thirst<95)
				print("MIGRANT ",JSON.stringify({"uid":moved_uid,"species":old.species_id,"minute":w.minute,"from":id,"to":target,"hunger":old.hunger,"thirst":old.thirst,"return":reverse,"short":short,"arrival_age":w.minute-int(arrival.get("minute",w.minute))}))
			for moved_uid in tx.uids:survey_depth[moved_uid]={"minute":tx.destination.minute,"depth":0}
			worlds[id]=tx.source;worlds[target]=tx.destination
			configure(tx.source);configure(tx.destination);transfers+=tx.uids.size()
			print("MULTI_TRANSFER ",JSON.stringify({"uids":tx.uids,"from":id,"to":target,"minute":tx.source.minute}))
	return true
func run():
	var root_id:="8,5";var w:=S.create_at_epoch(root_id,360*96)
	if w==null:quit(2);return
	worlds[root_id]=w
	for a in w.animals.values():
		founders[a.uid]=a.species_id
		if a.species_id=="VENONAT":tracked[a.uid]=a.gender
	configure(w)
	var start:=S.clock(w);var now:=start
	while now<start+days*1440*96:
		now+=480
		for id in worlds.keys():
			var model=worlds[id]
			while not S.advance_native_toward(model,now,0):pass
			for table in [model.animals,model.habitat_records]:
				for actor in table.values():
					if not actor.alive or not actor.has("regional_arrival"):continue
					var a:Dictionary=actor.regional_arrival
					var depth:int=T.M.entry_depth(model,actor,model.pos(actor.cell))
					var row:Dictionary=survey_depth.get(actor.uid,{"minute":a.minute,"depth":0})
					if int(row.minute)!=int(a.minute):row={"minute":a.minute,"depth":0}
					row.depth=maxi(int(row.depth),depth);survey_depth[actor.uid]=row
			for event in model.events:
				if event.kind!="death" or deaths_seen.has(event.uid):continue
				deaths_seen[event.uid]=true;var cause:String=event.data.get("cause","unknown")
				death_causes[cause]=int(death_causes.get(cause,0))+1
				print("MULTI_DEATH ",JSON.stringify({"region":id,"uid":event.uid,"minute":event.minute,"data":event.data}))
		if not commit_departures(now):quit(2);return
		var elapsed:=int((now-start)/96)
		if elapsed%60==0:
			for id in worlds:
				var model=worlds[id];var records:Dictionary=model.animals.duplicate(false);model.HabitatOwner.snapshot_records(model,records)
				for a in records.values():
					if not a.alive or a.is_egg:continue
					observed+=1;severe+=int(a.hunger>=95 or a.thirst>=95)
		if elapsed%1440!=0:continue
		var states:Dictionary={};var live:=0;var eggs:=0;var deaths:=0;var births:=0;var species:Dictionary={};var vn:Dictionary={};var originals:=0
		for id in worlds:
			var model=worlds[id];var snap:Dictionary=model.snapshot();states[id]=snap
			deaths+=int(model.totals.deaths);births+=int(model.totals.births)
			for a in snap.animals.values():
				if tracked.has(a.uid):vn[a.uid]={"region":id,"alive":a.alive,"hunger":a.hunger,"hp":a.hp,"cell":a.cell,"species":a.species_id}
				if not a.alive:continue
				if a.is_egg:eggs+=1;continue
				live+=1;species[a.species_id]=int(species.get(a.species_id,0))+1
				if founders.has(a.uid):originals+=1
		var directory:=S.identity_directory(states)
		var ok:bool=directory.get("ok",false) and founders.keys().all(func(uid):return directory.owners.has(uid))
		if elapsed==1440 or elapsed==days*1440 or elapsed==14400:
			for id in states:
				if S.restore_native(id,JSON.parse_string(JSON.stringify(states[id])),directory.get("known",{}))==null:ok=false
		var row:Dictionary={"day":int(elapsed/1440),"regions":worlds.size(),"living":live,"eggs":eggs,"births":births,"deaths":deaths,"originals_alive":originals,"venonat":vn,"species":species,"transfers":transfers,"rejected":rejected,"severe":severe,"observed":observed,"identity_ok":ok,"recent_reversals":reversals,"premature_reversals":premature,"death_causes":death_causes.duplicate()}
		rows.append(row);print("MULTI_DAY ",JSON.stringify(row))
		var f:=FileAccess.open(OUT+"daily.json",FileAccess.WRITE);f.store_string(JSON.stringify(rows));f.close()
		if not ok:quit(1);return
		await process_frame
	var result:Dictionary={"days":days,"final":rows.back(),"ok":severe<=ceili(float(observed)*0.01) and transfers>0 and premature==0 and tracked.keys().all(func(uid):return rows.back().venonat.get(uid,{}).get("alive",false)) and deaths_seen.size()==int(rows.back().deaths)}
	print("MULTI_RESULT ",JSON.stringify(result));quit(0 if result.ok else 1)
