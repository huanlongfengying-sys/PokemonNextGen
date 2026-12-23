extends SceneTree
func _initialize():call_deferred("run")
func capture(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func terrain_submit(d,m)->void:
 d.set_pose();d.seen.clear();d.terrain_scope.clear();d.terrain_group(m);d.finish_frame()
func signatures(m)->Dictionary:
 var out:Dictionary={}
 for k in m.chunks:
  var rows:Array=[]
  for n in m.chunks[k]:
   rows.append([hash(n.get_meta("orbit_mesh_arrays")),n.texture.get_instance_id(),n.z_index,n.get_meta("face_direction",Vector2.ZERO),n.visible])
  out[k]=rows
 return out
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;root.add_child(g);await process_frame
 g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
 for i in range(8):await process_frame
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var v=g.ecology_view;var m=v.orbit_mesh;var d=g.native_orbit_depth;var before:Dictionary=g.ecology.snapshot()
 var results:Dictionary={};var geom_bad:=0;var bad:=[0,0];var pixels:=[0,0];var idle_bad:=0
 for mode in [false,true]:
  m.retain_idle_chunks=mode;v.terrain_spec_reuse_enabled=mode;v.sparse_soil_render_enabled=mode;v.reorient_view()
  var start_specs:int=v.terrain_specs_reused;var start_writes:int=v.terrain_cells_written;var start_rebuild:int=m.rebuild_count;var start_reuse:int=m.chunk_reuses;var cost:=0;var peak:=0;var rows:Array=[]
  for i in range(24):
   var yaw:=float(i%12)*TAU/12.0;var pitch:float=[0.74,0.35,0.74,0.12][i%4]
   var t:=Time.get_ticks_usec()
   g.orbit_set_pose(yaw,pitch,true);v.refresh_sections();v.update_resource_scope(true);terrain_submit(d,m)
   cost+=Time.get_ticks_usec()-t
   await process_frame
   terrain_submit(d,m)
   var im:=await capture(d);var sig:=signatures(m)
   peak=maxi(peak,m.idle_chunks.size())
   for row in m.idle_chunks.values():
    for n in row.nodes:
     if n.is_inside_tree() or n.visible:idle_bad+=1
   if not mode:rows.append([sig,im])
   else:
    if sig!=results[false].rows[i][0]:geom_bad+=1
    var local_bad:=[0,0]
    for j in range(2):
     var a:Image=results[false].rows[i][1][j];var b:Image=im[j]
     for y in range(0,b.get_height(),8):
      for x in range(0,b.get_width(),8):
       var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);pixels[j]+=1
       if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.12:bad[j]+=1;local_bad[j]+=1
    print("CHUNK_POSE_DELTA ",i," ",local_bad)
  results[mode]={"rows":rows,"rebuilds":m.rebuild_count-start_rebuild,"reuses":m.chunk_reuses-start_reuse,"mean_ms":cost/24000.0,"peak_idle":peak,"spec_reuses":v.terrain_specs_reused-start_specs,"cell_writes":v.terrain_cells_written-start_writes}
 var a:Dictionary=results[false].duplicate();a.erase("rows");var b:Dictionary=results[true].duplicate();b.erase("rows")
 var same:bool=before==g.ecology.snapshot()
 print("CHUNK_RESIDENCY ",JSON.stringify({"reference":a,"resident":b,"geometry_bad":geom_bad,"pixel_bad":bad,"pixels":pixels,"idle_bad":idle_bad,"snapshot_same":same}))
 var ok:bool=same and geom_bad==0 and idle_bad==0 and b.reuses>0 and b.spec_reuses>0 and b.cell_writes<a.cell_writes and b.rebuilds<a.rebuilds and b.peak_idle<=m.IDLE_CHUNK_LIMIT and float(bad[0])/maxi(1,pixels[0])<0.001 and float(bad[1])/maxi(1,pixels[1])<0.001
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if ok else 1)

