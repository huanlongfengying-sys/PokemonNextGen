extends SceneTree
func _initialize():call_deferred("run")
func capture(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame;g.orbit_set_pose(0.0,0.74)
 g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
 for i in range(6):await process_frame
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var v=g.ecology_view;var d=g.native_orbit_depth;var state:Dictionary=g.ecology.snapshot()
 var err:=[0,0];var samples:=[0,0];var times:=[0,0];var visits:=[0,0];var scope_errors:=0
 for i in range(16):
  g.orbit_set_pose(float(i)*TAU/16.0,[0.74,0.35,0.12,1.0][i%4],true)
  v.embedded_visual_tick(0.0);d.sync()
  var shots:Dictionary={};var admitted:Dictionary={}
  for mode in ([false,true] if i%2==0 else [true,false]):
   v.exact_scope_index_enabled=mode
   var t:=Time.get_ticks_usec();var old:int=v.scope_cpu_visits
   for j in range(4):
    v.resource_scope_stamp.clear();v.apply_orbit_pose(true,true);d.sync()
   times[int(mode)]+=Time.get_ticks_usec()-t;visits[int(mode)]+=v.scope_cpu_visits-old
   admitted[mode]=v.resource_admitted.duplicate()
   shots[mode]=await capture(d)
  if admitted[false]!=admitted[true]:scope_errors+=1
  for j in range(2):
   var a:Image=shots[false][j];var b:Image=shots[true][j]
   for y in range(0,b.get_height(),4):
    for x in range(0,b.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);samples[j]+=1
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.12:err[j]+=1
 var same:bool=state==g.ecology.snapshot()
 print("SCOPE_INDEX_AB ",JSON.stringify({"errors":err,"samples":samples,"scope_errors":scope_errors,"visits":visits,"times_us":times,"snapshot_same":same,"rebuilds":v.scope_cpu_rebuilds}))
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if same and scope_errors==0 and err==[0,0] and visits[1]<visits[0] else 1)

