extends SceneTree
func _initialize():call_deferred("run")
func capture(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func signature(d)->Dictionary:
 var rows:Dictionary={}
 for r in d.proxies.values()+d.resident_draw_rows():
  if not is_instance_valid(r.source) or not r.get("world_billboard",false):continue
  if not d.proxy_visible(r):continue
  rows[r.source.get_instance_id()]=[r.vertices,r.uv,r.tint,r.params.get("billboard_origin"),r.params.get("billboard_anchor"),r.params.get("bend"),r.params.get("branch"),r.params.get("atlas_factor")]
 return rows
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame;g.orbit_set_pose(0.0,0.74)
 g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
 for i in range(6):await process_frame
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var v=g.ecology_view;var d=g.native_orbit_depth;var batch=d.batch
 var state:Dictionary=g.ecology.snapshot()
 var times:=[0,0];var mismatches:=[0,0];var pixels:=[0,0];var rows_bad:=0;var peak_slots:=0;var peak_active:=0;var owner_bad:=0
 for i in range(10):
  g.orbit_set_pose(float(i)*TAU/10.0,0.74,true);v.embedded_visual_tick(0.0)
  var shots:Dictionary={};var sig:Dictionary={}
  for mode in ([false,true] if i%2==0 else [true,false]):
   d.region_static_instances_enabled=true;d.region_gpu_scope_enabled=mode
   v.resource_scope_stamp.clear();v.apply_orbit_pose(true)
   d.sync(g.region_surface_nodes,g.trainer_ball_flight)
   var t:=Time.get_ticks_usec()
   for j in range(4):d.sync(g.region_surface_nodes,g.trainer_ball_flight)
   times[int(mode)]+=Time.get_ticks_usec()-t
   sig[mode]=signature(d);shots[mode]=await capture(d)
   if mode:
    peak_slots=maxi(peak_slots,batch.resident_slots);peak_active=maxi(peak_active,d.resident_resource_active.size())
    for sid in d.resident_resource_rows:
     if d.proxies.has(sid):owner_bad+=1
  if sig[false]!=sig[true]:
   rows_bad+=1
   print("ROW_MISMATCH ",i," counts ",sig[false].size()," ",sig[true].size())
   for sid in sig[false]:
    if sig[false][sid]!=sig[true].get(sid,[]):print("ROW_DIFF ",sid," ",sig[false][sid]," ",sig[true].get(sid,[]));break
  for j in range(2):
   var a:Image=shots[false][j];var b:Image=shots[true][j]
   for y in range(0,b.get_height(),4):
    for x in range(0,b.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);pixels[j]+=1
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.12:mismatches[j]+=1
 d.region_static_instances_enabled=true;d.region_gpu_scope_enabled=true;v.resource_scope_stamp.clear();v.apply_orbit_pose(true);d.sync(g.region_surface_nodes,g.trainer_ball_flight)
 var skipped:int=v.native_projection_skips;var initial_slots:int=batch.resident_slots;var builds:int=d.resident_resource_builds;var uploads:int=batch.resident_buffer_writes;var masks:int=batch.mask_updates
 for i in range(60):
  g.orbit_set_pose(float(i)*TAU/60.0,0.74,true);v.embedded_visual_tick(0.0);d.sync(g.region_surface_nodes,g.trainer_ball_flight)
  await process_frame
 var same:bool=state==g.ecology.snapshot()
 print("GPU_AUTO_SCOPE ",JSON.stringify({"reference_us":times[0],"candidate_us":times[1],"mismatch":mismatches,"pixels":pixels,"row_mismatch":rows_bad,"peak_slots":peak_slots,"peak_active":peak_active,"initial_slots":initial_slots,"final_slots":batch.resident_slots,"rotation_builds":d.resident_resource_builds-builds,"rotation_uploads":batch.resident_buffer_writes-uploads,"rotation_mask_updates":batch.mask_updates-masks,"projection_skips":v.native_projection_skips-skipped,"owner_bad":owner_bad,"snapshot_same":same}))
 var ok:bool=same and rows_bad==0 and owner_bad==0 and peak_slots>1000 and mismatches==[0,0] and v.native_projection_skips>skipped
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if ok else 1)

