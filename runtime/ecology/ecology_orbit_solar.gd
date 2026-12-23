extends Node
## One orthographic light-space depth map from the existing submitted mesh
## buffers. No parallel terrain, hand-painted shadows, or simulation owner.
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const DepthShader=preload("res://runtime/ecology/ecology_orbit_depth.gdshader")
const SIZE:=1536
const PARAMS=["use_pose_packet","pose_packet","source_tex","basis","pitch","depth_y","projected","billboard_local","world_billboard","billboard_anchor","encoded_terrain_height","animation_step","animation_frames","animation_duration","effect_kind","frame_uv","opaque_min","opaque_size","wave","amplitude","side_view","wing_flex","facing_sign","hit_flash","crawl_compress","crawl_arch","head_pitch","bend","branch","atlas_factor","energy_color","billboard_origin","billboard_foot","surface_kind","face_normal"]
var buffer:SubViewport
var camera:Camera3D
var state:Dictionary={}
var center:=Vector3.ZERO
var right:=Vector3.RIGHT
var up:=Vector3.UP
var span:=1800.0
var casters:Dictionary={}
var terrain_materials:Dictionary={}
var static_root:Node3D
var static_casters:Dictionary={}
var static_materials:Dictionary={}
var static_main_materials:Dictionary={}
var static_signature:Array=[]
var static_changed:=false
var static_animated:=false
func remove_static(id:int)->void:
	if not static_casters.has(id):return
	var row:Dictionary=static_casters[id]
	row.node.hide();row.node.queue_free();static_casters.erase(id);static_changed=true
func clear_static()->void:
	for id in static_casters.keys():remove_static(id)
	static_materials.clear();static_main_materials.clear();static_animated=false;static_signature.clear()
func reconcile_static(rows:Dictionary)->void:
	var used:Dictionary={};static_main_materials.clear();static_animated=false
	for id in static_casters.keys():
		if not rows.has(id):remove_static(id)
	for id in rows:
		var row:Dictionary=rows[id];var key:int=row.material.get_instance_id()
		used[key]=true;static_main_materials[key]=row.material
		static_animated=static_animated or (row.params.get("animation_step",Vector2.ZERO)!=Vector2.ZERO and float(row.params.get("animation_frames",1.0))>1.0) or not immutable_texture(row.texture)
		if static_casters.has(id):continue
		if not static_materials.has(key):
			var material:=ShaderMaterial.new();material.shader=DepthShader;material.set_shader_parameter("tint",Color.WHITE)
			for k in PARAMS:
				if row.params.has(k):material.set_shader_parameter(k,row.params[k])
			static_materials[key]=material
		var node:=MeshInstance3D.new();node.mesh=row.node.mesh;node.custom_aabb=node.mesh.get_aabb().grow(16.0)
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.material_override=static_materials[key]
		static_root.add_child(node);static_casters[id]={"node":node,"material":key};static_changed=true
	for k in static_materials.keys():
		if not used.has(k):static_materials.erase(k)
func sync_static(signature:Array)->bool:
	var active:=not static_casters.is_empty()
	var xform:=Transform3D(Basis(right,up,state.get("direction",Vector3.UP)),center+Vector3(state.get("direction",Vector3.UP))*2048.0) if active else Transform3D.IDENTITY
	if camera.transform!=xform:camera.transform=xform
	if static_root.visible!=bool(signature[0]):static_root.visible=signature[0]
	var dirty:=static_changed or static_signature!=signature
	if dirty:
		for m in static_main_materials.values():uniforms(m,false,signature)
		for m in static_materials.values():uniforms(m,true,signature)
	static_signature=signature;static_changed=false
	return dirty

var enabled:=true
var dirty_updates_enabled:=true
var capture_signature:Array=[]
var capture_requests:=0
static func immutable_texture(tex:Texture2D)->bool:
	return tex is CompressedTexture2D or (is_instance_valid(tex) and tex.get_meta("immutable_native_art",false))
func initialize()->void:
	buffer=SubViewport.new();buffer.name="CelestialShadowMap";buffer.own_world_3d=true;buffer.transparent_bg=true;buffer.size=Vector2i.ONE*SIZE;buffer.msaa_3d=Viewport.MSAA_DISABLED;buffer.render_target_update_mode=SubViewport.UPDATE_ALWAYS;add_child(buffer)
	camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.near=0.1;camera.far=4096.0;buffer.add_child(camera);camera.cull_mask=1;camera.make_current()
	static_root=Node3D.new();static_root.position=Vector3(-16,-16,0);buffer.add_child(static_root)
func pose(w,raw:Vector2,extent:Vector2,zoom:float,pitch:float)->void:
	state=Climate.celestial(w)
	var direction:Vector3=state.direction
	right=Vector3(-direction.y,direction.x,0.0).normalized()
	if right.length_squared()<0.01:right=Vector3.RIGHT
	up=direction.cross(right).normalized()
	span=clampf(extent.length()/maxf(0.25,zoom)/maxf(0.12,pitch)*1.35+350.0,1152.0,4096.0)
	# Texel-snapped light origin avoids crawling shadows during camera motion.
	var at:=Vector3(raw.x,raw.y,0.0);var step:=span/SIZE
	center=right*snappedf(at.dot(right),step)+up*snappedf(at.dot(up),step)+direction*snappedf(at.dot(direction),step)
	if camera.size!=span:camera.size=span
func light_signature()->Array:
	return [enabled and float(state.get("strength",0.0))>0.001,state.get("direction",Vector3.UP),right,up,center,span,float(state.get("strength",0.0)),state.get("color",Color.WHITE)]
func uniforms(m:ShaderMaterial,capture:bool,signature:Array=[])->void:
	if signature.is_empty():signature=light_signature()
	# The material owns its presentation cache; no extra source registry or
	# persistent world state. Rebind on shader replacement or mode change.
	var shader_id:int=m.shader.get_instance_id() if m.shader!=null else 0
	var prior:Array=m.get_meta("solar_uniform_signature",[])
	var full:bool=prior.size()!=signature.size() or m.get_meta("solar_uniform_shader",-1)!=shader_id or m.get_meta("solar_uniform_capture",null)!=capture
	if not full and prior==signature:return
	# Camera movement usually changes only the light center/span. The
	# original shader receives exactly the same values, without resending
	# direction, color, strength or texture to every material each turn.
	if full:
		m.set_shader_parameter("shadow_capture",capture)
		m.set_shader_parameter("solar_texel",1.0/SIZE)
		if not capture:m.set_shader_parameter("solar_map",buffer.get_texture())
		m.set_meta("solar_uniform_shader",shader_id);m.set_meta("solar_uniform_capture",capture)
	var names:Array=["solar_enabled","solar_direction","solar_right","solar_up","solar_center","solar_span","solar_strength","solar_color"]
	for i in range(names.size()):
		if full or prior[i]!=signature[i]:m.set_shader_parameter(names[i],signature[i])
	m.set_meta("solar_uniform_signature",signature)
func sync(proxies:Dictionary,signature:Array=[],batch_dirty:bool=false,batch_live:bool=false)->void:
	if signature.is_empty():signature=light_signature()
	var lit:bool=signature[0]
	var dirty:bool=batch_dirty or capture_signature!=signature
	dirty=sync_static(signature) or dirty
	var animated:=batch_live or static_animated
	capture_signature=signature
	var seen:Dictionary={}
	var updated:Dictionary={};var shared_used:Dictionary={};var main_updated:Dictionary={}
	for id in proxies:
		var row:Dictionary=proxies[id]
		if row.batched:continue
		if row.get("outside_scope",false):
			if casters.has(id):
				seen[id]=true
				if casters[id].visible:casters[id].hide();dirty=true
			if not row.get("shared_terrain",[]).is_empty():shared_used[row.material.get_instance_id()]=true
			continue
		var source:ShaderMaterial=row.material
		var source_id:=source.get_instance_id()
		if not main_updated.has(source_id):
			main_updated[source_id]=true;uniforms(source,false,signature)
		if not lit or not row.get("solar_cast",false) or not row.node is MeshInstance3D or row.node.mesh==null:
			if row.get("static_resident",false) and casters.has(id):
				seen[id]=true
				if casters[id].visible:casters[id].hide();dirty=true
				if not row.get("shared_terrain",[]).is_empty():shared_used[source_id]=true
			continue
		seen[id]=true
		# TIME is only used for atlas frame animation. Mutable GPU texture
		# sources have no reliable content revision, so retain live capture.
		animated=animated or (row.params.get("animation_step",Vector2.ZERO)!=Vector2.ZERO and float(row.params.get("animation_frames",1.0))>1.0) or not immutable_texture(row.texture)
		# World terrain/physical billboards do not depend on camera pose in
		# the light pass. Other projected casters retain the live redraw.
		animated=animated or (row.projected and int(row.params.get("surface_kind",0))!=2)
		var shared:bool=not row.get("shared_terrain",[]).is_empty()
		if shared:shared_used[source_id]=true
		if not casters.has(id):
			dirty=true
			var n:=MeshInstance3D.new();n.custom_aabb=AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000));n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var m:ShaderMaterial
			if shared and terrain_materials.has(source_id):m=terrain_materials[source_id]
			else:
				m=ShaderMaterial.new();m.shader=DepthShader;m.set_shader_parameter("tint",Color.WHITE)
				if shared:terrain_materials[source_id]=m
			n.material_override=m;buffer.add_child(n);casters[id]=n
		var node:MeshInstance3D=casters[id]
		if not node.visible:node.show();dirty=true
		if node.mesh!=row.node.mesh:node.mesh=row.node.mesh;dirty=true
		# Physical structural faces can use the same light-space frustum
		# as resident terrain, without a second geometry representation.
		var bounded:bool=row.get("physical_face_bounds",false) and not static_casters.is_empty()
		if node.get_meta("physical_face_bounds",false)!=bounded:
			node.set_meta("physical_face_bounds",bounded);node.reparent(static_root if bounded else buffer,false);dirty=true
		if bounded:
			var aabb:AABB=node.mesh.get_aabb().grow(48.0)
			if node.custom_aabb!=aabb:node.custom_aabb=aabb;dirty=true
		elif node.custom_aabb.size!=Vector3(200000,200000,200000):node.custom_aabb=AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000));dirty=true
		var geometry_revision:int=row.get("geometry_revision",0)
		if node.get_meta("capture_geometry_revision",-1)!=geometry_revision:
			node.set_meta("capture_geometry_revision",geometry_revision);dirty=true
		var material:ShaderMaterial=node.material_override
		if updated.has(material.get_instance_id()):continue
		updated[material.get_instance_id()]=true
		var revision:int=row.params.get("_shadow_revision",0)
		if material.get_meta("solar_caster_revision",-1)!=revision or material.get_meta("solar_caster_source",0)!=source_id:
			dirty=true
			var full:bool=material.get_meta("solar_caster_source",0)!=source_id
			var changed:Dictionary=row.params.get("_shadow_dirty",{})
			for key in PARAMS if full or changed.is_empty() else changed.keys():
				var value:Variant=row.params.get(key)
				if value!=null:material.set_shader_parameter(key,value)
			changed.clear()
			material.set_meta("solar_caster_revision",revision);material.set_meta("solar_caster_source",source_id)
		uniforms(material,true,signature)
	for id in casters.keys():
		if not seen.has(id):casters[id].hide();casters[id].queue_free();casters.erase(id);dirty=true
	for id in terrain_materials.keys():
		if not shared_used.has(id):terrain_materials.erase(id)
	# UPDATE_ONCE remains pending until the rendering server consumes it.
	# A second sync in the same frame must not cancel a pending redraw.
	if not lit:buffer.render_target_update_mode=SubViewport.UPDATE_DISABLED
	elif not dirty_updates_enabled or animated:buffer.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	elif dirty or buffer.render_target_update_mode==SubViewport.UPDATE_ALWAYS:
		buffer.render_target_update_mode=SubViewport.UPDATE_ONCE;capture_requests+=1
