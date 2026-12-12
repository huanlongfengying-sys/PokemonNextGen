extends "res://tools/qa_building_orbit_dec10.gd"
func capture_depth(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true
 root.add_child(g);await process_frame
 var w=g.ecology;w.minute=720;g.refresh_climate_visual();var p:=site(g)
 check(p.x>=0,"real clear building site")
 if p.x<0:root.remove_child(g);g.free();result();return
 var keys:=["WALL","ROOF","FLOOR","DOOR","STAIRS","PLATFORM","RAMP","LADDER"]
 var bag=T.bag(w,T.PLAYER)
 for key in keys:bag.add("ECO_BUILD_"+key,3)
 w.trainers[T.PLAYER].bag=bag.snapshot()
 var placed:Array=[]
 for i in range(keys.size()):
  var q:=p+Vector2i(i%4,2*(i/4))
  var r:=install(g,keys[i],q,q+Vector2i.DOWN)
  check(not r.is_empty(),"paid placement "+keys[i])
  if not r.is_empty():placed.append(r)
 if placed.size()!=keys.size():root.remove_child(g);g.free();result();return
 stand(g,p+Vector2i(1,1));g.orbit_capture(true);g.orbit_set_pose(0.29,0.74);g.ecology_view.sync_actors(false)
 await process_frame;await process_frame
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var d=g.native_orbit_depth;var before:Dictionary=w.snapshot()
 var old_polys:Dictionary={};var old_poses:Dictionary={};var pixels:=[0,0];var bad:=[0,0];var unchanged:=0;var checked:=0;var native_faces:=0;var visibility_bad:=0;var geometry_bad:=0
 for i in range(8):
  # Force the previous compatible polygon pose before the new camera turn.
  for r in placed:
   var group:=volume(g,r)
   if group==null:continue
   V.project_faces(w,group)
   old_poses[r.id]=group.get_meta("projected_pose")
   for f in group.get_children():old_polys[f.get_instance_id()]=f.polygon.duplicate()
  g.orbit_set_pose(0.21+i*TAU/8.0,[0.74,0.35,0.12][i%3]);g.sync_native_orbit_depth()
  var poses_ok:=true
  for r in placed:
   var group:=volume(g,r)
   if group==null:poses_ok=false;continue
   if not group.get_meta("native_faces",false):poses_ok=false
   if group.get_meta("projected_pose")!=old_poses[r.id]:poses_ok=false
   for f in group.get_children():
    if not old_polys.has(f.get_instance_id()):continue
    checked+=1;unchanged+=int(old_polys[f.get_instance_id()]==f.polygon)
    var row:Dictionary=d.proxies.get(f.get_instance_id(),{})
    if row.is_empty():continue
    native_faces+=1
    var normal:Vector2=f.get_meta("normal")
    if row.node.visible!=(normal==Vector2.ZERO or H.plane_project(w,normal).y>0.0001):visibility_bad+=1
    var src:Array=f.get_meta("world_face")
    var raw:=Vector2(w.pos(r.cell))*32.0
    var support:float=H.display_height(w,w.pos(r.cell))
    for j in range(1,src.size()-1):
     for k in [0,j,j+1]:
      var pt:Vector3=src[k]
      var expected:=Vector3(raw.x+pt.x+16,raw.y+pt.y+16,support+pt.z)
      var ix:int=(j-1)*3+[0,j,j+1].find(k)
      if row.vertices[ix].distance_to(expected)>0.001:geometry_bad+=1
  check(poses_ok,"native building faces do not publish compatibility pose "+str(i))
  var native:=await capture_depth(d)
  for r in placed:
   var group:=volume(g,r)
   if group!=null:V.project_faces(w,group);group.set_meta("native_faces",false)
  d.sync(g.region_surface_nodes,g.trainer_ball_flight)
  var legacy:=await capture_depth(d)
  for j in range(2):
   var a:Image=native[j];var b:Image=legacy[j]
   for y in range(0,a.get_height(),4):
    for x in range(0,a.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);pixels[j]+=1
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:bad[j]+=1
  for r in placed:
   var group:=volume(g,r)
   if group!=null:group.set_meta("native_faces",true)
 check(checked>0 and unchanged==checked,"no compatibility polygon writes in native camera pass")
 check(native_faces>0 and visibility_bad==0 and geometry_bad==0,"physical faces and visibility match real structural geometry")
 check(float(bad[0])/pixels[0]<0.001 and float(bad[1])/pixels[1]<0.001,"real GPU reference/native image equivalence")
 check(w.snapshot()==before,"no building or individual ledger mutation")
 print("NATIVE_BUILDING_RESULT ",JSON.stringify({"checks":count,"failed":failed,"unchanged":unchanged,"checked":checked,"native_faces":native_faces,"visibility_bad":visibility_bad,"geometry_bad":geometry_bad,"pixels":pixels,"bad":bad}))
 Engine.time_scale=1.0;root.remove_child(g);g.free();result()

