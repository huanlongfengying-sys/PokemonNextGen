extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const OUT="res://.motion-unification/remote-throughput-food-dec09/formal-remote10-result.json"
const MIN_FREE:=1610612736
func _initialize():call_deferred("run")
func run()->void:
 if DisplayServer.get_name()=="headless" or int(OS.get_memory_info().get("free",0))<MIN_FREE:quit(3);return
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
 root.add_child(game);await process_frame
 if not preload("res://tools/qa_formal_founder_policy.gd").valid(game.ecology) or not game.region_offscreen_enabled or not game.habitat_owner_mode_enabled:game.free();quit(2);return
 var w=game.ecology;var base:int=S.clock(w);var ids:Array=[]
 # Same production geographic generator, canonical snapshots, genuine clocks.
 # All three neighbors are seeded only for this isolated scheduler load test.
 for delta in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
  if int(OS.get_memory_info().get("free",0))<MIN_FREE:game.free();quit(3);return
  var id:String=S.Atlas.neighbor(game.region_active,delta)
  var remote:=S.create_at_epoch(id,base)
  if remote==null:game.free();quit(2);return
  var snap:=remote.snapshot();var identity:Dictionary={}
  for uid in snap.animals:identity[uid]=true
  for uid in snap.get("population_retired",{}):identity[uid]=true
  for uid in snap.get("trainers",{}):identity[uid]=true
  game.publish_remote_transfer_row(id,{"snapshot":S.encode(snap),"identities":identity,"departure":{},"clock":base})
  ids.append(id)
  remote=null;snap={}
 var frames:Array[float]=[];var peak:=0.0;var severe_frames:=0;var worst_lag:=0.0;var observations:=0;var critical:=0
 var samples:Array=[];var reason:="90_seconds"
 var first:=Time.get_ticks_usec();var last:=first;var next_sample:=first+15000000;var next_hour:=base+5760
 game.set_ecology_speed(10.0);game.ecology_clock_enabled=true
 while Time.get_ticks_usec()-first<90000000:
  await process_frame
  var now:=Time.get_ticks_usec();var ms:=float(now-last)/1000.0;last=now
  frames.append(ms);peak=maxf(peak,ms);severe_frames+=int(ms>500)
  var clock:int=S.clock(w)
  if clock>=next_hour and not w.biology_pending():
   next_hour+=5760
   for table in [w.animals,w.habitat_records]:
    for a in table.values():
     if a.alive and not a.is_egg:observations+=1;critical+=int(a.hunger>=95 or a.thirst>=95)
  if now>=next_sample:
   var lag:Dictionary={}
   for id in game.region_dormant:lag[id]=float(clock-int(game.region_clock_cache.get(id,base)))/96.0
   for n in lag.values():worst_lag=maxf(worst_lag,float(n))
   samples.append({"seconds":float(now-first)/1000000.0,"lag_minutes":lag,"commits":game.region_background_commits,"failures":game.region_background_failures})
   print("REMOTE10_SAMPLE ",JSON.stringify(samples.back()))
   next_sample=now+15000000
   if int(OS.get_memory_info().get("free",0))<MIN_FREE:reason="physical_memory_guard";break
 game.ecology_clock_enabled=false
 var elapsed:=float(last-first)/1000000.0;var actual:=float(S.clock(w)-base)/60.0/maxf(0.001,elapsed)
 frames.sort()
 var p95:float=frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)] if not frames.is_empty() else 9999.0
 var final_lag:Dictionary={};var advanced:=true
 for id in game.region_dormant:final_lag[id]=float(S.clock(w)-int(game.region_clock_cache.get(id,base)))/96.0
 for id in ids:advanced=advanced and int(game.region_clock_cache.get(id,base))>base
 var lag_ok:bool=advanced and final_lag.values().all(func(n):return n<=120.0 and n>=0.0)
 var restore:=false
 if reason=="90_seconds" and int(OS.get_memory_info().get("free",0))>=MIN_FREE:
  if w.biology_pending():w.advance_biology()
  var envelope:Dictionary={"version":3,"seed":S.Atlas.SEED,"active":game.region_active,"dormant":game.region_dormant.duplicate(),"epoch":game.region_epoch,"visited":game.region_visited.keys()}
  restore=S.validate_envelope(envelope,JSON.parse_string(JSON.stringify(w.snapshot())),null,false,1)
 var report:Dictionary={"reason":reason,"seconds":elapsed,"actual":actual,"fps":float(frames.size())/maxf(elapsed,0.001),"p95_ms":p95,"max_ms":peak,"over500":severe_frames,"remote_commits":game.region_background_commits,"remote_failures":game.region_background_failures,"samples":samples,"final_lag_minutes":final_lag,"all_seeded_regions_advanced":advanced,"lag_pass":lag_ok,"max_observed_lag_minutes":worst_lag,"restore":restore,"severe":critical,"observed":observations}
 var pass_all:bool=reason=="90_seconds" and actual>=9.8 and p95<=33.3 and severe_frames==0 and lag_ok and restore and game.region_background_failures==0 and observations>0 and critical<=float(observations)*0.01
 report["passed"]=pass_all
 var f:=FileAccess.open(OUT,FileAccess.WRITE)
 if f!=null:f.store_string(JSON.stringify(report));f.close()
 print("REMOTE10_RESULT ",JSON.stringify(report))
 game.free();quit(0 if pass_all else 1)
