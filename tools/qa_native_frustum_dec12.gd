extends SceneTree
func _initialize():call_deferred("run")
func capture(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame;g.orbit_set_pose(0.0,0.74)
 g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
 for i in range(6):await process_frame
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var d=g.native_orbit_depth;var v=g.ecology_view
 var state:Dictionary=g.ecology.snapshot()
 var totals:=[0,0];var errors:=[0,0];var max_errors:=[0,0];var native_nodes:=0;var max_projection_error:=0.0
 for i in range(12):
  g.camera.zoom=Vector2.ONE*[1.0,1.5,2.0][i%3]
  g.orbit_set_pose(float(i)*TAU/12.0,[0.74,0.35,0.12,1.0][i%4],true);v.embedded_visual_tick(0.0)
  var shots:Dictionary={}
  for mode in ([false,true] if i%2==0 else [true,false]):
   d.native_terrain_frustum_enabled=mode
   d.sync(g.region_surface_nodes,g.trainer_ball_flight)
   shots[mode]=await capture(d)
   if mode:
    if not d.native_camera_live:print("CAMERA NOT LIVE");g.free();quit(2);return
    native_nodes=maxi(native_nodes,d.native_terrain_rows.size())
    for row in d.native_terrain_pick_rows():
     if not row.get("native_camera_terrain",false) or not row.node.visible:continue
     var p:Vector3=row.vertices[0]
     var native:Vector2=d.camera.unproject_position(d.native_camera_root.to_global(p))
     var q:Vector3=d.pick_vertex(p,false)
     var old:Vector2=d.transform_to_screen*Vector2(q.x,q.y)
     # Native camera projection before the compatibility depth adjustment;
     # at pitch 1 the clamp's screen-y scaling is handled by the shader.
     if d.pitch<0.97:max_projection_error=maxf(max_projection_error,native.distance_to(old))
  var pose_errors:=[0,0]
  for j in range(2):
   var a:Image=shots[false][j];var b:Image=shots[true][j]
   for y in range(0,b.get_height(),4):
    for x in range(0,b.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);totals[j]+=1
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.12:errors[j]+=1;pose_errors[j]+=1
   max_errors[j]=maxi(max_errors[j],pose_errors[j])
  print("CAMERA_POSE ",i," errors ",pose_errors," pitch ",d.pitch)
  if pose_errors[0]>0 and i==0:
   shots[false][0].save_png("res://qa_reports/native_frustum_reference_dec12.png");shots[true][0].save_png("res://qa_reports/native_frustum_candidate_dec12.png")
 var same:bool=state==g.ecology.snapshot()
 print("NATIVE_FRUSTUM_AB ",JSON.stringify({"samples":totals,"mismatches":errors,"max_pose":max_errors,"native_nodes":native_nodes,"projection_error_px":max_projection_error,"snapshot_same":same}))
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if same and errors[1]==0 and max_errors[0]<=64 and float(errors[0])/totals[0]<0.001 and native_nodes>0 and max_projection_error<0.05 else 1)

