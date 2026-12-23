extends SceneTree
func _initialize():call_deferred("run")
func capture(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func configure(g,mode:bool):
 g.ecology_view.orbit_mesh.retain_idle_chunks=mode
 g.ecology_view.terrain_spec_reuse_enabled=mode
 g.ecology_view.sparse_soil_render_enabled=mode
 g.native_orbit_depth.native_source_reuse_enabled=mode
func sample(g,mode:bool)->Dictionary:
 configure(g,mode);g.orbit_set_pose(0.0,0.74);g.ecology_view.reorient_view()
 for i in range(8):await process_frame
 var costs:Array=[];var start:=Time.get_ticks_usec();var last:=start;var stages:Dictionary={}
 var writes:int=g.ecology_view.terrain_cells_written;var rebuilds:int=g.ecology_view.orbit_mesh.rebuild_count
 for i in range(180):
  var t:=Time.get_ticks_usec()
  g.orbit_set_pose(float(i)*TAU/180.0,0.74,true)
  stages.pose=int(stages.get("pose",0))+Time.get_ticks_usec()-t
  await process_frame
  var now:=Time.get_ticks_usec();costs.append(float(now-last)/1000.0);last=now
  for k in g.frame_profile:stages[k]=int(stages.get(k,0))+int(g.frame_profile[k])
 costs.sort()
 for k in stages:stages[k]=float(stages[k])/180000.0
 return {"fps":180.0/(float(last-start)/1000000.0),"p95_ms":costs[170],"stages_ms":stages,"writes":g.ecology_view.terrain_cells_written-writes,"rebuilds":g.ecology_view.orbit_mesh.rebuild_count-rebuilds}
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;root.add_child(g);await process_frame
 g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
 for i in range(8):await process_frame
 var state:Dictionary=g.ecology.snapshot()
 g.frame_profile_enabled=true
 var reference:=await sample(g,false)
 var candidate:=await sample(g,true)
 print("RENDER_AB ",JSON.stringify({"reference":reference,"candidate":candidate,"snapshot_same":state==g.ecology.snapshot()}))
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var v=g.ecology_view;var m=v.orbit_mesh;var d=g.native_orbit_depth
 g.orbit_set_pose(1.2,0.74,true);v.refresh_sections();v.update_resource_scope(true)
 d.sync(g.region_surface_nodes,g.trainer_ball_flight);var a:=await capture(d)
 configure(g,false)
 for k in v.loaded_sections:m.mark(k)
 m.sync(v);await process_frame
 d.sync(g.region_surface_nodes,g.trainer_ball_flight);var b:=await capture(d)
 var bad:=[0,0];var pixels:=[0,0]
 for j in range(2):
  for y in range(0,a[j].get_height(),4):
   for x in range(0,a[j].get_width(),4):
    var c:Color=a[j].get_pixel(x,y);var e:Color=b[j].get_pixel(x,y);pixels[j]+=1
    if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.12:bad[j]+=1
 print("COMPOSITE_AB ",JSON.stringify({"bad":bad,"pixels":pixels,"snapshot_same":state==g.ecology.snapshot()}))
 var ok:bool=state==g.ecology.snapshot() and float(bad[0])/maxi(1,pixels[0])<0.001 and float(bad[1])/maxi(1,pixels[1])<0.001
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if ok else 1)

