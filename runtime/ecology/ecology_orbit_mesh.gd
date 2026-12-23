extends Node2D
## Presentation-only chunk batches. The existing TileSet supplies every
## texel; the heightfield supplies every vertex elevation. One shader
## projects textured tops and vertical faces for arbitrary yaw/pitch.
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const Terrain=preload("res://runtime/ecology/ecology_terrain.gd")
const NativeTerrainRecord=preload("res://runtime/ecology/ecology_native_terrain_record.gd")
const NATIVE_DONOR_MASK:=1<<19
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
uniform float height_scale=1.0;
void vertex(){
    float elevation=COLOR.a*height_scale;
    vec2 v=VERTEX-vec2(16.0);
    VERTEX=vec2(v.x*basis.x-v.y*basis.y,(v.x*basis.y+v.y*basis.x)*pitch)+vec2(16.0)-vec2(0.0,elevation);
    COLOR.a=opacity;
    UV+=animation_step*floor(mod(TIME/animation_duration,animation_frames));
}
"""
var shader:Shader
static var common_shader:Shader
var materials:Dictionary={}
var tile_materials:Dictionary={}
var chunks:Dictionary={}
var dirty:Dictionary={}
var faces:Array[Node]=[]
var rebuild_count:=0
var triangles:=0
var last_yaw:=0.0
var last_pitch:=1.0
var map_scale:=Vector2.ONE
var map_offset:=Vector2.ZERO
var native_batches:=false
var native_records:=false
# One common mesh builder, with native packed top-face templates. The
# temporary templates contain only local geometry; world offsets are
# applied by Godot's packed-array transform rather than GDScript loops.
class PackedTop extends RefCounted:
	var vertices:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var colors:=PackedColorArray()
var packed_top_enabled:=true
var top_templates:Dictionary={}
var top_template_hits:=0
var top_template_misses:=0

# Bounded, detached native chunk residency. The active section registry
# remains the only draw owner; idle chunks never enter a depth submission.
const IDLE_CHUNK_LIMIT:=12
var retain_idle_chunks:=true
var idle_chunks:Dictionary={}
var chunk_signatures:Dictionary={}
var chunk_reuses:=0
var chunk_evictions:=0
# At most two inactive regional surfaces retain GPU resource references.
# On disk the same source arrays are reusable across process lifetimes.
const REGION_IDLE_LIMIT:=2
var region_residency:Dictionary={}
var region_key:Array=[]
var region_heights:=PackedByteArray()
var region_reuses:=0
static var disk_enabled:=true
static var disk_code_stamp:Array=[]
var disk_region:Dictionary={}
var disk_art:Dictionary={}
var disk_reuses:=0
var disk_writes:=0
var disk_write_usec:=0
static func disk_directory(key:Array)->String:
	# Derived geometry stays on the project drive, never in a save slot.
	return ProjectSettings.globalize_path("res://.godot/nextgen_terrain/"+str(key[0]).validate_filename())
static func texture_receipt(tex:Texture2D)->Array:
	var im:=tex.get_image()
	if im==null or im.is_empty():return []
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(im.get_data())
	return [im.get_size(),im.get_format(),h.finish().hex_encode()]
static func art_sources(view,ground_only:bool=false)->Dictionary:
	var out:Dictionary={};var ts:TileSet=view.get_node("Terrain").tile_set
	for i in range(ts.get_source_count()):
		var id:=ts.get_source_id(i);var source:=ts.get_source(id) as TileSetAtlasSource
		if source!=null and source.texture!=null:out["ground:"+str(id)]=source.texture
	if not ground_only:
		if is_instance_valid(view.snow_layer):out["snow"]=view.snow_layer.tile_set.get_source(0).texture
		for id in ["height_face_rock","height_waterfall"]:
			var tex:Texture2D=view.texture(id)
			if tex!=null:out[id]=tex
	return out
static func art_receipts(art:Dictionary)->Dictionary:
	var out:Dictionary={}
	for id in art:out[id]=texture_receipt(art[id])
	return out
static func disk_inputs(view)->Array:
	if disk_code_stamp.is_empty():
		for path in ["ecology_orbit_mesh.gd","ecology_terrain.gd","ecology_heightfield.gd","caterpie_lab.gd"]:
			disk_code_stamp.append(FileAccess.get_sha256("res://runtime/ecology/"+path))
	return [disk_code_stamp,art_receipts(art_sources(view,true))]
static func disk_read(path:String,limit:int)->Variant:
	if not FileAccess.file_exists(path):return null
	var f:=FileAccess.open_compressed(path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	if f==null or f.get_length()>limit:return null
	return f.get_var(false)
static func disk_write(path:String,value:Variant)->bool:
	var temp:=path+".pending"
	var f:=FileAccess.open_compressed(temp,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	if f==null:return false
	f.store_var(value,false);f.close()
	if FileAccess.file_exists(path) and DirAccess.remove_absolute(path)!=OK:return false
	return DirAccess.rename_absolute(temp,path)==OK
static func read_disk_region(view)->Dictionary:
	if not disk_enabled or DisplayServer.get_name()=="headless" or not view.embedded or not view.full_region_render():return {}
	var key:=region_identity(view);var dir:=disk_directory(key)
	var value:Variant=disk_read(dir+"/region.bin",16777216)
	if not value is Dictionary or value.get("key",[])!=key or value.get("inputs",[])!=disk_inputs(view) or not value.get("heights") is PackedByteArray or not value.get("chunks") is Dictionary:return {}
	if value.chunks.size()>ceili(float(view.world.map_width)/view.SECTION_SIZE)*ceili(float(view.world.map_height)/view.SECTION_SIZE):return {}
	for k in value.chunks:
		var record:Variant=value.chunks[k]
		if not k is Vector2i or not record is Array or record.size()!=2 or not record[0] is Array or record[0].size()!=8 or not record[0][2] is Rect2i or not record[0][7] is PackedInt32Array or record[0][7].size()!=record[0][2].get_area()*7:return {}
	value.directory=dir
	return value
func persist_region(records:Dictionary)->void:
	if disk_region.is_empty():return
	var start:=Time.get_ticks_usec();var dir:String=disk_region.directory
	if DirAccess.make_dir_recursive_absolute(dir)!=OK:return
	var previous:Dictionary=disk_region.get("chunks",{});var written:Dictionary={};var changed:=false
	for k in records:
		var sig:Array=records[k][0];var old:Array=previous.get(k,[]);var path:String=dir+"/%d_%d.mesh"%[k.x,k.y]
		if not old.is_empty() and old[0][2]==sig[2] and old[0][7]==sig[7] and height_neighborhood_equal(disk_region.heights,region_heights,sig[2],region_key[1]) and FileAccess.file_exists(path):written[k]=[sig,[]];continue
		var rows:Array=[]
		for row in records[k][1]:
			var art_id:String=""
			for id in disk_art:
				if disk_art[id]==row[1]:art_id=id;break
			if art_id=="":break
			var m:ShaderMaterial=row[2]
			rows.append([art_id,row[3],row[6],m.get_shader_parameter("animation_step"),m.get_shader_parameter("animation_frames"),m.get_shader_parameter("animation_duration"),m.get_shader_parameter("opacity"),row[4],row[5]])
		if rows.size()!=records[k][1].size():continue
		if disk_write(path,[disk_region.inputs,disk_region.art,sig[2],sig[7],height_window(region_heights,sig[2],region_key[1]),rows]):written[k]=[sig,[]];disk_writes+=1;changed=true
	if not changed and written.size()==previous.size() and disk_region.heights==region_heights:return
	var manifest:Dictionary={"key":region_key,"inputs":disk_region.inputs,"art":disk_region.art,"heights":region_heights,"chunks":written}
	if disk_write(dir+"/region.bin",manifest):
		for k in previous:
			if not written.has(k):DirAccess.remove_absolute(dir+"/%d_%d.mesh"%[k.x,k.y])
		manifest.directory=dir;disk_region=manifest
	disk_write_usec+=Time.get_ticks_usec()-start
static func height_window(heights:PackedByteArray,area:Rect2i,size:Vector2i)->PackedByteArray:
	var out:=PackedByteArray()
	if heights.is_empty():return out
	var rect:=area.grow(2).intersection(Rect2i(Vector2i.ZERO,size))
	for y in range(rect.position.y,rect.end.y):
		var start:=y*size.x+rect.position.x
		out.append_array(heights.slice(start,start+rect.size.x))
	return out
func disk_chunk(k:Vector2i,sig:Array)->Array:
	var value:Variant=disk_read(str(disk_region.get("directory",""))+"/%d_%d.mesh"%[k.x,k.y],67108864)
	if not value is Array or value.size()!=6 or value.slice(0,5)!=[disk_region.inputs,disk_region.art,sig[2],sig[7],height_window(region_heights,sig[2],region_key[1])]:return []
	var rows:Variant=value[5]
	if not rows is Array or rows.size()>128:return []
	var out:Array=[]
	for row in rows:
		if not row is Array or row.size()!=9 or not disk_art.has(row[0]) or not row[1] is int or not row[2] is Vector2 or not row[3] is Vector2 or not row[7] is Array or row[7].size()!=Mesh.ARRAY_MAX or not row[8] is AABB:return []
		var arrays:Array=row[7];var verts:Variant=arrays[Mesh.ARRAY_VERTEX]
		if not verts is PackedVector3Array or verts.is_empty() or verts.size()>500000 or verts.size()%3!=0 or not arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array or arrays[Mesh.ARRAY_TEX_UV].size()!=verts.size() or not arrays[Mesh.ARRAY_COLOR] is PackedColorArray or arrays[Mesh.ARRAY_COLOR].size()!=verts.size():return []
		var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		if mesh.get_surface_count()!=1:return []
		out.append([mesh,disk_art[row[0]],material_for(row[3],int(row[4]),float(row[5]),float(row[6])),row[1],arrays,row[8],row[2]])
	return out
static func region_identity(view,scale:Vector2=Vector2.ONE,offset:Vector2=Vector2.ZERO)->Array:
	var w=view.world
	return [w.get_meta("region_id",H.Atlas.ANCHOR),Vector2i(w.map_width,w.map_height),view.render_region,w.environment_enabled,w.totals.get("world_geography_v3",false),Terrain.palette_name(w.get_meta("regional_climate",{}).get("biome","forest")),w.totals.get("natural_landforms_v2",false),scale,offset,w.rng.seed,H.enabled(w),w.totals.get(H.Atlas.PlanGeo.VERSION,false),w.totals.get("kanto_regional_ecology_v1",false)]
func retain_region()->void:
	if region_key.is_empty() or chunks.is_empty():return
	var records:Dictionary={}
	for k in chunks:
		if dirty.has(k) or not chunk_signatures.has(k):continue
		var rows:Array=[]
		for n in chunks[k]:
			if not is_instance_valid(n) or n.is_queued_for_deletion() or not n is NativeTerrainRecord:continue
			rows.append([n.mesh,n.texture,n.material,n.z_index,n.get_meta("orbit_mesh_arrays"),n.get_meta("orbit_world_bounds"),n.get_meta("face_direction",Vector2.ZERO)])
		if rows.size()==chunks[k].size():records[k]=[chunk_signatures[k],rows]
	if records.is_empty():return
	persist_region(records)
	region_residency.erase(region_key)
	region_residency[region_key]={"chunks":records,"heights":region_heights}
	while region_residency.size()>REGION_IDLE_LIMIT:region_residency.erase(region_residency.keys()[0])
static func height_neighborhood_equal(old:PackedByteArray,current:PackedByteArray,area:Rect2i,size:Vector2i)->bool:
	if old.size()!=current.size():return false
	if old.is_empty():return true
	var rect:=area.grow(2).intersection(Rect2i(Vector2i.ZERO,size))
	for y in range(rect.position.y,rect.end.y):
		var start:=y*size.x+rect.position.x
		if old.slice(start,start+rect.size.x)!=current.slice(start,start+rect.size.x):return false
	return true
func restore_region_chunk(k:Vector2i,record:Array,signature:Array)->void:
	var nodes:Array[Node]=[]
	for row in record[1]:
		var n:=NativeTerrainRecord.new();n.mesh=row[0];n.texture=row[1];n.material=row[2];n.z_index=row[3]
		n.set_meta("orbit_mesh_arrays",row[4]);n.set_meta("orbit_mesh_revision",n.mesh.get_instance_id());n.set_meta("orbit_world_bounds",row[5])
		if row[6]!=Vector2.ZERO:n.set_meta("face_direction",row[6]);faces.append(n)
		add_child(n);nodes.append(n);triangles+=row[4][Mesh.ARRAY_VERTEX].size()/3
	chunks[k]=nodes;chunk_signatures[k]=signature;region_reuses+=1
func discard_idle(k:Vector2i)->void:
	if not idle_chunks.has(k):return
	for n in idle_chunks[k].nodes:
		if is_instance_valid(n):n.free()
	idle_chunks.erase(k)
	chunk_evictions+=1
func park_chunk(k:Vector2i)->void:
	discard_idle(k)
	var nodes:Array=chunks[k]
	for n in nodes:
		faces.erase(n)
		n.hide();remove_child(n)
	idle_chunks[k]={"nodes":nodes,"signature":chunk_signatures[k]}
	chunks.erase(k);chunk_signatures.erase(k)
	while idle_chunks.size()>IDLE_CHUNK_LIMIT:discard_idle(idle_chunks.keys()[0])
func restore_chunk(k:Vector2i)->void:
	var row:Dictionary=idle_chunks[k]
	chunks[k]=row.nodes;chunk_signatures[k]=row.signature
	idle_chunks.erase(k)
	for n in row.nodes:
		add_child(n)
		if n.has_meta("face_direction"):
			faces.append(n)
			var d:Vector2=n.get_meta("face_direction")
			n.visible=d.rotated(last_yaw).y>0.0001
		else:n.show()
	chunk_reuses+=1
func cached_ground_row(view,k:Vector2i,atlas:TileSet)->Array:
	if not retain_idle_chunks or not idle_chunks.has(k):return []
	var sig:Array=idle_chunks[k].signature
	if sig[0]!=view.presentation_owner_id() or sig[1]!=view.world.totals.get("surface_height_revision",0) or sig[3]!=atlas.get_instance_id():return []
	return sig
func chunk_signature(view,k:Vector2i,atlas:TileSet)->Array:
	var area:=Rect2i(k*view.SECTION_SIZE,Vector2i.ONE*view.SECTION_SIZE).intersection(view.render_region)
	var values:=PackedInt32Array()
	values.resize(area.get_area()*7)
	var i:=0
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var p:=Vector2i(x,y)
			var q:Vector4i=view.native_ground_specs.get(p,Vector4i(-1,0,0,0))
			var snow:Vector2i=view.snow_drawn.get(p,Vector2i(-1,0))
			values[i]=q.x;values[i+1]=q.y;values[i+2]=q.z;values[i+3]=q.w
			values[i+4]=DIRS.find(view.waterfall_candidates.get(p,Vector2i.ZERO))+1
			values[i+5]=snow.x;values[i+6]=snow.y;i+=7
	# The revision covers edits and their two-cell corner influence.
	# The immutable base belongs to the same live world.
	return signature_from_rows(view,area,atlas,values)
func signature_from_rows(view,area:Rect2i,atlas:TileSet,values:PackedInt32Array)->Array:
	return [view.presentation_owner_id(),view.world.totals.get("surface_height_revision",0),area,atlas.get_instance_id(),view.snow_layer.tile_set.get_instance_id() if is_instance_valid(view.snow_layer) else 0,map_scale,map_offset,values]
func _exit_tree()->void:
	retain_region()
	for k in idle_chunks.keys():discard_idle(k)

func batch_depth(z:int)->int:
	# Native depth stores real elevation per vertex; only the layer bias
	# distinguishes coplanar snow, rock, water and ground.
	return DEPTH_BASE+posmod(z-DEPTH_BASE,DEPTH_STEP) if native_batches else z
func _ready()->void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	if common_shader==null:common_shader=Shader.new();common_shader.code=SHADER_CODE
	shader=common_shader
static func depth(h:float,bias:int=0)->int:
	return DEPTH_BASE+clampi(floori(h/8.0),0,20)*DEPTH_STEP+bias
func material_for(step:Vector2,frames:int,duration:float,opacity:float)->ShaderMaterial:
	var key:=[step,frames,duration,opacity]
	if not materials.has(key):
		var m:=ShaderMaterial.new();m.shader=shader
		m.set_shader_parameter("animation_step",step);m.set_shader_parameter("animation_frames",float(frames));m.set_shader_parameter("animation_duration",duration);m.set_shader_parameter("opacity",opacity)
		m.set_shader_parameter("basis",Vector2(cos(last_yaw),sin(last_yaw)));m.set_shader_parameter("pitch",last_pitch)
		m.set_shader_parameter("height_scale",float(H.MAX_DISPLAY_HEIGHT))
		materials[key]=m
	return materials[key]
func set_pose(yaw:float,pitch:float)->void:
	if yaw==last_yaw and pitch==last_pitch:return
	var old_basis:=Vector2(cos(last_yaw),sin(last_yaw))
	last_yaw=yaw;last_pitch=pitch
	var basis:=Vector2(cos(yaw),sin(yaw))
	if not native_records:
		for m:ShaderMaterial in materials.values():
			m.set_shader_parameter("basis",basis);m.set_shader_parameter("pitch",pitch)
	# All cliff normals are cardinal. Their visibility changes only at a
	# facing boundary, not at every incremental yaw update.
	var old_facing:=Vector2(old_basis.y,old_basis.x)
	var facing:=Vector2(basis.y,basis.x)
	if not native_records and DIRS.any(func(d):return (Vector2(d).dot(old_facing)>0.0001)!=(Vector2(d).dot(facing)>0.0001)):
		for node in faces:
			if not is_instance_valid(node):continue
			var d:Vector2=node.get_meta("face_direction")
			node.visible=d.dot(facing)>0.0001
func mark(k:Vector2i)->void:dirty[k]=true
func mark_cell(p:Vector2i,size:int)->void:mark(Vector2i(floori(float(p.x)/size),floori(float(p.y)/size)))
func remove_chunk(k:Vector2i)->void:
	for node in chunks.get(k,[]):
		faces.erase(node);node.queue_free();node.hide()
	chunks.erase(k);chunk_signatures.erase(k)
func clear_chunks()->void:
	for k in chunks.keys():remove_chunk(k)
	for k in idle_chunks.keys():discard_idle(k)
	chunk_signatures.clear();dirty.clear()
func sync(view)->void:
	if dirty.is_empty() and view.has_method("full_region_render") and view.full_region_render() and chunks.size()==view.loaded_sections.size() and idle_chunks.is_empty():return
	var direct:bool=view.has_method("direct_terrain_active") and view.direct_terrain_active()
	var atlas:TileSet=view.get_node("Terrain").tile_set if direct else null
	var resident:bool=retain_idle_chunks and direct and native_batches
	if not resident:
		for k in idle_chunks.keys():discard_idle(k)
		chunk_signatures.clear()
	for k in chunks.keys():
		if view.loaded_sections.has(k):continue
		if resident and chunk_signatures.has(k):park_chunk(k)
		else:remove_chunk(k)
	for k in view.loaded_sections:
		if not chunks.has(k):dirty[k]=true
	var heights:=H.grid(view.world) if not dirty.is_empty() and H.enabled(view.world) else PackedByteArray()
	var prior:Dictionary={};var same_heights:=false
	if resident and native_records and view.full_region_render() and view.embedded:
		if region_key.is_empty():
			region_residency=view.terrain_region_residency;region_key=region_identity(view,map_scale,map_offset)
			prior=region_residency.get(region_key,{});region_residency.erase(region_key)
			if disk_enabled and map_scale==Vector2.ONE and map_offset==Vector2.ZERO:
				disk_art=art_sources(view);var art:=art_receipts(disk_art)
				disk_region=prior if prior.has("directory") else read_disk_region(view)
				if disk_region.is_empty() or disk_region.get("art",{})!=art:
					if prior.has("directory"):prior={}
					disk_region={"directory":disk_directory(region_key),"inputs":disk_inputs(view),"art":art,"heights":PackedByteArray(),"chunks":{}}
				elif prior.is_empty():prior=disk_region
			if not prior.is_empty():same_heights=prior.heights==heights
		if not dirty.is_empty():region_heights=heights
	var profile_memo:Variant={} if view.world.get_meta("exact_render_profile_memo",true) else null
	packed_top_enabled=bool(view.world.get_meta("native_packed_top",true))
	top_templates.clear()
	for k:Vector2i in dirty.keys():
		if not view.loaded_sections.has(k):continue
		if resident:
			if not chunks.has(k) and not prior.is_empty() and prior.chunks.has(k):
				var record:Array=prior.chunks[k];var old:Array=record[0];var current:=chunk_signature(view,k,atlas)
				if old[2]==current[2] and old[7]==current[7] and (same_heights or height_neighborhood_equal(prior.heights,heights,current[2],region_key[1])):
					if record[1].is_empty() and prior.has("directory"):
						var rows:=disk_chunk(k,current)
						if not rows.is_empty():restore_region_chunk(k,[old,rows],current);disk_reuses+=1;continue
						disk_region.chunks.erase(k)
					elif not record[1].is_empty():restore_region_chunk(k,record,current);continue
			# A new chunk already reads every source row. Derive its
			# exact residency receipt in that pass, not a second scan.
			if not chunks.has(k) and not idle_chunks.has(k):
				build_chunk(view,k,direct,atlas,profile_memo,heights,true)
				continue
			var signature:=chunk_signature(view,k,atlas)
			if chunks.has(k) and chunk_signatures.get(k,[])==signature:continue
			if idle_chunks.has(k):
				if idle_chunks[k].signature==signature:
					restore_chunk(k);continue
				discard_idle(k)
			build_chunk(view,k,direct,atlas,profile_memo,heights);chunk_signatures[k]=signature
		else:build_chunk(view,k,direct,atlas,profile_memo,heights)
	dirty.clear()
	top_templates.clear()
func quad(rows:Dictionary,tex:Texture2D,z:int,d:Vector2i,step:Vector2,frames:int,duration:float,opacity:float,points:PackedVector2Array,elev:Array,rect:Rect2,tint:Color)->void:
	if tex==null or rect.size.x<=0.0 or rect.size.y<=0.0:return
	z=batch_depth(z)
	var key:=[tex.get_instance_id(),z,d,step,frames,duration,opacity]
	if not rows.has(key):rows[key]={"texture":tex,"depth":z,"direction":d,"material":material_for(step,frames,duration,opacity),"vertices":[],"uv":[],"colors":[]}
	var row:Dictionary=rows[key]
	var uv:=[rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
	var size:=Vector2(tex.get_size())
	# Six vertices per quad. Elevation is a vertex attribute, not a node.
	for i in [0,1,2,0,2,3]:
		row.vertices.append(points[i]);row.uv.append(Vector2(uv[i])/size)
		row.colors.append(Color(tint.r,tint.g,tint.b,float(elev[i])/H.MAX_DISPLAY_HEIGHT))
func top(rows:Dictionary,layer:TileMapLayer,p:Vector2i,profile:PackedFloat32Array,overlay:bool=false)->void:
	if not is_instance_valid(layer):return
	var id:=layer.get_cell_source_id(p)
	if id<0:return
	top_spec(rows,layer.tile_set,id,layer.get_cell_atlas_coords(p),layer.get_cell_alternative_tile(p),p,profile,overlay)
func top_spec(rows:Dictionary,tileset:TileSet,id:int,tile:Vector2i,alt:int,p:Vector2i,profile:PackedFloat32Array,overlay:bool=false)->void:
	var key:=[tileset.get_instance_id(),id,tile,alt]
	if not tile_materials.has(key):
		var atlas:=tileset.get_source(id) as TileSetAtlasSource
		if atlas==null:return
		var data:=atlas.get_tile_data(tile,alt)
		if data==null:return
		var tex:=atlas.texture;var region:=Rect2(atlas.get_tile_texture_region(tile,0));var frames:=atlas.get_tile_animation_frames_count(tile)
		var step:=Vector2.ZERO
		if frames>1:step=(Vector2(atlas.get_tile_texture_region(tile,1).position)-region.position)/tex.get_size()
		tile_materials[key]={"tex":tex,"region":region,"frames":frames,"step":step,"tint":data.modulate,"size":Vector2(tex.get_size())}
	var desc:Dictionary=tile_materials[key]
	var tex:Texture2D=desc.tex;var region:Rect2=desc.region;var frames:int=desc.frames;var step:Vector2=desc.step;var tint:Color=desc.tint;var size:Vector2=desc.size
	var pos:=Vector2(p)*32.0;var h:=profile[0];var lift:=H.display_elevation(h)
	var flat:=true
	var z_index:=batch_depth(depth(h,4 if overlay else 2))
	# Atlas previews may map a half-resolution region to the same geographic
	# extent. Repeat the donor ground texels rather than enlarging them.
	# Water/snow autotiles keep their actual shore masks.
	var resample:=map_scale!=Vector2.ONE and not overlay and (id!=0 or tile.x<2)
	if packed_top_enabled and native_batches and native_records and map_scale==Vector2.ONE and map_offset==Vector2.ZERO:
		var batch_key:=[tex.get_instance_id(),z_index,Vector2i.ZERO,step,frames,0.18,tint.a]
		if not rows.has(batch_key):rows[batch_key]={"texture":tex,"depth":z_index,"direction":Vector2i.ZERO,"material":material_for(step,frames,0.18,tint.a),"packed":PackedTop.new()}
		var packed:PackedTop=rows[batch_key].packed
		var template_key:=[key,profile]
		var template:PackedTop=top_templates.get(template_key)
		if template==null:
			template=PackedTop.new()
			for z in profile:
				if not is_equal_approx(z,h):flat=false;break
			if flat:
				var points:=[Vector2.ZERO,Vector2(32,0),Vector2(32,32),Vector2(0,32)]
				var uvs:=[region.position,Vector2(region.end.x,region.position.y),region.end,Vector2(region.position.x,region.end.y)]
				var color:=Color(tint.r,tint.g,tint.b,lift/H.MAX_DISPLAY_HEIGHT)
				for i in [0,1,2,0,2,3]:
					var q:Vector2=points[i]
					template.vertices.append(Vector3(q.x,q.y,color.a*H.MAX_DISPLAY_HEIGHT));template.uv.append(Vector2(uvs[i])/size);template.colors.append(color)
			else:
				for i in range(1,9):
					for j in [0,i,i%8+1]:
						var q:Vector2=H.SURFACE_POINTS[j]+Vector2(16,16)
						var color:=Color(tint.r,tint.g,tint.b,H.display_elevation(profile[j])/H.MAX_DISPLAY_HEIGHT)
						template.vertices.append(Vector3(q.x,q.y,color.a*H.MAX_DISPLAY_HEIGHT));template.uv.append((region.position+q/32.0*region.size)/size);template.colors.append(color)
			top_templates[template_key]=template;top_template_misses+=1
		else:top_template_hits+=1
		packed.vertices.append_array(Transform3D(Basis.IDENTITY,Vector3(pos.x,pos.y,0))*template.vertices)
		packed.uv.append_array(template.uv);packed.colors.append_array(template.colors)
		return
	for z in profile:
		if not is_equal_approx(z,h):flat=false;break
	if flat and not resample:
		quad(rows,tex,z_index,Vector2i.ZERO,step,frames,0.18,tint.a,PackedVector2Array([pos,pos+Vector2(32,0),pos+Vector2(32,32),pos+Vector2(0,32)]),[lift,lift,lift,lift],region,tint);return
	var batch_key:=[tex.get_instance_id(),z_index,Vector2i.ZERO,step,frames,0.18,tint.a]
	if not rows.has(batch_key):rows[batch_key]={"texture":tex,"depth":z_index,"direction":Vector2i.ZERO,"material":material_for(step,frames,0.18,tint.a),"vertices":[],"uv":[],"colors":[]}
	var row:Dictionary=rows[batch_key]
	for i in range(1,9):
		var midpoint:Vector2=(H.SURFACE_POINTS[i]+H.SURFACE_POINTS[i%8+1])/3.0+Vector2(16,16)
		var origin:=Vector2(floorf(midpoint.x/16.0)*16.0 if map_scale.x>1.0 else 0.0,floorf(midpoint.y/16.0)*16.0 if map_scale.y>1.0 else 0.0)
		for j in [0,i,i%8+1]:
			var offset:Vector2=H.SURFACE_POINTS[j]+Vector2(16,16)
			var uv_offset:Vector2=(offset-origin)*map_scale if resample else offset
			row.vertices.append(pos+offset);row.uv.append((region.position+uv_offset/32.0*region.size)/size)
			row.colors.append(Color(tint.r,tint.g,tint.b,H.display_elevation(profile[j])/H.MAX_DISPLAY_HEIGHT))
func wall(rows:Dictionary,view,p:Vector2i,d:Vector2i,upper_profile:PackedFloat32Array,lower_profile:PackedFloat32Array,waterfall:bool)->void:
	var center:=Vector2(p)*32.0+Vector2(16,16);var edge:=H.face_indices(d);var other:=H.face_indices(-d)
	var high:=int(upper_profile[0]);var low:=int(lower_profile[0]);var bands:=maxi(1,(high-low)/8)
	var tex:Texture2D=view.texture("height_face_rock")
	if tex==null:return
	var variants:=maxi(1,tex.get_width()/32)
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
			# Repeat native rock courses rather than stretch the original art
			# over the enlarged cliff. Water uses the same vertical segments.
			var courses:=maxi(1,ceili(rise/32.0))
			for course in range(courses):
				var t0:=float(course)/courses;var t1:=float(course+1)/courses
				var z:=[lerpf(elev[3],elev[0],t1),lerpf(elev[2],elev[1],t1),lerpf(elev[2],elev[1],t0),lerpf(elev[3],elev[0],t0)]
				# Coherent geological courses, with irregular boundaries instead
				# of a repeated peak silhouette on every half-tile.
				var stratum:=floori((z[0]+z[1])*0.5/48.0)
				var lateral:=p.x if d.y!=0 else p.y
				var patch:=floori(float(lateral+posmod(hash(Vector2i(stratum,p.x*d.x+p.y*d.y)),3))/3.0)
				var course_variant:=posmod(hash(Vector3i(patch,stratum,p.x*d.x+p.y*d.y)),variants)*32
				var uv:=Rect2(course_variant+i*16,0,16,minf(float(tex.get_height()),rise/courses))
				quad(rows,tex,depth(h,0),d,Vector2.ZERO,1,0.18,1.0,points,z,uv,shade)
				if waterfall:
					var water:Texture2D=view.texture("height_waterfall")
					if water!=null:quad(rows,water,depth(h,1),d,Vector2(32.0/water.get_width(),0),4,0.12,1.0,points,z,Rect2(i*16,0,16,minf(float(water.get_height()),rise/courses)),Color.WHITE)
func build_chunk(view,k:Vector2i,packed:bool=false,active_atlas:TileSet=null,profile_memo:Variant=null,base:PackedByteArray=PackedByteArray(),capture_signature:bool=false)->void:
	remove_chunk(k)
	var layer:TileMapLayer=null if packed else view.get_node("Terrain")
	var tileset:TileSet=active_atlas if active_atlas!=null else view.tileset if packed else layer.tile_set
	var w=view.world
	var area:=Rect2i(k*view.SECTION_SIZE,Vector2i(view.SECTION_SIZE,view.SECTION_SIZE)).intersection(view.render_region)
	var rows:Dictionary={};var profiles:Dictionary={}
	var signature_rows:=PackedInt32Array()
	var signature_cursor:=0
	if capture_signature:signature_rows.resize(area.get_area()*7)
	if base.is_empty() and H.enabled(w):base=H.grid(w)
	var edits:Dictionary={}
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var p:=Vector2i(x,y)
			if not packed and layer.get_cell_source_id(p)<0:continue
			if not profiles.has(p):profiles[p]=H.visual_profile(w,p,base,edits,profile_memo)
			var profile:PackedFloat32Array=profiles[p];var h:=int(profile[0])
			var fall:=Vector2i.ZERO
			if packed:
				var q:Vector4i
				if active_atlas!=null:
					q=view.native_ground_specs.get(p,Vector4i(-1,0,0,0))
					fall=view.waterfall_candidates.get(p,Vector2i.ZERO)
					var snow:Vector2i=view.snow_drawn.get(p,Vector2i(-1,0))
					if capture_signature:
						signature_rows[signature_cursor]=q.x;signature_rows[signature_cursor+1]=q.y
						signature_rows[signature_cursor+2]=q.z;signature_rows[signature_cursor+3]=q.w
						signature_rows[signature_cursor+4]=DIRS.find(fall)+1
						signature_rows[signature_cursor+5]=snow.x;signature_rows[signature_cursor+6]=snow.y
						signature_cursor+=7
					if q.x<0:continue
					top_spec(rows,tileset,q.x,Vector2i(q.y,0),q.z,p,profile)
					if snow.x>=0 and is_instance_valid(view.snow_layer):
						top_spec(rows,view.snow_layer.tile_set,0,Vector2i(snow.x,0),snow.y,p,profile,true)
				else:
					var spec:Array=view.spec_at(p)
					if spec[0]<0:continue
					Terrain.apply_material(tileset,spec)
					top_spec(rows,tileset,spec[0],Vector2i(spec[1],0),spec[2],p,profile)
					if spec[4]>0:fall=DIRS[spec[4]-1]
			else:
				top(rows,layer,p,profile)
				top(rows,view.snow_layer,p,profile,true)
				fall=view.waterfall_candidates.get(p,Vector2i.ZERO)
			if h<=0:continue
			for d:Vector2i in DIRS:
				var neighbor:=p+d
				if not w.inside(neighbor):continue # atlas seam, not a cliff into the void
				var low:int=base[neighbor.y*w.map_width+neighbor.x] if not base.is_empty() else 0
				if h-low>H.MAX_WALK_RISE:
					if not profiles.has(p+d):profiles[p+d]=H.visual_profile(w,p+d,base,edits,profile_memo)
					wall(rows,view,p,d,profile,profiles[p+d],fall==d)
	chunks[k]=upload_rows(rows,area);rebuild_count+=1
	if capture_signature:chunk_signatures[k]=signature_from_rows(view,area,tileset,signature_rows)
func upload_rows(rows:Dictionary,area:Rect2i)->Array[Node]:
	var nodes:Array[Node]=[]
	var transformed:=map_scale!=Vector2.ONE or map_offset!=Vector2.ZERO
	var lo:=Vector2(area.position*32)*map_scale+map_offset
	var hi:=Vector2(area.end*32)*map_scale+map_offset
	var a:=lo-Vector2(16,16);var b:=hi-Vector2(16,16)
	var bounds:=AABB(Vector3(a.x,a.y,0.0),Vector3(b.x-a.x,b.y-a.y,H.MAX_DISPLAY_HEIGHT))
	var radius:=maxf(lo.length(),hi.length())+H.MAX_DISPLAY_HEIGHT+64.0
	for row in rows.values():
		var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX)
		if row.has("packed"):
			var packed:PackedTop=row.packed
			arrays[Mesh.ARRAY_VERTEX]=packed.vertices;arrays[Mesh.ARRAY_TEX_UV]=packed.uv;arrays[Mesh.ARRAY_COLOR]=packed.colors
		else:
			arrays[Mesh.ARRAY_TEX_UV]=PackedVector2Array(row.uv)
			arrays[Mesh.ARRAY_COLOR]=PackedColorArray(row.colors)
			if native_batches:
				# Native vertices are emitted once from the common geometry.
				# No intermediate packed 2D array or second transform pass.
				var physical:=PackedVector3Array();physical.resize(row.vertices.size())
				var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
				for i in range(row.vertices.size()):
					var p:Vector2=row.vertices[i]
					if transformed:p=p*map_scale+map_offset
					physical[i]=Vector3(p.x,p.y,colors[i].a*H.MAX_DISPLAY_HEIGHT)
				arrays[Mesh.ARRAY_VERTEX]=physical
			else:
				var vertices:=PackedVector2Array(row.vertices)
				if transformed:
					for i in range(vertices.size()):vertices[i]=vertices[i]*map_scale+map_offset
				arrays[Mesh.ARRAY_VERTEX]=vertices
		var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var node:Node=NativeTerrainRecord.new() if native_batches and native_records else MeshInstance2D.new()
		node.mesh=mesh;node.texture=row.texture;node.material=row.material;node.z_index=row.depth
		if native_batches and node is CanvasItem:node.visibility_layer=NATIVE_DONOR_MASK
		# The depth bridge consumes the exact CPU upload arrays. Reading them
		# back from RenderingServer for every new batch stalls the GPU queue.
		node.set_meta("orbit_mesh_arrays",arrays)
		node.set_meta("orbit_mesh_revision",mesh.get_instance_id())
		# One conservative world-space section bound for both camera and light.
		node.set_meta("orbit_world_bounds",bounds)
		add_child(node)
		# Shader displacement is not reflected in the original planar AABB.
		# Use a bounded enclosing rect for any orbit of this chunk.
		if node is CanvasItem:RenderingServer.canvas_item_set_custom_rect(node.get_canvas_item(),true,Rect2(-radius,-radius,radius*2.0,radius*2.0))
		if row.direction!=Vector2i.ZERO:
			node.set_meta("face_direction",Vector2(row.direction));faces.append(node)
			if not native_records:node.visible=Vector2(row.direction).rotated(last_yaw).y>0.0001
		nodes.append(node);triangles+=arrays[Mesh.ARRAY_VERTEX].size()/3
	return nodes
