extends SceneTree
# Official scene and transient in-memory state only. No alternative journal.
const Store=preload("res://runtime/realtime_save.gd")
const Formal=preload("res://runtime/formal_ecology.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures.append(label)
func make()->Model:
 var w:=Model.new(); w.configure_kanto_test_profile(true); w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; return w
func run()->void:
 var game:=Formal.new()
 check(game.autosave_path==Store.FORMAL_PATH and game.ecology_time_multiplier==10.0,"official journal and requested x10")
 check(is_equal_approx(game.requested_ecology_seconds(1.0),10.0),"ten simulated seconds requested for every wall second")
 game.set_ecology_speed(1.0)
 check(is_equal_approx(game.requested_ecology_seconds(1.0),1.0),"x1 switch")
 game.set_ecology_speed(5.0)
 check(is_equal_approx(game.requested_ecology_seconds(1.0),5.0),"x5 switch")
 game.set_ecology_speed(10.0)
 check(is_equal_approx(game.requested_ecology_seconds(2.0),20.0),"x10 not clamped to quarter second")
 var blocked:=Store.new("user://__nonformal_save_rejected.json")
 check(not blocked.commit({"ecology":{"test_profile":"kanto_large_v3"}}) and blocked.candidates().is_empty() and not FileAccess.file_exists(blocked.base+".a") and not FileAccess.file_exists(blocked.base+".b"),"nonformal persistence refused without creating file")
 game.free()
 var w:=make(); w.setup()
 check(w.KantoTrialMap.install_founders(w),"actual official founder rules")
 var original:=JSON.parse_string(JSON.stringify(w.snapshot())) as Dictionary
 var a:=make(); var b:=make()
 if not a.restore(original.duplicate(true)) or not b.restore(original.duplicate(true)):
  check(false,"transient official model restore"); quit(1); return
 a.exact_idle_batch_enabled=false; b.exact_idle_batch_enabled=true
 var t:=Time.get_ticks_usec(); a.advance_realtime(1.0); var slow:=Time.get_ticks_usec()-t
 t=Time.get_ticks_usec(); b.advance_realtime(1.0); var fast:=Time.get_ticks_usec()-t
 check(a.snapshot()==b.snapshot() and a.rt_subtick==60 and b.idle_steps_batched==60,"idle bulk ticks exact, no fake advancement")
 print("IDLE_FIXED60_MS baseline=",slow/1000.0," optimized=",fast/1000.0)
 # Queue a real set of ordinary ground moves, then compare exact outcomes.
 var count:=0
 for x in w.animals.values():
  if not w.Profiles.mobile(x) or x.attached!="" or x.has("underground"): continue
  for d in w.DIRS:
   var q:=w.pos(x.cell)+d
   if w.walkable(q) and w.Motor.queue_ground(w,x,q,"crawl"):
    count+=1; break
  if count>=32: break
 check(count>=12,"ordinary physical jobs admitted")
 original=JSON.parse_string(JSON.stringify(w.snapshot()))
 a=make(); b=make()
 if not a.restore(original.duplicate(true)) or not b.restore(original.duplicate(true)):
  check(false,"real movement state restore"); quit(1); return
 a.exact_grid_reuse_enabled=false; b.exact_grid_reuse_enabled=true
 t=Time.get_ticks_usec(); a.advance_realtime(1.0); slow=Time.get_ticks_usec()-t
 t=Time.get_ticks_usec(); b.advance_realtime(1.0); fast=Time.get_ticks_usec()-t
 check(a.snapshot()==b.snapshot(),"reused index preserves exact 60-step world")
 print("ACTIVE_FIXED60_MS baseline=",slow/1000.0," optimized=",fast/1000.0," movers=",count)
 # A tight frame budget must retain unprocessed requested seconds.
 var old:float=b.rt_fraction
 var pos0:int=b.rt_subtick
 b.advance_realtime(10.0,1)
 var spent:int=b.rt_subtick-pos0
 check(spent>=1 and is_equal_approx(b.rt_fraction+float(spent)/60.0,old+10.0),"overload retains entire x10 request")
 var store:=Store.new(Store.FORMAL_PATH)
 var candidates:=store.candidates()
 if not candidates.is_empty():
  var formal:=make()
  var ok:=false
  for row in candidates:
   if row.state.get("ecology",{}) is Dictionary and formal.restore(row.state.ecology):
    ok=true; print("FORMAL_READ_ONLY_RESTORE rev=",row.revision," minute=",formal.minute," population=",formal.animals.size()); break
  check(ok,"existing official journal read-only restore")
 else: print("FORMAL_READ_ONLY_RESTORE no official history")
 print("FORMAL_CLOCK_POLICY failures=",failures)
 quit(0 if failures.is_empty() else 1)
