extends Node2D
## Presentation-only bridge into Godot's native 3D depth buffer. Sources
## remain the original terrain batches, polygon faces and animated sprites.
## Neither the physics model nor the save gains a second owner.
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const ShaderSource=preload("res://runtime/ecology/ecology_orbit_depth.gdshader")
const Particles=preload("res://runtime/ecology/ecology_orbit_particles.gd")
const Solar=preload("res://runtime/ecology/ecology_orbit_solar.gd")
const Batch=preload("res://runtime/ecology/ecology_orbit_batch.gd")
const MASK:=1<<19
const DEFORM_PARAMS=["frame_uv","opaque_min","opaque_size","wave","amplitude","side_view","wing_flex","facing_sign","hit_flash","crawl_compress","crawl_arch","head_pitch"]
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
var batch:Node
var terrain_materials:Dictionary={}
var retain_static_terrain:=true
var static_reentries:=0
var static_creations:=0
var terrain_scope:Dictionary={}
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
	if DisplayServer.get_name()=="headless":return
	if not underground:
		solar=Solar.new();solar.name="CelestialLighting";add_child(solar);solar.initialize()
		batch=Batch.new();batch.name="NativeAtlasBatch";add_child(batch)
	pose_image=Image.create(4,1,false,Image.FORMAT_RGBAF)
	pose_packet=ImageTexture.create_from_image(pose_image)
	buffer=SubViewport.new();buffer.name="NativeDepthBuffer";buffer.own_world_3d=true;buffer.transparent_bg=true
	buffer.render_target_update_mode=SubViewport.UPDATE_ALWAYS;buffer.msaa_3d=Viewport.MSAA_DISABLED;add_child(buffer)
	camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.near=0.1;camera.far=32768.0;buffer.add_child(camera);camera.cull_mask=1;camera.make_current()
	transparent_shader=Shader.new();transparent_shader.code=ShaderSource.code.replace("depth_draw_opaque","depth_draw_never").replace("if (c.a<0.35) discard;","if (c.a<0.01) discard;").replace("ALBEDO=c.rgb;","ALBEDO=c.rgb; ALPHA=c.a;")
	additive_shader=Shader.new();additive_shader.code=transparent_shader.code.replace("depth_draw_never,","depth_draw_never, blend_add,")
	var im:=Image.create(1,1,false,Image.FORMAT_RGBA8);im.fill(Color.WHITE);white=ImageTexture.create_from_image(im)
	# Keep the composite beneath remaining HUD/effects but inside the
	# native Light2D z range (entrance daylight, torch, campfire, etc.).
	display=Sprite2D.new();display.name="DepthComposite";display.texture=buffer.get_texture();display.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;display.z_as_relative=false;display.z_index=-512;add_child(display)
	get_viewport().canvas_cull_mask &= ~MASK
	active=true
func _exit_tree()->void:
	for id in suppressed:
		var source:Variant=suppressed[id].source
		if is_instance_valid(source):source.visibility_layer=int(suppressed[id].layer)
	if active and is_instance_valid(get_viewport()):get_viewport().canvas_cull_mask |= MASK
	active=false
func suppress(source:CanvasItem)->void:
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
	if camera.size!=float(size.y):camera.size=float(size.y)
	var screen_transform:=get_global_transform_with_canvas().affine_inverse()*Transform2D(0.0,extent*0.5)
	if display.transform!=screen_transform:display.transform=screen_transform
	var focus:=transform_to_screen.affine_inverse()*(extent*0.5)-Vector2(16,16)
	focus_depth=focus.y/pitch*depth_y
	var next_pose:Array=[Vector2(cos(yaw),sin(yaw)),pitch,depth_y,transform_to_screen.x,transform_to_screen.y,transform_to_screen.origin,extent*0.5,focus_depth]
	if pose_values!=next_pose:
		pose_values=next_pose;pose_revision+=1
		pose_image.set_pixel(0,0,Color(next_pose[0].x,next_pose[0].y,pitch,depth_y))
		pose_image.set_pixel(1,0,Color(next_pose[3].x,next_pose[3].y,next_pose[4].x,next_pose[4].y))
		pose_image.set_pixel(2,0,Color(next_pose[5].x,next_pose[5].y,next_pose[6].x,next_pose[6].y))
		pose_image.set_pixel(3,0,Color(focus_depth,0,0,0))
		pose_packet.update(pose_image)
	if is_instance_valid(solar):solar.pose(view.world,H.plane_unproject(view.world,focus),extent,transform_to_screen.x.length(),pitch)
	terrain_scope_pose()
func param(row:Dictionary,key:String,value:Variant)->void:
	var cached:Dictionary=row.params
	if cached.has(key) and cached[key]==value:return
	cached[key]=value
	if row.batched:
		parameter_revision+=1;row.batch_revision=parameter_revision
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
	if is_instance_valid(row.node):
		row.node.hide();row.node.queue_free()
func proxy_visible(row:Dictionary)->bool:
	return row.batched or (is_instance_valid(row.node) and row.node.visible)
func acquire(source:CanvasItem,transparent:bool,visible:bool=true,shared:Array=[],direct:bool=false)->Dictionary:
	var id:=source.get_instance_id();seen[id]=true
	if proxies.has(id) and proxies[id].batched!=direct:
		release_proxy(proxies[id]);proxies.erase(id)
	# Exactly one GPU representation. Atlas instances need a pick record,
	# not an individual MeshInstance3D, ArrayMesh or ShaderMaterial.
	if direct:
		if not proxies.has(id):proxies[id]={"node":null,"material":null,"signature":null,"transparent":false,"source":source,"params":{},"shared_terrain":[],"batched":true}
		suppress(source);return proxies[id]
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
func terrain(source:MeshInstance2D)->void:
	var visible:=source.is_visible_in_tree()
	if (not visible and (not is_instance_valid(solar) or not source.has_meta("face_direction") or not source.get_parent().is_visible_in_tree())) or source.mesh==null or source.texture==null:return
	var key:=source.mesh.get_instance_id();var id:=source.get_instance_id()
	var static_mesh:bool=source.get_meta("orbit_mesh_revision",0)==key
	var in_light:=true
	if static_mesh and source.has_meta("orbit_world_bounds"):
		var scope:=terrain_visibility(source.get_meta("orbit_world_bounds"))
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
	for child in group.get_children():
		if child is MeshInstance2D:terrain(child)
func polygon_face(source:Polygon2D,raw:Vector2,support:float,group:Node2D,scale:Vector2=Vector2.ONE)->void:
	var visible:=source.is_visible_in_tree()
	if group.get_meta("native_faces",false):
		var normal:Vector2=source.get_meta("normal",Vector2.ZERO)
		visible=group.is_visible_in_tree() and (normal==Vector2.ZERO or normal.rotated(yaw).y*pitch>0.0001)
	if (not visible and (not is_instance_valid(solar) or not group.is_visible_in_tree())) or source.texture==null:return
	var points:Array=source.get_meta("world_face",[])
	if points.size()<3:return
	var color:Color=source.color*group.modulate;var row:=acquire(source,color.a<0.99,visible);style(row,source.texture,color,false,0.55,1)
	var normal:Vector2=source.get_meta("normal",Vector2.ZERO)
	param(row,"face_normal",Vector3(normal.x,normal.y,0.0));row.solar_cast=true
	var signature:Array=[raw,support,points,source.uv,scale,source.texture.get_size()]
	if row.signature==signature and not row.transparent:return
	var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray()
	var dims:=Vector2(source.texture.get_size())
	for i in range(1,points.size()-1):
		for j in [0,i,i+1]:
			var p:Vector3=points[j];vertices.append(Vector3(raw.x+p.x*scale.x+16,raw.y+p.y*scale.y+16,support+p.z*scale.x));uv.append(source.uv[j]/dims);colors.append(Color.WHITE)
	commit(row,vertices,uv,colors,signature)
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
	# Reuse the existing native row when an immutable atlas sprite's
	# actual input properties are unchanged. No frame UV construction,
	# shader dispatch or geometry-key comparison on camera-only turns.
	var input:Array=[]
	if native_world and not transparent and original==null and source is Sprite2D and source.texture is CompressedTexture2D:
		input=[source.texture,source.texture.get_size(),source.region_enabled,source.region_rect,source.hframes,source.vframes,source.frame,source.get_rect(),source.flip_h,source.flip_v,source.transform,color,raw,support,anchor_offset,world_offset]
		var id:=source.get_instance_id()
		var prior:Dictionary=proxies.get(id,{})
		if prior.get("native_source_key",[])==input and prior.get("batched",false):
			seen[id]=true;suppress(source);prior.solar_cast=true;return
	var f:=frame(source)
	if f.is_empty():return
	var rect:Rect2=f.rect
	var points:Array=[rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
	if original is ShaderMaterial:
		var path:String=original.shader.resource_path if original.shader!=null else ""
		if path.ends_with("ecology_body_deform.gdshader"):effect=1
		elif path.ends_with("ecology_canopy.gdshader"):effect=2
		elif original.shader!=null and "uniform vec4 energy_color" in original.shader.code:effect=3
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
	if original is ShaderMaterial:
		if effect==3:param(row,"energy_color",original.get_shader_parameter("energy_color"))
		for key in (DEFORM_PARAMS if effect==1 else CANOPY_PARAMS if effect==2 else []):
			var value:Variant=original.get_shader_parameter(key)
			if value!=null:param(row,key,value)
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
			for face in volume.get_children():
				if face is Polygon2D:polygon_face(face,anchor.raw,anchor.support,volume,strip.region_scale if grid_bound else Vector2.ONE)
		else:billboard(s,anchor.raw,anchor.support,local_point(n.global_position),16.0,true)
	for anchor in strip.bodies:
		var s:Sprite2D=anchor.node
		if not s.is_visible_in_tree():continue
		billboard(s,anchor.raw,anchor.support+anchor.height,Vector2.INF if native else local_point(s.global_position),16.0,true,native,Vector2.ZERO)
func sync(remote:Dictionary={},flight:Variant=null)->void:
	if not active or not is_instance_valid(view):return
	set_pose();submission_inverse=space.global_transform.affine_inverse();seen.clear();terrain_scope.clear();var w=view.world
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
	for id in view.plants:
		if not w.resources.has(id):continue
		var s:Sprite2D=view.plants[id];var node:Node2D=s.get_parent()
		if not node.is_visible_in_tree():continue
		var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell);var raw:=Vector2(p)*32.0;var h:=cell_support(p);var volume:Node2D=node.get_node_or_null("BuildingVolume")
		node.set_meta("depth_target",{"resource":id})
		if is_instance_valid(volume) and volume.visible:
			for face in volume.get_children():
				if face is Polygon2D:polygon_face(face,raw,h,volume)
			if s.visible:suppress(s)
		else:
			var anchored:bool=view.resource_plain_root(r,node)
			billboard(s,raw,h,Vector2.INF,16.0,true,anchored)
		var flame:AnimatedSprite2D=node.get_node_or_null("CampfireFlame")
		if is_instance_valid(flame):billboard(flame,raw,h,local_point(node.global_position))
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
		var s:Sprite2D=view.cave_entrances[id];var h:float=s.get_meta("orbit_support",0.0);h=H.display_elevation(h)
		var foot:=local_point(s.global_position);var raw:=H.plane_unproject(w,foot-H.view_anchor(w,Vector2(16,32))+Vector2(0,h));billboard(s,raw,h,foot,16.0,true)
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
	finish_frame();submission_inverse=null
## On demand, intersect the same submitted triangles and atlas texels.
## No separate picking geometry or screen-distance priority.
func pick(screen:Vector2)->Dictionary:
	if not active:return {}
	var local:=transform_to_screen.affine_inverse()*(screen.floor()+Vector2(0.5,0.5));var best:=-INF;var result:Dictionary={};var images:Dictionary={}
	for row in proxies.values():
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
	for id in proxies.keys():
		if seen.has(id):continue
		var row:Dictionary=proxies[id];release_proxy(row);proxies.erase(id)
	# Source suppression has the same frame lifetime as GPU ownership.
	# A volume can hide its donor sprite without ever creating a proxy.
	for id in suppressed.keys():
		var old:Dictionary=suppressed[id]
		if is_instance_valid(old.source):
			if seen.has(id) or int(old.frame)==submission_frame:continue
			old.source.visibility_layer=int(old.layer)
		suppressed.erase(id)
	submission_frame+=1
	var used:Dictionary={}
	for row in proxies.values():
		var key:Array=row.get("shared_terrain",[])
		if not key.is_empty():used[key]=true
	for key in terrain_materials.keys():
		if not used.has(key):terrain_materials.erase(key)
	if is_instance_valid(solar):
		var lighting:Array=solar.light_signature()
		if is_instance_valid(batch):batch.sync(self,lighting)
		solar.sync(proxies,lighting,is_instance_valid(batch) and batch.shadow_dirty,is_instance_valid(batch) and batch.shadow_live)
