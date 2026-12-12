extends Node
## Native MultiMesh submission of identical opaque atlas faces. The original
## proxy vertices remain authoritative for picking. No simulation or asset copy.
const ShaderSource=preload("res://runtime/ecology/ecology_orbit_depth.gdshader")
const BOUNDS=AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000))
var groups:Dictionary={}
var instances:=0
var draws:=0
var atlas_frames_enabled:=true
var shadow_dirty:=false
var shadow_live:=false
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
	return [row.texture.get_instance_id(),[] if packed_uv(row) else row.uv,row.tint,row.bias,row.get("world_billboard",false)]
func material(d,row:Dictionary,capture:bool,packed:bool)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=ShaderSource
	m.set_shader_parameter("instance_billboard",true);m.set_shader_parameter("instance_atlas_frame",packed);m.set_shader_parameter("instance_world",row.get("world_billboard",false));m.set_shader_parameter("projected",true)
	m.set_shader_parameter("surface_kind",2);m.set_shader_parameter("source_tex",row.texture)
	m.set_shader_parameter("tint",Color.WHITE if capture else row.tint);m.set_shader_parameter("depth_bias",row.bias)
	m.set_shader_parameter("use_pose_packet",true);m.set_shader_parameter("pose_packet",d.pose_packet)
	return m
func instance_node(parent:Node,mm:MultiMesh,m:ShaderMaterial)->MultiMeshInstance3D:
	var n:=MultiMeshInstance3D.new();n.multimesh=mm;n.material_override=m;n.custom_aabb=BOUNDS;n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n);return n
func make_group(d,row:Dictionary,packed:bool)->Dictionary:
	var vertices:=PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3(1,1,0),Vector3.ZERO,Vector3(1,1,0),Vector3.UP])
	var colors:=PackedColorArray();colors.resize(6);colors.fill(Color.WHITE)
	var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]) if packed else row.uv;arrays[Mesh.ARRAY_COLOR]=colors
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.custom_aabb=BOUNDS
	var main:=instance_node(d.buffer,mm,material(d,row,false,packed))
	var shadow:=instance_node(d.solar.buffer,mm,material(d,row,true,packed))
	return {"mesh":mm,"main":main,"shadow":shadow,"data":PackedFloat32Array()}
func fill_row(data:PackedFloat32Array,at:int,row:Dictionary,pitch:float,packed:bool=false)->void:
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
func sync(d,signature:Array=[])->void:
	var pending:Dictionary={};instances=0;draws=0;shadow_dirty=false;shadow_live=false;frame_serial+=1;idle_groups=0
	for row in d.proxies.values():
		if not row.batched:continue
		shadow_live=shadow_live or not row.texture is CompressedTexture2D
		var revision:int=row.get("batch_revision",0)
		var stamp:=[revision,atlas_frames_enabled]
		if row.get("batch_key_stamp",[])!=stamp:
			row.batch_key=key(row);row.batch_key_stamp=stamp
		var k:Array=row.batch_key
		if not pending.has(k):pending[k]=[]
		pending[k].append(row)
	if signature.is_empty():signature=d.solar.light_signature()
	for k in pending:
		var rows:Array=pending[k]
		if not groups.has(k):
			groups[k]=make_group(d,rows[0],k[1].is_empty());shadow_dirty=true;group_creations+=1
		var g:Dictionary=groups[k];var mm:MultiMesh=g.mesh
		if not g.main.visible:
			g.main.show();shadow_dirty=true;group_reentries+=1
		g.last_active=frame_serial
		if mm.instance_count<rows.size() or mm.instance_count>rows.size()*4:
			var capacity:=1
			while capacity<rows.size():capacity*=2
			mm.instance_count=capacity
		# Physical atlas rows do not depend on camera yaw or pitch. Rebuild
		# the native instance buffer only when its actual content changes.
		var revision:Array=[mm.instance_count]
		if not rows[0].get("world_billboard",false):revision.append(d.pitch)
		for row in rows:revision.append(row.get("batch_revision",0))
		if g.get("revision",[])!=revision:
			var data:=PackedFloat32Array();data.resize(mm.instance_count*12)
			for i in range(rows.size()):fill_row(data,i*12,rows[i],d.pitch,k[1].is_empty())
			if g.data!=data:mm.buffer=data;g.data=data;shadow_dirty=true
			g.revision=revision
			g.rebuilds=int(g.get("rebuilds",0))+1
		if mm.visible_instance_count!=rows.size():mm.visible_instance_count=rows.size();shadow_dirty=true
		d.solar.uniforms(g.main.material_override,false,signature)
		d.solar.uniforms(g.shadow.material_override,true,signature)
		g.shadow.visible=signature[0];instances+=rows.size();draws+=1
	for k in groups.keys():
		if pending.has(k):continue
		var g:Dictionary=groups[k]
		if g.main.visible:
			g.main.hide();g.shadow.hide();shadow_dirty=true
		if retain_idle_groups and frame_serial-int(g.last_active)<=IDLE_FRAMES and idle_groups<MAX_IDLE_GROUPS:
			idle_groups+=1;continue
		g.main.queue_free();g.shadow.queue_free();groups.erase(k)
