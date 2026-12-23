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
 d.native_structure_region_enabled=false;d.sync();g.ecology_view.apply_orbit_pose(false);d.sync()
 var merged_faces:=0;var legacy_faces:=0;var instanced_faces:=0
 var volume_hits:=0;var volume_exact:=true
 var merge_exact:=true;var merge_shared:=true;var merge_stable:=true;var merge_groups:=0;var template_groups:=0
 var pixels:=[0,0];var bad:=[0,0];var unchanged:=0;var checked:=0;var native_faces:=0;var visibility_bad:=0;var geometry_bad:=0
 for i in range(8):
  # The native representation contains data only, with no per-face
  # CanvasItem. Compare the actual submitted triangles against that data.
  g.orbit_set_pose(0.21+i*TAU/8.0,[0.74,0.35,0.12][i%3]);g.sync_native_orbit_depth()
  var poses_ok:=true
  for r in placed:
   var group:=volume(g,r)
   if group==null:poses_ok=false;continue
   if not group.get_meta("native_faces",false) or not group.get_meta("direct_faces",false) or group.get_child_count()!=0:poses_ok=false
   var faces:Array=group.get_meta("face_rows",[])
   for j in range(faces.size()):
    var f:Dictionary=faces[j]
    checked+=1;unchanged+=int(group.get_child_count()==0)
    var row:Dictionary=d.proxies.get("%d:%d"%[group.get_instance_id(),j],{})
    if row.is_empty():geometry_bad+=1;continue
    native_faces+=1;instanced_faces+=int(row.get("direct_volume",false) and row.batched and row.node==null and row.source==group)
    var normal:Vector2=f.normal
    if d.proxy_visible(row)!=(normal==Vector2.ZERO or H.plane_project(w,normal).y>0.0001):visibility_bad+=1
    var src:Array=f.points
    var raw:=Vector2(w.pos(r.cell))*32.0
    var support:float=H.display_height(w,w.pos(r.cell))
    for t in range(1,src.size()-1):
     for k in [0,t,t+1]:
      var pt:Vector3=src[k]
      var expected:=Vector3(raw.x+pt.x+16,raw.y+pt.y+16,support+pt.z)
      var ix:int=(t-1)*3+[0,t,t+1].find(k)
      if row.vertices[ix].distance_to(expected)>0.001:geometry_bad+=1
  check(poses_ok,"native building faces do not publish compatibility pose "+str(i))
  var hit_before:int=d.physical_volume_faces_reused
  d.sync(g.region_surface_nodes,g.trainer_ball_flight)
  volume_hits+=d.physical_volume_faces_reused-hit_before
  var reuse_rows:Dictionary={}
  for id in d.proxies:
   var row:Dictionary=d.proxies[id]
   if row.get("physical_face",false):reuse_rows[id]=[row.vertices,row.uv,row.tint,d.proxy_visible(row)]
  d.physical_volume_reuse_enabled=false;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
  var ref_rows:Dictionary={}
  for id in d.proxies:
   var row:Dictionary=d.proxies[id]
   if row.get("physical_face",false):ref_rows[id]=[row.vertices,row.uv,row.tint,d.proxy_visible(row)]
  volume_exact=volume_exact and reuse_rows==ref_rows
  d.physical_volume_reuse_enabled=true
  var native:=await capture_depth(d)
  if i==0:
   var mesh_ids:Dictionary={}
   for k in d.batch.pending:
    if k.size()!=8 or k[6]!="physical":continue
    var merged:Dictionary=d.batch.groups[k]
    mesh_ids[k]=merged.mesh.get_instance_id()
    merge_shared=merge_shared and merged.main.mesh==merged.mesh and merged.shadow.mesh==merged.mesh
    var vertices:=PackedVector3Array();var uvs:=PackedVector2Array();var normals:=PackedFloat32Array()
    for slot in range(d.batch.pending[k].size()):
     var row:Dictionary=d.batch.pending[k][slot]
     vertices.append_array(row.vertices);uvs.append_array(row.uv)
     var n:Vector3=row.params.face_normal
     for j in range(row.vertices.size()):normals.append_array([n.x,n.y,n.z,float(slot)])
    var data:Array=merged.mesh.surface_get_arrays(0)
    merge_exact=merge_exact and data[Mesh.ARRAY_VERTEX]==vertices and data[Mesh.ARRAY_TEX_UV]==uvs and data[Mesh.ARRAY_CUSTOM0]==normals
   merge_groups=mesh_ids.size()
   var rebuilds:int=d.batch.physical_mesh_rebuilds
   d.sync(g.region_surface_nodes,g.trainer_ball_flight)
   merge_stable=d.batch.physical_mesh_rebuilds==rebuilds and mesh_ids.keys().all(func(k):return d.batch.groups.has(k) and d.batch.groups[k].mesh.get_instance_id()==mesh_ids[k])
   d.batch.merge_physical_enabled=false;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
   template_groups=d.batch.pending.keys().filter(func(k):return k.size()==9 and k[6]=="physical").size()
   d.batch.merge_physical_enabled=true;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
  d.physical_face_instances_enabled=false;d.physical_face_reuse_enabled=false;w.set_meta("exact_ground_face_merge",false)
  for r in placed:
   var group:=volume(g,r)
   if group!=null and V.kind(r)=="ground":merged_faces+=group.get_meta("face_rows",[]).size()
   var s:Sprite2D=g.ecology_view.plants[r.id];g.ecology_view.project_building_plane(r,s,s.get_parent())
   group=volume(g,r)
   if group!=null and V.kind(r)=="ground":legacy_faces+=group.get_meta("face_rows",[]).size()
  for r in placed:
   var group:=volume(g,r)
   if group!=null:group.set_meta("direct_faces",false);V.project_faces(w,group);group.set_meta("native_faces",false)
  d.sync(g.region_surface_nodes,g.trainer_ball_flight)
  var legacy:=await capture_depth(d)
  for j in range(2):
   var a:Image=native[j];var b:Image=legacy[j]
   for y in range(0,a.get_height(),4):
    for x in range(0,a.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);pixels[j]+=1
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:bad[j]+=1
  d.physical_face_instances_enabled=true;d.physical_face_reuse_enabled=true;w.set_meta("exact_ground_face_merge",true)
  for r in placed:
   var s:Sprite2D=g.ecology_view.plants[r.id];g.ecology_view.project_building_plane(r,s,s.get_parent())
   var group:=volume(g,r)
   if group!=null:group.set_meta("native_faces",true)
  d.sync(g.region_surface_nodes,g.trainer_ball_flight)
 check(volume_hits>0 and volume_exact,"complete volume reuse equals individual native submissions")
 check(instanced_faces>0,"opaque physical faces use existing batch registry, no individual GPU node")
 check(merge_groups>0 and template_groups>=merge_groups and merge_exact and merge_shared,"material groups share exact canonical triangles, UVs and normals across main and shadow")
 check(merge_stable,"unchanged submission never rebuilds the merged structural mesh")
 check(merged_faces>0 and legacy_faces==merged_faces*8,"same eight physical ground triangles submitted as one fan")
 check(checked>0 and unchanged==checked,"no per-face CanvasItem in native camera pass")
 check(native_faces>0 and visibility_bad==0 and geometry_bad==0,"physical faces and visibility match real structural geometry")
 check(float(bad[0])/pixels[0]<0.001 and float(bad[1])/pixels[1]<0.001,"real GPU reference/native image equivalence")
 check(w.snapshot()==before,"no building or individual ledger mutation")
 if "--region-structure-proof" in OS.get_cmdline_user_args():
  var v=g.ecology_view;var errors:=[0,0];var samples:=[0,0];var stable:=true;var admitted:=0;var mesh_ids:Dictionary={}
  d.native_structure_region_enabled=true;d.sync()
  for r in placed:admitted+=int(d.native_structure_owned(r.id))
  var prior_builds:int=d.native_structure_builds
  var prior_visits:int=d.native_structure_visits
  var resident_ids:Array=d.native_structure_rows.keys()
  check(not resident_ids.is_empty() and resident_ids.all(func(id):return not d.proxies.has(id) and d.batch.registered.has(id)),"persistent structure rows are absent from frame lifetime registry")
  for k in d.batch.structure_groups:mesh_ids[k]=d.batch.structure_groups[k].mesh.get_instance_id()
  var dispatches:int=d.batch.structure_dispatches
  for i in range(8):
   g.orbit_set_pose(0.21+i*TAU/8.0,[0.74,0.35,0.12][i%3]);d.sync()
   stable=stable and d.native_structure_builds==prior_builds
   for k in mesh_ids:stable=stable and d.batch.structure_groups.has(k) and d.batch.structure_groups[k].mesh.get_instance_id()==mesh_ids[k]
  check(admitted==placed.size() and not mesh_ids.is_empty() and stable,"all paid opaque structures own stable native frustum meshes through eight camera turns")
  check(d.native_structure_visits==prior_visits,"camera-only turns never dispatch static structure reconciliation")
  check(d.batch.structure_dispatches==dispatches and d.batch.structure_materials.size()<=d.batch.structure_groups.size(),"persistent batch executes only actual changes and shares chunk materials")
  for i in range(8):
   g.orbit_set_pose(0.21+i*TAU/8.0,[0.74,0.35,0.12][i%3]);d.sync()
   var resident:=await capture_depth(d)
   d.native_structure_region_enabled=false;d.sync();v.apply_orbit_pose(false);d.sync()
   var reference:=await capture_depth(d)
   for j in range(2):
    var a:Image=resident[j];var b:Image=reference[j]
    for y in range(0,a.get_height(),4):
     for x in range(0,a.get_width(),4):
      var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);samples[j]+=1
      if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:errors[j]+=1
   d.native_structure_region_enabled=true;d.sync()
  check(errors==[0,0],"native region ownership matches legacy opaque geometry in both GPU passes")
  check(w.snapshot()==before,"native region owner and camera turns do not mutate game state")
  print("REGION_STRUCTURE_PROOF ",JSON.stringify({"admitted":admitted,"groups":mesh_ids.size(),"stable":stable,"bad":errors,"samples":samples}))
  d.native_structure_region_enabled=false;d.sync();v.apply_orbit_pose(false);d.sync()
 if "--physical-scope-proof" in OS.get_cmdline_user_args():
  var v=g.ecology_view;var r:Dictionary=placed[0];var group:=volume(g,r);var ids:Array=[];var meshes:Dictionary={}
  for id in d.proxies:
   var row:Dictionary=d.proxies[id]
   if row.get("direct_volume",false) and row.source==group:
    ids.append(id);var k:Array=d.batch.registered[id];meshes[k]=d.batch.groups[k].mesh.get_instance_id()
  var stable:=not ids.is_empty();var masks:=0
  var rebuilds:int=d.batch.physical_mesh_rebuilds
  v.park_resource(r.id);v.resource_admitted.erase(r.id);d.sync()
  for id in ids:
   if not d.proxies.has(id) or d.proxies[id].get("resident_active",true):stable=false
   else:masks+=1
  stable=stable and d.batch.physical_mesh_rebuilds==rebuilds
  var hidden:=await capture_depth(d)
  v.admit_resource(r.id);group.get_parent().show();v.resource_admitted[r.id]=true;d.sync()
  stable=stable and d.batch.physical_mesh_rebuilds==rebuilds
  for k in meshes:stable=stable and d.batch.groups.has(k) and d.batch.groups[k].mesh.get_instance_id()==meshes[k]
  for id in ids:stable=stable and d.proxies.has(id) and d.proxies[id].get("resident_active",false)
  v.park_resource(r.id);v.resource_admitted.erase(r.id);d.retain_physical_scope_enabled=false;d.sync()
  var reference:=await capture_depth(d);var scope_bad:=[0,0];var scope_samples:=[0,0]
  for j in range(2):
   var a:Image=hidden[j];var b:Image=reference[j]
   for y in range(0,a.get_height(),4):
    for x in range(0,a.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);scope_samples[j]+=1
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:scope_bad[j]+=1
  check(stable and masks>0,"actual park/admit keeps exact physical mesh and masks both passes")
  check(scope_bad==[0,0],"parked physical geometry matches removal in both render passes")
  print("PHYSICAL_SCOPE_PROOF ",JSON.stringify({"stable":stable,"masked_faces":masks,"bad":scope_bad,"samples":scope_samples}))
 if "--mutation-proof" in OS.get_cmdline_user_args():
  var v=g.ecology_view;var roof:Dictionary=placed[1];var door:Dictionary=placed[3];var floor:Dictionary=placed[2]
  d.native_structure_region_enabled=true;d.sync()
  var floor_group:=volume(g,floor);var generation:int=floor_group.get_meta("geometry_generation")
  var visits:int=d.native_structure_visits
  check(stand(g,p+Vector2i(2,1)),"native player changes cell outside the roof")
  v.refresh_roof_visibility(g.cell);d.sync()
  check(d.native_structure_visits-visits<placed.size() and floor_group.get_meta("geometry_generation")==generation,"player movement does not revisit all structural geometry")
  check(stand(g,w.pos(roof.cell)),"native player enters the actual roof")
  v.refresh_roof_visibility(g.cell);v.apply_orbit_pose(false);d.sync()
  check(not d.native_structure_owned(roof.id) and d.native_cutaway_roofs.has(roof.id) and is_equal_approx(volume(g,roof).modulate.a,0.22),"cutaway transfers sole roof ownership to transparent renderer")
  check(stand(g,p+Vector2i(3,1)),"native player leaves roof and approaches door")
  v.refresh_roof_visibility(g.cell);v.apply_orbit_pose(false);d.sync()
  check(d.native_structure_owned(roof.id) and not d.native_cutaway_roofs.has(roof.id),"roof returns to resident ownership")
  var old_door:=volume(g,door);var old_generation:int=old_door.get_meta("geometry_generation")
  check(g.building_action(door,"door"),"native door operation")
  g.refresh_building(door.id);d.sync()
  check(w.walkable(w.pos(door.cell)) and d.native_structure_owned(door.id) and volume(g,door).get_meta("geometry_generation")!=old_generation,"only real door mutation publishes new geometry")
  var removed_ids:Array=d.native_structure_groups[door.id].ids.keys() if d.native_structure_owned(door.id) else []
  check(B.operate(w,g.player_survival,door,g.cell,"pack"),"native paid recovery of door kit")
  g.refresh_building(door.id);d.sync()
  check(not w.resources.has(door.id) and not d.native_structure_owned(door.id) and removed_ids.all(func(id):return not d.native_structure_rows.has(id) and not d.batch.registered.has(id)),"actual teardown removes all persistent rows and batch membership")
  check(floor_group.get_meta("geometry_generation")==generation and clone(w)!=null,"unrelated floor geometry and native save integrity retained")
 print("NATIVE_BUILDING_RESULT ",JSON.stringify({"checks":count,"failed":failed,"unchanged":unchanged,"checked":checked,"native_faces":native_faces,"instanced_faces":instanced_faces,"volume_faces_reused":volume_hits,"volume_exact":volume_exact,"merged_floor_faces":merged_faces,"legacy_floor_faces":legacy_faces,"visibility_bad":visibility_bad,"geometry_bad":geometry_bad,"pixels":pixels,"bad":bad,"merge_groups":merge_groups,"template_groups":template_groups,"merge_exact":merge_exact,"merge_shared":merge_shared,"merge_stable":merge_stable}))
 Engine.time_scale=1.0;root.remove_child(g);g.free();result()

