extends SceneTree
func _initialize():call_deferred("run")
var fails:Array=[]
var checks:=0
func ck(ok:bool,name:String):
 checks+=1;print("PASS " if ok else "FAIL ",name)
 if not ok:fails.append(name)
func middle(g,pressed:bool):
 var e:=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_MIDDLE;e.pressed=pressed;g._input(e)
func motion(g,relative:Vector2):
 var e:=InputEventMouseMotion.new();e.relative=relative;g._input(e)
func sample(g,label:String,seconds:float,rate:float,turn:bool,coalesced:bool=true)->Dictionary:
 g.ecology_clock_enabled=rate>0
 if rate>0:g.set_ecology_speed(rate)
 g.frame_profile_enabled=true
 var start:=Time.get_ticks_usec();var last:=start;var before:int=g.fixed_clock_position()
 var frames:Array=[];var stages:Dictionary={};var pose_us:=0
 while Time.get_ticks_usec()-start<seconds*1000000:
  if turn:
   var t:=Time.get_ticks_usec()
   g.orbit_set_pose(float(t-start)/1000000.0*0.65,0.74,coalesced)
   pose_us+=Time.get_ticks_usec()-t
  await process_frame
  var now:=Time.get_ticks_usec();frames.append(float(now-last)/1000.0);last=now
  for k in g.frame_profile:stages[k]=int(stages.get(k,0))+int(g.frame_profile[k])
 var elapsed:=float(last-start)/1000000.0
 frames.sort()
 var out={"case":label,"fps":frames.size()/elapsed,"p95_ms":frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)],"actual":float(g.fixed_clock_position()-before)*g.ecology.Motor.DT/elapsed,"debt":g.ecology.rt_fraction,"pose_ms":float(pose_us)/maxi(1,frames.size())/1000.0,"stages":{}}
 for k in stages:out.stages[k]=float(stages[k])/maxi(1,frames.size())/1000.0
 print("ORBIT_RATE ",JSON.stringify(out))
 g.ecology_clock_enabled=false;await process_frame
 return out
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame;g.input_enabled=true
 ck(not g.orbit_mouse and g.orbit_continuous,"initial view is 2.5D without automatic mouse capture")
 g.orbit_capture(false);g.orbit_set_pose(0.0,0.74)
 for i in range(12):await process_frame
 var w=g.ecology;var yaw:float=g.orbit_yaw
 motion(g,Vector2(75,0));g.orbit_flush_input()
 ck(g.orbit_yaw==yaw and not g.orbit_mouse,"idle mouse does not rotate")
 middle(g,true);motion(g,Vector2(30,0));g.orbit_flush_input()
 ck(g.orbit_mouse and g.orbit_yaw!=yaw,"middle held rotates")
 yaw=g.orbit_yaw;motion(g,Vector2(15,0));middle(g,false)
 ck(not g.orbit_mouse and g.orbit_yaw!=yaw and g.orbit_motion==Vector2.ZERO,"release flushes final motion and restores cursor")
 yaw=g.orbit_yaw;motion(g,Vector2(60,0));g.orbit_flush_input()
 ck(g.orbit_yaw==yaw and not g.orbit_mouse,"release stops rotation")
 ck(DisplayServer.get_name()=="headless" or Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"cursor restored")
 var start:int=g.fixed_clock_position()
 g.set_ecology_speed(10.0);w.rt_fraction=23.456
 g.set_ecology_speed(1.0)
 ck(w.rt_fraction>=0 and w.rt_fraction<w.Motor.DT and g.fixed_clock_position()==start and g.live_rebased_seconds>23.0,"downshift rebases unexecuted high-rate wall requests without rewinding world")
 ck(g.requested_ecology_seconds(0.125)==0.125,"1x admission actual seconds")
 g.set_ecology_speed(10.0)
 ck(g.requested_ecology_seconds(0.125)==1.25,"10x admission actual seconds")
 g.set_ecology_speed(1.0)
 if DisplayServer.get_name()!="headless":
  var old:=await sample(g,"rotation_before_coalescing",6,0,true,false)
  var optimized:=await sample(g,"rotation_coalesced",6,0,true,true)
  ck(optimized.pose_ms<old.pose_ms,"duplicate pose work reduced")
 var one:=await sample(g,"live_1x_rotation",10,1,true)
 var ten:=await sample(g,"live_10x_rotation",12,10,true)
 var down:=await sample(g,"downshift_1x_rotation",10,1,true)
 ck(one.actual>=0.8 and one.actual<=1.2 and down.actual>=0.8 and down.actual<=1.2,"actual 1x before and after 10x")
 ck(ten.actual>=one.actual*3.0 and ten.actual>=down.actual*3.0,"actual 10x measurably faster")
 if DisplayServer.get_name()!="headless":
  print("STRICT_TARGET ",ten.fps>=60 and ten.actual>=9.8 and ten.p95_ms<=16.667)
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png("res://qa_reports/orbit_speed_dec12.png")
 print("ORBIT_SPEED_RESULT ",JSON.stringify({"checks":checks,"failures":fails}))
 root.remove_child(g);g.free();quit(0 if fails.is_empty() else 1)

