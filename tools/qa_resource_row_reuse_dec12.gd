extends SceneTree
func _initialize():call_deferred("run")
func capture(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func signature(d)->Dictionary:
 var rows:Dictionary={}
 for id in d.proxies:
  var r:Dictionary=d.proxies[id]
  if not is_instance_valid(r.source) or not r.get("world_billboard",false):continue
  if not d.proxy_visible(r):continue
  rows[id]=[r.vertices,r.uv,r.tint,r.params.get("billboard_origin"),r.params.get("billboard_anchor"),r.params.get("bend"),r.params.get("branch"),r.params.get("atlas_factor")]
 return rows
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame;g.orbit_set_pose(0.0,0.74)
 g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
 for i in range(6):await process_frame
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var v=g.ecology_view;var d=g.native_orbit_depth
 d.region_static_instances_enabled=false;d.region_gpu_scope_enabled=false
 v.resource_scope_stamp.clear();v.apply_orbit_pose(true)
 d.sync(g.region_surface_nodes,g.trainer_ball_flight)
 var state:Dictionary=g.ecology.snapshot()
 var times:=[0,0];var mismatches:=[0,0];var pixels:=[0,0];var rows_bad:=0;var changed:=0
 var hits:int=d.resource_row_reuses
 for i in range(12):
  g.orbit_set_pose(float(i)*TAU/12.0,0.74,true);v.embedded_visual_tick(0.0)
  # Change actual visible source inputs, not the simulation snapshot.
  var ids:Array=v.resource_draw_ids()
  if not ids.is_empty():
   var s:Sprite2D=v.plants[ids[i%ids.size()]]
   s.flip_h=not s.flip_h
   s.modulate=Color(0.98,0.97,0.96,1.0)
   if s.material is ShaderMaterial:s.material.set_shader_parameter("bend",0.02)
   changed+=1
  var shots:Dictionary={};var sig:Dictionary={}
  for mode in ([false,true] if i%2==0 else [true,false]):
   d.resource_row_reuse_enabled=mode
   d.sync(g.region_surface_nodes,g.trainer_ball_flight)
   var t:=Time.get_ticks_usec()
   for j in range(4):d.sync(g.region_surface_nodes,g.trainer_ball_flight)
   times[int(mode)]+=Time.get_ticks_usec()-t
   sig[mode]=signature(d);shots[mode]=await capture(d)
  if sig[false]!=sig[true]:rows_bad+=1
  for j in range(2):
   var a:Image=shots[false][j];var b:Image=shots[true][j]
   for y in range(0,b.get_height(),4):
    for x in range(0,b.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);pixels[j]+=1
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.12:mismatches[j]+=1
 var same:bool=state==g.ecology.snapshot()
 print("RESOURCE_ROW_AB ",JSON.stringify({"reference_us":times[0],"candidate_us":times[1],"reuse_hits":d.resource_row_reuses-hits,"mismatch":mismatches,"pixels":pixels,"row_mismatch":rows_bad,"changed_donors":changed,"snapshot_same":same}))
 var ok:bool=same and rows_bad==0 and changed==12 and d.resource_row_reuses>hits and mismatches==[0,0]
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if ok else 1)

