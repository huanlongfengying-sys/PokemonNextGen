extends Node2D
## Presentation-only bridge into Godot's native 3D depth buffer. Sources
## remain the original terrain batches, polygon faces and animated sprites.
## Neither the physics model nor the save gains a second owner.
const TerrainMesh=preload("res://runtime/ecology/ecology_orbit_mesh.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const ShaderSource=preload("res://runtime/ecology/ecology_orbit_depth.gdshader")
const Particles=preload("res://runtime/ecology/ecology_orbit_particles.gd")
const Solar=preload("res://runtime/ecology/ecology_orbit_solar.gd")
const Batch=preload("res://runtime/ecology/ecology_orbit_batch.gd")
const MASK:=TerrainMesh.NATIVE_DONOR_MASK
const DEFORM_PARAMS=["frame_uv","opaque_min","opaque_size","wave","amplitude","side_view","wing_flex","facing_sign","hit_flash","crawl_compress","crawl_arch","head_pitch","tera_strength","tera_color","tera_pattern"]
const CANOPY_PARAMS=["bend","branch","atlas_factor"]
var view:Node2D
var space:Node2D
var underground:=false
var buffer:SubViewport
var camera:Camera3D
var display:Sprite2D
var transparent_shader:Shader
var additive_shader:Shader
var proxies:Dictionary={}
var suppressed:Dictionary={}
var seen:Dictionary={}
var submission_frame:=0
var yaw:=0.0
var pitch:=0.8
var depth_y:=0.6
var transform_to_screen:=Transform2D.IDENTITY
var extent:=Vector2(960,640)
var focus_depth:=0.0
var active:=false
var white:Texture2D
var solar:Node
var pose_values:Array=[]
var pose_revision:=0
var pose_image:Image
var pose_packet:ImageTexture
var parameter_revision:=0
var shared_pose_enabled:=true
var batch_enabled:=true
var world_billboards_enabled:=true
var native_source_reuse_enabled:=true
var native_source_reuses:=0
var resource_row_reuse_enabled:=true
var resource_row_reuses:=0
var native_camera_enabled:=true
var native_camera_live:=false
var native_camera_zoom:=1.0
var native_camera_root:Node3D
func update_native_camera(focus:Vector2,size:Vector2i)->void:
	var zoom:=transform_to_screen.x.x
	var enabled:=native_camera_enabled and shared_pose_enabled and not underground and zoom>0.001 and absf(transform_to_screen.x.y)<0.00001 and absf(transform_to_screen.y.x)<0.00001 and absf(transform_to_screen.y.y-zoom)<0.00001
	native_camera_live=enabled
	native_camera_zoom=zoom if enabled else 1.0
	var next_size:=float(size.y)/native_camera_zoom
	if camera.size!=next_size:camera.size=next_size
	if not enabled:
		if camera.transform!=Transform3D.IDENTITY:camera.transform=Transform3D.IDENTITY
		if is_instance_valid(native_camera_root):native_camera_root.transform=Transform3D.IDENTITY
		return
	var c:=cos(yaw);var s:=sin(yaw)
	# World X / -Y / elevation, orthonormal camera axes. Only one root
	# transform changes when the physical elevation scale changes.
	var right:=Vector3(c,s,0.0)
	var up:=Vector3(-s*pitch,c*pitch,depth_y).normalized()
	var backward:=right.cross(up).normalized()
	var raw:Vector2=H.plane_unproject(view.world,focus)
	var center:=Vector3(raw.x,-raw.y,0.0)
	var transform:=Transform3D(Basis(right,up,backward),center+backward*16384.0)
	if camera.transform!=transform:camera.transform=transform
	var root_transform:=Transform3D(Basis(Vector3.RIGHT,Vector3(0,-1,0),Vector3(0,0,1.0/depth_y)),Vector3(-16,16,0))
	if native_camera_root.transform!=root_transform:native_camera_root.transform=root_transform

# Region-owned GPU instances for immutable, ordinary static donors.
# Existing local scopes drive an instance mask, not allocation/membership.
var region_static_instances_enabled:=true
var resident_tree_native_enabled:=true # Existing dynamic path is the exact GPU A/B reference.
var region_gpu_scope_enabled:=true
var resident_scope_mode:=false
var resident_scope_height:=-1
var resident_dirty_updates:=0
var native_structure_region_enabled:=true
var native_structure_groups:Dictionary={}
var native_structure_rows:Dictionary={}
var native_cutaway_roofs:Dictionary={}
var native_structure_stamp:Array=[]
var native_structure_builds:=0
var native_structure_visits:=0
func all_proxy_rows()->Array:
	return proxies.values()+native_structure_rows.values()
func native_structure_scope_active()->bool:
	return native_structure_region_enabled and physical_face_instances_enabled and native_camera_live and resident_auto_scope_active() and is_instance_valid(batch) and batch.merge_physical_enabled
func native_structure_owned(id:String)->bool:
	return native_structure_scope_active() and native_structure_groups.has(id)
func structure_eligible(r:Dictionary)->bool:
	var B=view.world.Entities.Buildings;var spec:Dictionary=B.TYPES.get(B.type_of(r),{})
	return r.kind=="structure" and not spec.is_empty() and float(spec.get("visual_alpha",1.0))>=0.99 and B.power_role(r)=="" and B.duration(B.type_of(r))==0 and not spec.get("requires_water",false) and not spec.has("lit_art") and not spec.get("night_light",false) and not spec.get("signal_lamp",false) and not spec.has("enabled_art") and not spec.has("axis_art") and not r.building.has("tower") and preload("res://runtime/ecology/ecology_building_orbit.gd").kind(r) in ["ground","wall","deck","access","roof"]
func drop_structure(id:String)->void:
	if not native_structure_groups.has(id):return
	var old:Dictionary=native_structure_groups[id]
	if is_instance_valid(old.group):
		old.group.remove_meta("region_structure")
		if old.group.has_meta("native_volume_submission"):old.group.remove_meta("native_volume_submission")
		if view.world.resources.has(id):old.group.get_parent().position=view.feet(view.world.pos(view.world.resources[id].cell))
	for sid in old.ids:
		if native_structure_rows.has(sid):release_proxy(native_structure_rows[sid]);native_structure_rows.erase(sid)
	native_structure_groups.erase(id)
	resident_owner_changed(id)
func sync_native_structures()->void:
	if not native_structure_scope_active():
		if not native_structure_groups.is_empty():
			for id in native_structure_groups.keys():drop_structure(id)
			resident_membership_revision+=1;view.resource_scope_stamp.clear();view.update_resource_scope(true)
		native_structure_stamp.clear();native_cutaway_roofs.clear()
		return
	var w=view.world
	var stamp:Array=[view.presentation_owner_id(),w.presentation_topology_revision,w.presentation_height_revision,w.player_obstacle]
	if stamp==native_structure_stamp:return
	var previous:Array=native_structure_stamp
	native_structure_stamp=stamp
	var B=w.Entities.Buildings;var wanted:Dictionary={};var scope_changed:=false
	var same_owner:bool=previous.size()==4 and previous[0]==stamp[0]
	if not same_owner and not previous.is_empty():
		# World restoration may reuse cell IDs, never carry its old GPU
		# structures into the new presentation owner merely because both
		# happen to lie outside the first camera envelope.
		for id in native_structure_groups.keys():drop_structure(id)
		native_cutaway_roofs.clear();resident_membership_revision+=1
	var delta:Variant=w.presentation_changes_since(int(previous[1])) if same_owner else null
	var heights:Variant=w.presentation_height_changes_since(int(previous[2])) if same_owner else null
	var candidates:Dictionary={}
	if delta is Dictionary and heights is Dictionary:
		for id in delta:
			var r:Dictionary=w.resources.get(id,{})
			var old:Dictionary=native_structure_groups.get(id,{})
			if r.get("kind","")!="structure" and old.is_empty() and not str(id).begins_with("structure:"):continue
			candidates[id]=true
			var p:Vector2i
			if not r.is_empty():p=w.pos(r.cell)
			elif not old.is_empty():p=old.key[0]
			else:
				var cell_parts:PackedStringArray=str(id).get_slice(":",1).split("_")
				if cell_parts.size()!=2:continue
				p=Vector2i(int(cell_parts[0]),int(cell_parts[1]))
			for neighbor in w.indexed_resource_ids("structure",p,1):candidates[neighbor]=true
		# The height journal is independent of topology. A changed support
		# influences only structures whose canonical 3x3 profile samples it.
		for p in heights:
			for dy in range(-1,2):
				for dx in range(-1,2):
					for id in w.resource_topology_cells.get(p+Vector2i(dx,dy),{}):
						if w.resources.get(id,{}).get("kind","")=="structure":candidates[id]=true
	else:
		for id in w.resource_kind_index.get("structure",[]):candidates[id]=true
		for id in native_structure_groups:candidates[id]=true
	# Player motion changes cutaway membership, not physical geometry.
	# Use the existing room scope and previous revealed roofs. A city-wide
	# wall/floor scan is never a consequence of one player step.
	if delta==null or previous[3]!=stamp[3] or not candidates.is_empty():
		candidates.merge(native_cutaway_roofs,true)
		var at:Vector2i=w.player_obstacle
		var under:bool=B.TYPES.get(B.type_of(B.layer_at(w,at,0)),{}).get("form","")=="roof"
		var rooms:Dictionary=B.rooms(w) if under else {}
		for id in view.roof_scope_candidates(at,under,rooms,"",""):
			if B.TYPES.get(B.type_of(w.resources.get(id,{})),{}).get("form","")=="roof":candidates[id]=true
	if candidates.is_empty():return
	native_structure_visits+=candidates.size()
	view.begin_refuge_render()
	for id in candidates:
		var r:Dictionary=w.resources.get(id,{})
		native_cutaway_roofs.erase(id)
		if r.is_empty() or not structure_eligible(r) or not view.render_region.has_point(w.pos(r.cell)):continue
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		if spec.get("form","")=="roof":
			if float(spec.get("roof_daylight",0.0))>0.02:continue
			if view.roof_cutaway(w.player_obstacle,w.pos(r.cell)):native_cutaway_roofs[id]=true;continue
		wanted[id]=true
		var p:Vector2i=w.pos(r.cell);var kind:String=B.type_of(r)
		# Only physical structure and appearance changes publish geometry.
		# The original canonical building volume is also the picking donor.
		var old:Dictionary=native_structure_groups.get(id,{})
		var key:Array=[p,kind,B.art(r,w.minute),r.building.hp,B.upper(r),r.building.get("open",false),r.building.get("roof_rise",[]).duplicate(),w.presentation_height_at(p,true)]
		if spec.get("form","")=="roof" or spec.get("access","")!="":key.append(B.topology_epoch(w))
		if not old.is_empty() and old.key==key and is_instance_valid(old.group) and not old.group.is_queued_for_deletion():continue
		var existed:bool=view.plants.has(id)
		view.make_resource_donor(r)
		if not view.plants.has(id):continue
		var s:Sprite2D=view.plants[id];var node:Node2D=s.get_parent()
		if existed:view.configure_building(r,s,node)
		var group:Node2D=node.get_node_or_null("BuildingVolume")
		if not is_instance_valid(group) or not group.get_meta("direct_faces",false):wanted.erase(id);continue
		var raw:=Vector2(p)*32.0;var h:=cell_support(p);var ids:Dictionary={}
		group.set_meta("region_structure",true);node.set_meta("depth_target",{"resource":id})
		var faces:Array=group.get_meta("face_rows",[])
		for i in range(faces.size()):
			var face:Dictionary=faces[i];var sid:String="%d:%d"%[group.get_instance_id(),i]
			if native_structure_rows.has(sid):proxies[sid]=native_structure_rows[sid];native_structure_rows.erase(sid)
			var tint:Color=Color(face.shade,face.shade,face.shade,1.0)*group.modulate
			submit_physical(group,face.points,face.uv,face.texture,face.normal,tint,raw,h,Vector2.ONE,sid)
			var row:Dictionary=proxies[sid]
			var chunk:=Vector2i(floori(float(p.x)/32.0),floori(float(p.y)/32.0))
			if row.get("structure_chunk",Vector2i(-1,-1))!=chunk:row.structure_chunk=chunk;batch.touch(row)
			# Transfer the existing row, not a copy. Persistent faces never
			# enter the frame lifetime/material/shadow scans again.
			native_structure_rows[sid]=row;proxies.erase(sid);seen.erase(sid)
			ids[sid]=true
		for sid in old.get("ids",{}):
			if not ids.has(sid) and native_structure_rows.has(sid):release_proxy(native_structure_rows[sid]);native_structure_rows.erase(sid)
		native_structure_groups[id]={"key":key,"group":group,"ids":ids};native_structure_builds+=1
		if old.is_empty():
			resident_owner_changed(id)
			scope_changed=true
		view.park_resource(id);view.resource_admitted.erase(id)
	for id in candidates:
		if not native_structure_groups.has(id):continue
		if wanted.has(id):continue
		var old:Dictionary=native_structure_groups[id]
		if is_instance_valid(old.group):old.group.remove_meta("region_structure")
		drop_structure(id);scope_changed=true
		if w.resources.has(id) and view.plants.has(id):
			var s:Sprite2D=view.plants[id];view.configure_building(w.resources[id],s,s.get_parent())
	view.end_refuge_render()
	if scope_changed:
		resident_membership_revision+=1;view.resource_scope_stamp.clear();view.update_resource_scope(true)
var resident_topology_delta_enabled:=true
var resident_topology_delta_visits:=0
var resident_full_reconciles:=0
func resident_auto_scope_active()->bool:
	return region_gpu_scope_enabled and region_static_instances_enabled and not underground and is_instance_valid(view) and view.has_method("full_region_render") and view.full_region_render() and batch_enabled and shared_pose_enabled and world_billboards_enabled
func native_scope_managed(id:String,r:Dictionary,s:Sprite2D,node:Node2D)->bool:
	if native_structure_owned(id):return true
	if not resident_auto_scope_active() or not resident_resource_ids.has(id):return false
	if view.resource_reactions.has(id):return false
	if view.resource_gpu_dirty.has(id):return resident_eligible(r,s,node)
	return true
# On-demand CPU picking consumes the same physical envelope as the GPU,
# never traversing the full region's inactive instance slots.
func resident_draw_rows()->Array:
	var out:Array=[]
	if not resident_auto_scope_active():out=resident_resource_active.values()
	else:
		var area:Rect2=view.camera_pixel_rect();var cast:Vector2=view.resource_shadow_axis()
		var local:Transform2D=view.global_transform.affine_inverse()
		for r in view.visible_resources():
			if not resident_resource_ids.has(r.id):continue
			var row:Dictionary=resident_resource_rows[resident_resource_ids[r.id]]
			if not row.get("resident_active",false) or not is_instance_valid(row.source):continue
			var p:Vector2i=view.world.pos(r.cell)
			if view.resource_in_scope(r,row.source,area,cast,local,view.feet(p)):out.append(row)
	# Cave mouths and opaque nests are just additional members of this same
	# resident registry. Picking uses their exact submitted triangles, never
	# a separate sprite hitbox or a second renderer.
	for id in resident_decor_ids:
		var sid:int=resident_decor_ids[id]
		if resident_resource_active.has(sid) and not out.has(resident_resource_active[sid]):out.append(resident_resource_active[sid])
	return out
var resident_resource_rows:Dictionary={}
var resident_resource_active:Dictionary={}
var resident_resource_ids:Dictionary={}
var resident_decor_ids:Dictionary={}
var resident_decor_stamp:Array=[]
var resident_decor_reconciles:=0
var resident_decor_pose_reuses:=0
var resident_decor_native_enabled:=true
var resident_membership_revision:=0
var resident_scope_dirty:Dictionary={}
var resident_scope_events:=0
func resident_owner_changed(id:String)->void:
	# The source of truth stays resident_resource_ids / native_structure_groups.
	# An individual GPU admission must not invalidate the whole CPU scope.
	if str(id).begins_with("@"):return
	resident_scope_dirty[id]=true;resident_scope_events+=1
	if is_instance_valid(view):view.resource_scope_stamp.clear()
var resident_resource_stamp:Array=[]
var resident_resource_builds:=0
func resident_eligible(r:Dictionary,s:Sprite2D,node:Node2D)->bool:
	if r.kind in ["leaf","structure"] or view.resource_reactions.has(r.id):return false
	if r.kind=="tree" and not resident_tree_native_enabled:return false
	# An undisturbed canopy shader is exactly its original atlas frame.
	# A real bend/occluding alpha/occupied refuge must return to the existing
	# dynamic billboard executor; never render a second version of the tree.
	if r.kind=="tree" and view.render_refuge_occupant(r.id)!="":return false
	var static_canopy:bool=r.kind=="tree" and s.material is ShaderMaterial and s.material.shader==view.Canopy and absf(float(s.material.get_shader_parameter("bend")))<0.000001
	if s.material!=null and not static_canopy:return false
	return view.resource_plain_root(r,node) and Solar.immutable_texture(s.texture) and s.texture_filter!=CanvasItem.TEXTURE_FILTER_LINEAR and s.self_modulate.a*s.modulate.a*node.modulate.a*view.actor_layer.modulate.a>=0.99
func resident_key(s:Sprite2D,node:Node2D,p:Vector2i)->Array:
	return [view.presentation_owner_id(),p,view.world.presentation_height_at(p),s.texture,s.region_enabled,s.region_rect,s.hframes,s.vframes,s.frame,s.centered,s.offset,s.flip_h,s.flip_v,s.transform,s.self_modulate,s.modulate,node.modulate,view.actor_layer.modulate,s.texture_filter,s.material,s.material.get_shader_parameter("atlas_factor") if s.material is ShaderMaterial else null]
func release_resident_resource(id:String)->void:
	if not resident_resource_ids.has(id):return
	var sid:int=resident_resource_ids[id]
	var row:Dictionary=resident_resource_rows[sid]
	if is_instance_valid(row.source):row.source.visibility_layer=int(row.donor_layer)
	batch.drop(row);resident_resource_rows.erase(sid);resident_resource_active.erase(sid);resident_resource_ids.erase(id);resident_membership_revision+=1
	resident_owner_changed(id)
func set_resident_active(row:Dictionary,on:bool)->void:
	batch.set_active(row,on)
	if on:resident_resource_active[row.batch_id]=row
	else:resident_resource_active.erase(row.batch_id)
func build_resident_resource(id:String,r:Dictionary,s:Sprite2D,node:Node2D,static_anchor:Vector2=Vector2.INF,target:Dictionary={})->Dictionary:
	var p:Vector2i=view.world.pos(r.cell);var key:=resident_key(s,node,p)
	var world_decor:bool=static_anchor!=Vector2.INF
	if world_decor:
		# For directly parented, immutable world sprites their Canvas x/y
		# change with camera yaw; the native geometry must not. Only local
		# axes and the stored physical offset belong to the GPU revision.
		key[13]=[s.transform.x,s.transform.y,static_anchor]
		key[16]=Color.WHITE
	var sid:=s.get_instance_id()
	var row:Dictionary=resident_resource_rows.get(sid,{})
	if not row.is_empty() and row.get("resource_row_key",[])==key:return row
	var f:=frame(s)
	if f.is_empty():return {}
	if row.is_empty():
		parameter_revision+=1
		var prior_layer:int=s.visibility_layer
		if suppressed.has(sid):prior_layer=int(suppressed[sid].layer);suppressed.erase(sid)
		if proxies.has(sid):release_proxy(proxies[sid]);proxies.erase(sid)
		row={"node":null,"material":null,"signature":null,"transparent":false,"source":s,"params":{},"shared_terrain":[],"batched":true,"batch_id":sid,"batch_order":parameter_revision,"world_billboard":true,"region_resident":true,"resident_active":false,"donor_layer":prior_layer}
		resident_resource_rows[sid]=row;resident_resource_ids[id]=sid;resident_membership_revision+=1
		resident_owner_changed(id)
		s.visibility_layer=MASK;node.set_meta("depth_target",target if world_decor else {"resource":id})
		batch.touch(row)
	row.resource_row_key=key
	var color:Color=s.self_modulate*s.modulate*(Color.WHITE if world_decor else node.modulate)*view.actor_layer.modulate
	style(row,f.tex,color,true,0.7,2,true)
	param(row,"world_billboard",true)
	var anchor:Vector2=static_anchor if world_decor else s.position
	param(row,"billboard_anchor",Vector3(anchor.x,anchor.y,16.0))
	param(row,"billboard_origin",Vector3(p.x*32.0,p.y*32.0,cell_support(p)))
	param(row,"billboard_foot",Vector2.ZERO);row.solar_cast=true
	var rect:Rect2=f.rect
	var points:Array=[rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
	var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray()
	for i in [0,1,2,0,2,3]:
		var q:=s.transform.basis_xform(points[i]);vertices.append(Vector3(q.x,q.y,-q.y));uv.append(f.uv[i]);colors.append(Color.WHITE)
	commit(row,vertices,uv,colors,[vertices,uv])
	param(row,"effect_kind",0)
	resident_resource_builds+=1
	return row
func sync_resident_decors()->void:
	# One index of immutable world-level donors, submitted into the existing
	# resident_resource_rows and NativeAtlasBatch. No alternate GPU system.
	var enabled:bool=resident_decor_native_enabled and region_static_instances_enabled and not underground and batch_enabled and shared_pose_enabled and world_billboards_enabled and is_instance_valid(batch) and is_instance_valid(view)
	var stamp:Array=[view.presentation_owner_id(),view.native_decor_revision,view.world.presentation_height_revision,view.cave_entrances.size(),view.nest_views.size(),enabled]
	if stamp==resident_decor_stamp:
		# A camera pose changes only native shader matrices and the visibility
		# of a real south-facing mouth. No frame/atlas/height/Canvas lookup,
		# no new resident key, no geometry or batch membership transaction.
		for sid in resident_decor_ids.values():
			var row:Dictionary=resident_resource_rows.get(sid,{})
			if not row.is_empty() and is_instance_valid(row.source):set_resident_active(row,row.source.visible and row.source.is_visible_in_tree())
		resident_decor_pose_reuses+=1
		return
	resident_decor_stamp=stamp;resident_decor_reconciles+=1
	var wanted:Dictionary={}
	if enabled:
		for kind in ["portal","nest"]:
			var sources:Dictionary=view.cave_entrances if kind=="portal" else view.nest_views
			for name in sources:
				var s:Sprite2D=sources[name]
				var id:String="@"+kind+":"+str(name)
				if not is_instance_valid(s) or not s.has_meta("native_world_cell") or not s.has_meta("native_world_anchor") or s.get_parent()!=view.actor_layer or s.texture==null or s.material!=null or s.texture_filter==CanvasItem.TEXTURE_FILTER_LINEAR or not (Solar.immutable_texture(s.texture) or s.texture is AtlasTexture and Solar.immutable_texture(s.texture.atlas)) or s.self_modulate.a*s.modulate.a*view.actor_layer.modulate.a<0.99:
					release_resident_resource(id);continue
				var p:Vector2i=s.get_meta("native_world_cell")
				var r:Dictionary={"id":id,"kind":kind,"cell":view.world.xy(p)}
				var target:Dictionary=s.get_meta("native_world_target",{})
				var row:=build_resident_resource(id,r,s,s,s.get_meta("native_world_anchor"),target)
				if row.is_empty():continue
				set_resident_active(row,s.visible and s.is_visible_in_tree())
				wanted[id]=s.get_instance_id()
	for id in resident_decor_ids:
		if not wanted.has(id):release_resident_resource(id)
	resident_decor_ids=wanted
func sync_resident_resources()->void:
	var enabled:bool=region_static_instances_enabled and view.full_region_render() and batch_enabled and shared_pose_enabled and world_billboards_enabled and is_instance_valid(batch)
	var auto_scope:=resident_auto_scope_active()
	if not enabled:
		for id in resident_resource_ids.keys():release_resident_resource(id)
		resident_decor_ids.clear();resident_decor_stamp.clear();resident_resource_stamp.clear();resident_scope_mode=false;return
	var stamp:Array=view.resource_membership_stamp()
	var height:int=view.world.presentation_height_revision
	var previous:Array=resident_resource_stamp
	var reconcile:bool=previous!=stamp or resident_scope_mode!=auto_scope or resident_scope_height!=height
	var delta:Variant=null
	if reconcile and resident_topology_delta_enabled and resident_scope_mode==auto_scope:
		delta=view.resource_topology_delta(previous,stamp)
		var changed:Variant=view.world.presentation_height_changes_since(resident_scope_height)
		if delta is Dictionary and changed is Dictionary:
			for p in changed:
				for id in view.world.resource_topology_cells.get(p,{}):
					if view.world.resources.get(id,{}).get("kind","") not in ["structure","tree","leaf","water"]:delta[id]=true
		else:delta=null
	resident_scope_height=height;resident_scope_mode=auto_scope
	var dirty:Array=[]
	if reconcile:
		resident_resource_stamp=stamp
		if delta is Dictionary:
			delta.merge(view.resource_gpu_dirty,true)
			dirty=delta.keys();resident_topology_delta_visits+=dirty.size()
		else:
			resident_full_reconciles+=1
			for id in resident_resource_ids.keys():
				if resident_decor_ids.has(id):continue
				if not view.plants.has(id) or not view.world.resources.has(id) or view.plants[id].get_instance_id()!=resident_resource_ids[id]:release_resident_resource(id)
			dirty=view.plants.keys()
	elif auto_scope:dirty=view.resource_gpu_dirty.keys()
	for id in dirty:
		if not view.plants.has(id) or not view.world.resources.has(id):
			release_resident_resource(id);continue
		var r:Dictionary=view.world.resources[id]
		var s:Sprite2D=view.plants[id];var node:Node2D=s.get_parent()
		if resident_resource_ids.has(id) and resident_resource_ids[id]!=s.get_instance_id():release_resident_resource(id)
		if not resident_eligible(r,s,node):
			release_resident_resource(id);continue
		if not auto_scope and resident_resource_ids.has(id):continue
		var row:=build_resident_resource(id,r,s,node)
		if auto_scope and not row.is_empty():set_resident_active(row,s.visible)
		resident_dirty_updates+=1
	view.resource_gpu_dirty.clear()

# Exact world-space donor inputs. The physical anchor never depends on
# camera pose. A texture/material/geometry/tint/height change re-enters
# the ordinary billboard executor, including animation shader parameters.
func resource_row_key(s:Sprite2D,node:Node2D,p:Vector2i)->Array:
	if not resource_row_reuse_enabled or not world_billboards_enabled or not batch_enabled or not shared_pose_enabled or not native_source_reuse_enabled or not is_instance_valid(batch) or not s.is_visible_in_tree() or not Solar.immutable_texture(s.texture):return []
	if node.get_parent()!=view.actor_layer:return []
	var m:Material=s.material
	var effect:Array=[]
	if m is ShaderMaterial:
		if m.shader==null or not m.shader.resource_path.ends_with("ecology_canopy.gdshader"):return []
		effect=[m.shader,m.get_shader_parameter("bend"),m.get_shader_parameter("branch"),m.get_shader_parameter("atlas_factor")]
	elif m!=null:return []
	return [view.presentation_owner_id(),p,view.world.presentation_height_at(p),s.texture,s.region_enabled,s.region_rect,s.hframes,s.vframes,s.frame,s.centered,s.offset,s.flip_h,s.flip_v,s.transform,s.self_modulate,s.modulate,node.modulate,view.actor_layer.modulate,s.texture_filter,m,effect]
func reuse_resource_row(s:Sprite2D,key:Array)->bool:
	if key.is_empty():return false
	var id:=s.get_instance_id()
	var row:Dictionary=proxies.get(id,{})
	if row.get("resource_row_key",[])!=key or not row.get("world_billboard",false) or row.get("transparent",false) or (not row.batched and not is_instance_valid(row.node)):return false
	seen[id]=true;suppress(s);row.solar_cast=true
	if not row.batched:
		if not row.node.visible:row.node.show()
		material_pose(row)
	resource_row_reuses+=1
	return true
var batch:Node
var terrain_materials:Dictionary={}
var retain_static_terrain:=true
var native_terrain_frustum_enabled:=true
var native_terrain_rows:Dictionary={}
var native_terrain_material_keys:Dictionary={}
var native_terrain_stamp:Array=[]
var native_terrain_transparent:Array=[]
var native_terrain_reconciles:=0
func clear_native_terrain()->void:
	for row in native_terrain_rows.values():release_proxy(row)
	native_terrain_rows.clear();native_terrain_stamp.clear();native_terrain_transparent.clear();native_terrain_material_keys.clear()
	if is_instance_valid(solar):solar.clear_static()
func reconcile_native_terrain(group:Node2D)->void:
	var stamp:Array=[group.get_instance_id(),group.rebuild_count,group.chunks.size()]
	if stamp==native_terrain_stamp:return
	native_terrain_stamp=stamp;native_terrain_reconciles+=1
	var wanted:Dictionary={};native_terrain_transparent=[]
	for nodes in group.chunks.values():
		for source in nodes:
			if not is_instance_valid(source) or source.is_queued_for_deletion():continue
			var alpha:float=source.material.get_shader_parameter("opacity")
			if alpha<0.99:native_terrain_transparent.append(source);continue
			var id:int=source.get_instance_id();wanted[id]=true
			if native_terrain_rows.has(id):continue
			terrain(source,Vector2i.ONE)
			if not proxies.has(id):continue
			var row:Dictionary=proxies[id]
			# Shared materials for the old path must not inherit the
			# resident shader's face-admission parameter.
			var key:Array=row.shared_terrain.duplicate();key.append("native_world_resident")
			if not terrain_materials.has(key):
				var m:ShaderMaterial=row.material.duplicate()
				terrain_materials[key]={"material":m,"params":row.params.duplicate()}
			row.shared_terrain=key;row.material=terrain_materials[key].material;row.params=terrain_materials[key].params
			row.node.material_override=row.material;param(row,"resident_native_terrain",true)
			row.node.custom_aabb=source.mesh.get_aabb().grow(48.0)
			row.node.show();row.solar_cast=true;row.outside_scope=false
			native_terrain_rows[id]=row;proxies.erase(id)
	for id in native_terrain_rows.keys():
		if not wanted.has(id):
			release_proxy(native_terrain_rows[id]);native_terrain_rows.erase(id)
	native_terrain_material_keys.clear()
	for row in native_terrain_rows.values():native_terrain_material_keys[row.shared_terrain]=true
	solar.reconcile_static(native_terrain_rows)
func native_terrain_pick_rows()->Array:
	var out:Array=[]
	for row in native_terrain_rows.values():
		var source:Node=row.source
		if not is_instance_valid(source):continue
		if source.has_meta("face_direction") and Vector2(source.get_meta("face_direction")).rotated(yaw).y<=0.0001:continue
		if terrain_visibility(source.get_meta("orbit_world_bounds")).x!=0:out.append(row)
	return out

var static_reentries:=0
var static_creations:=0
var terrain_scope:Dictionary={}
var terrain_scope_cache_enabled:=true
var terrain_scope_signature:Array=[]
var terrain_scope_evaluations:=0
var profile_enabled:=false
var profile_rows:Dictionary={}
func profile_stamp()->int:return Time.get_ticks_usec() if profile_enabled else 0
func profile_stage(key:String,start:int)->int:
	if not profile_enabled:return 0
	var now:=Time.get_ticks_usec();profile_rows[key]=now-start;return now
func prepare_terrain_scope()->void:
	var signature:Array=[yaw,pitch,transform_to_screen,extent]
	if is_instance_valid(solar):signature.append_array([solar.enabled,float(solar.state.get("strength",0.0))>0.001,solar.center,solar.right,solar.up,solar.span])
	if not terrain_scope_cache_enabled or signature!=terrain_scope_signature:
		terrain_scope.clear();terrain_scope_signature=signature

var terrain_screen_x:=Vector3.ZERO
var terrain_screen_y:=Vector3.ZERO
var terrain_screen_origin:=Vector2.ZERO
func terrain_scope_pose()->void:
	var c:=cos(yaw);var q:=sin(yaw)
	# An affine transform's extremum over a box is its center plus the
	# absolute row dot half-extents. Exactly the eight-corner envelope.
	terrain_screen_x=Vector3(transform_to_screen.x.x*c+transform_to_screen.y.x*q*pitch,-transform_to_screen.x.x*q+transform_to_screen.y.x*c*pitch,-transform_to_screen.y.x)
	terrain_screen_y=Vector3(transform_to_screen.x.y*c+transform_to_screen.y.y*q*pitch,-transform_to_screen.x.y*q+transform_to_screen.y.y*c*pitch,-transform_to_screen.y.y)
	terrain_screen_origin=transform_to_screen*Vector2(16,16)
# Read-only terrain references valid only during a synchronous submission.
var frame_height_base:=PackedByteArray()
var frame_height_edits:Dictionary={}
var submission_inverse:Variant=null
const POSE_KEYS=["basis","pitch","depth_y","canvas_x","canvas_y","canvas_origin","screen_half","focus_depth"]
func initialize(owner:Node2D,cave:bool=false)->void:
	view=owner
	underground=cave;space=owner.actor_layer if cave else owner
	if not cave and "native_depth_owner" in owner:owner.native_depth_owner=self
	if DisplayServer.get_name()=="headless":return
	if not underground:
		solar=Solar.new();solar.name="CelestialLighting";add_child(solar);solar.initialize()
		batch=Batch.new();batch.name="NativeAtlasBatch";add_child(batch)
	pose_image=Image.create(8,1,false,Image.FORMAT_RGBAF)
	pose_packet=ImageTexture.create_from_image(pose_image)
	buffer=SubViewport.new();buffer.name="NativeDepthBuffer";buffer.own_world_3d=true;buffer.transparent_bg=true
	buffer.render_target_update_mode=SubViewport.UPDATE_ALWAYS;buffer.msaa_3d=Viewport.MSAA_DISABLED;add_child(buffer)
	camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.near=0.1;camera.far=32768.0;buffer.add_child(camera);camera.cull_mask=1;camera.make_current()
	native_camera_root=Node3D.new();native_camera_root.name="PhysicalWorld";buffer.add_child(native_camera_root)
	transparent_shader=Shader.new();transparent_shader.code=ShaderSource.code.replace("depth_draw_opaque","depth_draw_never").replace("if (c.a<0.35) discard;","if (c.a<0.01) discard;").replace("ALBEDO=c.rgb;","ALBEDO=c.rgb; ALPHA=c.a;")
	additive_shader=Shader.new();additive_shader.code=transparent_shader.code.replace("depth_draw_never,","depth_draw_never, blend_add,")
	var im:=Image.create(1,1,false,Image.FORMAT_RGBA8);im.fill(Color.WHITE);white=ImageTexture.create_from_image(im)
	# Keep the composite beneath remaining HUD/effects but inside the
	# native Light2D z range (entrance daylight, torch, campfire, etc.).
	display=Sprite2D.new();display.name="DepthComposite";display.texture=buffer.get_texture();display.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;display.z_as_relative=false;display.z_index=-512;add_child(display)
	get_viewport().canvas_cull_mask &= ~MASK
	active=true
func _exit_tree()->void:
	for row in resident_resource_rows.values():
		if is_instance_valid(row.source):row.source.visibility_layer=int(row.donor_layer)
	for id in suppressed:
		var source:Variant=suppressed[id].source
		if is_instance_valid(source):source.visibility_layer=int(suppressed[id].layer)
	if active and is_instance_valid(get_viewport()):get_viewport().canvas_cull_mask |= MASK
	active=false
func suppress(source:Node)->void:
	if not source is CanvasItem:return
	var id:=source.get_instance_id()
	if not suppressed.has(id):suppressed[id]={"source":source,"layer":source.visibility_layer}
	suppressed[id].frame=submission_frame
	if source.visibility_layer!=MASK:source.visibility_layer=MASK
func local_transform()->Transform2D:
	return space.global_transform.affine_inverse() if submission_inverse==null else submission_inverse
func local_point(p:Vector2)->Vector2:return local_transform()*p
func depth_at(raw:Vector2,elevation:float)->float:return raw.rotated(yaw).y*depth_y+elevation*pitch
func set_pose()->void:
	yaw=H.view_yaw(view.world);pitch=H.view_pitch(view.world);depth_y=maxf(0.25,sqrt(maxf(0.0,1.0-pitch*pitch)))
	transform_to_screen=space.get_global_transform_with_canvas();extent=view.get_viewport_rect().size
	var size:=Vector2i(extent).max(Vector2i.ONE)
	if buffer.size!=size:buffer.size=size
	var screen_transform:=get_global_transform_with_canvas().affine_inverse()*Transform2D(0.0,extent*0.5)
	if display.transform!=screen_transform:display.transform=screen_transform
	var focus:=transform_to_screen.affine_inverse()*(extent*0.5)-Vector2(16,16)
	focus_depth=focus.y/pitch*depth_y
	update_native_camera(focus,size)
	var next_pose:Array=[Vector2(cos(yaw),sin(yaw)),pitch,depth_y,transform_to_screen.x,transform_to_screen.y,transform_to_screen.origin,extent*0.5,focus_depth]
	if resident_auto_scope_active():
		var area:Rect2=view.camera_pixel_rect()
		var scope:Rect2i=view.visual_region().grow(2).intersection(view.render_region)
		var cast:Vector2=view.resource_shadow_axis()
		next_pose.append_array([area,scope,cast])
	next_pose.append_array([native_camera_live,native_camera_zoom])
	if pose_values!=next_pose:
		pose_values=next_pose;pose_revision+=1
		pose_image.set_pixel(0,0,Color(next_pose[0].x,next_pose[0].y,pitch,depth_y))
		pose_image.set_pixel(1,0,Color(next_pose[3].x,next_pose[3].y,next_pose[4].x,next_pose[4].y))
		pose_image.set_pixel(2,0,Color(next_pose[5].x,next_pose[5].y,next_pose[6].x,next_pose[6].y))
		pose_image.set_pixel(3,0,Color(focus_depth,0,0,0))
		if resident_auto_scope_active():
			var a:Rect2=next_pose[8];var s:Rect2i=next_pose[9];var c:Vector2=next_pose[10]
			pose_image.set_pixel(4,0,Color(a.position.x,a.position.y,a.end.x,a.end.y))
			pose_image.set_pixel(5,0,Color(s.position.x*32.0,s.position.y*32.0,s.end.x*32.0,s.end.y*32.0))
			pose_image.set_pixel(6,0,Color(c.x,c.y,H.MAX_DISPLAY_HEIGHT,0.0))
		pose_image.set_pixel(7,0,Color(1.0 if native_camera_live else 0.0,native_camera_zoom,0.0,0.0))
		pose_packet.update(pose_image)
	if is_instance_valid(solar):solar.pose(view.world,H.plane_unproject(view.world,focus),extent,transform_to_screen.x.length(),pitch)
	terrain_scope_pose()
func param(row:Dictionary,key:String,value:Variant)->void:
	var cached:Dictionary=row.params
	if cached.has(key) and cached[key]==value:return
	cached[key]=value
	if row.batched:
		parameter_revision+=1;row.batch_revision=parameter_revision
		batch.touch(row)
		return
	row.material.set_shader_parameter(key,value)
	if key in Solar.PARAMS:
		parameter_revision+=1;cached["_shadow_revision"]=parameter_revision
		if not cached.has("_shadow_dirty"):cached["_shadow_dirty"]={}
		cached._shadow_dirty[key]=true
func material_pose(row:Dictionary)->void:
	if row.batched:return
	# A shared texture already contains the current camera pose. No
	# per-material parameter traversal on an ordinary camera turn.
	if shared_pose_enabled and row.params.get("use_pose_packet",false) and row.params.get("pose_packet")==pose_packet:return
	if row.pose_revision==pose_revision and row.params.get("use_pose_packet",false)==shared_pose_enabled:return
	param(row,"use_pose_packet",shared_pose_enabled)
	if shared_pose_enabled:param(row,"pose_packet",pose_packet)
	else:
		for i in range(POSE_KEYS.size()):param(row,POSE_KEYS[i],pose_values[i])
	row.pose_revision=pose_revision
func release_proxy(row:Dictionary)->void:
	if row.batched and is_instance_valid(batch):batch.drop(row)
	if is_instance_valid(row.node):
		row.node.hide();row.node.queue_free()
func proxy_visible(row:Dictionary)->bool:
	if row.get("physical_face",false):
		var normal:Vector3=row.params.face_normal
		if row.has("structure_chunk"):return is_instance_valid(row.source) and (normal==Vector3.ZERO or Vector2(normal.x,normal.y).rotated(yaw).y*pitch>0.0001)
		return is_instance_valid(row.source) and (row.source.is_visible_in_tree() if row.get("direct_volume",false) else row.source.get_parent().is_visible_in_tree()) and (normal==Vector3.ZERO or Vector2(normal.x,normal.y).rotated(yaw).y*pitch>0.0001)
	if row.get("region_resident",false):return row.get("resident_active",false)
	return row.batched or (is_instance_valid(row.node) and row.node.visible)
func acquire(source:Node,transparent:bool,visible:bool=true,shared:Array=[],direct:bool=false,record_id:Variant=null)->Dictionary:
	var id:Variant=source.get_instance_id() if record_id==null else record_id;seen[id]=true
	if proxies.has(id) and proxies[id].batched!=direct:
		release_proxy(proxies[id]);proxies.erase(id)
	# Exactly one GPU representation. Atlas instances need a pick record,
	# not an individual MeshInstance3D, ArrayMesh or ShaderMaterial.
	if direct:
		if not proxies.has(id):
			parameter_revision+=1
			proxies[id]={"node":null,"material":null,"signature":null,"transparent":false,"source":source,"params":{},"shared_terrain":[],"batched":true,"batch_id":id,"batch_order":parameter_revision}
			batch.touch(proxies[id])
		if record_id==null:suppress(source)
		return proxies[id]
	var additive:bool=source.material is CanvasItemMaterial and source.material.blend_mode==CanvasItemMaterial.BLEND_MODE_ADD
	var shader:Shader=additive_shader if additive else transparent_shader if transparent else ShaderSource
	if not proxies.has(id):
		var instance:GeometryInstance3D
		if source is CPUParticles2D:instance=Particles.make(buffer)
		else:
			instance=MeshInstance3D.new();instance.custom_aabb=AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000));instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;buffer.add_child(instance)
		instance.name="Depth_%d"%id;instance.sorting_use_aabb_center=false
		var m:ShaderMaterial;var params:Dictionary={}
		if not shared.is_empty() and terrain_materials.has(shared):
			m=terrain_materials[shared].material;params=terrain_materials[shared].params
		else:
			m=ShaderMaterial.new();m.shader=shader
			if not shared.is_empty():terrain_materials[shared]={"material":m,"params":params}
		instance.material_override=m
		proxies[id]={"node":instance,"material":m,"signature":null,"transparent":transparent,"source":source,"params":params,"pose_revision":-1,"shared_terrain":shared,"batched":false}
	var row:Dictionary=proxies[id]
	if row.material.shader!=shader:
		row.material.shader=shader;row.params.clear();row.pose_revision=-1
	row.transparent=transparent or additive
	if row.node.visible!=visible:row.node.visible=visible
	material_pose(row);suppress(source)
	return row
func commit(row:Dictionary,vertices:PackedVector3Array,uv:PackedVector2Array,colors:PackedColorArray,signature:Variant)->void:
	if row.batched:
		if row.signature!=signature:
			parameter_revision+=1;row.batch_revision=parameter_revision
			batch.touch(row)
		row.signature=signature;row.vertices=vertices;row.uv=uv
		return
	if row.transparent and not vertices.is_empty():
		var center:=Vector3.ZERO
		for p in vertices:center+=p
		center/=float(vertices.size());row.node.position=Vector3(0,0,pick_vertex(center,row.projected,row).z-focus_depth+row.bias-16384.0)
	if row.signature==signature:return
	parameter_revision+=1;row.geometry_revision=parameter_revision
	# Reuse the native vertex buffer for small moving/rotating geometry.
	# UV or color changes still rebuild the full mesh; picking uses the same
	# authoritative CPU vertices. No extra geometry owner or visual LOD.
	var dynamic:=vertices.size()<=64
	var reused:=false
	if dynamic and row.get("dynamic_vertex",false) and row.vertices.size()==vertices.size() and row.uv==uv and row.colors==colors:
		var mesh:ArrayMesh=row.node.mesh
		if mesh!=null:
			var bytes:=vertices.to_byte_array()
			var stride:=RenderingServer.mesh_surface_get_format_vertex_stride(mesh.surface_get_format(0),vertices.size())
			if bytes.size()==stride*vertices.size():
				if row.vertices!=vertices:mesh.surface_update_vertex_region(0,0,bytes)
				reused=true
	if not reused:
		var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_COLOR]=colors
		var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE if dynamic else 0);row.node.mesh=mesh
	row.signature=signature;row.dynamic_vertex=dynamic
	if dynamic:row.colors=colors
	row.vertices=vertices;row.uv=uv
func style(row:Dictionary,tex:Texture2D,color:Color,projected:bool,bias:float,kind:int=0,local_billboard:bool=false)->void:
	param(row,"source_tex",tex);param(row,"tint",color);param(row,"projected",projected);param(row,"depth_bias",bias)
	param(row,"billboard_local",local_billboard)
	param(row,"surface_kind",kind);row.solar_cast=false
	row.texture=tex;row.tint=color;row.projected=projected;row.bias=bias
func terrain_visibility(bounds:AABB)->Vector2i:
	if terrain_scope.has(bounds):return terrain_scope[bounds]
	terrain_scope_evaluations+=1
	var mid:=bounds.get_center();var radius:=bounds.size*0.5
	var center:=terrain_screen_origin+Vector2(terrain_screen_x.dot(mid),terrain_screen_y.dot(mid))
	var half:=Vector2(terrain_screen_x.abs().dot(radius),terrain_screen_y.abs().dot(radius))
	# Tiny conservative margin covers single-precision dot rounding.
	var camera_hit:=Rect2(center-half,half*2.0).grow(2.01).intersects(Rect2(Vector2.ZERO,extent))
	var light_hit:=false
	if is_instance_valid(solar) and solar.enabled and float(solar.state.get("strength",0.0))>0.001:
		var delta:Vector3=mid-solar.center
		var c:=Vector2(delta.dot(solar.right),delta.dot(solar.up))
		var h:=Vector2(solar.right.abs().dot(radius),solar.up.abs().dot(radius))
		var limit:Vector2=Vector2.ONE*solar.span*0.5
		light_hit=Rect2(c-h,h*2.0).grow(8.01).intersects(Rect2(-limit,limit*2.0))
	var out:=Vector2i(int(camera_hit),int(light_hit));terrain_scope[bounds]=out;return out
func terrain(source:Node,known_scope:Variant=null)->void:
	var visible:bool=source.is_visible_in_tree()
	if source is TerrainMesh.NativeTerrainRecord and source.has_meta("face_direction"):
		visible=visible and Vector2(source.get_meta("face_direction")).rotated(yaw).y>0.0001
	if (not visible and (not is_instance_valid(solar) or not source.has_meta("face_direction") or not source.get_parent().is_visible_in_tree())) or source.mesh==null or source.texture==null:return
	var key:int=source.mesh.get_instance_id();var id:=source.get_instance_id()
	var static_mesh:bool=source.get_meta("orbit_mesh_revision",0)==key
	var in_light:=true
	if static_mesh and source.has_meta("orbit_world_bounds"):
		var scope:Vector2i=known_scope if known_scope is Vector2i else terrain_visibility(source.get_meta("orbit_world_bounds"))
		visible=visible and scope.x!=0;in_light=scope.y!=0
		if not visible and not in_light:
			# Keep a native opaque chunk proxy until its actual source
			# chunk unloads or changes. Hidden means no draw, no shadow,
			# no picking. Rotation alone cannot destroy its GPU owner.
			if retain_static_terrain and proxies.has(id):
				var cached:Dictionary=proxies[id]
				if cached.signature==key and not cached.transparent and not source.is_queued_for_deletion():
					seen[id]=true;cached.node.hide();cached.solar_cast=false;cached.static_resident=true;cached.outside_scope=true
			return
	if static_mesh and proxies.has(id) and proxies[id].signature==key:
		var old:Dictionary=proxies[id];seen[id]=true
		if old.get("outside_scope",false):static_reentries+=1
		old.outside_scope=false
		old.static_resident=retain_static_terrain and not old.transparent
		if old.node.visible!=visible:old.node.visible=visible
		old.solar_cast=not old.transparent and in_light
		if old.get("native_camera_terrain",false)!= (native_camera_live and not old.transparent and not underground):
			old.native_camera_terrain=native_camera_live and not old.transparent and not underground
			old.node.reparent(native_camera_root if old.native_camera_terrain else buffer,false)
			old.node.custom_aabb=source.mesh.get_aabb().grow(2.0) if old.native_camera_terrain else AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000))
		material_pose(old);return
	var material:ShaderMaterial=source.material
	var alpha:float=material.get_shader_parameter("opacity")
	var normal:Vector2=source.get_meta("face_direction",Vector2.ZERO)
	var bias:=float(posmod(source.z_index+300,20))*0.035
	var shared:Array=[]
	if static_mesh and alpha>=0.99:shared=[source.texture.get_instance_id(),alpha,normal,bias,material.get_shader_parameter("animation_step"),material.get_shader_parameter("animation_frames"),material.get_shader_parameter("animation_duration")]
	var row:=acquire(source,alpha<0.99,visible,shared);style(row,source.texture,Color(1,1,1,alpha),false,bias,1)
	if static_mesh and row.signature!=key:static_creations+=1
	row.static_resident=retain_static_terrain and static_mesh and alpha>=0.99
	row.outside_scope=false
	param(row,"face_normal",Vector3(normal.x,normal.y,0.0));row.solar_cast=alpha>=0.99 and in_light
	for name in ["animation_step","animation_frames","animation_duration"]:param(row,name,material.get_shader_parameter(name))
	if row.signature==key:return
	var arrays:Array=source.get_meta("orbit_mesh_arrays",[]) if source.get_meta("orbit_mesh_revision",0)==key else []
	if arrays.is_empty():arrays=source.mesh.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array and static_mesh:
		param(row,"encoded_terrain_height",true)
		row.node.mesh=source.mesh;row.signature=key;row.dynamic_vertex=false
		if native_camera_live and not row.transparent and not underground:
			row.node.reparent(native_camera_root,false)
			row.node.custom_aabb=source.mesh.get_aabb().grow(2.0)
			row["native_camera_terrain"]=true
		row.vertices=arrays[Mesh.ARRAY_VERTEX];row.uv=arrays[Mesh.ARRAY_TEX_UV]
		if row.transparent:
			var center:=Vector3.ZERO
			for p in row.vertices:center+=p
			center/=float(maxi(1,row.vertices.size()));row.node.position=Vector3(0,0,pick_vertex(center,false).z-focus_depth+row.bias-16384.0)
		return
	param(row,"encoded_terrain_height",false)
	var vertices:=PackedVector3Array();var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	for i in range(arrays[Mesh.ARRAY_VERTEX].size()):
		var p:Vector2=arrays[Mesh.ARRAY_VERTEX][i];vertices.append(Vector3(p.x,p.y,colors[i].a*H.MAX_DISPLAY_HEIGHT));var color:=colors[i];color.a=1.0;colors[i]=color
	commit(row,vertices,arrays[Mesh.ARRAY_TEX_UV],colors,key)
func terrain_group(group:Node2D)->void:
	if not is_instance_valid(group):return
	if group is TerrainMesh and group.native_records and native_terrain_frustum_enabled and native_camera_live and view.full_region_render():
		reconcile_native_terrain(group)
		for child in native_terrain_transparent:
			if is_instance_valid(child) and not child.is_queued_for_deletion():terrain(child)
		return
	if not underground and group==view.orbit_mesh and not native_terrain_rows.is_empty():clear_native_terrain()
	# Test one physical bound per resident chunk, not one per material
	# and cliff mesh. Meshes outside both view and light never submit.
	if group is TerrainMesh and retain_static_terrain and not group.chunks.is_empty():
		for nodes in group.chunks.values():
			if nodes.is_empty():continue
			var first:Node=nodes[0]
			if not is_instance_valid(first):continue
			var bounds:Variant=first.get_meta("orbit_world_bounds",null)
			var scope:Variant=terrain_visibility(bounds) if bounds is AABB else null
			if scope==Vector2i.ZERO:continue
			for child in nodes:
				if is_instance_valid(child) and not child.is_queued_for_deletion():terrain(child,scope)
		return
	for child in group.get_children():
		if (child is MeshInstance2D or child is TerrainMesh.NativeTerrainRecord) and not child.is_queued_for_deletion():terrain(child)
var physical_face_reuse_enabled:=true
var physical_face_instances_enabled:=true
var physical_volume_reuse_enabled:=true
var retain_physical_scope_enabled:=true
var physical_volume_reuses:=0
var physical_volume_faces_reused:=0
func submit_volume(group:Node2D,raw:Vector2,h:float,scale:Vector2=Vector2.ONE)->void:
	# The volume owner replaces all face children on a geometry change.
	# Renew the complete previous submission as a set instead of visiting
	# its individual opaque instance faces on every camera turn.
	var physical:bool=physical_face_instances_enabled and batch_enabled and shared_pose_enabled and is_instance_valid(batch) and is_instance_valid(solar) and group.get_meta("native_faces",false) and group.modulate.a>=0.99
	var direct:bool=physical and group.get_meta("direct_faces",false)
	var eligible:bool=physical_volume_reuse_enabled and physical and group.has_meta("geometry_generation")
	var key:Array=[get_instance_id(),group.get_meta("geometry_generation",0),group.get_meta("face_rows",[]).size() if direct else group.get_child_count(),raw,h,scale,group.modulate,direct]
	var prior:Dictionary=group.get_meta("native_volume_submission",{})
	if eligible and prior.get("key",[])==key and prior.get("frame",-2)==submission_frame-1:
		seen.merge(prior.ids,true)
		prior.frame=submission_frame
		physical_volume_reuses+=1;physical_volume_faces_reused+=prior.ids.size()
		return
	var ids:Dictionary={}
	if direct:
		var faces:Array=group.get_meta("face_rows",[])
		for i in range(faces.size()):
			var face:Dictionary=faces[i];var id:String="%d:%d"%[group.get_instance_id(),i]
			var tint:Color=Color(face.shade,face.shade,face.shade,1.0)*group.modulate
			submit_physical(group,face.points,face.uv,face.texture,face.normal,tint,raw,h,scale,id)
			ids[id]=true
		if eligible:group.set_meta("native_volume_submission",{"key":key,"frame":submission_frame,"ids":ids})
		elif group.has_meta("native_volume_submission"):group.remove_meta("native_volume_submission")
		return
	if group.get_meta("direct_faces",false):
		preload("res://runtime/ecology/ecology_building_orbit.gd").ensure_polygons(group)
	for face in group.get_children():
		if not face is Polygon2D:eligible=false;continue
		polygon_face(face,raw,h,group,scale)
		if eligible:
			var id:int=face.get_instance_id()
			if seen.has(id) and proxies.has(id) and proxies[id].get("physical_face",false):ids[id]=true
			else:eligible=false
	if eligible:group.set_meta("native_volume_submission",{"key":key,"frame":submission_frame,"ids":ids})
	elif group.has_meta("native_volume_submission"):group.remove_meta("native_volume_submission")
func submit_physical(source:Node2D,points:Array,uvs:PackedVector2Array,tex:Texture2D,normal:Vector2,color:Color,raw:Vector2,support:float,scale:Vector2,record_id:Variant=null)->void:
	var signature:Array=[raw,support,points,uvs,scale,tex.get_size()]
	var id:Variant=source.get_instance_id() if record_id==null else record_id
	var prior:Dictionary=proxies.get(id,{})
	if prior.get("physical_face",false) and prior.signature==signature and prior.tint==color and prior.texture==tex and prior.params.face_normal==Vector3(normal.x,normal.y,0.0):
		seen[id]=true
		batch.set_active(prior,true)
		if record_id!=null:prior.volume_generation=source.get_meta("geometry_generation",0)
		if record_id==null:suppress(source)
		return
	var row:=acquire(source,false,true,[],true,record_id)
	row.physical_face=true;row.direct_volume=record_id!=null
	batch.set_active(row,true)
	if record_id!=null:row.volume_generation=source.get_meta("geometry_generation",0)
	style(row,tex,color,false,0.55,1)
	param(row,"face_normal",Vector3(normal.x,normal.y,0.0));row.solar_cast=true
	var origin:=Vector3(raw.x+16,raw.y+16,support)
	if row.signature!=signature:
		var vertices:=PackedVector3Array();var local:=PackedVector3Array();var uv:=PackedVector2Array();var dims:=Vector2(tex.get_size())
		for i in range(1,points.size()-1):
			for j in [0,i,i+1]:
				var p:Vector3=points[j];var q:=Vector3(p.x*scale.x,p.y*scale.y,p.z*scale.x)
				local.append(q);vertices.append(q+origin);uv.append(uvs[j]/dims)
		row.physical_vertices=local;row.physical_origin=origin
		commit(row,vertices,uv,PackedColorArray(),signature)
func polygon_face(source:Polygon2D,raw:Vector2,support:float,group:Node2D,scale:Vector2=Vector2.ONE)->void:
	var visible:=source.is_visible_in_tree()
	if group.get_meta("native_faces",false):
		var normal:Vector2=source.get_meta("normal",Vector2.ZERO)
		visible=group.is_visible_in_tree() and (normal==Vector2.ZERO or normal.rotated(yaw).y*pitch>0.0001)
	if (not visible and (not is_instance_valid(solar) or not group.is_visible_in_tree())) or source.texture==null:return
	var points:Array=source.get_meta("world_face",[])
	if points.size()<3:return
	var normal:Vector2=source.get_meta("normal",Vector2.ZERO)
	var color:Color=source.color*group.modulate
	# The existing native instance registry can submit identical opaque
	# structural geometry too. Only translation differs per source. The
	# shader handles face orientation for both camera-only and full frames.
	if physical_face_instances_enabled and group.get_meta("native_faces",false) and color.a>=0.99 and batch_enabled and shared_pose_enabled and is_instance_valid(batch) and is_instance_valid(solar):
		submit_physical(source,points,source.uv,source.texture,normal,color,raw,support,scale)
		return
	# Structural faces with the same exact texture, tint and normal share
	# the existing native material/solar registry. A damaged or cut-away
	# face must leave that group before changing any shared uniforms.
	var shared:Array=["physical_face",source.texture.get_instance_id(),color,normal] if physical_face_reuse_enabled and color.a>=0.99 else []
	var id:=source.get_instance_id()
	if proxies.has(id) and proxies[id].shared_terrain!=shared:
		release_proxy(proxies[id]);proxies.erase(id)
	var row:=acquire(source,color.a<0.99,visible,shared);style(row,source.texture,color,false,0.55,1)
	param(row,"face_normal",Vector3(normal.x,normal.y,0.0));row.solar_cast=true
	var signature:Array=[raw,support,points,source.uv,scale,source.texture.get_size()]
	if row.signature==signature and row.transparent:
		# The sort depth changes with pose; the physical vertices do not.
		commit(row,row.vertices,row.uv,PackedColorArray(),signature)
	elif row.signature!=signature:
		var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray()
		var dims:=Vector2(source.texture.get_size())
		for i in range(1,points.size()-1):
			for j in [0,i,i+1]:
				var p:Vector3=points[j];vertices.append(Vector3(raw.x+p.x*scale.x+16,raw.y+p.y*scale.y+16,support+p.z*scale.x));uv.append(source.uv[j]/dims);colors.append(Color.WHITE)
		commit(row,vertices,uv,colors,signature)
	# Real world bounds in the existing physical camera, just like native
	# terrain. Transparent depth sorting retains the original fallback.
	var bounded:bool=physical_face_reuse_enabled and native_camera_live and not row.transparent and not underground
	if row.get("physical_face_bounds",false)!=bounded:
		row.physical_face_bounds=bounded
		row.node.reparent(native_camera_root if bounded else buffer,false)
	if bounded and row.node.mesh!=null:
		var aabb:AABB=row.node.mesh.get_aabb().grow(48.0)
		if row.node.custom_aabb!=aabb:row.node.custom_aabb=aabb
	elif not bounded and row.node.custom_aabb.size!=Vector3(200000,200000,200000):row.node.custom_aabb=AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000))
func frame(source:Node2D)->Dictionary:
	var tex:Texture2D;var region:Rect2;var rect:Rect2;var flip_h:=false;var flip_v:=false
	if source is Sprite2D:
		tex=source.texture
		if tex==null:return {}
		region=source.region_rect if source.region_enabled else Rect2(Vector2.ZERO,Vector2(tex.get_size()))
		var dim:=region.size/Vector2(source.hframes,source.vframes);region=Rect2(region.position+Vector2(source.frame_coords)*dim,dim)
		rect=source.get_rect();flip_h=source.flip_h;flip_v=source.flip_v
	elif source is AnimatedSprite2D:
		tex=source.sprite_frames.get_frame_texture(source.animation,source.frame) if source.sprite_frames!=null else null
		if tex==null:return {}
		var dim:=Vector2(tex.get_size());region=Rect2(Vector2.ZERO,dim);rect=Rect2(source.offset-(dim*0.5 if source.centered else Vector2.ZERO),dim);flip_h=source.flip_h;flip_v=source.flip_v
	else:return {}
	if tex is AtlasTexture:
		region.position+=tex.region.position-tex.margin.position;tex=tex.atlas
	if tex==null:return {}
	var lo:=region.position/Vector2(tex.get_size());var hi:=region.end/Vector2(tex.get_size())
	if flip_h:var swap:=lo.x;lo.x=hi.x;hi.x=swap
	if flip_v:var swap:=lo.y;lo.y=hi.y;hi.y=swap
	return {"tex":tex,"rect":rect,"uv":[lo,Vector2(hi.x,lo.y),hi,Vector2(lo.x,hi.y)]}
func source_color(source:CanvasItem)->Color:
	var color:=source.self_modulate;var node:Node=source
	while node is CanvasItem and node!=view:
		color*=node.modulate;node=node.get_parent()
	return color
func billboard(source:Node2D,raw:Vector2,support:float,foot:Vector2,anchor_offset:float=16.0,physical:bool=false,world_local:bool=false,world_offset:Variant=null)->void:
	if not is_instance_valid(source) or not source.is_visible_in_tree():return
	var color:=source_color(source)
	var transparent:bool=color.a<0.99 or source.texture_filter==CanvasItem.TEXTURE_FILTER_LINEAR
	var original:Material=source.material;var effect:=0
	var native_world:bool=physical and world_local and world_billboards_enabled and batch_enabled and shared_pose_enabled and is_instance_valid(batch)
	# Read the existing effect once. Unchanged opaque physical donors,
	# including canopy/deformation shaders, reuse their exact native row.
	var shader_values:Dictionary={}
	if original is ShaderMaterial:
		var path:String=original.shader.resource_path if original.shader!=null else ""
		if path.ends_with("ecology_body_deform.gdshader"):effect=1
		elif path.ends_with("ecology_canopy.gdshader"):effect=2
		elif original.shader!=null and "uniform vec4 energy_color" in original.shader.code:effect=3
		for key in (DEFORM_PARAMS if effect==1 else CANOPY_PARAMS if effect==2 else ["energy_color"] if effect==3 else []):
			var value:Variant=original.get_shader_parameter(key)
			if value!=null:shader_values[key]=value
	var input:Array=[]
	if native_source_reuse_enabled and native_world and not transparent and (original==null or effect!=0) and source is Sprite2D and Solar.immutable_texture(source.texture):
		input=[source.texture,source.texture.get_size(),source.region_enabled,source.region_rect,source.hframes,source.vframes,source.frame,source.get_rect(),source.flip_h,source.flip_v,source.transform,color,raw,support,anchor_offset,world_offset,effect,shader_values]
		var id:=source.get_instance_id()
		var prior:Dictionary=proxies.get(id,{})
		if prior.get("native_source_key",[])==input and prior.get("world_billboard",false) and (prior.batched or is_instance_valid(prior.node)):
			seen[id]=true;suppress(source);prior.solar_cast=true
			if not prior.batched:
				if not prior.node.visible:prior.node.show()
				material_pose(prior)
			native_source_reuses+=1
			return
	var f:=frame(source)
	if f.is_empty():return
	var rect:Rect2=f.rect
	var points:Array=[rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
	var direct:bool=is_instance_valid(batch) and batch_enabled and shared_pose_enabled and physical and not transparent and effect==0 and not (original is CanvasItemMaterial and original.blend_mode==CanvasItemMaterial.BLEND_MODE_ADD)
	# Ordinary anchored resources publish their actual physical position
	# and sprite-local geometry. Camera changes do not change these rows.
	# Other sources still use their existing animation/compatibility pose.
	var xf:Transform2D=source.transform if native_world else local_transform()*source.global_transform
	if native_world and world_offset is Vector2:xf.origin=world_offset
	var row:=acquire(source,transparent,true,[],direct)
	row.world_billboard=native_world
	if input.is_empty():row.erase("native_source_key")
	else:row.native_source_key=input
	style(row,f.tex,color,true,0.7,2 if physical else 0,true)
	param(row,"world_billboard",native_world)
	var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray()
	if native_world:
		param(row,"billboard_anchor",Vector3(xf.origin.x,xf.origin.y,anchor_offset))
	else:
		if foot==Vector2.INF:foot=local_point(source.get_parent().global_position)
		var d:=depth_at(raw,support)+anchor_offset/16.0*H.foot_offset(view.world)/pitch*depth_y
		param(row,"billboard_anchor",Vector3(xf.origin.x,xf.origin.y,d+(foot.y-xf.origin.y)*pitch))
	if physical:
		param(row,"billboard_origin",Vector3(raw.x,raw.y,support));param(row,"billboard_foot",Vector2.ZERO if native_world else foot);row.solar_cast=true
	var geometry_key:Array=[rect,xf.x,xf.y,f.uv]
	if row.get("billboard_geometry",[])!=geometry_key or row.signature==null or not row.has("vertices"):
		for i in [0,1,2,0,2,3]:
			var p:Vector2=xf.basis_xform(points[i]);vertices.append(Vector3(p.x,p.y,-p.y));uv.append(f.uv[i]);colors.append(Color.WHITE)
		commit(row,vertices,uv,colors,[vertices,uv]);row.billboard_geometry=geometry_key
	elif row.transparent:
		commit(row,row.vertices,row.uv,row.colors,row.signature)
	for key in shader_values:param(row,key,shader_values[key])
	param(row,"effect_kind",effect)
func particles(source:CPUParticles2D,raw:Vector2,h:float,foot:Vector2,offset:float)->void:
	if source.texture==null or source.process_mode==Node.PROCESS_MODE_DISABLED:return
	if not source.emitting and not proxies.has(source.get_instance_id()):return
	var tex:Texture2D=source.texture;var region:=Vector4(0,0,1,1)
	if tex is AtlasTexture:
		var dims:=Vector2(tex.atlas.get_size());var r:Rect2=tex.region;region=Vector4(r.position.x/dims.x,r.position.y/dims.y,r.size.x/dims.x,r.size.y/dims.y)
	var row:=acquire(source,true);style(row,tex.atlas if tex is AtlasTexture else tex,source_color(source),true,0.9)
	var at:=local_point(source.global_position);var d:=depth_at(raw,h)+offset/16.0*H.foot_offset(view.world)/pitch*depth_y+(foot.y-at.y)*pitch
	param(row,"particle_geometry",true);param(row,"particle_uv",region)
	Particles.sync(row,source,tex,Vector3(at.x,at.y,d))
func flat_polygon(source:Polygon2D,support:float)->void:
	if not is_instance_valid(source) or not source.is_visible_in_tree() or source.polygon.size()<3:return
	var row:=acquire(source,true);style(row,white,source.color*source_color(source),true,0.45)
	var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray();var xf:=local_transform()*source.global_transform
	for i in range(1,source.polygon.size()-1):
		for j in [0,i,i+1]:
			var p:=xf*source.polygon[j];vertices.append(Vector3(p.x,p.y,(p.y-16.0+support)/pitch*depth_y+support*pitch));uv.append(Vector2.ZERO);colors.append(Color.WHITE)
	commit(row,vertices,uv,colors,vertices)
func support(raw:Vector2)->float:
	if underground:return 0.0
	if frame_height_base.is_empty():return H.display_elevation(H.sample(view.world,raw))
	return H.display_elevation(H.sample_grid(view.world,raw,frame_height_base,frame_height_edits))
func cell_support(p:Vector2i)->float:
	if frame_height_base.is_empty():return float(H.display_height(view.world,p))
	return float(roundi(H.display_elevation(H.read_height(view.world,p,frame_height_base,frame_height_edits))))
## One anchor for an entire visual hierarchy. World-space effects may
## override it with a Vector3 (world xy, relative elevation).
func submit_tree(node:Node,raw:Vector2,h:float,foot:Vector2,offset:float=16.0,body_root:Node2D=null,body_lift:float=0.0)->void:
	if node is CanvasItem and not node.is_visible_in_tree():return
	if str(node.name) in ["NativeHP","NativeHPTrail","NativeSP","HealthTrack","HealthFill","StaminaTrack","StaminaFill","TribeLeaderMarker","SleepSymbol"]:return
	if node.has_meta("depth_point"):
		var p:Vector3=node.get_meta("depth_point");raw=Vector2(p.x,p.y);h=support(raw)+p.z;foot=local_point(node.global_position);offset=0.0;body_root=null
	if node is Sprite2D or node is AnimatedSprite2D:
		var body:bool=str(node.name) in ["Sprite","ShellLeft","ShellRight"] and node.get_parent().has_meta("depth_target")
		var native:bool=body and is_instance_valid(body_root) and node.get_parent()==body_root
		billboard(node,raw,h,foot,offset,body,native,node.position+Vector2(0,body_lift) if native else null)
	elif node is CPUParticles2D:particles(node,raw,h,foot,offset)
	elif node is Polygon2D:
		if node.name=="GroundShadow":flat_polygon(node,h if node.get_parent().get_meta("attached_tree","")!="" else support(raw))
		else:shape_triangles(node,node.polygon,node.color,raw,h,foot,offset)
	elif node is Line2D and node.name not in ["HealthTrack","HealthFill","StaminaTrack","StaminaFill"]:
		var points:=PackedVector2Array()
		for i in range(1,node.points.size()):
			var a:Vector2=node.points[i-1];var b:Vector2=node.points[i];var n:Vector2=(b-a).orthogonal().normalized()*node.width*0.5
			points.append_array(PackedVector2Array([a+n,b+n,b-n,a+n,b-n,a-n]))
		shape_triangles(node,points,node.default_color,raw,h,foot,offset,true)
	for child in node.get_children():
		if child is Node2D:submit_tree(child,raw,h,foot,offset,body_root,body_lift)
func shape_triangles(source:Node2D,points:PackedVector2Array,color:Color,raw:Vector2,h:float,foot:Vector2,offset:float,already_triangles:bool=false)->void:
	if points.size()<3:return
	var indices:=PackedInt32Array(range(points.size())) if already_triangles else Geometry2D.triangulate_polygon(points)
	if indices.is_empty():return
	var row:=acquire(source,true);style(row,white,color*source_color(source),true,0.8)
	var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray();var xf:=local_transform()*source.global_transform
	var d:=depth_at(raw,h)+offset/16.0*H.foot_offset(view.world)/pitch*depth_y
	for i in indices:
		var p:=xf*points[i];vertices.append(Vector3(p.x,p.y,d+(foot.y-p.y)*pitch));uv.append(Vector2.ZERO);colors.append(Color.WHITE)
	commit(row,vertices,uv,colors,vertices)
func submit_visual(node:Node2D)->void:
	if not is_instance_valid(node) or not node.is_visible_in_tree():return
	var foot:=local_point(node.global_position);var anchor:=H.view_anchor(view.world,Vector2(16,32));var raw:=H.plane_unproject(view.world,foot-anchor);var h:=support(raw)
	if not underground:raw=H.plane_unproject(view.world,foot-anchor+Vector2(0,h));h=support(raw)
	submit_tree(node,raw,h,foot)
func submit_body(n:Node2D,raw:Vector2,h:float,lift:float)->void:
	var foot:=local_point(n.global_position)-Vector2(0,lift)
	# A published interpolated body has an exact physical foot. The
	# animated sprite offset includes lift; restore it relative to
	# that foot before sending the world-space billboard to the GPU.
	var expected:=H.project(view.world,Vector3(raw.x,raw.y,0),Vector2(16,32),h)
	var native:bool=n.has_meta("render_elevation") and n.get_parent()==view.actor_layer and view.actor_layer.transform==Transform2D.IDENTITY and n.rotation==0.0 and n.scale==Vector2.ONE and n.skew==0.0 and foot.distance_to(expected)<0.002
	submit_tree(n,raw,h,foot,16.0,n if native else null,lift)
func submit_region(strip)->void:
	if not is_instance_valid(strip) or not strip.is_visible_in_tree():return
	var native:bool=world_billboards_enabled and batch_enabled and shared_pose_enabled and is_instance_valid(batch) and strip.get_parent()==view and strip.transform==Transform2D.IDENTITY
	strip.pose(yaw,pitch,native)
	terrain_group(strip.mesh);terrain_group(strip.seam)
	for anchor in strip.decor:
		var s:Sprite2D=anchor.node
		if not s.is_visible_in_tree():continue
		var half:float=absf(s.scale.y)*s.get_rect().size.y*0.5;var h:float=float(anchor.lift)-half
		billboard(s,anchor.plane,h,Vector2.INF if native else local_point(s.global_position)+Vector2(0,half),0.0,true,native,Vector2(0,-half))
	for anchor in strip.structures:
		var n:Node2D=anchor.node
		if not n.is_visible_in_tree():continue
		var s:Sprite2D=anchor.sprite;var volume:Node2D=n.get_node_or_null("BuildingVolume")
		if is_instance_valid(volume) and volume.visible:
			var grid_bound:bool=preload("res://runtime/ecology/ecology_building_orbit.gd").kind(anchor.resource) in ["ground","wall","roof","deck","access"]
			submit_volume(volume,anchor.raw,anchor.support,strip.region_scale if grid_bound else Vector2.ONE)
		else:billboard(s,anchor.raw,anchor.support,local_point(n.global_position),16.0,true)
	for anchor in strip.bodies:
		var s:Sprite2D=anchor.node
		if not s.is_visible_in_tree():continue
		billboard(s,anchor.raw,anchor.support+anchor.height,Vector2.INF if native else local_point(s.global_position),16.0,true,native,Vector2.ZERO)
func sync(remote:Dictionary={},flight:Variant=null)->void:
	if not active or not is_instance_valid(view):return
	var stamp:=profile_stamp()
	set_pose();submission_inverse=space.global_transform.affine_inverse();seen.clear();prepare_terrain_scope();var w=view.world
	stamp=profile_stage("camera",stamp)
	if underground:
		view.sync_depth_terrain(true);terrain_group(view.depth_terrain)
		for uid in view.actors:
			if not w.animals.has(uid):continue
			var n:Node2D=view.actors[uid];var raw:Vector2=w.Caves.render_point(w.animals[uid])-Vector2(16,32)
			n.set_meta("depth_target",{"actor":uid})
			submit_tree(n,raw,0.0,local_point(n.global_position))
		var actor_nodes:Dictionary={}
		for n in view.actors.values():actor_nodes[n]=true
		for node in view.actor_layer.get_children():
			if node is Node2D and node!=view.depth_terrain and not actor_nodes.has(node):submit_visual(node)
		finish_frame();submission_inverse=null;return
	frame_height_base=H.base_grid(w) if H.enabled(w) else PackedByteArray()
	frame_height_edits=w.totals.get("surface_height_edits",{}) if not frame_height_base.is_empty() else {}
	terrain_group(view.orbit_mesh)
	sync_native_structures()
	stamp=profile_stage("terrain",stamp)
	sync_resident_resources()
	sync_resident_decors()
	var draw_ids:Array=view.resource_draw_ids()
	var auto_scope:=resident_auto_scope_active()
	if not auto_scope:
		var active_ids:Dictionary={}
		for id in draw_ids:
			if resident_resource_ids.has(id):active_ids[resident_resource_ids[id]]=true
		for sid in resident_decor_ids.values():active_ids[sid]=true
		for sid in resident_resource_active.keys():
			if not active_ids.has(sid):set_resident_active(resident_resource_active[sid],false)
	for id in draw_ids:
		if native_structure_owned(id):continue
		if not w.resources.has(id):continue
		var s:Sprite2D=view.plants[id];var node:Node2D=s.get_parent()
		var r:Dictionary=w.resources[id]
		# The indexed receipt above already handled every actual static
		# resource/height/visual change. A camera turn must never revisit its
		# atlas frame, support, shaders or Canvas transform for admission.
		if auto_scope and resident_resource_ids.has(id):
			set_resident_active(resident_resource_rows[resident_resource_ids[id]],s.visible)
			continue
		if resident_resource_ids.has(id):
			var resident:Dictionary=resident_resource_rows[resident_resource_ids[id]]
			if auto_scope and resident_eligible(r,s,node):
				set_resident_active(resident,s.visible);continue
			if not node.is_visible_in_tree() or not s.visible:
				set_resident_active(resident,false);continue
			if resident_eligible(r,s,node):
				resident=build_resident_resource(id,r,s,node)
				if not resident.is_empty():set_resident_active(resident,true);continue
			release_resident_resource(id)
		if region_static_instances_enabled and view.full_region_render() and batch_enabled and shared_pose_enabled and world_billboards_enabled and node.is_visible_in_tree() and s.visible and resident_eligible(r,s,node):
			var resident:=build_resident_resource(id,r,s,node)
			if not resident.is_empty():set_resident_active(resident,true);continue
		if not node.is_visible_in_tree():continue
		var p:Vector2i=w.pos(r.cell)
		var anchored:bool=view.resource_plain_root(r,node)
		var reuse_key:=resource_row_key(s,node,p) if anchored else []
		# Ordinary static resources cannot own building volumes or flames.
		if anchored and reuse_resource_row(s,reuse_key):continue
		var raw:=Vector2(p)*32.0;var h:=cell_support(p);var volume:Node2D=node.get_node_or_null("BuildingVolume")
		node.set_meta("depth_target",{"resource":id})
		if is_instance_valid(volume) and volume.visible:
			submit_volume(volume,raw,h)
			if s.visible:suppress(s)
		else:
			billboard(s,raw,h,Vector2.INF,16.0,true,anchored)
			var source_id:=s.get_instance_id()
			if seen.has(source_id) and proxies.has(source_id):
				proxies[source_id].resource_row_key=reuse_key
		var flame:AnimatedSprite2D=node.get_node_or_null("CampfireFlame")
		if is_instance_valid(flame):billboard(flame,raw,h,local_point(node.global_position))
	stamp=profile_stage("resources",stamp)
	for uid in view.actors:
		if not w.animals.has(uid):continue
		var n:Node2D=view.actors[uid]
		if not n.is_visible_in_tree():continue
		# Use the actual interpolated pose; resolve physics defaults only
		# when the visual owner has not published the corresponding values.
		var raw:Vector2;var lift:float
		if n.has_meta("render_world_point") and n.has_meta("physical_height"):
			raw=n.get_meta("render_world_point");lift=float(n.get_meta("physical_height"))
		else:
			var a:Dictionary=w.animals[uid]
			var loc:Vector3=w.SpatialMotion.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),w.SpatialMotion.airborne(a))
			raw=n.get_meta("render_world_point",Vector2(loc.x,loc.y));lift=float(n.get_meta("physical_height",loc.z))
		var h:float=float(n.get_meta("render_elevation")) if n.has_meta("render_elevation") else support(raw)+lift
		n.set_meta("depth_target",{"actor":uid})
		submit_body(n,raw,h,lift)
	for id in view.cave_entrances:
		if resident_decor_ids.has("@portal:"+str(id)):continue
		var s:Sprite2D=view.cave_entrances[id]
		if not is_instance_valid(s) or not s.has_meta("native_world_cell"):continue
		var p:Vector2i=s.get_meta("native_world_cell")
		billboard(s,Vector2(p)*32.0,cell_support(p),Vector2.INF,16.0,true,true,s.get_meta("native_world_anchor",Vector2.ZERO))
	for id in view.nest_views:
		if resident_decor_ids.has("@nest:"+str(id)):continue
		var nest:Sprite2D=view.nest_views[id]
		if not is_instance_valid(nest) or not nest.has_meta("native_world_cell"):continue
		var p:Vector2i=nest.get_meta("native_world_cell")
		# Translucent or animated nests keep their original blending shader,
		# but still use physical world coordinates instead of Canvas unproject.
		billboard(nest,Vector2(p)*32.0,cell_support(p),Vector2.INF,16.0,true,true,nest.get_meta("native_world_anchor",Vector2.ZERO))
	for strip in remote.values():submit_region(strip)
	for node in view.field_views.values():submit_visual(node)
	for node in view.track_views.values():submit_visual(node)
	for node in view.meat_views.values():
		if node is Node2D:submit_visual(node)
	for node in view.visual_transients:
		if is_instance_valid(node) and node is Node2D:submit_visual(node)
	if flight!=null:
		for node in [flight.sprite,flight.echo,flight.ray]:
			if is_instance_valid(node):submit_visual(node)
	frame_height_base=PackedByteArray();frame_height_edits={}
	profile_stage("actors_effects",stamp)
	finish_frame();submission_inverse=null
## On demand, intersect the same submitted triangles and atlas texels.
## No separate picking geometry or screen-distance priority.
func pick(screen:Vector2)->Dictionary:
	if not active:return {}
	var local:=transform_to_screen.affine_inverse()*(screen.floor()+Vector2(0.5,0.5));var best:=-INF;var result:Dictionary={};var images:Dictionary={}
	for row in all_proxy_rows()+resident_draw_rows()+native_terrain_pick_rows():
		if not row.has("vertices") or not is_instance_valid(row.source) or not proxy_visible(row) or float(row.tint.a)<0.5:continue
		var source:Node=row.source
		if source is Line2D or source is Polygon2D and not source.has_meta("world_face"):continue
		var owner:Dictionary={};var parent:Node=source
		while parent!=null and parent!=view:
			if parent.has_meta("depth_target"):owner=parent.get_meta("depth_target");break
			parent=parent.get_parent()
		# Terrain and other opaque geometry still occlude selectable objects.
		var vertices:PackedVector3Array=row.vertices;var uv:PackedVector2Array=row.uv
		for i in range(0,vertices.size(),3):
			var a:=pick_vertex(vertices[i],row.projected,row);var b:=pick_vertex(vertices[i+1],row.projected,row);var c:=pick_vertex(vertices[i+2],row.projected,row)
			var aa:=Vector2(a.x,a.y);var bb:=Vector2(b.x,b.y)-aa;var cc:=Vector2(c.x,c.y)-aa;var p:=local-aa;var denominator:=bb.cross(cc)
			if absf(denominator)<0.00001:continue
			var u:=p.cross(cc)/denominator;var v:=bb.cross(p)/denominator
			if u<0.0 or v<0.0 or u+v>1.0:continue
			var depth:=a.z+(b.z-a.z)*u+(c.z-a.z)*v+float(row.bias)
			if depth<=best:continue
			var tex:Texture2D=row.texture;var tid:=tex.get_instance_id()
			if not images.has(tid):images[tid]=tex.get_image()
			var im:Image=images[tid]
			if im==null or im.is_empty():continue
			var at:=uv[i]+(uv[i+1]-uv[i])*u+(uv[i+2]-uv[i])*v
			var step:Variant=row.params.get("animation_step",Vector2.ZERO)
			if step is Vector2 and step!=Vector2.ZERO:
				var duration:float=row.params.get("animation_duration",0.18);var frames:float=row.params.get("animation_frames",1.0)
				at+=step*floorf(fposmod(float(Time.get_ticks_msec())/1000.0/maxf(duration,0.001),frames))
			if not row.batched:at=pick_uv(row.material,at)
			if not at.is_finite():continue
			var pixel:=Vector2i(at*Vector2(im.get_size())).clamp(Vector2i.ZERO,im.get_size()-Vector2i.ONE)
			if im.get_pixelv(pixel).a*float(row.tint.a)<0.35:continue
			best=depth;result=owner.duplicate();result["hit"]=true;result["depth"]=depth
	return result
func pick_uv(m:ShaderMaterial,at:Vector2)->Vector2:
	var effect:Variant=m.get_shader_parameter("effect_kind")
	if effect==1:
		var frame:Vector4=m.get_shader_parameter("frame_uv");var origin:=Vector2(frame.x,frame.y);var size:=Vector2(frame.z,frame.w)
		var lo:Vector2=m.get_shader_parameter("opaque_min");var span:Vector2=m.get_shader_parameter("opaque_size");var q:=((at-origin)/size-lo)/span.max(Vector2.ONE*0.001)
		var compress:float=m.get_shader_parameter("crawl_compress");var head:float=m.get_shader_parameter("head_pitch")
		if float(m.get_shader_parameter("side_view"))>0.5:
			q.x=0.5+(q.x-0.5)/maxf(0.85,1.0-compress)
			var axis:=q.x if float(m.get_shader_parameter("facing_sign"))>0.0 else 1.0-q.x
			var arch:=sin(clampf(axis,0.0,1.0)*PI)
			q.y+=arch*arch*(float(m.get_shader_parameter("crawl_arch"))*(0.8+0.2*axis)+float(m.get_shader_parameter("amplitude"))*sin(float(m.get_shader_parameter("wave"))))
			q.y=1.0+(q.y-1.0)/maxf(0.8,1.0+head*smoothstep(0.35,0.9,axis))
		else:q.y=1.0+(q.y-1.0)/maxf(0.8,1.0-compress*0.6+head)
		var local:=lo+q*span;local.y-=float(m.get_shader_parameter("wing_flex"))*pow(absf(q.x-0.5)*2.0,1.6)*span.y
		if local.x<0.0 or local.y<0.0 or local.x>1.0 or local.y>1.0:return Vector2.INF
		return origin+local*size
	if effect==2:
		var factor:float=m.get_shader_parameter("atlas_factor");var q:=at*factor
		q.x-=float(m.get_shader_parameter("bend"))*(1.0-smoothstep(0.45,0.68,q.y))*(1.0-smoothstep(0.08,0.48,absf(q.x-float(m.get_shader_parameter("branch")))))
		if q.x<0.0 or q.y<0.0 or q.x>=1.0 or q.y>=1.0:return Vector2.INF
		return q/factor
	return at
func pick_vertex(p:Vector3,projected:bool,row:Dictionary={})->Vector3:
	if projected:
		if row.get("params",{}).get("billboard_local",false):
			var at:Vector3=row.params.billboard_anchor
			if row.get("world_billboard",false):
				var origin:Vector3=row.params.billboard_origin
				var r:=Vector2(origin.x,origin.y).rotated(yaw)
				var anchor:=at.z*minf(1.0,pitch/0.58)
				var offset:=Vector2(at.x+p.x,at.y+p.y)
				return Vector3(r.x+16.0+offset.x,r.y*pitch+16.0+anchor-origin.z+offset.y,r.y*depth_y+origin.z*pitch+anchor/pitch*depth_y-offset.y*pitch)
			return Vector3(at.x+p.x,at.y+p.y,at.z+p.z*pitch)
		return p
	var r:Vector2=(Vector2(p.x,p.y)-Vector2(16,16)).rotated(yaw)
	return Vector3(r.x+16.0,r.y*pitch+16.0-p.z,r.y*depth_y+p.z*pitch)
func finish_frame()->void:
	var stamp:=profile_stamp()
	for id in proxies.keys():
		if seen.has(id):continue
		var row:Dictionary=proxies[id]
		# A parked opaque structure is still the same geometry. Keep its
		# existing batch row, but remove it from both raster passes. Actual
		# destruction, geometry changes and transparency still drop the row.
		if retain_physical_scope_enabled and batch_enabled and shared_pose_enabled and physical_face_instances_enabled and is_instance_valid(batch) and batch.merge_physical_enabled and row.get("direct_volume",false) and is_instance_valid(row.source) and row.source.is_inside_tree() and not row.source.is_queued_for_deletion() and not row.source.get_parent().is_queued_for_deletion() and not row.source.is_visible_in_tree() and row.source.get_meta("direct_faces",false) and row.source.get_meta("geometry_generation",0)==row.get("volume_generation",-1):
			batch.set_active(row,false);continue
		if retain_static_terrain and row.get("static_resident",false) and is_instance_valid(row.source) and row.source.is_inside_tree() and not row.source.is_queued_for_deletion() and row.source.mesh!=null and row.signature==row.source.mesh.get_instance_id():
			# A region-resident mesh skipped by the chunk broad phase
			# stays allocated but cannot draw or cast a shadow.
			row.node.hide();row.solar_cast=false;row.outside_scope=true;seen[id]=true
			continue
		release_proxy(row);proxies.erase(id)
	# Source suppression has the same frame lifetime as GPU ownership.
	# A volume can hide its donor sprite without ever creating a proxy.
	for id in suppressed.keys():
		var old:Dictionary=suppressed[id]
		if is_instance_valid(old.source):
			if seen.has(id) or int(old.frame)==submission_frame:continue
			old.source.visibility_layer=int(old.layer)
		suppressed.erase(id)
	submission_frame+=1
	var used:Dictionary=native_terrain_material_keys.duplicate()
	for row in proxies.values():
		var key:Array=row.get("shared_terrain",[])
		if not key.is_empty():used[key]=true
	for key in terrain_materials.keys():
		if not used.has(key):terrain_materials.erase(key)
	stamp=profile_stage("lifetime",stamp)
	if is_instance_valid(solar):
		var lighting:Array=solar.light_signature()
		if is_instance_valid(batch):batch.sync(self,lighting)
		stamp=profile_stage("batch",stamp)
		solar.sync(proxies,lighting,is_instance_valid(batch) and batch.shadow_dirty,is_instance_valid(batch) and batch.shadow_live)
		profile_stage("solar",stamp)
