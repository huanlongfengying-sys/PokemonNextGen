extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const Worker=preload("res://runtime/ecology/ecology_region_worker.gd")
var fails:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1
 if not ok:fails.append(label)
 print("THROUGHPUT ","PASS " if ok else "FAIL ",label)
func request(worker,job:Dictionary)->Dictionary:
 if not worker.start(job):return {}
 var t:=Time.get_ticks_usec()
 while Time.get_ticks_usec()-t<55000000:
  var r:Dictionary=worker.poll()
  if not r.is_empty():return r
  await process_frame
  OS.delay_msec(2)
 return {}
func run():
 var id:="7,5";var w:=S.create_at_epoch(id,360*96)
 if w==null:quit(2);return
 var initial:=w.snapshot();var encoded:=S.encode(initial);var start:=S.clock(w)
 var worker:=Worker.new()
 # Identical starting snapshot, old production-sized intervals vs shared habitat batch.
 var old_prior:=encoded;var old_ms:=0.0;var old_us:=0
 for i in range(3):
  var t:=Time.get_ticks_usec()
  var r:Dictionary=await request(worker,{"id":id,"prior":old_prior,"epoch":0,"base":start+i*3840,"goal":start+(i+1)*3840,"known":{},"tier":2})
  old_ms+=float(Time.get_ticks_usec()-t)/1000.0
  ck(r.get("ok",false) and r.get("clock",-1)==start+(i+1)*3840,"legacy 40-minute transaction "+str(i))
  if not r.get("ok",false):worker.shutdown();quit(1);return
  old_prior=r.snapshot;old_us+=int(r.get("total_us",0))
 var t:=Time.get_ticks_usec()
 var result:Dictionary=await request(worker,{"id":id,"prior":encoded,"epoch":0,"base":start,"goal":start+S.REMOTE_BATCH_STEPS,"known":{},"tier":2,"habitat_owner":true})
 var new_ms:=float(Time.get_ticks_usec()-t)/1000.0
 ck(result.get("ok",false) and result.get("clock",-1)==start+11520,"new two-hour real worker transaction reaches exact clock")
 if not result.get("ok",false):print("WORKER_FAIL ",result);worker.shutdown();quit(1);return
 var final:Dictionary=S.decode(result.snapshot)
 var restored:=S.restore_native(id,final)
 ck(restored!=null,"native restore worker output")
 ck(int(result.get("habitat_archived",0))>0 and int(result.get("habitat_events",0))>0,"worker actually uses habitat ownership")
 ck(initial.animals.keys().all(func(uid):return final.animals.has(uid) or final.get("population_retired",{}).has(uid)),"original identities retained")
 print("THROUGHPUT_DIAG ",JSON.stringify({"legacy_wall_ms":old_ms,"new_wall_ms":new_ms,"legacy_worker_us":old_us,"new_worker_us":result.get("total_us"),"archived":result.get("habitat_archived"),"events":result.get("habitat_events"),"meals":result.get("habitat_meals"),"minutes":120,"game_minutes_per_wall_second":120000.0/new_ms}))
 worker.shutdown()
 # Schedule uses real debt, does not advance any clock on admission.
 var cache:Dictionary={"4,3":0,"3,4":0};var horizons:Dictionary={};var dormant:Dictionary={"4,3":"","3,4":""}
 ck(S.next_remote_due("3,3",dormant,0,480,cache,horizons)=="" and cache["4,3"]==0,"no credit on non-due region")
 var due:=S.next_remote_due("3,3",dormant,0,5760,cache,horizons)
 ck(due!="" and cache[due]==0 and horizons[due]==5760,"real 60-minute near-region deadline")
 ck(S.remote_goal(0,30000)==11520,"catch-up is bounded and retains remaining debt")
 print("THROUGHPUT_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
 quit(0 if fails.is_empty() else 1)
