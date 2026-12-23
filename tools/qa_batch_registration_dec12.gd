extends SceneTree
func _initialize():call_deferred("run")
func capture(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;root.add_child(g);await process_frame
 g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
 for i in range(8):await process_frame
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var d=g.native_orbit_depth;var batch=d.batch;var snapshot:Dictionary=g.ecology.snapshot()
 var results:Dictionary={};var bad:=[0,0];var pixels:=[0,0];var hidden_bad:=0;var bound_bad:=0;var count_mismatch:=0
 for mode in [false,true]:
  batch.incremental_enabled=mode;batch.retain_idle_groups=true
  var classified:int=batch.rows_classified
  var start_create:int=batch.group_creations;var start_reentry:int=batch.group_reentries;var cost:=0;var peak_idle:=0;var rows:Array=[]
  for i in range(20):
   var yaw:=float(i%10)*TAU/10.0
   var start:=Time.get_ticks_usec();g.orbit_set_pose(yaw,0.74,true);d.sync(g.region_surface_nodes,g.trainer_ball_flight);cost+=Time.get_ticks_usec()-start
   var images:=await capture(d);var counts:=[batch.instances,batch.draws]
   peak_idle=maxi(peak_idle,batch.idle_groups)
   if batch.idle_groups>batch.MAX_IDLE_GROUPS:bound_bad+=1
   for group in batch.groups.values():
    if not group.main.visible and group.shadow.visible:hidden_bad+=1
   if not mode:rows.append([images,counts])
   else:
    if counts!=results[false].rows[i][1]:count_mismatch+=1
    for j in range(2):
     var old:Image=results[false].rows[i][0][j];var now:Image=images[j]
     for y in range(0,now.get_height(),8):
      for x in range(0,now.get_width(),8):
       var a:=old.get_pixel(x,y);var b:=now.get_pixel(x,y);pixels[j]+=1
       if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)+absf(a.a-b.a)>0.12:bad[j]+=1
  results[mode]={"rows":rows,"created":batch.group_creations-start_create,"reentered":batch.group_reentries-start_reentry,"mean_ms":cost/20000.0,"peak_idle":peak_idle,"classified":batch.rows_classified-classified}
 var a:Dictionary=results[false].duplicate();a.erase("rows")
 var b:Dictionary=results[true].duplicate();b.erase("rows")
 var same:bool=snapshot==g.ecology.snapshot()
 print("BATCH_REGISTRATION ",JSON.stringify({"reference":a,"resident":b,"bad":bad,"pixels":pixels,"snapshot_same":same,"hidden_bad":hidden_bad,"bound_bad":bound_bad,"count_mismatch":count_mismatch}))
 var ok:bool=same and hidden_bad==0 and bound_bad==0 and count_mismatch==0 and b.classified<a.classified and float(bad[0])/maxi(1,pixels[0])<0.001 and float(bad[1])/maxi(1,pixels[1])<0.001
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if ok else 1)