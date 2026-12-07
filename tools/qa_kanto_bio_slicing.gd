extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures.append(label)
func make()->W:
 var w:=W.new(); w.configure_kanto_test_profile(true); w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; return w
func run()->void:
 var w:=make(); w.setup(); check(w.KantoTrialMap.install_founders(w),"real 296 founder fixture")
 w.minute=475
 var raw:=JSON.parse_string(JSON.stringify(w.snapshot())) as Dictionary
 var a:=make(); var b:=make()
 if not a.restore(raw.duplicate(true)) or not b.restore(raw.duplicate(true)):
  check(false,"detached restore"); quit(1); return
 check(a.snapshot()==b.snapshot(),"same initial world")
 var t:=Time.get_ticks_usec(); a.tick(); var full:=Time.get_ticks_usec()-t
 b.begin_biology(); var count:=0; var worst:=0; var total:=0
 while b.biology_pending() and count<20000:
  t=Time.get_ticks_usec(); b.advance_biology(7000); var cost:=Time.get_ticks_usec()-t
  worst=maxi(worst,cost); total+=cost; count+=1
 check(not b.biology_pending() and count>1,"five-minute transaction actually sliced")
 check(a.snapshot()==b.snapshot(),"identical world after full-hour resource and actor updates")
 print("BIO_SLICE_FULL_MS ",full/1000.0," total_ms=",total/1000.0," slices=",count," worst_ms=",worst/1000.0)
 # Integrated driver must withhold further physics until the earlier logical tick is complete.
 var c:=make(); check(c.restore(raw.duplicate(true)),"driver restore")
 c.rt_subtick=c.realtime_clock_steps()-1
 c.advance_realtime(c.Motor.DT,1)
 check(c.biology_pending() and c.rt_subtick==0,"live driver defers biological transaction")
 var m:=c.minute
 c.advance_realtime(c.Motor.DT,1)
 check(c.biology_pending() and c.rt_subtick==0 and c.minute==m,"no extra physical steps during pending transaction")
 c.advance_biology()
 check(not c.biology_pending(),"pending transaction drains for save")
 print("KANTO_BIO_SLICING failures=",failures)
 quit(0 if failures.is_empty() else 1)
