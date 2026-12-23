extends SceneTree
func _initialize():call_deferred("run")
func capture(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 if "--city" in OS.get_cmdline_user_args():
  var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/urban_soak_checkpoint_dec14.json"))
  if not g.apply_snapshot(doc.snapshot):print("CITY_RESTORE_FAILED");quit(1);return
 g.orbit_set_pose(0.0,0.74)
 g.ecology.minute=int(g.ecology.minute/1440)*1440+720;g.climate_visual_minute=-1;g.refresh_climate_visual()
 for i in range(6):await process_frame
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var v=g.ecology_view;var d=g.native_orbit_depth
 var errors:=[0,0];var samples:=[0,0];var times:=[0,0];var calls:=[0,0];var state_errors:=0
 for i in range(8):
  g.orbit_set_pose(float(i)*TAU/8.0,0.74,true);v.embedded_visual_tick(0.0);d.sync()
  var rows:Array=v.visible_resources()
  # Real resource appearance mutation (in-memory only).
  for r in rows:
   if r.kind in ["grass","flower","shrub"] and r.stock>0:r.stock-=1;break
  var state:Dictionary=g.ecology.snapshot();var shots:Dictionary={}
  for mode in ([false,true] if i%2==0 else [true,false]):
   v.resource_change_dispatch_enabled=mode
   var t:=Time.get_ticks_usec();var old:int=v.resource_visual_dispatches
   for j in range(4):
    v.begin_refuge_render()
    for r in rows:v.sync_resource_presentation(r,false)
    v.end_refuge_render();d.sync()
   times[int(mode)]+=Time.get_ticks_usec()-t;calls[int(mode)]+=v.resource_visual_dispatches-old
   shots[mode]=await capture(d)
  if state!=g.ecology.snapshot():state_errors+=1
  for j in range(2):
   var a:Image=shots[false][j];var b:Image=shots[true][j]
   for y in range(0,b.get_height(),4):
    for x in range(0,b.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);samples[j]+=1
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.12:errors[j]+=1
 print("RESOURCE_CHANGE_DISPATCH ",JSON.stringify({"errors":errors,"samples":samples,"calls":calls,"times_us":times,"skips":v.resource_unchanged_skips,"state_errors":state_errors,"plain_building_skips":v.unchanged_plain_buildings,"tree_skips":v.unchanged_trees,"roof_skips":v.unchanged_roofs,"pose_only":v.building_pose_only}))
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if errors==[0,0] and state_errors==0 and calls[1]<calls[0] else 1)
