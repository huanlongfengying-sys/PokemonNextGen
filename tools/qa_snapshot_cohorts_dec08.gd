extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const Worker=preload("res://runtime/ecology/ecology_region_worker.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("SNAPSHOT_COHORT ","PASS " if ok else "FAIL ",label)
func request(worker,job:Dictionary)->Dictionary:
	if not worker.start(job):return {}
	var t:=Time.get_ticks_usec()
	while Time.get_ticks_usec()-t<55000000:
		var r:Dictionary=worker.poll()
		if not r.is_empty():return r
		await process_frame
		OS.delay_msec(4)
	return {}
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var initial:Dictionary=w.snapshot()
	var init_hash:=JSON.stringify(initial).sha256_text()
	var start:=Time.get_ticks_usec();var result:=C.advance(initial,3840);var ms:=float(Time.get_ticks_usec()-start)/1000.0
	print("SNAPSHOT_INITIAL ",JSON.stringify({"ok":result.get("ok",false),"reason":result.get("reason",""),"groups":result.get("groups",0),"animals":initial.animals.size(),"resources":initial.resources.size(),"ms":ms}))
	ck(result.get("ok",false),"ordinary real native regional snapshot admits independent interval")
	if not result.get("ok",false):quit(1);return
	var out:Dictionary=result.snapshot
	ck(C.clock(out)==3840 and out.minute==40,"exact elapsed forty minutes without physics stepping")
	ck(initial.animals.keys()==out.animals.keys() and initial.animals.keys().all(func(uid):return initial.animals[uid].personal_id==out.animals[uid].personal_id and (not initial.animals[uid].alive or out.animals[uid].age==initial.animals[uid].age+40)),"identity and individual age preserved")
	ck(JSON.stringify(initial).sha256_text()==init_hash,"source snapshot untouched until publish")
	ck(result.meals>0 or result.drinks>0,"real group intake transactions")
	var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(out)))
	ck(restored!=null,"all original native validators accept independent snapshot")
	if restored!=null:
		ck(restored.Entities.Basins.conserved(restored,restored.resources,restored.animals,restored.caves,restored.totals,restored.water_cells) and restored.Meat.valid(restored,restored.animals,restored.totals,restored.caves,restored.minute) and restored.Waste.valid(restored.animals,restored.soil,restored.totals,true),"native water, meat and residue ledgers")
	var baseline:=S.restore_native(id,JSON.parse_string(JSON.stringify(initial)))
	if baseline==null:quit(2);return
	baseline.set_meta("remote_event_span",0);baseline.set_meta("lod_motion_stride",6);baseline.set_meta("lod_motion_focus",Vector2i(-1,-1));baseline.set_meta("lod_event_queue",true);baseline.set_meta("remote_cohort_enabled",true)
	start=Time.get_ticks_usec()
	while not S.advance_native_toward(baseline,3840,0):pass
	var old_ms:=float(Time.get_ticks_usec()-start)/1000.0
	ck(S.clock(baseline)==3840,"baseline completes equal elapsed time")
	var invalid:=initial.duplicate(true);invalid.world_fields={"pending":{}}
	ck(not C.advance(invalid,3840).get("ok",false),"pending field transaction never silently skipped")
	var current:Dictionary=out;var pure_minutes:=40;var second_start:=Time.get_ticks_usec()
	for i in range(8):
		var next:=C.advance(current,C.clock(current)+3840,id)
		if not next.get("ok",false):print("INDEPENDENT_BOUNDARY ",current.minute," ",next.reason);break
		current=next.snapshot;pure_minutes+=int(next.minutes)
		print("INDEPENDENT_STEP ",current.minute," meals=",next.meals," drinks=",next.drinks)
	ck(pure_minutes>=120,"independent path evolves at least two hours including hourly resource transactions")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(current)))!=null,"multi-hour independent snapshot accepted by native restore")
	print("INDEPENDENT_LONG_RESULT ",pure_minutes," wall_ms=",float(Time.get_ticks_usec()-second_start)/1000.0)
	var worker:=Worker.new();var prior:=S.encode(initial);var direct_jobs:=0;var direct_ms:=0.0
	for j in range(8):
		var base:=j*3840
		var r:Dictionary=await request(worker,{"id":id,"prior":prior,"epoch":0,"base":base,"goal":base+3840,"known":{},"tier":2})
		print("COHORT_IPC_JOB ",JSON.stringify({"job":j,"ok":r.get("ok",false),"direct":r.get("snapshot_only",false),"reason":r.get("snapshot_boundary",""),"total_us":r.get("total_us",0),"setup_us":r.get("setup_us",-1),"clock":r.get("clock",-1)}))
		if not r.get("ok",false) or int(r.clock)!=base+3840:break
		if r.get("snapshot_only",false) and int(r.setup_us)==0:direct_jobs+=1;direct_ms+=float(r.total_us)/1000.0
		prior=r.snapshot
	ck(direct_jobs==8,"eight actual background jobs advance without native world restoration")
	ck(S.restore_native(id,S.decode(prior))!=null,"actual worker output reloads into native world")
	var old:Dictionary=await request(worker,{"id":id,"prior":S.encode(initial),"epoch":0,"base":0,"goal":3840,"known":{},"tier":2,"snapshot_cohort_enabled":false})
	ck(old.get("ok",false) and not old.get("snapshot_only",false),"same background process completes native comparison")
	print("COHORT_IPC_RESULT ",JSON.stringify({"direct_jobs":direct_jobs,"direct_total_ms":direct_ms,"direct_avg_ms":direct_ms/maxi(1,direct_jobs),"native_ms":float(old.get("total_us",0))/1000.0,"launches":worker.launches}))
	worker.shutdown()
	# Stress a genuine hunter from the unchanged native habitat. Change
	# only hunger/energy in this isolated fixture, never positions or stats.
	var trial:Dictionary=initial.duplicate(true);var ledger:=C.Ledger.new(trial,id)
	var idx:=C.index(trial);var hunter:Dictionary={};var habitat:Dictionary={}
	for g in idx.groups.values():
		for uid in g.ids:
			var a:Dictionary=trial.animals[uid]
			if not C.Profiles.hunts(a):continue
			a.hunger=85.0;a.energy=100.0
			for b in trial.animals.values():
				if b.uid==uid or not C.Profiles.prey_for(a,b) or C.key(C.sector(C.cell(b.cell)))!=g.sector or C.Profiles.aquatic_resident(a)!=C.Profiles.aquatic_resident(b):continue
				if not ledger.load_identity():continue
				var value:=C.Birds.hunt_value(ledger,a,b,float(ledger.distance(C.cell(a.cell),C.cell(b.cell))))
				if value.get("viable",false):hunter=a;habitat=g;break
			if not hunter.is_empty():break
		if not hunter.is_empty():break
	if not hunter.is_empty():
		var source:Dictionary=trial.duplicate(true);var uid:String=hunter.uid;var kill:=false
		for j in range(12):
			trial=source.duplicate(true);ledger=C.Ledger.new(trial,id)
			for k in range(j):ledger.rng.randf()
			if C.hunt(trial,ledger,trial.animals[uid],habitat,idx) and int(trial.totals.get("deaths",0))>int(source.totals.get("deaths",0)):
				trial.rng_state=str(ledger.rng.state);kill=true;break
		ck(kill,"statistical hunt completes actual death and food transaction")
		if kill:
			ck(int(trial.totals.get("meat_generated_g",0))>=int(trial.totals.get("meat_eaten_g",0)) and int(trial.totals.get("meat_eaten_g",0))>0,"carcass mass is debited once")
			ck(S.restore_native(id,JSON.parse_string(JSON.stringify(trial)))!=null,"predation fixture restores with native validators")
			print("COHORT_PREDATION_RESULT ",JSON.stringify({"deaths":trial.totals.get("deaths",0),"generated_g":trial.totals.get("meat_generated_g",0),"eaten_g":trial.totals.get("meat_eaten_g",0)}))
	else:print("COHORT_PREDATION_UNEXERCISED no viable pair in initial habitat")
	print("SNAPSHOT_COHORT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"old_ms":old_ms,"new_ms":ms,"minutes":result.minutes,"groups":result.groups,"actors":result.actors,"meals":result.meals,"drinks":result.drinks}))
	quit(0 if failures.is_empty() else 1)
