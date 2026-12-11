extends Node2D
## Presentation-only bridge into Godot's native 3D depth buffer. Sources
## remain the original terrain batches, polygon faces and animated sprites.
## Neither the physics model nor the save gains a second owner.
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const ShaderSource=preload("res://runtime/ecology/ecology_orbit_depth.gdshader")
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
var proxies:Dictionary={}
var suppressed:Dictionary={}
var seen:Dictionary={}
var yaw:=0.0
var pitch:=0.8
var depth_y:=0.6
var transform_to_screen:=Transform2D.IDENTITY
var extent:=Vector2(960,640)
var focus_depth:=0.0
var active:=false
var white:Texture2D
func initialize(owner:Node2D,cave:bool=false)->void:
	view=owner
	underground=cave;space=owner.actor_layer if cave else owner
	if DisplayServer.get_name()=="headless":return
	buffer=SubViewport.new();buffer.name="NativeDepthBuffer";buffer.own_world_3d=true;buffer.transparent_bg=true
	buffer.render_target_update_mode=SubViewport.UPDATE_ALWAYS;buffer.msaa_3d=Viewport.MSAA_DISABLED;add_child(buffer)
	camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.near=0.1;camera.far=4096.0;buffer.add_child(camera);camera.make_current()
	transparent_shader=Shader.new();transparent_shader.code=ShaderSource.code.replace("depth_draw_opaque","depth_draw_never").replace("if (c.a<0.35) discard;","if (c.a<0.01) discard;").replace("ALBEDO=c.rgb;","ALBEDO=c.rgb; ALPHA=c.a;")
	var im:=Image.create(1,1,false,Image.FORMAT_RGBA8);im.fill(Color.WHITE);white=ImageTexture.create_from_image(im)
	# Keep the composite beneath remaining HUD/effects but inside the
	# native Light2D z range (entrance daylight, torch, campfire, etc.).
	display=Sprite2D.new();display.name="DepthComposite";display.texture=buffer.get_texture();display.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;display.z_as_relative=false;display.z_index=-512;add_child(display)
	get_viewport().canvas_cull_mask &= ~MASK
	active=true
func _exit_tree()->void:
	for id in suppressed:
		var source:CanvasItem=suppressed[id].source
		if is_instance_valid(source):source.visibility_layer=int(suppressed[id].layer)
	if active and is_instance_valid(get_viewport()):get_viewport().canvas_cull_mask |= MASK
	active=false
func suppress(source:CanvasItem)->void:
	var id:=source.get_instance_id()
	if not suppressed.has(id):suppressed[id]={"source":source,"layer":source.visibility_layer}
	source.visibility_layer=MASK
func depth_at(raw:Vector2,elevation:float)->float:return raw.rotated(yaw).y*depth_y+elevation*pitch
func set_pose()->void:
	yaw=H.view_yaw(view.world);pitch=H.view_pitch(view.world);depth_y=maxf(0.25,sqrt(maxf(0.0,1.0-pitch*pitch)))
	transform_to_screen=space.get_global_transform_with_canvas();extent=view.get_viewport_rect().size
	var size:=Vector2i(extent).max(Vector2i.ONE)
	if buffer.size!=size:buffer.size=size
	camera.size=float(size.y)
	display.transform=get_global_transform_with_canvas().affine_inverse()*Transform2D(0.0,extent*0.5)
	var focus:=transform_to_screen.affine_inverse()*(extent*0.5)-Vector2(16,16)
	focus_depth=focus.y/pitch*depth_y
func material_pose(m:ShaderMaterial)->void:
	m.set_shader_parameter("basis",Vector2(cos(yaw),sin(yaw)));m.set_shader_parameter("pitch",pitch);m.set_shader_parameter("depth_y",depth_y)
	m.set_shader_parameter("canvas_x",transform_to_screen.x);m.set_shader_parameter("canvas_y",transform_to_screen.y);m.set_shader_parameter("canvas_origin",transform_to_screen.origin)
	m.set_shader_parameter("screen_half",extent*0.5);m.set_shader_parameter("focus_depth",focus_depth)
func acquire(source:CanvasItem,transparent:bool)->Dictionary:
	var id:=source.get_instance_id();seen[id]=true
	if not proxies.has(id):
		var instance:=MeshInstance3D.new();instance.name="Depth_%d"%id;instance.custom_aabb=AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000));instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;buffer.add_child(instance)
		var m:=ShaderMaterial.new();m.shader=transparent_shader if transparent else ShaderSource;instance.material_override=m
		proxies[id]={"node":instance,"material":m,"signature":null,"transparent":transparent,"source":source}
	var row:Dictionary=proxies[id]
	if row.transparent!=transparent:
		row.transparent=transparent;row.material.shader=transparent_shader if transparent else ShaderSource
	row.node.show();material_pose(row.material);suppress(source)
	return row
func commit(row:Dictionary,vertices:PackedVector3Array,uv:PackedVector2Array,colors:PackedColorArray,signature:Variant)->void:
	if row.signature==signature:return
	var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_COLOR]=colors
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);row.node.mesh=mesh;row.signature=signature
	row.vertices=vertices;row.uv=uv
func style(row:Dictionary,tex:Texture2D,color:Color,projected:bool,bias:float)->void:
	var m:ShaderMaterial=row.material
	m.set_shader_parameter("source_tex",tex);m.set_shader_parameter("tint",color);m.set_shader_parameter("projected",projected);m.set_shader_parameter("depth_bias",bias)
	row.texture=tex;row.tint=color;row.projected=projected;row.bias=bias
func terrain(source:MeshInstance2D)->void:
	if not source.is_visible_in_tree() or source.mesh==null or source.texture==null:return
	var material:ShaderMaterial=source.material
	var alpha:float=material.get_shader_parameter("opacity")
	var row:=acquire(source,alpha<0.99);style(row,source.texture,Color(1,1,1,alpha),false,float(posmod(source.z_index+300,20))*0.035)
	var m:ShaderMaterial=row.material
	for name in ["animation_step","animation_frames","animation_duration"]:m.set_shader_parameter(name,material.get_shader_parameter(name))
	var key:=source.mesh.get_instance_id()
	if row.signature==key:return
	var arrays:Array=source.mesh.surface_get_arrays(0);var vertices:=PackedVector3Array();var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	for i in range(arrays[Mesh.ARRAY_VERTEX].size()):
		var p:Vector2=arrays[Mesh.ARRAY_VERTEX][i];vertices.append(Vector3(p.x,p.y,colors[i].a*176.0));var color:=colors[i];color.a=1.0;colors[i]=color
	commit(row,vertices,arrays[Mesh.ARRAY_TEX_UV],colors,key)
func terrain_group(group:Node2D)->void:
	if not is_instance_valid(group):return
	for child in group.get_children():
		if child is MeshInstance2D:terrain(child)
func polygon_face(source:Polygon2D,raw:Vector2,support:float,group:Node2D,scale:Vector2=Vector2.ONE)->void:
	if not source.is_visible_in_tree() or source.texture==null:return
	var points:Array=source.get_meta("world_face",[])
	if points.size()<3:return
	var color:Color=source.color*group.modulate;var row:=acquire(source,color.a<0.99);style(row,source.texture,color,false,0.55)
	var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray()
	var dims:=Vector2(source.texture.get_size())
	for i in range(1,points.size()-1):
		for j in [0,i,i+1]:
			var p:Vector3=points[j];vertices.append(Vector3(raw.x+p.x*scale.x+16,raw.y+p.y*scale.y+16,support+p.z*scale.x));uv.append(source.uv[j]/dims);colors.append(Color.WHITE)
	commit(row,vertices,uv,colors,[raw,support,points,source.uv,scale])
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
func billboard(source:Node2D,raw:Vector2,support:float,foot:Vector2,anchor_offset:float=16.0)->void:
	if not is_instance_valid(source) or not source.is_visible_in_tree():return
	var f:=frame(source)
	if f.is_empty():return
	var rect:Rect2=f.rect;var xf:=space.global_transform.affine_inverse()*source.global_transform
	var points:Array=[rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
	var color:=source_color(source);var row:=acquire(source,color.a<0.99);style(row,f.tex,color,true,0.7)
	var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray()
	# The original foot convention is one half-tile down from the tile
	# center. Preserve the native sprite alignment, including elevation.
	var d:=depth_at(raw,support)+anchor_offset/pitch*depth_y
	for i in [0,1,2,0,2,3]:
		var p:Vector2=xf*points[i];vertices.append(Vector3(p.x,p.y,d+(foot.y-p.y)*pitch));uv.append(f.uv[i]);colors.append(Color.WHITE)
	commit(row,vertices,uv,colors,[vertices,uv])
	var m:ShaderMaterial=row.material
	var original:Material=source.material;var effect:=0
	if original is ShaderMaterial:
		var path:String=original.shader.resource_path if original.shader!=null else ""
		if path.ends_with("ecology_body_deform.gdshader"):effect=1
		elif path.ends_with("ecology_canopy.gdshader"):effect=2
		for key in (DEFORM_PARAMS if effect==1 else CANOPY_PARAMS if effect==2 else []):
			var value:Variant=original.get_shader_parameter(key)
			if value!=null:m.set_shader_parameter(key,value)
	m.set_shader_parameter("effect_kind",effect)
func flat_polygon(source:Polygon2D,support:float)->void:
	if not is_instance_valid(source) or not source.is_visible_in_tree() or source.polygon.size()<3:return
	var row:=acquire(source,true);style(row,white,source.color*source_color(source),true,0.45)
	var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray();var xf:=space.global_transform.affine_inverse()*source.global_transform
	for i in range(1,source.polygon.size()-1):
		for j in [0,i,i+1]:
			var p:=xf*source.polygon[j];vertices.append(Vector3(p.x,p.y,(p.y-16.0+support)/pitch*depth_y+support*pitch));uv.append(Vector2.ZERO);colors.append(Color.WHITE)
	commit(row,vertices,uv,colors,vertices)
func support(raw:Vector2)->float:return 0.0 if underground else H.display_elevation(H.sample(view.world,raw))
## One anchor for an entire visual hierarchy. World-space effects may
## override it with a Vector3 (world xy, relative elevation).
func submit_tree(node:Node,raw:Vector2,h:float,foot:Vector2,offset:float=16.0)->void:
	if node is CanvasItem and not node.is_visible_in_tree():return
	if str(node.name) in ["NativeHP","NativeHPTrail","NativeSP","HealthTrack","HealthFill","StaminaTrack","StaminaFill","TribeLeaderMarker","SleepSymbol"]:return
	if node.has_meta("depth_point"):
		var p:Vector3=node.get_meta("depth_point");raw=Vector2(p.x,p.y);h=support(raw)+p.z;foot=space.to_local(node.global_position);offset=0.0
	if node is Sprite2D or node is AnimatedSprite2D:billboard(node,raw,h,foot,offset)
	elif node is Polygon2D:
		if node.name=="GroundShadow":flat_polygon(node,h)
		else:shape_triangles(node,node.polygon,node.color,raw,h,foot,offset)
	elif node is Line2D and node.name not in ["HealthTrack","HealthFill","StaminaTrack","StaminaFill"]:
		var points:=PackedVector2Array()
		for i in range(1,node.points.size()):
			var a:Vector2=node.points[i-1];var b:Vector2=node.points[i];var n:Vector2=(b-a).orthogonal().normalized()*node.width*0.5
			points.append_array(PackedVector2Array([a+n,b+n,b-n,a+n,b-n,a-n]))
		shape_triangles(node,points,node.default_color,raw,h,foot,offset,true)
	for child in node.get_children():
		if child is Node2D:submit_tree(child,raw,h,foot,offset)
func shape_triangles(source:Node2D,points:PackedVector2Array,color:Color,raw:Vector2,h:float,foot:Vector2,offset:float,already_triangles:bool=false)->void:
	if points.size()<3:return
	var indices:=PackedInt32Array(range(points.size())) if already_triangles else Geometry2D.triangulate_polygon(points)
	if indices.is_empty():return
	var row:=acquire(source,true);style(row,white,color*source_color(source),true,0.8)
	var vertices:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray();var xf:=space.global_transform.affine_inverse()*source.global_transform
	var d:=depth_at(raw,h)+offset/pitch*depth_y
	for i in indices:
		var p:=xf*points[i];vertices.append(Vector3(p.x,p.y,d+(foot.y-p.y)*pitch));uv.append(Vector2.ZERO);colors.append(Color.WHITE)
	commit(row,vertices,uv,colors,vertices)
func submit_visual(node:Node2D)->void:
	if not is_instance_valid(node):return
	var foot:=space.to_local(node.global_position);var raw:=H.plane_unproject(view.world,foot-Vector2(16,32));var h:=support(raw)
	if not underground:raw=H.plane_unproject(view.world,foot-Vector2(16,32-h));h=support(raw)
	submit_tree(node,raw,h,foot)
func sync(remote:Dictionary={},flight:Variant=null)->void:
	if not active or not is_instance_valid(view):return
	set_pose();seen.clear();var w=view.world
	if underground:
		view.sync_depth_terrain(true);terrain_group(view.depth_terrain)
		for uid in view.actors:
			if not w.animals.has(uid):continue
			var n:Node2D=view.actors[uid];var raw:Vector2=w.Caves.render_point(w.animals[uid])-Vector2(16,32)
			n.set_meta("depth_target",{"actor":uid})
			submit_tree(n,raw,0.0,space.to_local(n.global_position))
		for node in view.actor_layer.get_children():
			if node is Node2D and node!=view.depth_terrain and node not in view.actors.values():submit_visual(node)
		finish_frame();return
	terrain_group(view.orbit_mesh)
	for id in view.plants:
		if not w.resources.has(id):continue
		var s:Sprite2D=view.plants[id];var node:Node2D=s.get_parent();var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell);var raw:=Vector2(p)*32.0;var h:=float(H.display_height(w,p));var volume:Node2D=node.get_node_or_null("BuildingVolume")
		node.set_meta("depth_target",{"resource":id})
		if is_instance_valid(volume) and volume.visible:
			for face in volume.get_children():
				if face is Polygon2D:polygon_face(face,raw,h,volume)
			if s.visible:suppress(s)
		else:billboard(s,raw,h,view.to_local(node.global_position))
		var flame:AnimatedSprite2D=node.get_node_or_null("CampfireFlame")
		if is_instance_valid(flame):billboard(flame,raw,h,view.to_local(node.global_position))
	for uid in view.actors:
		if not w.animals.has(uid):continue
		var n:Node2D=view.actors[uid];var a:Dictionary=w.animals[uid];var loc:Vector3=w.SpatialMotion.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),w.SpatialMotion.airborne(a));var raw:=Vector2(loc.x,loc.y);var h:=H.display_elevation(H.sample(w,raw));var foot:=view.to_local(n.global_position)
		n.set_meta("depth_target",{"actor":uid})
		submit_tree(n,raw,h,foot)
	for id in view.cave_entrances:
		var s:Sprite2D=view.cave_entrances[id];var h:float=s.get_meta("orbit_support",0.0);h=H.display_elevation(h)
		var foot:=view.to_local(s.global_position);var raw:=H.plane_unproject(w,foot-Vector2(16,32-h));billboard(s,raw,h,foot)
	for strip in remote.values():
		if not is_instance_valid(strip):continue
		terrain_group(strip.mesh);terrain_group(strip.seam)
		for anchor in strip.decor:
			var s:Sprite2D=anchor.node;var half:float=absf(s.scale.y)*s.get_rect().size.y*0.5;var h:float=float(anchor.lift)-half
			billboard(s,anchor.plane,h,view.to_local(s.global_position)+Vector2(0,half),0.0)
		for anchor in strip.structures:
			var n:Node2D=anchor.node;var s:Sprite2D=anchor.sprite;var volume:Node2D=n.get_node_or_null("BuildingVolume")
			if is_instance_valid(volume) and volume.visible:
				for face in volume.get_children():
					if face is Polygon2D:polygon_face(face,anchor.raw,anchor.support,volume,strip.region_scale)
			else:billboard(s,anchor.raw,anchor.support,view.to_local(n.global_position))
		for anchor in strip.bodies:
			var s:Sprite2D=anchor.node
			billboard(s,anchor.raw,anchor.support+anchor.height,view.to_local(s.global_position))
	for node in view.field_views.values():submit_visual(node)
	for node in view.track_views.values():submit_visual(node)
	for node in view.meat_views.values():
		if node is Node2D:submit_visual(node)
	if flight!=null:
		for node in [flight.sprite,flight.echo,flight.ray]:
			if is_instance_valid(node):submit_visual(node)
	finish_frame()
## On demand, intersect the same submitted triangles and atlas texels.
## No separate picking geometry or screen-distance priority.
func pick(screen:Vector2)->Dictionary:
	if not active:return {}
	var local:=transform_to_screen.affine_inverse()*(screen.floor()+Vector2(0.5,0.5));var best:=-INF;var result:Dictionary={};var images:Dictionary={}
	for row in proxies.values():
		if not row.has("vertices") or not is_instance_valid(row.source) or not row.node.visible or float(row.tint.a)<0.5:continue
		var source:Node=row.source
		if source is Line2D or source is Polygon2D and not source.has_meta("world_face"):continue
		var owner:Dictionary={};var parent:Node=source
		while parent!=null and parent!=view:
			if parent.has_meta("depth_target"):owner=parent.get_meta("depth_target");break
			parent=parent.get_parent()
		# Terrain and other opaque geometry still occlude selectable objects.
		var vertices:PackedVector3Array=row.vertices;var uv:PackedVector2Array=row.uv
		for i in range(0,vertices.size(),3):
			var a:=pick_vertex(vertices[i],row.projected);var b:=pick_vertex(vertices[i+1],row.projected);var c:=pick_vertex(vertices[i+2],row.projected)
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
			var step:Variant=row.material.get_shader_parameter("animation_step")
			if step is Vector2 and step!=Vector2.ZERO:
				var duration:float=row.material.get_shader_parameter("animation_duration");var frames:float=row.material.get_shader_parameter("animation_frames")
				at+=step*floorf(fposmod(float(Time.get_ticks_msec())/1000.0/maxf(duration,0.001),frames))
			at=pick_uv(row.material,at)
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
func pick_vertex(p:Vector3,projected:bool)->Vector3:
	if projected:return p
	var r:Vector2=(Vector2(p.x,p.y)-Vector2(16,16)).rotated(yaw)
	return Vector3(r.x+16.0,r.y*pitch+16.0-p.z,r.y*depth_y+p.z*pitch)
func finish_frame()->void:
	for id in proxies.keys():
		if seen.has(id):continue
		var row:Dictionary=proxies[id];row.node.queue_free();proxies.erase(id)
		if suppressed.has(id):
			var old:Dictionary=suppressed[id]
			if is_instance_valid(old.source):old.source.visibility_layer=int(old.layer)
			suppressed.erase(id)
