extends SceneTree
func _initialize():call_deferred("run")
func capture(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func support_proof()->void:
 var S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
 var P=preload("res://runtime/ecology/ecology_render_publication.gd")
 var H=preload("res://runtime/ecology/ecology_heightfield.gd")
 var w=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed))
 var base:=H.base_grid(w);var checked:=0;var errors:=0;var max_error:=0.0;var old_max:=0.0
 var publication=P.new()
 for y in range(4,w.map_height-4,8):
  for x in range(4,w.map_width-4,8):
   var at:=Vector2i(x,y)
   if H.read_height(w,at,base,{})<=0:continue
   publication.capture_camera(w,"",at)
   for i in range(4):
    var yaw:=float(i)*PI/2.0+0.23;var pitch:float=[0.74,0.35,0.12,1.0][i]
    for model in [w,publication.camera_model]:
     model.set_meta("presentation_continuous",true);model.set_meta("presentation_yaw",yaw);model.set_meta("presentation_pitch",pitch)
    var live:=H.project(w,publication.camera_anchor)
    var detached:=H.project(publication.camera_model,publication.camera_anchor,Vector2(16,32),publication.camera_support)
    var err:=live.distance_to(detached);max_error=maxf(max_error,err);errors+=int(err>0.001);checked+=1
    old_max=maxf(old_max,live.distance_to(H.project(publication.camera_model,publication.camera_anchor)))
 print("CAMERA_SUPPORT_PROOF ",JSON.stringify({"samples":checked,"errors":errors,"max_error":max_error,"previous_error":old_max}));quit(0 if checked>0 and errors==0 and old_max>0 else 1)
func run():
 if "--support-proof" in OS.get_cmdline_user_args():support_proof();return
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame;g.orbit_set_pose(0.0,0.74)
 g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
 for i in range(6):await process_frame
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var v=g.ecology_view;var d=g.native_orbit_depth;var state:Dictionary=g.ecology.snapshot()
 var err:=[0,0];var samples:=[0,0];var scope_errors:=0
 g.independent_render_enabled=true
 g.render_publication.capture_camera(g.ecology,g.native_avatar.uid,g.cell);g.independent_publication_ready=true
 for i in range(12):
  var angle:=float(i)*TAU/12.0;var pitch:float=[0.74,0.35,0.12,1.0][i%4]
  var shots:Dictionary={};var admitted:Dictionary={}
  for mode in ([false,true] if i%2==0 else [true,false]):
   if mode:
    g.simulation_pose=[angle,pitch]
    if not g.simulation_render_frame(0.0):print("FAIL render");g.free();quit(2);return
   else:
    g.orbit_set_pose(angle,pitch,true);v.embedded_visual_tick(0.0);d.sync()
   admitted[mode]=v.resource_admitted.duplicate()
   shots[mode]=await capture(d)
  if admitted[false]!=admitted[true]:scope_errors+=1
  for j in range(2):
   var a:Image=shots[false][j];var b:Image=shots[true][j]
   for y in range(0,b.get_height(),4):
    for x in range(0,b.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);samples[j]+=1
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.12:err[j]+=1
  print("PUBLICATION_POSE ",i," errors ",err," scope ",scope_errors)
 var same:bool=state==g.ecology.snapshot() and v.world==g.ecology
 print("RENDER_PUBLICATION_AB ",JSON.stringify({"errors":err,"samples":samples,"scope_errors":scope_errors,"snapshot_same":same,"capture_us":g.render_publication.capture_usec,"frames":g.independent_render_frames}))
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if same and scope_errors==0 and err==[0,0] else 1)

