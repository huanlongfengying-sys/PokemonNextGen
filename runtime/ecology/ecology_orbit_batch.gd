extends Node
## Native MultiMesh submission of identical opaque atlas faces. The original
## proxy vertices remain authoritative for picking. No simulation or asset copy.
const Solar=preload("res://runtime/ecology/ecology_orbit_solar.gd")
const ShaderSource=preload("res://runtime/ecology/ecology_orbit_depth.gdshader")
const BOUNDS=AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000))
var groups:Dictionary={}
var structure_groups:Dictionary={}
var structure_materials:Dictionary={}
var structure_pending:Dictionary={}
var structure_instances:=0
var structure_dispatches:=0
func region_key(k:Array)->bool:
	return k.size()==9 and k[6]=="physical" and k[8] is Vector2i
func all_groups()->Dictionary:
	var out:=groups.duplicate();out.merge(structure_groups);return out
func release_structure_group(k:Array)->void:
	if not structure_groups.has(k):return
	var g:Dictionary=structure_groups[k]
	structure_instances-=int(g.get("active_count",0))
	g.main.hide();g.shadow.hide();g.main.queue_free();g.shadow.queue_free()
	structure_groups.erase(k)
	var mk:Array=k.slice(0,8);var materials:Dictionary=structure_materials[mk]
	materials.refs-=1
	if materials.refs==0:structure_materials.erase(mk)
	shadow_dirty=true
var instances:=0
var draws:=0
var atlas_frames_enabled:=true
var merge_physical_enabled:=true
var last_physical_mode:=true
var physical_mesh_rebuilds:=0
var shadow_dirty:=false
var shadow_live:=false
var mask_dirty:Dictionary={}
var mask_updates:=0
var resident_buffer_writes:=0
var resident_slots:=0
# A short, bounded presentation-only residency window prevents an orbit
# from repeatedly allocating the same atlas batch and its shadow twin.
const IDLE_FRAMES:=120
const MAX_IDLE_GROUPS:=64
var retain_idle_groups:=true
var frame_serial:=0
var group_creations:=0
var group_reentries:=0
var idle_groups:=0
# Native world rows already carry local corner offsets in the spare
# axis components. Their unused projected x/y can hold two exact
# integer atlas endpoints instead, with no new instance attribute.
func packed_uv(row:Dictionary)->bool:
	if not atlas_frames_enabled or not row.get("world_billboard",false):return false
	var dims:Vector2i=row.texture.get_size()
	if dims.x<=0 or dims.y<=0 or dims.x>2048 or dims.y>2048 or (dims.x&(dims.x-1))!=0 or (dims.y&(dims.y-1))!=0:return false
	var lo:Vector2=row.uv[0];var hi:Vector2=row.uv[2]
	for p in [lo,hi]:
		var px:Vector2=p*Vector2(dims)
		if p.x<0.0 or p.y<0.0 or p.x>1.0 or p.y>1.0 or px!=px.round():return false
	return true
func key(row:Dictionary)->Array:
	if row.get("physical_face",false):
		# Structural triangles already contain canonical world positions and
		# UVs. Geometry is not a material key; different-sized faces can
		# share the same native draw and the same light-space mesh.
		if merge_physical_enabled:
			var k:Array=[row.texture.get_instance_id(),[],row.tint,row.bias,false,false,"physical",Vector3.ZERO]
			if row.has("structure_chunk"):k.append(row.structure_chunk)
			return k
		return [row.texture.get_instance_id(),row.uv,row.tint,row.bias,false,false,"physical",row.params.face_normal,row.physical_vertices]
	return [row.texture.get_instance_id(),[] if packed_uv(row) else row.uv,row.tint,row.bias,row.get("world_billboard",false),row.get("region_resident",false)]
func material(d,row:Dictionary,capture:bool,packed:bool)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=ShaderSource
	if row.get("physical_face",false):
		m.set_shader_parameter("instance_physical_face",true);m.set_shader_parameter("resident_native_terrain",true)
		m.set_shader_parameter("face_normal",row.params.face_normal);m.set_shader_parameter("surface_kind",1)
		m.set_shader_parameter("source_tex",row.texture);m.set_shader_parameter("tint",Color.WHITE if capture else row.tint)
		m.set_shader_parameter("depth_bias",row.bias);m.set_shader_parameter("use_pose_packet",true);m.set_shader_parameter("pose_packet",d.pose_packet)
		return m
	m.set_shader_parameter("instance_masked",row.get("region_resident",false));m.set_shader_parameter("instance_billboard",true);m.set_shader_parameter("instance_atlas_frame",packed);m.set_shader_parameter("instance_world",row.get("world_billboard",false));m.set_shader_parameter("projected",true)
	m.set_shader_parameter("surface_kind",2);m.set_shader_parameter("source_tex",row.texture)
	m.set_shader_parameter("tint",Color.WHITE if capture else row.tint);m.set_shader_parameter("depth_bias",row.bias)
	m.set_shader_parameter("use_pose_packet",true);m.set_shader_parameter("pose_packet",d.pose_packet)
	return m
func instance_node(parent:Node,mm:MultiMesh,m:ShaderMaterial)->MultiMeshInstance3D:
	var n:=MultiMeshInstance3D.new();n.multimesh=mm;n.material_override=m;n.custom_aabb=BOUNDS;n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n);return n
func make_group(d,row:Dictionary,packed:bool)->Dictionary:
	var physical:bool=row.get("physical_face",false)
	if physical and merge_physical_enabled:
		var main:=MeshInstance3D.new();var shadow:=MeshInstance3D.new()
		for node in [main,shadow]:
			node.custom_aabb=BOUNDS;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		main.material_override=material(d,row,false,false);shadow.material_override=material(d,row,true,false)
		if row.has("structure_chunk"):
			var mk:Array=key(row).slice(0,8)
			if not structure_materials.has(mk):
				structure_materials[mk]={"main":main.material_override,"shadow":shadow.material_override,"texture":row.texture,"refs":0}
			var mats:Dictionary=structure_materials[mk];mats.refs+=1
			main.material_override=mats.main;shadow.material_override=mats.shadow
		main.material_override.set_shader_parameter("physical_vertex_normal",true);shadow.material_override.set_shader_parameter("physical_vertex_normal",true)
		if row.has("structure_chunk"):
			d.native_camera_root.add_child(main);d.solar.static_root.add_child(shadow)
		else:d.buffer.add_child(main);d.solar.buffer.add_child(shadow)
		return {"mesh":null,"main":main,"shadow":shadow,"data":PackedFloat32Array()}
	var vertices:PackedVector3Array=row.physical_vertices if physical else PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3(1,1,0),Vector3.ZERO,Vector3(1,1,0),Vector3.UP])
	var colors:=PackedColorArray();colors.resize(vertices.size());colors.fill(Color.WHITE)
	var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]) if packed else row.uv;arrays[Mesh.ARRAY_COLOR]=colors
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.custom_aabb=BOUNDS
	var main:=instance_node(d.buffer,mm,material(d,row,false,packed))
	var shadow:=instance_node(d.solar.buffer,mm,material(d,row,true,packed))
	return {"mesh":mm,"main":main,"shadow":shadow,"data":PackedFloat32Array()}
func fill_row(data:PackedFloat32Array,at:int,row:Dictionary,pitch:float,packed:bool=false)->void:
	if row.get("physical_face",false):
		var origin:Vector3=row.physical_origin
		data[at]=1.0;data[at+3]=origin.x;data[at+5]=1.0;data[at+7]=origin.y;data[at+10]=1.0;data[at+11]=origin.z
		return
	var v:PackedVector3Array=row.vertices
	var a:Vector3=row.params.billboard_anchor;var origin:Vector3=row.params.billboard_origin;var foot:Vector2=row.params.billboard_foot
	var x:=v[1]-v[0];var y:=v[5]-v[0]
	var corner:=Vector3(a.x+v[0].x,a.y+v[0].y,a.z if row.get("world_billboard",false) else a.z+v[0].z*pitch)
	data[at]=x.x;data[at+1]=y.x;data[at+2]=origin.x;data[at+3]=corner.x
	data[at+4]=x.y;data[at+5]=y.y;data[at+6]=origin.y;data[at+7]=corner.y
	data[at+8]=corner.x-foot.x;data[at+9]=corner.y-foot.y;data[at+10]=origin.z;data[at+11]=corner.z
	if packed:
		var dims:Vector2i=row.texture.get_size();var lo:=Vector2i((row.uv[0]*Vector2(dims)).round());var hi:=Vector2i((row.uv[2]*Vector2(dims)).round())
		data[at+3]=lo.x+lo.y*(dims.x+1);data[at+7]=hi.x+hi.y*(dims.x+1)
# Rows remain owned by the depth registry. Changes notify the native batch
# once; camera-only frames no longer regroup every unchanged billboard.
var incremental_enabled:=true
var registered:Dictionary={}
var memberships:Dictionary={}
var pending:Dictionary={}
var touched:Dictionary={}
var dirty_groups:Dictionary={}
var registry_valid:=false
var last_atlas_mode:=true
var rows_classified:=0
func touch(row:Dictionary)->void:
	touched[row.batch_id]=row
func set_active(row:Dictionary,on:bool)->void:
	if row.get("resident_active",false)==on:return
	row.resident_active=on;mask_dirty[row.batch_id]=row
func drop(row:Dictionary)->void:
	var id:Variant=row.batch_id
	touched.erase(id);mask_dirty.erase(id)
	if not registered.has(id):return
	var k:Array=registered[id]
	memberships[k].erase(id);dirty_groups[k]=true;registered.erase(id)
func refresh_memberships(d)->void:
	if not registry_valid or last_atlas_mode!=atlas_frames_enabled or last_physical_mode!=merge_physical_enabled or not incremental_enabled:
		registered.clear();memberships.clear();pending.clear();touched.clear();dirty_groups.clear()
		structure_pending.clear()
		for k in structure_groups:dirty_groups[k]=true
		for row in d.all_proxy_rows():
			if row.batched:touch(row)
		for row in d.resident_resource_rows.values():touch(row)
		registry_valid=incremental_enabled;last_atlas_mode=atlas_frames_enabled;last_physical_mode=merge_physical_enabled
	for id in touched:
		var row:Dictionary=touched[id];var k:Array=key(row);rows_classified+=1
		if registered.has(id) and registered[id]!=k:
			var previous:Array=registered[id]
			memberships[previous].erase(id);dirty_groups[previous]=true
		if not memberships.has(k):memberships[k]={}
		memberships[k][id]=row;registered[id]=k;dirty_groups[k]=true
	touched.clear()
	for k in dirty_groups:
		var target:Dictionary=structure_pending if region_key(k) else pending
		if memberships.get(k,{}).is_empty():
			target.erase(k);memberships.erase(k)
			if region_key(k):release_structure_group(k)
		else:
			var rows:Array=memberships[k].values()
			rows.sort_custom(func(a,b):return a.batch_order<b.batch_order)
			target[k]=rows
func sync(d,signature:Array=[])->void:
	instances=0;draws=0;shadow_dirty=false;shadow_live=false;frame_serial+=1;idle_groups=0;resident_slots=0
	refresh_memberships(d)
	var mask_groups:Dictionary={}
	for id in mask_dirty:
		if not registered.has(id):continue
		var key:Array=registered[id]
		if not mask_groups.has(key):mask_groups[key]=[]
		mask_groups[key].append(mask_dirty[id])
	if signature.is_empty():signature=d.solar.light_signature()
	var work:Array=pending.keys()
	for k in dirty_groups:
		if structure_pending.has(k):work.append(k)
	for k in work:
		var permanent:bool=region_key(k)
		var owner:Dictionary=structure_groups if permanent else groups
		var rows:Array=structure_pending[k] if permanent else pending[k]
		shadow_live=shadow_live or not Solar.immutable_texture(rows[0].texture)
		if not owner.has(k):
			owner[k]=make_group(d,rows[0],k[1].is_empty());shadow_dirty=true;group_creations+=1
		var g:Dictionary=owner[k]
		if k.size()>=8 and k[6]=="physical" and (k.size()==8 or k[8] is Vector2i):
			var region_structure:bool=k.size()==9
			if dirty_groups.has(k) or g.mesh==null:
				var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var normals:=PackedFloat32Array()
				var slots:Dictionary={};var active_count:=0
				var mask:Image=null if region_structure else Image.create(mini(1024,rows.size()),ceili(float(rows.size())/1024.0),false,Image.FORMAT_L8)
				for i in range(rows.size()):
					var row:Dictionary=rows[i]
					if region_structure:active_count+=1
					else:
						slots[row.batch_id]=i
						if row.get("resident_active",true):active_count+=1;mask.set_pixel(i%1024,i/1024,Color.WHITE)
					vertices.append_array(row.vertices);uv.append_array(row.uv)
					var n:Vector3=row.params.face_normal
					for j in range(row.vertices.size()):normals.append_array([n.x,n.y,n.z,float(i)])
				var colors:=PackedColorArray();colors.resize(vertices.size());colors.fill(Color.WHITE)
				var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_COLOR]=colors
				arrays[Mesh.ARRAY_CUSTOM0]=normals
				var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
				g.mesh=mesh;g.main.mesh=mesh;g.shadow.mesh=mesh;shadow_dirty=true;physical_mesh_rebuilds+=1
				if region_structure:
					g.main.custom_aabb=mesh.get_aabb().grow(48.0);g.shadow.custom_aabb=g.main.custom_aabb
					structure_instances+=active_count-int(g.get("active_count",0));structure_dispatches+=1
				g.rebuilds=int(g.get("rebuilds",0))+1
				g.slots=slots;g.active_count=active_count
				if not region_structure:
					g.mask=mask;g.mask_texture=ImageTexture.create_from_image(mask)
					for node in [g.main,g.shadow]:node.material_override.set_shader_parameter("physical_scope_mask",g.mask_texture)
			# Region mesh lifetime and light visibility belong to the native
			# camera/light roots; no frame-local mask or material update.
			if region_structure:continue
			var changed:=false
			for row in mask_groups.get(k,[]):
				if not g.slots.has(row.batch_id):continue
				var i:int=g.slots[row.batch_id];var on:bool=row.get("resident_active",true)
				var at:=Vector2i(i%1024,i/1024)
				if (g.mask.get_pixelv(at).r>0.5)==on:continue
				g.mask.set_pixelv(at,Color.WHITE if on else Color.BLACK);g.active_count+=1 if on else -1;changed=true;mask_updates+=1
			if changed:g.mask_texture.update(g.mask);shadow_dirty=true
			var shown:bool=g.active_count>0
			var masked:bool=g.active_count<rows.size()
			if g.get("masked",null)!=masked:
				g.masked=masked
				for node in [g.main,g.shadow]:node.material_override.set_shader_parameter("physical_scope_masked",masked)
			if g.main.visible!=shown:g.main.visible=shown;shadow_dirty=true;group_reentries+=int(shown)
			g.last_active=frame_serial
			if shown:
				d.solar.uniforms(g.main.material_override,false,signature);d.solar.uniforms(g.shadow.material_override,true,signature)
				instances+=g.active_count;draws+=1
			g.shadow.visible=shown and signature[0]
			continue
		var mm:MultiMesh=g.mesh
		var resident:bool=k[5]
		if not resident and not g.main.visible:
			g.main.show();shadow_dirty=true;group_reentries+=1
		g.last_active=frame_serial
		if mm.instance_count<rows.size() or mm.instance_count>rows.size()*4:
			var capacity:=1
			while capacity<rows.size():capacity*=2
			mm.instance_count=capacity
		# Physical atlas rows do not depend on camera yaw or pitch. Rebuild
		# the native instance buffer only when its actual content changes.
		var pose_key:Variant=null if rows[0].get("world_billboard",false) or rows[0].get("physical_face",false) else d.pitch
		if dirty_groups.has(k) or not g.has("revision") or g.get("pose_key")!=pose_key:
			var revision:Array=[mm.instance_count]
			if pose_key!=null:revision.append(pose_key)
			for row in rows:revision.append(row.get("batch_revision",0))
			g.pose_key=pose_key
			if g.get("revision",[])!=revision:
				var stride:=12
				var data:=PackedFloat32Array();data.resize(mm.instance_count*stride)
				var slots:Dictionary={};var active_count:=0
				for i in range(rows.size()):
					fill_row(data,i*stride,rows[i],d.pitch,k[1].is_empty())
					if resident:
						slots[rows[i].batch_id]=i
						if rows[i].get("resident_active",false):active_count+=1
						else:data[i*stride+11]=-10000000.0
				if g.data!=data:
					mm.buffer=data;g.data=data;shadow_dirty=true
					if resident:resident_buffer_writes+=1
				if resident:g.slots=slots;g.active_count=active_count
				g.revision=revision
				g.rebuilds=int(g.get("rebuilds",0))+1
		if resident:
			resident_slots+=rows.size()
			for row in mask_groups.get(k,[]):
				if not g.slots.has(row.batch_id):continue
				var at:int=g.slots[row.batch_id];var on:bool=row.resident_active
				var offset:int=at*12
				var foot:float=row.params.billboard_anchor.z if on else -10000000.0
				if g.data[offset+11]==foot:continue
				g.active_count+=1 if on else -1
				g.data[offset+11]=foot
				# Compatibility and Forward+ use the same native 3x4 transform
				# layout. Only the inactive foot sentinel changes; UV, origin
				# and both local plane axes remain byte-identical.
				var data:PackedFloat32Array=g.data
				mm.set_instance_transform(at,Transform3D(Basis(Vector3(data[offset],data[offset+4],data[offset+8]),Vector3(data[offset+1],data[offset+5],data[offset+9]),Vector3(data[offset+2],data[offset+6],data[offset+10])),Vector3(data[offset+3],data[offset+7],foot)))
				mask_updates+=1;shadow_dirty=true
			var shown:bool=g.active_count>0
			var auto_scope:bool=d.resident_auto_scope_active()
			if g.get("auto_scope",null)!=auto_scope:
				g.auto_scope=auto_scope
				g.main.material_override.set_shader_parameter("instance_auto_scope",auto_scope)
				g.shadow.material_override.set_shader_parameter("instance_auto_scope",auto_scope)
				shadow_dirty=true
			if g.main.visible!=shown:g.main.visible=shown;shadow_dirty=true
			if shown:
				d.solar.uniforms(g.main.material_override,false,signature)
				d.solar.uniforms(g.shadow.material_override,true,signature)
				instances+=int(g.active_count);draws+=1
			g.shadow.visible=shown and signature[0]
		else:
			d.solar.uniforms(g.main.material_override,false,signature)
			d.solar.uniforms(g.shadow.material_override,true,signature)
			g.shadow.visible=signature[0];instances+=rows.size();draws+=1
		if mm.visible_instance_count!=rows.size():mm.visible_instance_count=rows.size();shadow_dirty=true
	# One light binding per actual shared material, not per region chunk.
	for mats in structure_materials.values():
		d.solar.uniforms(mats.main,false,signature);d.solar.uniforms(mats.shadow,true,signature)
		shadow_live=shadow_live or not Solar.immutable_texture(mats.texture)
	instances+=structure_instances;draws+=structure_groups.size()
	dirty_groups.clear();mask_dirty.clear()
	for k in groups.keys():
		if pending.has(k):continue
		var g:Dictionary=groups[k]
		if g.main.visible:
			g.main.hide();g.shadow.hide();shadow_dirty=true
		if retain_idle_groups and frame_serial-int(g.last_active)<=IDLE_FRAMES and idle_groups<MAX_IDLE_GROUPS:
			idle_groups+=1;continue
		g.main.queue_free();g.shadow.queue_free();groups.erase(k)
