extends Node2D
## Presentation-only chunk batches. The existing TileSet supplies every
## texel; the heightfield supplies every vertex elevation. One shader
## projects textured tops and vertical faces for arbitrary yaw/pitch.
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const DEPTH_BASE:=-300
const DEPTH_STEP:=20
const DIRS=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const SHADER_CODE="""
shader_type canvas_item;
uniform vec2 basis=vec2(1.0,0.0);
uniform float pitch=1.0;
uniform vec2 animation_step=vec2(0.0);
uniform float animation_frames=1.0;
uniform float animation_duration=0.18;
uniform float opacity=1.0;
void vertex(){
    float elevation=COLOR.a*176.0;
    vec2 v=VERTEX-vec2(16.0);
    VERTEX=vec2(v.x*basis.x-v.y*basis.y,(v.x*basis.y+v.y*basis.x)*pitch)+vec2(16.0)-vec2(0.0,elevation);
    COLOR.a=opacity;
    UV+=animation_step*floor(mod(TIME/animation_duration,animation_frames));
}
"""
var shader:Shader
var materials:Dictionary={}
var chunks:Dictionary={}
var dirty:Dictionary={}
var faces:Array[MeshInstance2D]=[]
var rebuild_count:=0
var triangles:=0
var last_yaw:=0.0
var last_pitch:=1.0
var map_scale:=Vector2.ONE
var map_offset:=Vector2.ZERO
func _ready()->void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	shader=Shader.new();shader.code=SHADER_CODE
static func depth(h:float,bias:int=0)->int:
	return DEPTH_BASE+clampi(floori(h/8.0),0,20)*DEPTH_STEP+bias
func material_for(step:Vector2,frames:int,duration:float,opacity:float)->ShaderMaterial:
	var key:=[step,frames,duration,opacity]
	if not materials.has(key):
		var m:=ShaderMaterial.new();m.shader=shader
		m.set_shader_parameter("animation_step",step);m.set_shader_parameter("animation_frames",float(frames));m.set_shader_parameter("animation_duration",duration);m.set_shader_parameter("opacity",opacity)
		m.set_shader_parameter("basis",Vector2(cos(last_yaw),sin(last_yaw)));m.set_shader_parameter("pitch",last_pitch)
		materials[key]=m
	return materials[key]
func set_pose(yaw:float,pitch:float)->void:
	last_yaw=yaw;last_pitch=pitch
	var basis:=Vector2(cos(yaw),sin(yaw))
	for m:ShaderMaterial in materials.values():
		m.set_shader_parameter("basis",basis);m.set_shader_parameter("pitch",pitch)
	for node in faces:
		if not is_instance_valid(node):continue
		var d:Vector2=node.get_meta("face_direction")
		node.visible=d.dot(Vector2(basis.y,basis.x))>0.0001
func mark(k:Vector2i)->void:dirty[k]=true
func mark_cell(p:Vector2i,size:int)->void:mark(Vector2i(floori(float(p.x)/size),floori(float(p.y)/size)))
func remove_chunk(k:Vector2i)->void:
	for node in chunks.get(k,[]):
		faces.erase(node);node.queue_free();node.hide()
	chunks.erase(k)
func clear_chunks()->void:
	for k in chunks.keys():remove_chunk(k)
	dirty.clear()
func sync(view)->void:
	for k in chunks.keys():
		if not view.loaded_sections.has(k):remove_chunk(k)
	for k in view.loaded_sections:
		if not chunks.has(k):dirty[k]=true
	for k:Vector2i in dirty.keys():
		if view.loaded_sections.has(k):build_chunk(view,k)
	dirty.clear()
func quad(rows:Dictionary,tex:Texture2D,z:int,d:Vector2i,step:Vector2,frames:int,duration:float,opacity:float,points:PackedVector2Array,elev:Array,rect:Rect2,tint:Color)->void:
	if tex==null or rect.size.x<=0.0 or rect.size.y<=0.0:return
	var key:=[tex.get_instance_id(),z,d,step,frames,duration,opacity]
	if not rows.has(key):rows[key]={"texture":tex,"depth":z,"direction":d,"material":material_for(step,frames,duration,opacity),"vertices":[],"uv":[],"colors":[]}
	var row:Dictionary=rows[key]
	var uv:=[rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
	# Six vertices per quad. Elevation is a vertex attribute, not a node.
	for i in [0,1,2,0,2,3]:
		row.vertices.append(points[i]);row.uv.append(Vector2(uv[i])/tex.get_size())
		row.colors.append(Color(tint.r,tint.g,tint.b,float(elev[i])/176.0))
func top(rows:Dictionary,layer:TileMapLayer,p:Vector2i,profile:PackedFloat32Array,overlay:bool=false)->void:
	if not is_instance_valid(layer):return
	var id:=layer.get_cell_source_id(p)
	if id<0:return
	var atlas:=layer.tile_set.get_source(id) as TileSetAtlasSource
	if atlas==null:return
	var tile:=layer.get_cell_atlas_coords(p);var data:=atlas.get_tile_data(tile,layer.get_cell_alternative_tile(p))
	if data==null:return
	var tex:=atlas.texture;var region:=Rect2(atlas.get_tile_texture_region(tile,0));var frames:=atlas.get_tile_animation_frames_count(tile)
	var step:=Vector2.ZERO
	if frames>1:step=(Vector2(atlas.get_tile_texture_region(tile,1).position)-region.position)/tex.get_size()
	var pos:=Vector2(p)*32.0;var h:=profile[0];var lift:=H.display_elevation(h)
	var flat:=true
	for z in profile:
		if not is_equal_approx(z,h):flat=false;break
	var z_index:=depth(h,4 if overlay else 2)
	if flat:
		quad(rows,tex,z_index,Vector2i.ZERO,step,frames,0.18,data.modulate.a,PackedVector2Array([pos,pos+Vector2(32,0),pos+Vector2(32,32),pos+Vector2(0,32)]),[lift,lift,lift,lift],region,data.modulate);return
	var key:=[tex.get_instance_id(),z_index,Vector2i.ZERO,step,frames,0.18,data.modulate.a]
	if not rows.has(key):rows[key]={"texture":tex,"depth":z_index,"direction":Vector2i.ZERO,"material":material_for(step,frames,0.18,data.modulate.a),"vertices":[],"uv":[],"colors":[]}
	var row:Dictionary=rows[key]
	for i in range(1,9):
		for j in [0,i,i%8+1]:
			var offset:Vector2=H.SURFACE_POINTS[j]+Vector2(16,16)
			row.vertices.append(pos+offset);row.uv.append((region.position+offset/32.0*region.size)/tex.get_size())
			row.colors.append(Color(data.modulate.r,data.modulate.g,data.modulate.b,H.display_elevation(profile[j])/176.0))
func wall(rows:Dictionary,view,p:Vector2i,d:Vector2i,upper_profile:PackedFloat32Array,lower_profile:PackedFloat32Array,waterfall:bool)->void:
	var center:=Vector2(p)*32.0+Vector2(16,16);var edge:=H.face_indices(d);var other:=H.face_indices(-d)
	var high:=int(upper_profile[0]);var low:=int(lower_profile[0]);var bands:=maxi(1,(high-low)/8)
	var tex:Texture2D=view.texture("height_face_rock")
	if tex==null:return
	var variant:=posmod(hash(p+d),maxi(1,tex.get_width()/32))*32
	var shade:=Color(0.77,0.73,0.70) if d.x==0 else Color(0.64,0.61,0.59)
	for i in range(2):
		var ia:int=edge[i];var ib:int=edge[i+1]
		var a:Vector2=center+H.SURFACE_POINTS[ia];var b:Vector2=center+H.SURFACE_POINTS[ib]
		var points:=PackedVector2Array([a,b,b,a])
		var top_a:=H.display_elevation(upper_profile[ia]);var top_b:=H.display_elevation(upper_profile[ib])
		var bottom_a:=H.display_elevation(lower_profile[other[2-i]]);var bottom_b:=H.display_elevation(lower_profile[other[1-i]])
		for band in range(bands):
			var f0:=float(band)/bands;var f1:=float(band+1)/bands;var h:=low+8*(band+1)
			var elev:=[lerpf(bottom_a,top_a,f1),lerpf(bottom_b,top_b,f1),lerpf(bottom_b,top_b,f0),lerpf(bottom_a,top_a,f0)]
			var rise:=maxf(1.0,(elev[0]+elev[1]-elev[2]-elev[3])*0.5)
			var uv:=Rect2(variant+i*16,0,16,minf(float(tex.get_height()),rise))
			quad(rows,tex,depth(h,0),d,Vector2.ZERO,1,0.18,1.0,points,elev,uv,shade)
			if waterfall:
				var water:Texture2D=view.texture("height_waterfall")
				if water!=null:quad(rows,water,depth(h,1),d,Vector2(32.0/water.get_width(),0),4,0.12,1.0,points,elev,Rect2(i*16,0,16,minf(float(water.get_height()),rise)),Color.WHITE)
func build_chunk(view,k:Vector2i)->void:
	remove_chunk(k)
	var layer:TileMapLayer=view.get_node("Terrain");var w=view.world
	var area:=Rect2i(k*view.SECTION_SIZE,Vector2i(view.SECTION_SIZE,view.SECTION_SIZE)).intersection(view.render_region)
	var rows:Dictionary={};var profiles:Dictionary={}
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var p:=Vector2i(x,y)
			if layer.get_cell_source_id(p)<0:continue
			if not profiles.has(p):profiles[p]=H.visual_profile(w,p)
			var profile:PackedFloat32Array=profiles[p];var h:=int(profile[0])
			top(rows,layer,p,profile)
			top(rows,view.snow_layer,p,profile,true)
			if h<=0:continue
			var fall:Vector2i=view.waterfall_candidates.get(p,Vector2i.ZERO)
			for d:Vector2i in DIRS:
				if not w.inside(p+d):continue # atlas seam, not a cliff into the void
				var low:=H.height(w,p+d)
				if h-low>H.MAX_WALK_RISE:
					if not profiles.has(p+d):profiles[p+d]=H.visual_profile(w,p+d)
					wall(rows,view,p,d,profile,profiles[p+d],fall==d)
	chunks[k]=upload_rows(rows,area);rebuild_count+=1
func upload_rows(rows:Dictionary,area:Rect2i)->Array[MeshInstance2D]:
	var nodes:Array[MeshInstance2D]=[]
	for row in rows.values():
		var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX)
		var vertices:=PackedVector2Array(row.vertices)
		if map_scale!=Vector2.ONE or map_offset!=Vector2.ZERO:
			for i in range(vertices.size()):vertices[i]=vertices[i]*map_scale+map_offset
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_TEX_UV]=PackedVector2Array(row.uv)
		arrays[Mesh.ARRAY_COLOR]=PackedColorArray(row.colors)
		var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var node:=MeshInstance2D.new();node.mesh=mesh;node.texture=row.texture;node.material=row.material;node.z_index=row.depth
		add_child(node)
		# Shader displacement is not reflected in the original planar AABB.
		# Use a bounded enclosing rect for any orbit of this chunk.
		var radius:=maxf((Vector2(area.end*32)*map_scale+map_offset).length(),(Vector2(area.position*32)*map_scale+map_offset).length())+H.MAX_DISPLAY_HEIGHT+64.0
		RenderingServer.canvas_item_set_custom_rect(node.get_canvas_item(),true,Rect2(-radius,-radius,radius*2.0,radius*2.0))
		if row.direction!=Vector2i.ZERO:
			node.set_meta("face_direction",Vector2(row.direction));faces.append(node)
			node.visible=Vector2(row.direction).rotated(last_yaw).y>0.0001
		nodes.append(node);triangles+=row.vertices.size()/3
	return nodes
