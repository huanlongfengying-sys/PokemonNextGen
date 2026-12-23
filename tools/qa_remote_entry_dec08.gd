extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Worker=preload("res://runtime/ecology/ecology_region_worker.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("REMOTE_ENTRY ","PASS " if ok else "FAIL ",label)
func request(worker,job:Dictionary)->Dictionary:
	if not worker.start(job):return {}
	var t:=Time.get_ticks_usec()
	while Time.get_ticks_usec()-t<120000000:
		var result:Dictionary=worker.poll()
		if not result.is_empty():return result
		await process_frame
		OS.delay_msec(4)
	return {}
func run():
	var id:="8,3";var worker:=Worker.new()
	ck(S.remote_tier("7,3",id)==2 and S.remote_tier(id,id)==0,"all dormant maps use cohort tier while active map is local")
	var first:=await request(worker,{"id":id,"prior":"","epoch":0,"base":0,"goal":480,"tier":2,"known":{}})
	ck(first.get("ok",false) and first.get("clock",-1)==480,"actual native worker publishes initial dormant checkpoint")
	if not first.get("ok",false):worker.shutdown();quit(1);return
	var prior:String=first.snapshot;var initial:Dictionary=S.decode(prior);var goal:=480*144
	var t:=Time.get_ticks_usec();var jobs:=0;var cohort_ticks:=0;var habitat_events:=0;var motion_updates:=0;var last_clock:=480;var reused:=true
	while last_clock<goal and jobs<20:
		var response:=await request(worker,{"kind":"travel_prepare","id":id,"prior":prior,"goal":goal,"known":{}})
		jobs+=1
		if not response.get("ok",false):print("ENTRY_ERROR ",response);break
		reused=reused and response.get("reused_model",false)
		cohort_ticks+=int(response.get("cohort_ticks",0));habitat_events+=int(response.get("habitat_events",0));motion_updates+=int(response.get("motion_updates",0))
		var next:int=response.clock
		if next<=last_clock or next>goal:break
		last_clock=next;prior=response.snapshot
		print("ENTRY_CHECKPOINT ",last_clock,"/",goal," reuse=",response.reused_model," cohort=",response.cohort_ticks)
	ck(last_clock==goal and jobs>=2,"large dormant debt reaches exact clock across bounded jobs")
	ck(reused and worker.launches==1,"same accepted native worker cache reused without repeated model restores")
	ck(habitat_events>0 and motion_updates>0,"catch-up performs actual cohort and coarse movement work")
	var final:Dictionary=S.decode(prior);var restored:=S.restore_native(id,final)
	ck(restored!=null and S.snapshot_clock(final)==goal,"final checkpoint passes native restore")
	if restored!=null:
		ck(initial.animals.keys().all(func(uid):return restored.animals.has(uid) or restored.population_retired.has(uid)),"founder identity archives preserved")
		ck(restored.Entities.Basins.conserved(restored,restored.resources,restored.animals,restored.caves,restored.totals,restored.water_cells) and restored.Meat.valid(restored,restored.animals,restored.totals,restored.caves,restored.minute) and restored.Materials.valid_balance(restored,restored.animals,restored.caves,restored.totals),"native water meat and material ledgers conserved")
		restored.set_meta("remote_cohort_enabled",true);restored.set_meta("lod_motion_stride",6);S.resume_local(restored)
		ck(not restored.get_meta("remote_cohort_enabled",true) and restored.get_meta("lod_motion_stride",0)==1,"visible world resumes full native policy")
		var active_goal:=S.clock(restored)+480
		for i in range(4):
			if S.advance_toward(restored,active_goal,0):break
		ck(S.clock(restored)==active_goal and restored.remote_cohort_actor_ticks==0,"after entry actual local biology advances without cohort owner")
	worker.shutdown()
	print("REMOTE_ENTRY_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"jobs":jobs,"clock":last_clock,"cohort_ticks":cohort_ticks,"habitat_events":habitat_events,"motion_updates":motion_updates,"wall_ms":(Time.get_ticks_usec()-t)/1000.0,"launches":worker.launches}))
	quit(0 if failures.is_empty() else 1)
