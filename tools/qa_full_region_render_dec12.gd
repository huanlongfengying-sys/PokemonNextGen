extends SceneTree
const A=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
const M=preload("res://runtime/ecology/ecology_orbit_mesh.gd")
const T=preload("res://runtime/ecology/ecology_terrain.gd")
const D=preload("res://runtime/ecology/ecology_orbit_depth.gd")
var checks:=0;var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func footprint(v)->Dictionary:
 return {"cells":v.native_ground_specs.size(),"chunks":v.orbit_mesh.chunks.size(),"expected":ceili(float(v.world.map_width)/v.SECTION_SIZE)*ceili(float(v.world.map_height)/v.SECTION_SIZE),"rebuilds":v.orbit_mesh.rebuild_count,"writes":v.terrain_cells_written,"ram":Performance.get_monitor(Performance.MEMORY_STATIC),"video":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}
func static_owners(v)->Dictionary:
 var ids:Dictionary={}
 for id in v.world.resources:
  if v.world.resources[id].kind not in ["water","leaf"] and v.plants.has(id):ids[id]=v.plants[id].get_instance_id()
 return ids
func static_count(v)->int:
 return v.world.resources.values().filter(func(r):return r.kind not in ["water","leaf"]).size()
func full(v)->bool:
 var a:=footprint(v)
 return a.cells==v.world.map_width*v.world.map_height and a.chunks==a.expected and v.loaded_sections.size()==a.expected
func mesh_ids(v)->Dictionary:
 var ids:Dictionary={}
 for k in v.orbit_mesh.chunks:ids[k]=v.orbit_mesh.chunks[k].map(func(n):return n.mesh.get_instance_id())
 return ids
func terrain_records(mesh)->Dictionary:
 var art:Dictionary={};var out:Dictionary={}
 for k in mesh.chunks:
  var rows:Array=[]
  for n in mesh.chunks[k]:
   var tex:Texture2D=n.texture;var id:int=tex.get_instance_id()
   if not art.has(id):
    var im:=tex.get_image();art[id]=[im.get_size(),im.get_format(),im.get_data()]
   var ar:Array=n.get_meta("orbit_mesh_arrays")
   rows.append([art[id],n.z_index,n.get_meta("face_direction",Vector2.ZERO),n.material.get_shader_parameter("animation_step"),n.material.get_shader_parameter("animation_frames"),n.material.get_shader_parameter("animation_duration"),n.material.get_shader_parameter("opacity"),ar[Mesh.ARRAY_VERTEX],ar[Mesh.ARRAY_TEX_UV],ar[Mesh.ARRAY_COLOR],n.get_meta("orbit_world_bounds")])
  out[k]=rows
 return out
func verify_lazy(v,prior:Dictionary,label:String):
 var area:Rect2i=v.visual_region().grow(2)
 var missing:=0
 for r in v.world.resources.values():
  if r.kind in ["water","leaf"]:continue
  if not v.plants.has(r.id) and (r.kind not in ["tree","structure"] or area.has_point(v.world.pos(r.cell))):missing+=1
 var current:=static_owners(v)
 ck(missing==0 and prior.keys().all(func(id):return current.get(id)==prior[id]),"every GPU and in-scope CPU donor present, existing IDs retained "+label)
func populate_full(v):
 # Exercise the original eager residency contract as well.
 v.lazy_cpu_donors_enabled=false
 v.resident_resource_stamp=[]
 v.make_resources()
 v.update_resource_scope(true)
func tree_native_owner_proof()->void:
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 if not is_instance_valid(g.ecology_view):
  ck(false,"native ecology scene initialized")
  root.remove_child(g);g.free();quit(1);return
 var v=g.ecology_view;var w=v.world
 var saved:Dictionary=w.snapshot()
 v.lazy_cpu_donors_enabled=false;v.resident_resource_stamp.clear();v.make_resources()
 var d:=D.new();v.add_child(d);d.view=v;d.space=v;d.active=true
 d.batch=D.Batch.new();d.add_child(d.batch)
 v.native_depth_owner=d
 var r:Dictionary={};var sprite:Sprite2D;var node:Node2D
 for candidate in w.resources.values():
  if candidate.get("kind","")!="tree" or not v.plants.has(candidate.id):continue
  var next_sprite:Sprite2D=v.plants[candidate.id]
  if not d.resident_eligible(candidate,next_sprite,next_sprite.get_parent()):continue
  r=candidate;sprite=next_sprite;node=sprite.get_parent();break
 ck(not r.is_empty(),"native real tree donor available with genuine atlas")
 if r.is_empty():g.free();quit(1);return
 var source_layer:int=sprite.visibility_layer
 var before_transform:Transform2D=node.transform
 var row:Dictionary=d.build_resident_resource(r.id,r,sprite,node)
 ck(not row.is_empty() and row.get("region_resident",false) and row.get("world_billboard",false) and row.vertices.size()==6 and d.resident_resource_ids.get(r.id)==sprite.get_instance_id(),"original tree owns native world-coordinate resident geometry")
 ck(node.transform==before_transform and row.params.billboard_origin.z==w.Entities.Heightfield.display_height(w,w.pos(r.cell)),"tree native row uses physical support without Canvas reprojection")
 var stable_vertices:PackedVector3Array=row.vertices.duplicate()
 var stable_key:Array=row.resource_row_key.duplicate(true)
 var static_kinds:Dictionary={};var ordinary_rows:=0
 for candidate in w.resources.values():
  if ordinary_rows>=256:break
  if not v.plants.has(candidate.id) and candidate.kind not in ["water","leaf","structure"]:
   # The fixture may omit individual optional donor types. Admit only
   # missing QA examples; production retains region-wide static ownership.
   v.make_resource_donor(candidate)
  if not v.plants.has(candidate.id):continue
  var donor:Sprite2D=v.plants[candidate.id]
  if not d.resident_eligible(candidate,donor,donor.get_parent()):continue
  var owned:Dictionary=d.build_resident_resource(candidate.id,candidate,donor,donor.get_parent())
  if owned.is_empty() or owned.vertices.size()!=6 or not owned.get("world_billboard",false):continue
  ordinary_rows+=1;static_kinds[candidate.kind]=int(static_kinds.get(candidate.kind,0))+1
 ck(ordinary_rows>=64 and static_kinds.size()>=3,"real ordinary static resource types share one world-owned resident registry")
 for i in range(8):
  d.yaw=float(i)*TAU/8.0;d.pitch=[0.74,0.35,0.12][i%3]
  ck(d.build_resident_resource(r.id,r,sprite,node)==row and row.vertices==stable_vertices and row.resource_row_key==stable_key and node.transform==before_transform,"camera pose leaves tree geometry and donor unchanged "+str(i))
 var original_canopy:ShaderMaterial=sprite.material as ShaderMaterial
 sprite.modulate.a=0.68
 ck(not d.resident_eligible(r,sprite,node),"canopy occlusion removes static ownership")
 v.admit_tree_dynamic(r.id)
 ck(node.get_parent()==v.actor_layer and node.visible and v.resource_admitted.has(r.id) and v.resource_gpu_dirty.has(r.id),"occlusion activates original dynamic donor, not a duplicate")
 d.release_resident_resource(r.id)
 ck(not d.resident_resource_ids.has(r.id) and sprite.visibility_layer==source_layer,"dynamic handoff retires resident slot and restores original donor")
 sprite.modulate.a=1.0
 if original_canopy!=null:
  if v.idle_canopy_materials.values().has(original_canopy):
   sprite.material=original_canopy.duplicate() as ShaderMaterial
   original_canopy=sprite.material as ShaderMaterial
  original_canopy.set_shader_parameter("bend",0.02)
  ck(not d.resident_eligible(r,sprite,node),"physical hit bends canopy using existing dynamic shader")
  original_canopy.set_shader_parameter("bend",0.0)
  v.restore_idle_canopy(sprite)
 v.resource_reactions[r.id]=0.30
 ck(not d.resident_eligible(r,sprite,node),"active physical hit cannot use static geometry")
 v.resource_reactions.erase(r.id)
 ck(d.resident_eligible(r,sprite,node),"ordinary canopy becomes native resident again when fully settled")
 var after:Dictionary=d.build_resident_resource(r.id,r,sprite,node)
 ck(after.vertices==stable_vertices and after.resource_row_key==stable_key and w.snapshot()==saved,"static return reuses exact world geometry and never changes world ledger")
 print("TREE_NATIVE_OWNER_PROOF ",JSON.stringify({"tree":r.id,"checks":checks,"failures":failures,"source":source_layer,"resident":d.resident_resource_ids.has(r.id),"camera_pose_count":8,"world_unchanged":w.snapshot()==saved,"ordinary_rows":ordinary_rows,"kinds":static_kinds}))
 d.release_resident_resource(r.id)
 g.free();quit(0 if failures.is_empty() else 1)
func resident_membership_delta_proof()->void:
 # World-owned resident IDs are a delta journal, not a global CPU stamp.
 # An unrelated remote GPU slot and a decor row cannot rescan local scope.
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 if not is_instance_valid(g.ecology_view):ck(false,"real native view loaded");g.free();quit(2);return
 g.set_process(false);g.set_physics_process(false)
 var v=g.ecology_view;var w=v.world;var before:Dictionary=w.snapshot()
 var d:=D.new();v.add_child(d);d.view=v;d.space=v;d.active=true
 d.batch=D.Batch.new();d.add_child(d.batch);v.native_depth_owner=d
 var local_ids:Dictionary=v.resource_scope_candidates()
 var near:Dictionary={};var far:Dictionary={}
 for r in w.resources.values():
  if not v.plants.has(r.id):continue
  var sprite:Sprite2D=v.plants[r.id];var n:Node2D=sprite.get_parent()
  if not d.resident_eligible(r,sprite,n):continue
  if local_ids.has(r.id) and near.is_empty():near=r
  elif not local_ids.has(r.id) and far.is_empty():far=r
  if not near.is_empty() and not far.is_empty():break
 ck(not near.is_empty() and not far.is_empty(),"authentic near and far immutable resources available")
 if near.is_empty() or far.is_empty():root.remove_child(g);g.free();quit(1);return
 v.resource_gpu_dirty.clear();v.scope_cpu_stamp.clear()
 v.cpu_resource_scope(local_ids)
 var initial_rebuilds:int=v.scope_cpu_rebuilds;var initial_visits:int=v.scope_cpu_delta_visits
 var far_sprite:Sprite2D=v.plants[far.id]
 d.build_resident_resource(far.id,far,far_sprite,far_sprite.get_parent())
 v.cpu_resource_scope(local_ids)
 ck(v.scope_cpu_rebuilds==initial_rebuilds and v.scope_cpu_delta_visits==initial_visits,"far resident membership never triggers local classification")
 var near_sprite:Sprite2D=v.plants[near.id]
 var row:Dictionary=d.build_resident_resource(near.id,near,near_sprite,near_sprite.get_parent())
 v.cpu_resource_scope(local_ids)
 ck(not row.is_empty() and v.scope_cpu_rebuilds==initial_rebuilds and v.scope_cpu_delta_visits==initial_visits+1 and not v.scope_cpu_ids.has(near.id),"local native admission reclassifies exactly one ID")
 d.release_resident_resource(near.id);v.cpu_resource_scope(local_ids)
 ck(v.scope_cpu_rebuilds==initial_rebuilds and v.scope_cpu_delta_visits==initial_visits+2 and v.scope_cpu_ids.has(near.id),"local dynamic handoff reclassifies exactly one ID")
 d.release_resident_resource(far.id)
 var prior:int=v.scope_cpu_delta_visits;var rebuilds:int=v.scope_cpu_rebuilds
 d.resident_membership_revision+=1 # A diagnostic-only increment, not an actual membership.
 v.cpu_resource_scope(local_ids)
 ck(v.scope_cpu_delta_visits==prior and v.scope_cpu_rebuilds==rebuilds,"unrelated global native revision cannot invalidate unchanged CPU scope")
 ck(w.snapshot()==before,"native ownership transfers never modify ecology state or save")
 print("RESIDENT_MEMBERSHIP_DELTA_PROOF ",JSON.stringify({"checks":checks,"failures":failures,"cpu_rebuilds":v.scope_cpu_rebuilds,"delta_visits":v.scope_cpu_delta_visits,"far":far.id,"near":near.id,"world_unchanged":w.snapshot()==before}))
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func world_decor_owner_proof()->void:
 # CPU/native authority proof with the real gameplay model and original
 # portal/nest textures. No renderer process, save write or extra scene copy.
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 if not is_instance_valid(g.ecology_view):ck(false,"actual scene loaded for static world decor");g.free();quit(2);return
 g.set_process(false);g.set_physics_process(false)
 var v=g.ecology_view;var w=v.world;var before:Dictionary=w.snapshot()
 var p:=Vector2i(-1,-1);var id:="";var kind:="burrow"
 for c in w.caves.values():
  if c.kind=="interior":continue
  for i in range(c.portals.size()):
   if c.kind=="hollow" and i==0:continue
   var point:Vector2i=w.pos(c.portals[i].surface)
   if not w.inside(point):continue
   var eligible_name:String=c.id+":"+str(i)
   if not v.cave_entrances.has(eligible_name):continue
   var eligible_sprite:Sprite2D=v.cave_entrances[eligible_name]
   if not is_instance_valid(eligible_sprite) or eligible_sprite.texture==null or not (D.Solar.immutable_texture(eligible_sprite.texture) or eligible_sprite.texture is AtlasTexture and D.Solar.immutable_texture(eligible_sprite.texture.atlas)):continue
   p=point;id=eligible_name;kind=c.kind;break
  if id!="":break
 ck(id!="","legitimate actual cave portal exists")
 if id=="":g.free();quit(1);return
 var made_portal:bool=not v.cave_entrances.has(id)
 var portal:Sprite2D=v.cave_entrances.get(id)
 if made_portal:
  portal=Sprite2D.new();portal.texture=v.texture("env4_mountain_mouth" if kind=="mountain" else "env7_burrow")
  if portal.texture==null:portal.free();ck(false,"existing cave art available");g.free();quit(1);return
  portal.scale=Vector2.ONE*32.0/float(portal.texture.get_width())
  v.actor_layer.add_child(portal);v.cave_entrances[id]=portal
  var offset:=Vector2(0,-portal.texture.get_height()*portal.scale.y/2.0)
  portal.position=v.feet(p)+offset
  portal.set_meta("native_world_cell",p);portal.set_meta("native_world_anchor",offset)
  portal.set_meta("native_world_target",{"portal":id,"cell":p})
  portal.set_meta("depth_target",{"portal":id,"cell":p})
 var tree_cell:=p
 for r in w.resources.values():
  if r.kind=="tree":tree_cell=w.pos(r.cell);break
 var nest:=Sprite2D.new();nest.texture=v.texture("grass_shelter")
 if nest.texture==null:ck(false,"original nest texture available");g.free();quit(1);return
 nest.hframes=4;nest.vframes=4;nest.frame=0;nest.scale=Vector2.ONE*0.65
 v.actor_layer.add_child(nest);v.nest_views["@proof_nest"]=nest
 nest.set_meta("native_world_cell",tree_cell);nest.set_meta("native_world_anchor",Vector2(3,-24))
 nest.set_meta("native_world_target",{"nest":"@proof_nest","cell":tree_cell})
 nest.set_meta("depth_target",{"nest":"@proof_nest","cell":tree_cell})
 nest.position=v.feet(tree_cell)+Vector2(3,-24)
 var d:=D.new();v.add_child(d);d.view=v;d.space=v;d.active=true
 d.batch=D.Batch.new();d.add_child(d.batch)
 d.sync_resident_decors()
 var portal_key:String="@portal:"+id;var nest_key:String="@nest:@proof_nest"
 ck(d.resident_decor_ids.has(portal_key) and d.resident_decor_ids.has(nest_key),"real portal plus full-alpha nest use one existing native resident registry")
 if not d.resident_decor_ids.has(portal_key) or not d.resident_decor_ids.has(nest_key):g.free();quit(1);return
 var portal_row:Dictionary=d.resident_resource_rows[d.resident_decor_ids[portal_key]]
 var nest_row:Dictionary=d.resident_resource_rows[d.resident_decor_ids[nest_key]]
 ck(portal_row.node==null and nest_row.node==null and portal_row.batched and nest_row.batched and portal_row.vertices.size()==6 and nest_row.vertices.size()==6,"portal/nest own native batch records, not parallel MeshInstance/Canvas owners")
 ck(portal.get_meta("depth_target").portal==id and nest.get_meta("depth_target").nest=="@proof_nest" and portal_row.params.billboard_origin.x==p.x*32.0,"native pixels carry their real world ID and cell into picking")
 var portal_stamp:Array=portal_row.resource_row_key.duplicate(true);var nest_stamp:Array=nest_row.resource_row_key.duplicate(true)
 var portal_vertices:PackedVector3Array=portal_row.vertices.duplicate();var nest_vertices:PackedVector3Array=nest_row.vertices.duplicate()
 var builds:int=d.resident_resource_builds
 var reconciles:int=d.resident_decor_reconciles
 for i in range(8):
  w.set_meta("presentation_yaw",float(i)*TAU/8.0)
  w.set_meta("presentation_pitch",[0.74,0.35,0.12][i%3])
  portal.position=v.feet(p)+portal.get_meta("native_world_anchor")
  nest.position=v.feet(tree_cell)+nest.get_meta("native_world_anchor")
  d.sync_resident_decors()
  ck(portal_row.resource_row_key==portal_stamp and nest_row.resource_row_key==nest_stamp and portal_row.vertices==portal_vertices and nest_row.vertices==nest_vertices and d.resident_resource_builds==builds and d.resident_decor_reconciles==reconciles,"eight camera turns retain both physical GPU geometry receipts "+str(i))
 var prior_visible:bool=portal.visible
 portal.visible=false;d.sync_resident_decors()
 ck(not d.resident_resource_active.has(d.resident_decor_ids[portal_key]) and d.resident_resource_builds==builds,"camera-facing cave occlusion only changes native slot visibility")
 portal.visible=true;d.sync_resident_decors()
 ck(d.resident_resource_active.has(d.resident_decor_ids[portal_key]) and d.resident_resource_builds==builds,"camera-facing cave return reuses identical GPU triangles")
 portal.visible=prior_visible;d.sync_resident_decors()
 nest.modulate.a=0.72;v.native_decor_revision+=1;d.sync_resident_decors()
 ck(not d.resident_decor_ids.has(nest_key) and d.resident_decor_ids.has(portal_key),"translucent nest returns to original blend executor without disabling alpha")
 nest.modulate.a=1.0;v.native_decor_revision+=1;d.sync_resident_decors()
 ck(d.resident_decor_ids.has(nest_key) and d.resident_resource_rows[d.resident_decor_ids[nest_key]].vertices==nest_vertices,"opaque nest restores native owner from same texture")
 # Follow the exact owner metadata into the real formal context menu and
 # inspection dispatcher. No artificial cave travel or model mutation.
 var hit:Dictionary=portal_row.source.get_meta("depth_target",{})
 var opened:bool=g.player_world_decor_menu(Vector2(128,96),hit)
 ck(opened and g.trainer_menu_target=="@portal:"+id and g.trainer_menu_rows.size()==2,"native cave target enters existing right-click context menu with genuine world cell")
 if opened and g.trainer_input_ready():
  var inspect_index:int=-1
  for i in range(g.trainer_menu_rows.size()):
   if g.trainer_menu_rows[i].get("kind","")=="world_decor" and g.trainer_menu_rows[i].get("value","")=="inspect":inspect_index=i;break
  if inspect_index>=0:g.trainer_context_selected(inspect_index)
  ck(inspect_index>=0 and g.ecology_view.interaction_notice!="","context menu inspection reaches real cave information via existing dispatcher")
 else:ck(false,"context menu input authorization available for real scene")
 ck(w.snapshot()==before,"native world decoration never mutates simulation or save")
 print("WORLD_DECOR_NATIVE_PROOF ",JSON.stringify({"checks":checks,"failures":failures,"portal":id,"nests":1,"rotations":8,"builds":d.resident_resource_builds,"world_unchanged":w.snapshot()==before}))
 if made_portal:v.cave_entrances.erase(id);portal.queue_free()
 v.nest_views.erase("@proof_nest");nest.queue_free()
 g.free();quit(0 if failures.is_empty() else 1)
func tree_gpu_frame(g,as_native:bool,spots:Array)->Dictionary:
 var v=g.ecology_view;var d=g.native_orbit_depth;var w=v.world
 d.resident_tree_native_enabled=as_native
 # These tree identities use the same resident/dynamic ownership handoff as
 # real damage and occlusion. Dirty only tree inputs, not all other resources.
 for id in v.plants:
  if w.resources.has(id) and w.resources[id].kind=="tree":v.resource_gpu_dirty[id]=true
 d.sync(g.region_surface_nodes,g.trainer_ball_flight)
 v.update_resource_scope(true)
 d.sync(g.region_surface_nodes,g.trainer_ball_flight)
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 var tree_slots:=0;var tree_visible:=0;var duplicates:=0
 for id in d.resident_resource_ids:
  if not w.resources.has(id) or w.resources[id].kind!="tree":continue
  tree_slots+=1
  var sid:int=d.resident_resource_ids[id]
  tree_visible+=int(d.resident_resource_active.has(sid))
  duplicates+=int(d.proxies.has(sid))
 var hits:Array=[]
 for spot in spots:
  var hit:Dictionary=d.pick(spot)
  hits.append([hit.get("resource",""),hit.get("actor",""),hit.get("hit",false)])
 return {"images":[d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()],"hits":hits,"slots":tree_slots,"visible":tree_visible,"duplicate":duplicates,"buffers":d.batch.resident_buffer_writes}
func tree_native_gpu_proof()->void:
 if DisplayServer.get_name()=="headless":ck(false,"GPU presentation requires real renderer");quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 if not is_instance_valid(g.ecology_view):ck(false,"actual native scene initialized");g.free();quit(2);return
 var v=g.ecology_view;var w=v.world
 v.lazy_cpu_donors_enabled=false;v.resident_resource_stamp.clear();v.make_resources()
 g.orbit_capture(true)
 g.orbit_set_pose(0.24,0.74)
 for i in range(4):await process_frame
 g.sync_native_orbit_depth()
 var d=g.native_orbit_depth
 if not is_instance_valid(d):
  ck(false,"actual native GPU depth owner constructed")
  root.remove_child(g);g.free();quit(2);return
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var snapshot:Dictionary=w.snapshot()
 var pixels:=[0,0];var wrong:=[0,0];var max_difference:=[0.0,0.0]
 var tree_resident:=0;var tree_visible:=0;var duplicate:=0;var pick_wrong:=0
 var proof:Array=[]
 for pose in range(4):
  g.orbit_set_pose(0.24+float(pose)*TAU/4.0,[0.74,0.35,0.12,0.74][pose],true)
  v.update_resource_scope(true)
  var extent:Vector2=d.buffer.size
  var spots:Array=[]
  for y in [0.35,0.65]:
   for x in [0.35,0.65]:spots.append(Vector2(extent.x*x,extent.y*y))
  var reference:Dictionary=await tree_gpu_frame(g,false,spots)
  var candidate:Dictionary=await tree_gpu_frame(g,true,spots)
  tree_resident+=int(candidate.slots);tree_visible+=int(candidate.visible);duplicate+=int(candidate.duplicate)
  var bad:=[0,0];var samples:=[0,0]
  for channel in range(2):
   var old:Image=reference.images[channel];var new:Image=candidate.images[channel]
   ck(old.get_size()==new.get_size() and not old.is_empty(),"native/reference GPU target dimensions pose "+str(pose)+" pass "+str(channel))
   if old.get_size()!=new.get_size():continue
   for y in range(0,old.get_height(),4):
    for x in range(0,old.get_width(),4):
     var a:Color=old.get_pixel(x,y);var b:Color=new.get_pixel(x,y)
     var error:float=absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)+absf(a.a-b.a)
     max_difference[channel]=maxf(float(max_difference[channel]),error)
     samples[channel]+=1;bad[channel]+=int(error>0.08)
   pixels[channel]+=samples[channel];wrong[channel]+=bad[channel]
  for i in range(spots.size()):pick_wrong+=int(reference.hits[i]!=candidate.hits[i])
  proof.append({"pose":pose,"bad":bad,"samples":samples,"tree_slots":candidate.slots,"tree_visible":candidate.visible,"duplicates":candidate.duplicate,"picks_equal":reference.hits==candidate.hits})
  ck(int(candidate.slots)>0 and int(candidate.visible)>0 and int(candidate.duplicate)==0,"real tree resident rows with single owner pose "+str(pose))
 ck(tree_resident>0 and tree_visible>0 and duplicate==0,"tree native GPU ownership is active, never parallel with proxy")
 ck(pick_wrong==0,"native and original sprite geometry preserve real resource/actor picking")
 # Exercise two genuine changes on a screen-admitted real tree. Both states
 # must be rendered by the original dynamic executor, never by two layers.
 g.orbit_set_pose(0.24,0.74,true)
 v.update_resource_scope(true);d.sync(g.region_surface_nodes,g.trainer_ball_flight)
 var selected:String="";var pick_at:=Vector2(d.buffer.size)*0.5
 var on_screen_trees:=0
 for id in d.resident_resource_ids:
  if not w.resources.has(id) or w.resources[id].kind!="tree" or not d.resident_resource_ids.has(id):continue
  var row:Dictionary=d.resident_resource_rows.get(d.resident_resource_ids[id],{})
  if row.is_empty() or not row.get("resident_active",false):continue
  var projected:Vector3=d.pick_vertex(row.vertices[0],true,row)
  var next:Vector3=d.pick_vertex(row.vertices[2],true,row)
  var p:Vector2=d.transform_to_screen*(Vector2(projected.x+next.x,projected.y+next.y)*0.5)
  if Rect2(Vector2.ZERO,Vector2(d.buffer.size)).grow(-24).has_point(p):
   on_screen_trees+=1;selected=id;pick_at=p;break
 ck(selected!="","on-screen resident canopy selected for real hit and occlusion GPU transitions")
 var interaction:Array=[]
 if selected!="":
  var s:Sprite2D=v.plants[selected];var sid:int=s.get_instance_id()
  var canopy:ShaderMaterial=s.material as ShaderMaterial
  var hit_spots:Array=[pick_at,Vector2(d.buffer.size)*0.5]
  for state in ["fade","hit"]:
   v.admit_tree_dynamic(selected)
   if state=="fade":s.modulate.a=0.62
   else:
    s.modulate.a=1.0;v.resource_reactions[selected]=0.30
    if canopy!=null:canopy.set_shader_parameter("bend",0.028)
   v.resource_gpu_dirty[selected]=true
   var original:Dictionary=await tree_gpu_frame(g,false,hit_spots)
   var native:Dictionary=await tree_gpu_frame(g,true,hit_spots)
   var dynamic:Dictionary=d.proxies.get(sid,{})
   ck(not d.resident_resource_ids.has(selected) and not dynamic.is_empty() and not dynamic.get("batched",true) and (dynamic.get("transparent",false) if state=="fade" else int(dynamic.get("params",{}).get("effect_kind",0))==2),"real "+state+" uses one original dynamic tree GPU owner")
   ck(original.hits==native.hits,"real "+state+" keeps reference resource picking")
   var state_bad:=[0,0];var state_pixels:=[0,0]
   for channel in range(2):
    var a:Image=original.images[channel];var b:Image=native.images[channel]
    if a.get_size()!=b.get_size():state_bad[channel]+=1;continue
    for y in range(0,a.get_height(),4):
     for x in range(0,a.get_width(),4):
      var c:Color=a.get_pixel(x,y);var e:Color=b.get_pixel(x,y)
      state_pixels[channel]+=1
      if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:state_bad[channel]+=1
   var good:bool=float(state_bad[0])/maxi(1,state_pixels[0])<0.001 and float(state_bad[1])/maxi(1,state_pixels[1])<0.001
   ck(good,"real "+state+" main and shadow output equals existing dynamic presentation")
   interaction.append({"state":state,"bad":state_bad,"pixels":state_pixels,"picks_equal":original.hits==native.hits})
  s.modulate.a=1.0
  if canopy!=null:canopy.set_shader_parameter("bend",0.0)
  v.resource_reactions.erase(selected);v.resource_gpu_dirty[selected]=true
  d.resident_tree_native_enabled=true;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
  ck(d.resident_resource_ids.has(selected) and not d.proxies.has(sid),"tree returns to one static native owner after both effects settle")
 ck(w.snapshot()==snapshot,"GPU proof never mutates official ecological ledger")
 var ratio:=[float(wrong[0])/maxi(1,pixels[0]),float(wrong[1])/maxi(1,pixels[1])]
 ck(ratio[0]<0.001 and ratio[1]<0.001,"main and solar GPU samples match existing exact 0.1 percent image threshold")
 var summary:Dictionary={"checks":checks,"failures":failures,"bad":wrong,"pixels":pixels,"ratio":ratio,"max_error":max_difference,"tree_rows":tree_resident,"tree_visible":tree_visible,"duplicates":duplicate,"pick_errors":pick_wrong,"poses":proof,"interaction_tree":selected,"on_screen_trees":on_screen_trees,"interactions":interaction,"renderer":DisplayServer.get_name()}
 print("TREE_NATIVE_GPU_PROOF ",JSON.stringify(summary))
 if not failures.is_empty():
  var report:=FileAccess.open("res://qa_reports/tree_native_gpu_dec17_failure.json",FileAccess.WRITE)
  if report!=null:report.store_string(JSON.stringify(summary,"  "));report.close()
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func native_reentry_gpu_proof()->void:
 # Same formal-scene renderer and same native geometry in both passes.
 # The only A/B switch is duplicate Canvas configuration on scope reentry.
 if DisplayServer.get_name()=="headless":ck(false,"native resource parity requires exclusive real GPU");quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 # As in native_first_rotation_profile, the formal scene may have finished
 # creating its ecology view before publishing the optional GPU owner.
 # Use the original formal dispatcher, not a synthetic depth fixture.
 if is_instance_valid(g.ecology_view) and not is_instance_valid(g.native_orbit_depth):g.sync_native_orbit_depth()
 if not is_instance_valid(g.ecology_view) or not is_instance_valid(g.native_orbit_depth):
  ck(false,"real formal native renderer available");root.remove_child(g);g.free();quit(2);return
 g.set_process(false);g.set_physics_process(false)
 var old_time_scale:float=Engine.time_scale;Engine.time_scale=0.000001
 var v=g.ecology_view;var d=g.native_orbit_depth;var before:Dictionary=g.ecology.snapshot();var rows:Array=[]
 ck(v.full_region_render(),"original region static ownership, not camera-lazy donors")
 for i in range(3):
  var pitch:float=[0.74,0.12,0.35][i];var yaw:float=[0.21,0.39,0.57][i]
  ck(g.orbit_set_pose(yaw,pitch,false),"original formal camera pose is applied at "+str(i))
  g.sync_native_orbit_depth()
  for warm in range(3):
   await process_frame;await RenderingServer.frame_post_draw
  # Only existing actual GPU residents in the real spatial scope qualify.
  # No new resources, donors or fallback camera-lazy creation are allowed.
  var expected:int=0
  for id in v.resource_scope_candidates():
   if not d.resident_resource_ids.has(id) or v.resource_gpu_dirty.has(id) or not v.world.resources.has(id):continue
   var r:Dictionary=v.world.resources[id];var sprite:Sprite2D=v.plants[id]
   if v.native_resource_scope_managed(id,r,sprite,sprite.get_parent()):expected+=1
  ck(expected>0,"real unchanged native resident IDs intersect camera scope at pose "+str(i))
  var images:Array=[];var picks:Array=[];var passes:Array=[]
  for optimize in [false,true,false]:
   v.native_scope_reentry_reuse_enabled=optimize
   # Make existing eligible IDs appear to enter the scope again, then
   # execute the EXACT production projection including heightfield input.
   v.resource_local.clear();v.resource_scope_stamp.clear()
   var count:int=v.native_scope_reentry_reuses
   var builds:int=d.resident_resource_builds
   var dispatched:int=v.resource_visual_dispatches
   var unchanged:int=v.resource_unchanged_skips
   v.apply_orbit_pose(false)
   g.sync_native_orbit_depth()
   await process_frame;await RenderingServer.frame_post_draw
   await process_frame;await RenderingServer.frame_post_draw
   var main:Image=d.buffer.get_texture().get_image()
   var shadow:Image=d.solar.buffer.get_texture().get_image()
   images.append([main,shadow])
   var spots:Array=[];var size:Vector2=d.buffer.size
   for y in [0.25,0.5,0.75]:
    for x in [0.25,0.5,0.75]:
     var p:Dictionary=d.pick(Vector2(size.x*x,size.y*y))
     spots.append([p.get("resource",""),p.get("actor",""),p.get("portal",""),p.get("nest",""),p.get("hit",false)])
   picks.append(spots)
   passes.append({"reuse_enabled":optimize,"reuse_hits":v.native_scope_reentry_reuses-count,"old_path_unchanged_checks":v.resource_unchanged_skips-unchanged,"visual_dispatches":v.resource_visual_dispatches-dispatched,"resident_builds":d.resident_resource_builds-builds})
  var comparisons:Array=[]
  for pair in [[0,2],[0,1],[1,2]]:
   var wrong:=[0,0];var pixels:=[0,0]
   for channel in range(2):
    var a:Image=images[pair[0]][channel];var b:Image=images[pair[1]][channel]
    if a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():wrong[channel]+=1;continue
    for y in range(0,a.get_height(),4):
     for x in range(0,a.get_width(),4):
      var ca:Color=a.get_pixel(x,y);var cb:Color=b.get_pixel(x,y)
      pixels[channel]+=1
      if absf(ca.r-cb.r)+absf(ca.g-cb.g)+absf(ca.b-cb.b)+absf(ca.a-cb.a)>0.08:wrong[channel]+=1
   var ratios:=[float(wrong[0])/maxi(1,pixels[0]),float(wrong[1])/maxi(1,pixels[1])]
   ck(pixels[0]>0 and pixels[1]>0 and ratios[0]<0.001 and ratios[1]<0.001,"same-pose main/shadow exact 0.1 percent parity "+str(pair)+" at pose "+str(i))
   ck(picks[pair[0]]==picks[pair[1]],"same-pose resource/cave/actor picking equality "+str(pair)+" at pose "+str(i))
   comparisons.append({"pair":pair,"wrong":wrong,"pixels":pixels,"ratios":ratios})
  ck(int(passes[1].reuse_hits)==expected and int(passes[0].reuse_hits)==0 and int(passes[2].reuse_hits)==0,"candidate exercises every actual eligible unchanged native resident, old executor stays original at pose "+str(i))
  ck(int(passes[1].resident_builds)<=int(passes[0].resident_builds),"candidate does not add resident geometry at pose "+str(i))
  rows.append({"yaw":yaw,"pitch":pitch,"expected_native":expected,"comparisons":comparisons,"passes":passes})
 v.native_scope_reentry_reuse_enabled=true
 ck(g.ecology.snapshot()==before,"original ecology ledger unchanged by paired render proof")
 print("NATIVE_REENTRY_GPU_PROOF ",JSON.stringify({"checks":checks,"failures":failures,"poses":rows,"renderer":DisplayServer.get_name()}))
 Engine.time_scale=old_time_scale
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func native_first_rotation_profile()->void:
 if DisplayServer.get_name()=="headless":ck(false,"real native GPU renderer required for rotation profile");quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 if is_instance_valid(g.ecology_view) and not is_instance_valid(g.native_orbit_depth):g.sync_native_orbit_depth()
 if not is_instance_valid(g.ecology_view) or not is_instance_valid(g.native_orbit_depth):ck(false,"real renderer initialized");g.free();quit(2);return
 var v=g.ecology_view;var d=g.native_orbit_depth;var before:Dictionary=g.ecology.snapshot()
 g.set_process(false);g.set_physics_process(false)
 v.view_profile_enabled=true;d.profile_enabled=true
 var rows:Array=[]
 for i in range(5):
  var yaw:float=0.21+float(i)*0.09
  v.view_profile_max.clear();d.profile_rows.clear()
  var static_builds:int=d.resident_resource_builds
  var gpu_writes:int=d.batch.resident_buffer_writes
  var mesh_rebuilds:int=d.batch.physical_mesh_rebuilds
  var rotations:int=v.orbit_mesh.rebuild_count
  var section_reuses:int=v.camera_only_section_reuses
  var decor_reuses:int=v.pose_decor_reuses
  var scope_rebuilds:int=v.scope_cpu_rebuilds
  var scope_delta:int=v.scope_cpu_delta_visits
  var structure_visits:int=d.native_structure_visits
  var structure_builds:int=d.native_structure_builds
  var full_reconciles:int=d.resident_full_reconciles
  var owner_events:int=d.resident_scope_events
  var decor_reconciles:int=d.resident_decor_reconciles
  var native_decor_reuses:int=d.resident_decor_pose_reuses
  var native_reentry_reuses:int=v.native_scope_reentry_reuses
  var start:int=Time.get_ticks_usec()
  g.orbit_set_pose(yaw,[0.74,0.35,0.12][i%3],true)
  v.embedded_visual_tick(0.0)
  g.sync_native_orbit_depth()
  var submitted:float=float(Time.get_ticks_usec()-start)/1000.0
  await process_frame;await RenderingServer.frame_post_draw
  rows.append({"angle":yaw,"submit_ms":submitted,"frame_ms":float(Time.get_ticks_usec()-start)/1000.0,"view_stages_us":v.view_profile_max.duplicate(),"depth_stages_us":d.profile_rows.duplicate(),"resource_rebuilds":d.resident_resource_builds-static_builds,"instance_buffer_writes":d.batch.resident_buffer_writes-gpu_writes,"physical_mesh_rebuilds":d.batch.physical_mesh_rebuilds-mesh_rebuilds,"terrain_rebuilds":v.orbit_mesh.rebuild_count-rotations,"camera_section_reuses":v.camera_only_section_reuses-section_reuses,"decor_pose_reuses":v.pose_decor_reuses-decor_reuses,"scope_full_rebuilds":v.scope_cpu_rebuilds-scope_rebuilds,"scope_dirty_visits":v.scope_cpu_delta_visits-scope_delta,"local_donors":v.plants.size(),"idle_canopy_materials":v.idle_canopy_materials.size(),"structure_visits":d.native_structure_visits-structure_visits,"structure_builds":d.native_structure_builds-structure_builds,"resident_full_reconciles":d.resident_full_reconciles-full_reconciles,"native_decor":d.resident_decor_ids.size()})
  rows[-1]["owner_events"]=d.resident_scope_events-owner_events
  rows[-1]["native_decor_reconciles"]=d.resident_decor_reconciles-decor_reconciles
  rows[-1]["native_decor_pose_reuses"]=d.resident_decor_pose_reuses-native_decor_reuses
  rows[-1]["native_scope_reentry_reuses"]=v.native_scope_reentry_reuses-native_reentry_reuses
 ck(g.ecology.snapshot()==before,"five actual camera rotations never change native ecology")
 print("FIRST_ROTATION_NATIVE_PROFILE ",JSON.stringify({"checks":checks,"failures":failures,"rows":rows,"renderer":DisplayServer.get_name()}))
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func native_rotation_cpu_profile()->void:
 # Real native view CPU-only path. This explicitly cannot substitute for
 # driver shader-compile/GPU long-frame acceptance.
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 if not is_instance_valid(g.ecology_view):ck(false,"real CPU view initialized");g.free();quit(2);return
 var v=g.ecology_view;var before:Dictionary=g.ecology.snapshot()
 g.set_process(false);g.set_physics_process(false);v.view_profile_enabled=true
 var rows:Array=[]
 for i in range(8):
  v.view_profile_max.clear()
  var builds:int=v.orbit_mesh.rebuild_count
  var section_reuses:int=v.camera_only_section_reuses
  var decor_reuses:int=v.pose_decor_reuses
  var scope_full_rebuilds:int=v.scope_cpu_rebuilds
  var scope_dirty_visits:int=v.scope_cpu_delta_visits
  var now:int=Time.get_ticks_usec()
  g.orbit_set_pose(0.21+float(i)*0.095,[0.74,0.35,0.12][i%3],true)
  v.embedded_visual_tick(0.0)
  rows.append({"pose":i,"cpu_ms":float(Time.get_ticks_usec()-now)/1000.0,"stages_us":v.view_profile_max.duplicate(),"terrain_rebuilds":v.orbit_mesh.rebuild_count-builds,"camera_section_reuses":v.camera_only_section_reuses-section_reuses,"decor_pose_reuses":v.pose_decor_reuses-decor_reuses,"scope_full_rebuilds":v.scope_cpu_rebuilds-scope_full_rebuilds,"scope_dirty_visits":v.scope_cpu_delta_visits-scope_dirty_visits,"local_donors":v.plants.size(),"resident_skip_count":v.native_projection_skips,"scope_visits":v.scope_cpu_visits})
 ck(before==g.ecology.snapshot(),"actual camera-only CPU view never mutates ecological simulation")
 print("ROTATION_CPU_PROOF ",JSON.stringify({"checks":checks,"failures":failures,"rows":rows}))
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func decor_gpu_frame(g,allow_native:bool,spots:Array)->Dictionary:
 var d=g.native_orbit_depth
 d.resident_decor_native_enabled=allow_native
 d.sync(g.region_surface_nodes,g.trainer_ball_flight)
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 var hits:Array=[]
 for spot in spots:
  var hit:Dictionary=d.pick(spot)
  hits.append([hit.get("portal",""),hit.get("nest",""),hit.get("resource",""),hit.get("actor","")])
 return {"images":[d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()],"hits":hits,"resident_count":d.resident_decor_ids.size()}
func decor_gpu_ownership_proof()->void:
 if DisplayServer.get_name()=="headless":ck(false,"real GPU required");quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 if not is_instance_valid(g.ecology_view):ck(false,"real gameplay scene loaded");g.free();quit(2);return
 g.orbit_capture(true);g.orbit_set_pose(0.24,0.74)
 for i in range(4):await process_frame
 g.sync_native_orbit_depth()
 if not is_instance_valid(g.native_orbit_depth):ck(false,"real native GPU depth initialized");g.free();quit(2);return
 var v=g.ecology_view;var w=v.world;var d=g.native_orbit_depth
 var portal_id:String="";var portal:Sprite2D;var portal_cell:=Vector2i(-1,-1)
 for id in v.cave_entrances:
  var s:Sprite2D=v.cave_entrances[id]
  if not is_instance_valid(s) or not s.visible or s.texture==null:continue
  if not (D.Solar.immutable_texture(s.texture) or s.texture is AtlasTexture and D.Solar.immutable_texture(s.texture.atlas)):continue
  var at:Vector2i=s.get_meta("native_world_cell",Vector2i(-1,-1))
  if not w.inside(at):continue
  portal_id=str(id);portal=s;portal_cell=at;break
 ck(portal_id!="","real native-eligible open cave mouth available")
 if portal_id=="":root.remove_child(g);g.free();quit(1);return
 # Only the test camera moves. Do not move or teleport any native actor.
 g.orbit_capture(false);g.camera.global_position=v.feet(portal_cell);g.camera.force_update_scroll()
 var nest_id:String=""
 for id in v.nest_views:
  var n:Sprite2D=v.nest_views[id]
  if is_instance_valid(n) and n.modulate.a>=0.99 and n.has_meta("native_world_cell"):nest_id=str(id);break
 if nest_id=="":
  # Existing nest atlas on a real tree, isolated presentation fixture only.
  var n:=Sprite2D.new();n.texture=v.texture("grass_shelter");n.hframes=4;n.vframes=4;n.frame=0;n.scale=Vector2.ONE*0.65
  nest_id="@decor_gpu_fixture";v.actor_layer.add_child(n);v.nest_views[nest_id]=n
  n.set_meta("native_world_cell",portal_cell);n.set_meta("native_world_anchor",Vector2(32,-26))
  n.set_meta("native_world_target",{"nest":nest_id,"cell":portal_cell});n.set_meta("depth_target",{"nest":nest_id,"cell":portal_cell})
  n.position=v.feet(portal_cell)+Vector2(32,-26)
 g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
 var original_state:Dictionary=w.snapshot()
 var pixels:=[0,0];var wrong:=[0,0];var max_error:=[0.0,0.0];var pick_errors:=0;var rows:Array=[]
 var selected:Vector2=Vector2.INF;var selected_hit:Dictionary={}
 for pose in range(3):
  g.orbit_set_pose(0.24+float(pose)*TAU/4.0,[0.74,0.35,0.74][pose],true)
  g.camera.global_position=v.feet(portal_cell);g.camera.force_update_scroll()
  v.update_resource_scope(true)
  d.resident_decor_native_enabled=true;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
  var spotlist:Array=[];var area:Vector2=d.buffer.size
  for x in [0.35,0.5,0.65]:
   for y in [0.35,0.5,0.65]:spotlist.append(Vector2(area.x*x,area.y*y))
  for key in d.resident_decor_ids:
   if not str(key).begins_with("@portal:"):continue
   var row:Dictionary=d.resident_resource_rows[d.resident_decor_ids[key]]
   if not row.get("resident_active",false):continue
   var a:Vector3=d.pick_vertex(row.vertices[0],true,row)
   var b:Vector3=d.pick_vertex(row.vertices[2],true,row)
   var center:Vector2=d.transform_to_screen*(Vector2(a.x+b.x,a.y+b.y)*0.5)
   if Rect2(Vector2.ZERO,area).grow(-24).has_point(center):
    for dx in [-12.0,-6.0,0.0,6.0,12.0]:
     for dy in [-12.0,-6.0,0.0,6.0,12.0]:
      var point:Vector2=center+Vector2(dx,dy)
      if d.pick(point).get("portal","")==portal_id:
       selected=point;selected_hit=d.pick(point);break
     if selected!=Vector2.INF:break
   if selected!=Vector2.INF:break
  if selected!=Vector2.INF:spotlist.append(selected)
  var legacy:Dictionary=await decor_gpu_frame(g,false,spotlist)
  var native:Dictionary=await decor_gpu_frame(g,true,spotlist)
  var bad:=[0,0];var samples:=[0,0]
  for channel in range(2):
   var old:Image=legacy.images[channel];var new:Image=native.images[channel]
   ck(not old.is_empty() and old.get_size()==new.get_size(),"real native/reference cave and nest GPU image size pose "+str(pose)+" pass "+str(channel))
   if old.get_size()!=new.get_size():continue
   for y in range(0,old.get_height(),4):
    for x in range(0,old.get_width(),4):
     var a:Color=old.get_pixel(x,y);var b:Color=new.get_pixel(x,y)
     var error:float=absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)+absf(a.a-b.a)
     samples[channel]+=1;bad[channel]+=int(error>0.08);max_error[channel]=maxf(float(max_error[channel]),error)
   pixels[channel]+=samples[channel];wrong[channel]+=bad[channel]
  for i in range(spotlist.size()):pick_errors+=int(legacy.hits[i]!=native.hits[i])
  ck(native.resident_count>0,"real native portal and nest use existing batch pose "+str(pose))
  rows.append({"pose":pose,"bad":bad,"samples":samples,"reference_pick_equal":legacy.hits==native.hits,"resident":native.resident_count})
 ck(pick_errors==0,"same submitted triangles preserve picking between normal and native geometry")
 ck(float(wrong[0])/maxi(1,pixels[0])<0.001 and float(wrong[1])/maxi(1,pixels[1])<0.001,"real main and solar images obey existing 0.1% pixel threshold")
 # Inject an actual mouse-button event into the existing scene input route;
 # dispatching a helper directly would not validate event-to-popup routing.
 var inspected:=false;var entered:=false;var target_verified:=false
 if selected!=Vector2.INF and selected_hit.get("portal","")==portal_id:
  var event:=InputEventMouseButton.new();event.button_index=MOUSE_BUTTON_RIGHT;event.position=selected;event.global_position=selected;event.pressed=true
  Input.parse_input_event(event)
  await process_frame
  target_verified=g.trainer_menu_target=="@portal:"+portal_id and is_instance_valid(g.trainer_menu)
  ck(target_verified,"real mouse right-click reaches native cave context menu")
  if target_verified:
   var observe_index:=-1;var enter_index:=-1
   for i in range(g.trainer_menu_rows.size()):
    if g.trainer_menu_rows[i].kind=="world_decor" and g.trainer_menu_rows[i].value=="inspect":observe_index=i
    if g.trainer_menu_rows[i].kind=="world_decor" and g.trainer_menu_rows[i].value=="enter":enter_index=i
   if observe_index>=0:
    g.trainer_menu.id_pressed.emit(observe_index);await process_frame
    inspected=g.ecology_view.interaction_notice!=""
   if enter_index>=0:
    g.trainer_menu.id_pressed.emit(enter_index);await process_frame
    entered=g.player_nav_goal.x>=0 or not g.player_decor_pending.is_empty() or g.map_id!=g.ecology.region_id(portal_cell)
  ck(inspected,"real mouse menu observes authentic cave information")
  ck(entered,"real mouse menu accepts legal walking/entry action without teleport")
 else:
  ck(false,"selected screen position ray-picks actual opaque cave")
 ck(w.snapshot()==original_state,"GPU visual verification leaves actual ecological ledger unchanged")
 var summary:Dictionary={"checks":checks,"failures":failures,"bad":wrong,"pixels":pixels,"ratio":[float(wrong[0])/maxi(1,pixels[0]),float(wrong[1])/maxi(1,pixels[1])],"max_error":max_error,"pick_errors":pick_errors,"selected_portal":portal_id,"native_mouse_hit":selected_hit,"input_menu":target_verified,"inspect":inspected,"enter_or_route":entered,"poses":rows,"renderer":DisplayServer.get_name()}
 print("DECOR_NATIVE_GPU_PROOF ",JSON.stringify(summary))
 var out:=FileAccess.open("res://qa_reports/decor_native_gpu_dec17.json" if failures.is_empty() else "res://qa_reports/decor_native_gpu_dec17_failure.json",FileAccess.WRITE)
 if out!=null:out.store_string(JSON.stringify(summary,"  "));out.close()
 Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func native_portal_travel_proof()->void:
 # Exclusive real-process fixture: keep the original official scene,
 # avatar, collision/navigation executors and Caves.enter contract. Never
 # teleport, write the official save or claim success for a queued intent.
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=true
 root.add_child(g);await process_frame
 if not is_instance_valid(g.ecology_view) or not g.native_avatar.active():
  ck(false,"official native avatar loaded into isolated unsaved scene");g.free();quit(2);return
 var w=g.ecology;var actor:Dictionary=g.native_avatar.body(g)
 var source_world:int=w.get_instance_id();var source_cell:Vector2i=g.cell
 var chosen:String="";var chosen_cave:String="";var at:=Vector2i(-1,-1);var cave_map:int=-1;var route_size:int=-1
 var width:float=w.Caves.required_width(actor)
 for cave in w.caves.values():
  if cave.kind=="interior":continue
  for i in range(cave.portals.size()):
   var e:Dictionary=cave.portals[i]
   if not e.open or e.get("aquatic",false) or width>float(e.width):continue
   var dest:Vector2i=w.pos(e.surface)
   if not g.player_nav_candidate(dest):continue
   var path:Array[Vector2i]=g.player_nav_route(dest)
   if path.is_empty() and dest!=g.cell:continue
   if path.size()>40:continue
   if chosen=="" or path.size()<route_size:
    chosen=cave.id+":"+str(i);chosen_cave=cave.id;at=dest;route_size=path.size();cave_map=w.Caves.cave_map(cave.id)
 ck(chosen!="","real reachable, physically wide non-aquatic entrance exists without teleport")
 if chosen=="":root.remove_child(g);g.free();quit(1);return
 var selected:bool=g.player_world_decor_menu(Vector2(160,120),{"portal":chosen,"cell":at})
 var enter_index:int=-1
 if selected:
  for i in range(g.trainer_menu_rows.size()):
   if g.trainer_menu_rows[i].get("kind","")=="world_decor" and g.trainer_menu_rows[i].get("value","")=="enter":enter_index=i;break
 ck(selected and enter_index>=0,"real entrance identity reaches existing context dispatcher")
 if enter_index<0:root.remove_child(g);g.free();quit(1);return
 g.trainer_context_selected(enter_index)
 if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
 var started:bool=not g.player_decor_pending.is_empty() or g.map_id==cave_map or not g.orbit_grid_intent.is_empty()
 ck(started,"native movement or centering actually accepted, not a fabricated cave transition")
 var arrived:=false;var frames:=0
 if started:
  while frames<2400:
   await physics_frame;await process_frame
   frames+=1
   if g.map_id==cave_map:
    var moved:Dictionary=g.native_avatar.body(g)
    if moved.get("underground",{}).get("cave","")==chosen_cave:
     arrived=true;break
   if g.player_nav_goal.x<0 and g.player_decor_pending.is_empty() and g.orbit_grid_intent.is_empty() and not g.busy:break
 # A cave id can contain colons. Compare the exact original cave owner
 # with the resulting underground UID, not a parsed display-name prefix.
 if g.map_id==cave_map:
  var real_actor:Dictionary=g.native_avatar.body(g)
  arrived=real_actor.get("underground",{}).get("cave","")==chosen_cave and w.Caves.cave_map(chosen_cave)==cave_map
 ck(arrived,"physical walking, native centering and actual cave map/UID transition completed")
 var arrival_map:int=g.map_id;var same_world:bool=w.get_instance_id()==source_world
 var restored:=false;var left:=false;var same_uid:=false
 if arrived:
  g.ecology_clock_enabled=false;g.simulation_finish()
  if g.ecology.biology_pending():g.ecology.advance_biology()
  var uid:String=g.native_avatar.uid
  var state:Dictionary=JSON.parse_string(JSON.stringify(g.snapshot()))
  restored=g.apply_snapshot(state)
  var body:Dictionary=g.native_avatar.body(g)
  same_uid=restored and g.native_avatar.uid==uid and body.get("underground",{}).get("cave","")==chosen_cave and g.map_id==cave_map
  ck(same_uid,"actual burrow map and same avatar restored through canonical JSON envelope")
  if same_uid:
   left=g.mountain_portal() and g.is_ecology_map(g.map_id) and g.cell==at and not g.native_avatar.body(g).has("underground")
  ck(left,"original cave exit transaction returns to original surface portal without teleport fixture")
 var result:Dictionary={"checks":checks,"failures":failures,"source_cell":source_cell,"portal":chosen,"path_steps":route_size,"frames":frames,"arrived":arrived,"real_map":arrival_map,"target_map":cave_map,"same_ecology_instance":same_world,"restored":restored,"same_uid_after_restore":same_uid,"left":left,"autosave_enabled":g.autosave_enabled}
 print("NATIVE_PORTAL_WALK_PROOF ",JSON.stringify(result))
 var report:=FileAccess.open("res://qa_reports/native_portal_walk_dec17.json" if failures.is_empty() else "res://qa_reports/native_portal_walk_dec17_failure.json",FileAccess.WRITE)
 if report!=null:report.store_string(JSON.stringify(result,"  "));report.close()
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func native_nest_walk_proof()->void:
 # The actual saved/world-generated nest, not a synthetic sprite or forced
 # teleport. Reuse the exact player movement, native owner and menu action.
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=true
 root.add_child(g);await process_frame
 if not is_instance_valid(g.ecology_view) or not g.native_avatar.active():
  ck(false,"real native player scene loaded");root.remove_child(g);g.free();quit(2);return
 var w=g.ecology;var v=g.ecology_view
 var selected:String="";var selected_cell:=Vector2i(-1,-1);var chosen_steps:int=999999
 for id in v.nest_views:
  var donor:Sprite2D=v.nest_views[id]
  if not is_instance_valid(donor) or not donor.has_meta("native_world_cell"):continue
  var p:Vector2i=donor.get_meta("native_world_cell")
  if g.player_nest_source_at(p,str(id)).is_empty():continue
  var goal:Vector2i=g.player_nav_choose(p)
  if goal.x<0 or w.distance(goal,p)>1:continue
  var path:Array[Vector2i]=g.player_nav_route(goal)
  if goal!=g.cell and path.is_empty():continue
  if path.size()>80:continue
  if path.size()<chosen_steps:selected=str(id);selected_cell=p;chosen_steps=path.size()
 ck(selected!="","real occupied or constructed nest is visible and reachable without invented fixture")
 if selected=="":root.remove_child(g);g.free();quit(1);return
 var valid:bool=g.player_world_decor_menu(Vector2(160,120),{"nest":selected,"cell":selected_cell})
 var action_index:int=-1
 if valid:
  for i in range(g.trainer_menu_rows.size()):
   if g.trainer_menu_rows[i].get("kind","")=="world_decor" and g.trainer_menu_rows[i].get("value","")=="approach":action_index=i;break
 ck(valid and action_index>=0,"real nest identity is accepted by the original context menu")
 if action_index<0:root.remove_child(g);g.free();quit(1);return
 g.trainer_context_selected(action_index)
 if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
 var accepted:bool=not g.player_decor_pending.is_empty()
 ck(accepted,"native player movement executor actually accepted nest approach")
 var start_cell:Vector2i=g.cell;var last_cell:Vector2i=g.cell;var no_teleport:=true;var observed:=false;var frames:=0
 if accepted:
  while frames<1600:
   await physics_frame;await process_frame
   frames+=1
   no_teleport=no_teleport and w.distance(g.cell,last_cell)<=1
   last_cell=g.cell
   if g.player_decor_pending.is_empty() and g.player_nav_goal.x<0:
    observed=v.interaction_notice.contains("巢穴") and w.distance(g.cell,selected_cell)<=1 and not g.player_nest_source_at(selected_cell,selected).is_empty()
    break
 ck(no_teleport,"walking to real nest never teleports or bypasses physical movement")
 ck(observed,"actual nest reached, still belongs to same tree, and original inspect action finished")
 var result:Dictionary={"checks":checks,"failures":failures,"nest":selected,"start":start_cell,"target":selected_cell,"end":g.cell,"path_steps":chosen_steps,"frames":frames,"no_teleport":no_teleport,"observed":observed,"autosave_enabled":g.autosave_enabled}
 print("NATIVE_NEST_WALK_PROOF ",JSON.stringify(result))
 var output:=FileAccess.open("res://qa_reports/native_nest_walk_dec17.json" if failures.is_empty() else "res://qa_reports/native_nest_walk_dec17_failure.json",FileAccess.WRITE)
 if output!=null:output.store_string(JSON.stringify(result,"  "));output.close()
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func run():
 if "--native-reentry-gpu-proof" in OS.get_cmdline_user_args():await native_reentry_gpu_proof();return
 if "--resident-membership-proof" in OS.get_cmdline_user_args():await resident_membership_delta_proof();return
 if "--native-nest-walk-proof" in OS.get_cmdline_user_args():await native_nest_walk_proof();return
 if "--native-portal-walk-proof" in OS.get_cmdline_user_args():await native_portal_travel_proof();return
 if "--decor-native-gpu-proof" in OS.get_cmdline_user_args():await decor_gpu_ownership_proof();return
 if "--rotation-cpu-profile" in OS.get_cmdline_user_args():await native_rotation_cpu_profile();return
 if "--rotation-hotpath-proof" in OS.get_cmdline_user_args():await native_first_rotation_profile();return
 if "--world-decor-native-proof" in OS.get_cmdline_user_args():await world_decor_owner_proof();return
 if "--tree-native-owner-proof" in OS.get_cmdline_user_args():await tree_native_owner_proof();return
 if "--tree-native-gpu-proof" in OS.get_cmdline_user_args():await tree_native_gpu_proof();return
 if DisplayServer.get_name()=="headless":quit(2);return
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 var start:=Time.get_ticks_usec()
 root.add_child(g);await process_frame
 var initial_view=g.ecology_view
 ck(g.orbit_continuous and is_instance_valid(initial_view.orbit_mesh) and full(initial_view),"interactive first map already owns the complete native geometry before any explicit camera rotation")
 var first_mesh:int=initial_view.orbit_mesh.get_instance_id() if is_instance_valid(initial_view.orbit_mesh) else -1
 var first_writes:int=initial_view.terrain_cells_written
 var first_rebuilds:int=initial_view.orbit_mesh.rebuild_count if is_instance_valid(initial_view.orbit_mesh) else -1
 ck(initial_view.get_node("Terrain").get_used_cells().is_empty(),"first map never needs legacy ground cells")
 print("DIRECT_FIRST_LOAD_MS ",(Time.get_ticks_usec()-start)/1000.0)
 g.orbit_set_pose(0.0,0.74)
 for i in range(6):await process_frame
 var v=g.ecology_view;var old_view:int=v.get_instance_id();var old_mesh:int=v.orbit_mesh.get_instance_id()
 ck(old_mesh==first_mesh and v.terrain_cells_written==first_writes and v.orbit_mesh.rebuild_count==first_rebuilds,"first camera rotation reuses the initial native terrain without any new material or mesh generation")
 print("FULL_MAP_LOAD ",JSON.stringify(footprint(v))," elapsed_ms ",(Time.get_ticks_usec()-start)/1000.0)
 ck(full(v),"entire native terrain present before camera rotation")
 ck(v.orbit_mesh.native_records and v.orbit_mesh.get_children().all(func(n):return not n is CanvasItem),"native terrain contains no legacy 2D render donors")
 if "--disk-terrain-proof" in OS.get_cmdline_user_args():
  var m=v.orbit_mesh;var state:Dictionary=g.ecology.snapshot()
  print("DISK_BEFORE ",JSON.stringify({"reused":m.disk_reuses,"rebuilt":m.rebuild_count,"chunks":m.chunks.size(),"ground_reuse":v.terrain_cells_written}))
  if "--expect-disk" in OS.get_cmdline_user_args():
   ck(m.disk_reuses==m.chunks.size() and m.rebuild_count==0,"all terrain geometry loaded from previous process")
   var reference:=terrain_records(m)
   m.clear_chunks();m.sync(v)
   ck(reference==terrain_records(m),"disk geometry exactly matches fresh native arrays and textures")
  m.retain_region()
  ck(m.disk_region.get("chunks",{}).size()==m.chunks.size(),"all chunks persisted in one region store")
  ck(state==g.ecology.snapshot(),"disk reuse does not mutate world")
  print("DISK_AFTER ",JSON.stringify({"written":m.disk_writes,"write_ms":m.disk_write_usec/1000.0,"checks":checks,"failures":failures}))
  g.free();quit(0 if failures.is_empty() else 1);return
 verify_lazy(v,{},"entry")
 var lazy_before:=static_owners(v)
 for i in range(8):
  g.orbit_set_pose(float(i)*TAU/8.0,0.74,true)
  await process_frame
  verify_lazy(v,lazy_before,str(i))
  lazy_before=static_owners(v)
 populate_full(v)
 await process_frame
 var static_before:=static_owners(v);ck(static_before.size()==static_count(v),"all current-region static resource donors resident");print("RESOURCE_RESIDENCY ",static_before.size())
 var gpu_before:int=g.native_orbit_depth.get_instance_id();var gpu_slots:int=g.native_orbit_depth.batch.resident_slots
 ck(gpu_slots>1000,"full-region GPU instance ownership established")
 var before:=footprint(v);var state:Dictionary=g.ecology.snapshot();var stamp:=Time.get_ticks_usec()
 for i in range(60):
  g.orbit_set_pose(float(i)*TAU/60.0,[0.74,0.35,0.12][i%3],true)
  await process_frame
 var after:=footprint(v)
 ck(full(v) and before.rebuilds==after.rebuilds and before.writes==after.writes,"camera changes do not generate or discard static ground")
 ck(g.region_surface_nodes.is_empty() and g.region_surface_pending.is_empty() and g.region_surface_cache.is_empty() and g.region_terrain_thread==null,"no neighbor rendering or terrain worker")
 ck(state==g.ecology.snapshot(),"rotation leaves ecology untouched")
 ck(static_owners(v)==static_before,"all static donor identities survive rotation")
 ck(g.native_orbit_depth.get_instance_id()==gpu_before and g.native_orbit_depth.batch.resident_slots==gpu_slots,"GPU region instance ownership survives rotation")
 var bad:=0
 for id in static_before:
  if v.plants[id].get_parent().visible and not v.resource_admitted.has(id):bad+=1
 ck(bad==0,"no nonadmitted static donor remains visible")
 print("FULL_MAP_ROTATE ",JSON.stringify(after)," fps ",60.0/((Time.get_ticks_usec()-stamp)/1000000.0))
 # Soil index must match the old exact ordered query at every pose.
 for i in range(10):
  var area:=Rect2i(i*11,i*7,35+i,27+i)
  v.soil_section_index_enabled=false;var ref:Array=v.soil_keys(area)
  v.soil_section_index_enabled=true;ck(ref==v.soil_keys(area),"indexed soil exact "+str(i))
 var a0:Dictionary=g.native_avatar.body(g)
 var seam:=Vector2i(-1,-1)
 for y in range(8,g.ecology.map_height-8):
  var q:=Vector2i(g.ecology.SEAM_X,y)
  if g.ecology.walkable(q) and g.ecology.SpatialMotion.landing_clear(g.ecology,a0,q):seam=q;break
 ck(seam.x>=0,"lawful internal seam arrival")
 if seam.x<0:g.free();quit(1);return
 a0.cell=g.ecology.xy(seam);a0.erase("rt_position")
 g.ecology.motion_grid.clear();g.ecology.motion_index_cache={}
 g.native_avatar.sync_view(g);await process_frame
 ck(g.ecology_view.get_instance_id()==old_view and g.ecology_view.orbit_mesh.get_instance_id()==old_mesh and g.ecology_view.orbit_mesh.rebuild_count==before.rebuilds,"internal seam retains entire native region")
 var prior:String=g.region_active;var target:String=A.neighbor(prior,Vector2i.RIGHT)
 var old_ids:=mesh_ids(v)
 var old_heights:=W.Entities.Heightfield.grid(g.ecology)
 var old_signatures:Dictionary=v.orbit_mesh.chunk_signatures.duplicate()
 var next=S.create_at_epoch(target,S.clock(g.ecology))
 if next==null:ck(false,"neighbor ecological model");g.free();quit(1);return
 var avatar:Dictionary=g.native_avatar.body(g)
 var departure:=Vector2i(-1,-1)
 for y in range(8,g.ecology.map_height-8):
  var q:Vector2i=g.ecology.RegionalMigration.edge_cell(g.ecology,avatar,Vector2i.RIGHT,y)
  if not g.ecology.walkable(q) or not g.ecology.SpatialMotion.landing_clear(g.ecology,avatar,q):continue
  if g.ecology.RegionalMigration.arrival(next,avatar,Vector2i.RIGHT,float(q.y)/(g.ecology.map_height-1)).x<0:continue
  departure=q;break
 ck(departure.x>=0,"lawful avatar border and entry available")
 if departure.x<0:g.free();quit(1);return
 # In-memory fixture positions the actual native player at an admitted
 # boundary; the production transfer still checks quiet, owner and history.
 avatar.cell=g.ecology.xy(departure);avatar.erase("rt_position")
 g.ecology.motion_grid.clear();g.ecology.motion_index_cache={}
 g.native_avatar.sync_view(g)
 old_view=g.ecology_view.get_instance_id();old_mesh=g.ecology_view.orbit_mesh.get_instance_id()
 g.region_pending={"target":target,"model":next,"goal":S.clock(g.ecology),"d":6,"along":float(departure.y)/(g.ecology.map_height-1),"from":prior}
 var committed:bool=g.finish_region_travel()
 if not committed:print("TRAVEL_NOTICE ",g.ecology_view.interaction_notice)
 ck(committed and g.region_active==target,"actual validated region transition")
 if not committed:g.free();quit(1);return
 await process_frame
 ck(not is_instance_id_valid(old_view) and not is_instance_id_valid(old_mesh),"old surface and its draw owner freed")
 ck(g.region_dormant.has(prior) and not g.region_dormant.has(target),"old region becomes dormant data, new sole active owner")
 ck(not is_instance_id_valid(gpu_before) and g.native_orbit_depth.view==g.ecology_view,"old GPU owner freed and new region sole owner")
 ck(full(g.ecology_view),"entire new region terrain present")
 verify_lazy(g.ecology_view,{},"after travel")
 populate_full(g.ecology_view)
 ck(static_owners(g.ecology_view).size()==static_count(g.ecology_view),"all new region static resource donors resident")
 ck(static_before.values().all(func(id):return not is_instance_id_valid(id)),"old static donor nodes freed")
 ck(g.region_surface_nodes.is_empty() and g.region_surface_pending.is_empty(),"old region never rendered from new map")
 print("NEW_MAP ",JSON.stringify(footprint(g.ecology_view)))
 var envelope:Dictionary=g.snapshot()
 ck(S.validate_envelope(envelope.regional_world,envelope.ecology),"native regional envelope valid")
 if "--return-proof" in OS.get_cmdline_user_args():
  var back:=S.restore_native(prior,S.decode(g.region_dormant[prior]),g.region_known_ids())
  if back==null:ck(false,"return model restored");g.free();quit(1);return
  var H=W.Entities.Heightfield;var changed:=Vector2i(-1,-1)
  for y in range(15,back.map_height-15):
   for x in range(15,back.map_width-15):
    var q:=Vector2i(x,y)
    if H.height(back,q)<H.STEP or back.resource_at(q)!="" or back.water_cells.has(back.key(q)) or back.Caves.near_portal(back,q,2):continue
    if back.animals.values().any(func(a):return back.visible_body(a) and back.distance(back.pos(a.cell),q)<=1):continue
    H.erosion_work(back,q,H.EROSION_WORK)
    if H.commit_erosion(back)==1:changed=q;break
   if changed.x>=0:break
  ck(changed.x>=0,"actual erosion committed while surface is unloaded")
  if changed.x<0:g.free();quit(1);return
  g.region_dormant[prior]=S.encode(back.snapshot())
  avatar=g.native_avatar.body(g);departure=Vector2i(-1,-1)
  for y in range(8,g.ecology.map_height-8):
   var q:Vector2i=g.ecology.RegionalMigration.edge_cell(g.ecology,avatar,Vector2i.LEFT,y)
   if not g.ecology.walkable(q) or not g.ecology.SpatialMotion.landing_clear(g.ecology,avatar,q):continue
   if g.ecology.RegionalMigration.arrival(back,avatar,Vector2i.LEFT,float(q.y)/(g.ecology.map_height-1)).x<0:continue
   departure=q;break
  ck(departure.x>=0,"lawful return crossing")
  if departure.x<0:g.free();quit(1);return
  avatar.cell=g.ecology.xy(departure);avatar.erase("rt_position")
  g.ecology.motion_grid.clear();g.ecology.motion_index_cache={};g.native_avatar.sync_view(g)
  g.region_pending={"target":prior,"model":back,"goal":S.clock(g.ecology),"d":4,"along":float(departure.y)/(g.ecology.map_height-1),"from":target}
  stamp=Time.get_ticks_usec();committed=g.finish_region_travel()
  ck(committed and g.region_active==prior,"actual validated return transfer")
  if not committed:g.free();quit(1);return
  await process_frame
  v=g.ecology_view;var mesh=v.orbit_mesh;var restored_ids:=mesh_ids(v);var current_heights:=H.grid(g.ecology)
  var expected:=0;var wrong:=0
  for k in restored_ids:
   var sig:Array=mesh.chunk_signatures[k];var old:Array=old_signatures.get(k,[])
   var valid:bool=not old.is_empty() and old[2]==sig[2] and old[7]==sig[7] and M.height_neighborhood_equal(old_heights,current_heights,sig[2],Vector2i(g.ecology.map_width,g.ecology.map_height))
   if valid:expected+=1
   if valid!=(old_ids.get(k,[])==restored_ids[k]):wrong+=1
  ck(full(v) and expected>0 and expected<restored_ids.size() and wrong==0 and mesh.region_reuses==expected,"only changed terrain neighborhoods rebuild; unchanged native mesh resource IDs reused")
  ck(g.terrain_region_residency.size()<=mesh.REGION_IDLE_LIMIT,"inactive mesh resource residency bounded")
  print("REGION_RETURN_PROOF ",JSON.stringify({"changed":changed,"chunks":restored_ids.size(),"reused":mesh.region_reuses,"rebuilt":mesh.rebuild_count,"expected":expected,"wrong":wrong,"specs_reused":v.terrain_specs_reused,"specs_written":v.terrain_cells_written,"elapsed_ms":(Time.get_ticks_usec()-stamp)/1000.0,"ram":Performance.get_monitor(Performance.MEMORY_STATIC),"video":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}))
  var atlas:TileSet=v.get_node("Terrain").tile_set;var read:=T.ground_read(g.ecology,atlas.has_source(2));var spec_bad:=0
  for p in v.native_ground_specs:
   var q:=T.ground_spec(g.ecology,p,atlas.has_source(1),atlas.has_source(2),true,current_heights,{},read)
   if v.native_ground_specs[p]!=Vector4i(q[0],q[1],q[2],q[3]):spec_bad+=1
  ck(v.terrain_specs_reused>0 and spec_bad==0,"reused dry materials match independent full material recomputation")
  var records:=terrain_records(mesh);var state_before:Dictionary=g.ecology.snapshot()
  mesh.clear_chunks();mesh.sync(v)
  ck(records==terrain_records(mesh) and state_before==g.ecology.snapshot(),"reused native vertices, UVs, colors, textures and bounds exactly match a fresh build")
  envelope=g.snapshot();ck(S.validate_envelope(envelope.regional_world,envelope.ecology),"return envelope valid after actual erosion and transfer")
 print("FULL_REGION_RESULT ",checks," failed=",failures)
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)

