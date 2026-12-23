extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize():call_deferred("run")
var performance_ok:=true
func sample(g,label:String,seconds:float,turn:bool,speed:float=10.0)->Dictionary:
 g.simulation_finish();g.set_ecology_speed(speed);g.ecology_clock_enabled=true
 var start_clock:int=S.clock(g.ecology);var start_pop:int=g.ecology.total_population()
 var initial_jobs:int=g.simulation_publications;var held:int=g.simulation_held_frames
 var t0:=Time.get_ticks_usec();var last:=t0;var frames:Array=[];var publishes:=0;var pose_frames:=0;var last_yaw:float=g.orbit_yaw
 while Time.get_ticks_usec()-t0<seconds*1000000.0:
  if turn:g.orbit_set_pose(float(Time.get_ticks_usec()-t0)/1000000.0*0.6,0.74,true)
  await process_frame
  var now:=Time.get_ticks_usec();frames.append((now-last)/1000.0);last=now
  if frames.back()>100:print("SPIKE ",frames.back()," ",g.frame_profile," lease=",g.simulation_owner.active()," commits=",g.wild_scoped_commits)
  if g.orbit_yaw!=last_yaw:pose_frames+=1;last_yaw=g.orbit_yaw
 g.ecology_clock_enabled=false;g.simulation_finish()
 var elapsed:float=(last-t0)/1000000.0
 frames.sort()
 var out:Dictionary={"case":label,"fps":frames.size()/elapsed,"p95_ms":frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)],"max_ms":frames.back(),"actual_speed":float(S.clock(g.ecology)-start_clock)*g.ecology.Motor.DT/elapsed,"pose_fps":pose_frames/elapsed,"publication_fps":float(g.simulation_publications-initial_jobs)/elapsed,"publications":g.simulation_publications-initial_jobs,"held_frames":g.simulation_held_frames-held,"population_start":start_pop,"population_end":g.ecology.total_population(),"clock_debt":g.ecology.rt_fraction,"independent_frames":g.independent_render_frames,"capture_us":g.render_publication.capture_usec,"captures":g.render_publication.publications,"copied_tables":g.render_publication.copied_tables}
 performance_ok=performance_ok and out.fps>=60 and out.p95_ms<=16.667 and absf(out.actual_speed-speed)<=0.02*speed and out.max_ms<100 and (not turn or out.pose_fps>=60)
 print("LEASE_SUSTAINED ",JSON.stringify(out));return out
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.frame_profile_enabled=true;g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 g.orbit_set_pose(0.0,0.74)
 for i in range(8):await process_frame
 var owner:int=g.ecology.get_instance_id()
 for speed in [1,3,5]:
  await sample(g,"rotate_"+str(speed),6.0,true,speed)
 var a:=await sample(g,"static",18.0,false)
 var b:=await sample(g,"rotate",30.0,true)
 await sample(g,"return_1",6.0,true,1.0)
 g.ecology_clock_enabled=true
 for i in range(120):
  await process_frame
  if g.simulation_owner.active():break
 var tab:=InputEventKey.new();tab.keycode=KEY_TAB;tab.pressed=true
 var initial_replays:int=g.simulation_input_replays
 g.get_viewport().push_input(tab,true)
 for i in range(120):
  await process_frame
  if g.player_bag_open():break
 var bag_ok:bool=g.player_bag_open() and g.simulation_input_replays>initial_replays
 print("INPUT_HANDOFF ",JSON.stringify({"bag_open":g.player_bag_open(),"replayed":g.simulation_input_replays-initial_replays}))
 g.ecology_clock_enabled=false;g.simulation_finish()
 if g.player_bag_open():g.player_bag_close()
 var before:Vector3=g.ecology.Motor.point3(g.ecology,g.native_avatar.body(g))
 g.ecology_clock_enabled=true
 Input.action_press("ui_right")
 var move_start:=Time.get_ticks_usec()
 while Time.get_ticks_usec()-move_start<1500000:
  await process_frame
 Input.action_release("ui_right")
 g.ecology_clock_enabled=false;g.simulation_finish()
 var after:Vector3=g.ecology.Motor.point3(g.ecology,g.native_avatar.body(g))
 var move_ok:bool=before.distance_to(after)>0.1
 print("MOTION_HANDOFF ",JSON.stringify({"before":str(before),"after":str(after),"moved":move_ok}))
 var same:bool=g.ecology.get_instance_id()==owner
 var valid:bool=S.validate_envelope(g.snapshot().regional_world,g.snapshot().ecology)
 var jobs:int=g.simulation_owner.jobs
 var ok:bool=bag_ok and move_ok and same and valid and jobs>10 and g.simulation_owner.launches==1 and b.publications>10
 print("STRICT_PERFORMANCE ",performance_ok)
 print("LEASE_GPU_RESULT ",JSON.stringify({"same_owner":same,"valid":valid,"jobs":jobs,"launches":g.simulation_owner.launches,"completed":ok}))
 root.remove_child(g);g.free();quit(0 if ok and performance_ok else 1)

