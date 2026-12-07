extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var store:=Save.new(Save.FORMAL_PATH)
 var candidates:=store.candidates()
 if candidates.is_empty():quit(1);return
 var original:Dictionary=candidates[0]
 var t:=Time.get_ticks_usec()
 var migration:=S.reactivate_population(original.state)
 if not migration.ok:print("MIGRATION_FAIL ",migration);quit(1);return
 print("MIGRATION_OK revision=",original.revision," restored=",migration.restored," population=",migration.population," relocated=",migration.relocated," ms=",(Time.get_ticks_usec()-t)/1000.0)
 var passed:=true
 for speed in [5.0,10.0]:
  var game=load("res://runtime/formal_ecology.tscn").instantiate()
  game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
  root.add_child(game);await process_frame
  t=Time.get_ticks_usec()
  if not game.apply_snapshot(migration.state):print("LIVE_LOAD_FAIL");quit(1);return
  var w=game.ecology
  print("LIVE_LOAD_FULL population=",w.animals.size()," archive=",w.population_retired.size()," ms=",(Time.get_ticks_usec()-t)/1000.0)
  var start:=Time.get_ticks_usec();var last:=start;var base:=S.clock(w)
  var frames:Array=[];var profile:Dictionary={};var count:=0
  w.perf_collect=true;game.frame_profile_enabled=true
  game.set_ecology_speed(speed);game.ecology_clock_enabled=true
  while Time.get_ticks_usec()-start<20000000:
   await process_frame
   if DisplayServer.get_name()=="headless":OS.delay_msec(4)
   var now:=Time.get_ticks_usec()
   frames.append(float(now-last)/1000.0);last=now
   for k in w.perf_times:profile[k]=int(profile.get(k,0))+int(w.perf_times[k])
   w.perf_times.clear()
   count+=1
  game.ecology_clock_enabled=false
  while w.biology_pending():w.advance_biology(0)
  frames.sort()
  var actual:=float(S.clock(w)-base)/60.0/(float(last-start)/1000000.0)
  var p95:float=frames[ceili(frames.size()*0.95)-1]
  var valid:=S.validate_native(game.region_active,w.snapshot(),game.region_known_ids())
  var ok:bool=actual>=speed*0.98 and p95<=33.3 and frames.back()<500 and valid and game.region_background_failures==0
  passed=passed and ok
  print("FULL_SPEED ",JSON.stringify({"target":speed,"actual":actual,"population":w.animals.size(),"p95":p95,"max":frames.back(),"debt":w.rt_fraction,"remote":game.region_background_commits,"remote_event_steps":game.region_background_event_steps,"remote_failed":game.region_background_failures,"valid":valid,"profile":profile,"pass":ok}))
  root.remove_child(game);game.free()
 print("FULL_SPEED_GATE ",passed)
 quit(0 if passed else 1)
