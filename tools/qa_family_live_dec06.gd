extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var store:=Store.new(Store.FORMAL_PATH)
 var candidates:=store.candidates()
 if candidates.is_empty():print("NO_SAVE");quit(1);return
 var candidate:Dictionary=candidates[0]
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
 root.add_child(game);await process_frame
 var t:=Time.get_ticks_usec()
 if not game.apply_snapshot(candidate.state):print("LIVE_LOAD_FAIL ",candidate.revision);quit(1);return
 var w=game.ecology
 print("LIVE_LOAD revision=",candidate.revision," population=",w.animals.size()," retired=",w.population_retired.size()," ms=",(Time.get_ticks_usec()-t)/1000.0)
 var retired:Dictionary=w.population_retired.duplicate(true)
 var moves:=0
 for d in [2,4,6,8]:
  if game.request_step(d,false):moves+=1;break
 print("LIVE_STEP ",moves," cell=",game.cell)
 var clock:=S.clock(w)
 game.frame_profile_enabled=true
 w.perf_collect=true
 game.set_ecology_speed(3.0);game.ecology_clock_enabled=true
 var first:=Time.get_ticks_usec();var last:=first;var frames:Array=[]
 var replacements:=0
 while Time.get_ticks_usec()-first<20000000:
  await process_frame
  if DisplayServer.get_name()=="headless":OS.delay_msec(4)
  var now:=Time.get_ticks_usec();var ms:=float(now-last)/1000.0;frames.append(ms);last=now
  if not is_same(w,game.ecology):replacements+=1;w=game.ecology;w.perf_collect=true
  if ms>100:print("LIVE_LONG ms=",ms," busy=",game.busy," stages=",game.frame_profile," world=",w.perf_times," pending=",not game.region_wild_pending.is_empty())
  w.perf_times.clear()
 game.ecology_clock_enabled=false
 while w.biology_pending():w.advance_biology(0)
 frames.sort()
 var snap:Dictionary=w.snapshot()
 var restored:=S.restore_native(game.region_active,snap,game.region_known_ids())
 print("LIVE_RUN actual=",float(S.clock(w)-clock)/60.0/(float(last-first)/1000000.0)," pop=",w.animals.size()," p95=",frames[ceili(frames.size()*0.95)-1]," max=",frames.back()," remote=",game.region_background_commits," failed=",game.region_background_failures," restore=",restored!=null," archive_unchanged=",retired==w.population_retired," replacements=",replacements," rejected=",game.region_remote_rejections," deferrals=",game.region_migration_deferrals)
 var ok:bool=restored!=null and retired==w.population_retired and moves>0 and S.clock(w)>clock and game.region_background_failures==0
 root.remove_child(game);game.free();quit(0 if ok else 1)
