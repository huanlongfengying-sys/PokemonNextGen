extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize():call_deferred("run")
func quantile(a:Array,q:float)->float:
 a.sort()
 return float(a[clampi(ceili(a.size()*q)-1,0,a.size()-1)]) if not a.is_empty() else 0.0
func sample(g,label:String,seconds:float,turn:bool)->Dictionary:
 g.ecology_clock_enabled=false;g.simulation_finish()
 var start_clock:int=S.clock(g.ecology);var start_pop:int=g.ecology.total_population()
 var initial_jobs:int=g.simulation_publications;var held:int=g.simulation_held_frames;var owner:int=g.ecology.get_instance_id()
 var start:=Time.get_ticks_usec();var last:=start;var window:=start;var window_clock:=start_clock
 var frames:Array=[];var rates:Array=[];var pose_frames:=0;var yaw:float=g.orbit_yaw;var owner_changes:=0
 g.set_ecology_speed(10.0);g.ecology_clock_enabled=true
 while Time.get_ticks_usec()-start<seconds*1000000:
  if turn:g.orbit_set_pose(float(Time.get_ticks_usec()-start)/1000000.0*0.6,0.74,true)
  await process_frame
  var now:=Time.get_ticks_usec();frames.append(float(now-last)/1000.0);last=now
  if yaw!=g.orbit_yaw:pose_frames+=1;yaw=g.orbit_yaw
  # Never touch the live world or its telemetry dictionaries on a lease.
  if not g.simulation_owner.active() and now-window>=2000000:
   var t:int=S.clock(g.ecology)
   rates.append(float(t-window_clock)*g.ecology.Motor.DT/(float(now-window)/1000000.0))
   window=now;window_clock=t
   if g.ecology.get_instance_id()!=owner:owner_changes+=1;owner=g.ecology.get_instance_id()
 g.ecology_clock_enabled=false;g.simulation_finish()
 var end:=Time.get_ticks_usec();var elapsed:float=float(end-start)/1000000.0
 if end-window>=1000000:rates.append(float(S.clock(g.ecology)-window_clock)*g.ecology.Motor.DT/(float(end-window)/1000000.0))
 var out:Dictionary={"case":label,"seconds":elapsed,"fps":frames.size()/elapsed,"p95_ms":quantile(frames,0.95),"max_ms":quantile(frames,1.0),"actual_speed":float(S.clock(g.ecology)-start_clock)*g.ecology.Motor.DT/elapsed,"pose_fps":pose_frames/elapsed,"publication_fps":float(g.simulation_publications-initial_jobs)/elapsed,"held_frames":g.simulation_held_frames-held,"min_sample_speed":rates.min() if not rates.is_empty() else -1,"windows":rates.size(),"clock_debt":g.ecology.rt_fraction,"population_start":start_pop,"population_end":g.ecology.total_population(),"owner_changes":owner_changes}
 print("LEASE_SAFE_RESULT ",JSON.stringify(out));return out
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 g.orbit_capture(false);g.orbit_set_pose(0.0,0.74)
 for i in range(8):await process_frame
 if not is_instance_valid(g.native_orbit_depth) or not g.native_orbit_depth.active:quit(2);return
 var a:=await sample(g,"static_10x",30.0,false)
 var b:=await sample(g,"rotate_10x",30.0,true)
 var ok:bool=a.fps>=60 and b.pose_fps>=60 and a.p95_ms<=16.667 and b.p95_ms<=16.667 and a.actual_speed>=9.8 and b.actual_speed>=9.8 and a.min_sample_speed>=9.5 and b.min_sample_speed>=9.5
 print("LEASE_SAFE_TARGET ",ok)
 root.remove_child(g);g.free();quit(0 if ok else 1)

