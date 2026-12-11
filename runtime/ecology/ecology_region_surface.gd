extends Node2D
## Read-only regional boundary strip. The existing region worker obtains
## the authoritative native terrain; the same OrbitMesh renders it here.
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const Terrain=preload("res://runtime/ecology/ecology_terrain.gd")
const MeshView=preload("res://runtime/ecology/ecology_orbit_mesh.gd")
const Buildings=preload("res://runtime/ecology/ecology_buildings.gd")
const BuildingOrbit=preload("res://runtime/ecology/ecology_building_orbit.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const SECTION_SIZE:=16
class SurfaceData extends RefCounted:
	var map_width:int
	var map_height:int
	var environment_enabled:=true
	var expanded_formal_kanto:=true
	var totals:Dictionary={}
	var resources:Dictionary={}
	func pos(p:Array)->Vector2i:return Vector2i(int(p[0]),int(p[1]))
	func inside(p:Vector2i)->bool:return p.x>=0 and p.y>=0 and p.x<map_width and p.y<map_height
	func key(p:Vector2i)->String:return "%d,%d"%[p.x,p.y]
var world:SurfaceData
var owner_view:Node2D
var render_region:Rect2i
var snow_layer:TileMapLayer
var waterfall_candidates:Dictionary={}
var tiles:TileMapLayer
var mesh:Node2D
var seam:Node2D
var decor:Array=[]
var structures:Array=[]
var bodies:Array=[]
var region_scale:=Vector2.ONE
var region_offset:=Vector2.ZERO
var specs:PackedByteArray
var remaining:Array[Vector2i]=[]
var projected_pose:=Vector2(INF,INF)
static func rect_data(r:Rect2i)->Array:return [r.position.x,r.position.y,r.size.x,r.size.y]
static func as_rect(a:Array)->Rect2i:return Rect2i(int(a[0]),int(a[1]),int(a[2]),int(a[3])) if a.size()==4 else Rect2i()
static func capture(w,requested:Array)->Dictionary:
	var bounds:=Rect2i(0,0,w.map_width,w.map_height);var area:=as_rect(requested).intersection(bounds)
	if not area.has_area() or area.get_area()>32768:return {}
	var bytes:=PackedByteArray();bytes.resize(area.get_area()*5)
	var flags:Dictionary={}
	for flag in [H.VERSION,H.LANDFORMS,H.ESCARPMENTS,H.RIDGE_RELIEF,H.Atlas.GEOGRAPHY]:flags[flag]=bool(w.totals.get(flag,false))
	# Presentation direction is not an ecological field and is never saved.
	var was_continuous:bool=H.continuous_view(w);w.set_meta("presentation_continuous",true)
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var p:=Vector2i(x,y);var at:=((y-area.position.y)*area.size.x+x-area.position.x)*5
			var material:=Terrain.ground_spec(w,p,flags[H.LANDFORMS],flags[H.Atlas.GEOGRAPHY],true)
			for i in range(4):bytes[at+i]=int(material[i])
			if w.water_cells.has(w.key(p)) and H.height(w,p)>H.MAX_WALK_RISE and w.Entities.liquid_at(w,p):
				var d:=H.down(w,p)
				if d!=Vector2i.ZERO and w.inside(p+d) and H.height(w,p)-H.height(w,p+d)>H.MAX_WALK_RISE:bytes[at+4]=MeshView.DIRS.find(d)+1
	var anchors:Array=[]
	for r in w.resources.values():
		if r.kind not in ["tree","grass","shrub","rock"] or not r.has("environment"):continue
		var p:Vector2i=w.pos(r.cell)
		if not area.has_point(p):continue
		var art:String=w.Entities.art(r);var dim:=Vector2(32,32)
		if art=="":continue
		match r.kind:
			"tree":
				var size:float=w.Entities.tree_size(r)
				dim=Vector2(w.Entities.width(r),w.Entities.height(r)) if r.environment.health>0 else Vector2(26,18)*size
				if art=="env17_dead_tree":dim=Vector2(24,48)*size
			"grass","shrub":dim=w.Entities.cover_geometry(r)
			"rock":
				dim=Vector2.ONE*22.0*float(r.environment.size)
				if art.begins_with("env4_ridge_"):dim=Vector2(32,32)
				if r.environment.health<=0:dim*=Vector2(0.8,0.45)
		anchors.append({"id":r.id,"cell":[p.x,p.y],"art":art,"size":[dim.x,dim.y],"health":r.environment.health})
	var built:Array=[];var residents:Array=[]
	for r in w.resources.values():
		if r.kind=="structure" and area.grow(1).has_point(w.pos(r.cell)):
			built.append({"resource":r.duplicate(true),"art":Buildings.art(r,w.minute)})
	# A read-only sample of real materialized individuals, never a new
	# actor, animation clock or population expansion in the dormant region.
	for a in w.animals.values():
		if a.has("underground") or not area.has_point(w.pos(a.cell)) or not w.visible_body(a):continue
		var at:Vector3=w.SpatialMotion.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),w.SpatialMotion.airborne(a))
		var v:Vector3=w.SpatialMotion.volume(a)
		residents.append({"id":a.uid,"at":[at.x,at.y,at.z],"asset":"egg" if a.is_egg else Profiles.asset(a),"direction":int(a.direction),"height":maxf(10.0,v.y*2.0),"alive":a.alive})
	w.set_meta("presentation_continuous",was_continuous)
	return {"area":rect_data(area),"size":[w.map_width,w.map_height],"id":str(w.get_meta("region_id",H.Atlas.ANCHOR)),"flags":flags,"biome":str(w.get_meta("regional_climate",{}).get("biome","forest")),"environment":w.environment_enabled,"heights":Marshalls.raw_to_base64(H.grid(w).compress(FileAccess.COMPRESSION_GZIP)),"specs":Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_GZIP)),"anchors":anchors,"structures":built,"bodies":residents}
func initialize(view:Node2D,payload:Dictionary,offset:Vector2,scale:Vector2)->bool:
	owner_view=view;render_region=as_rect(payload.get("area",[]))
	region_offset=offset;region_scale=scale
	var size:Array=payload.get("size",[])
	if size.size()!=2 or not render_region.has_area():return false
	world=SurfaceData.new();world.map_width=int(size[0]);world.map_height=int(size[1]);world.totals=payload.flags.duplicate();world.environment_enabled=payload.environment
	var h:=Marshalls.base64_to_raw(payload.heights).decompress_dynamic(world.map_width*world.map_height,FileAccess.COMPRESSION_GZIP)
	specs=Marshalls.base64_to_raw(payload.specs).decompress_dynamic(render_region.get_area()*5,FileAccess.COMPRESSION_GZIP)
	if h.size()!=world.map_width*world.map_height or specs.size()!=render_region.get_area()*5:return false
	world.set_meta("region_id",payload.id);world.set_meta("presentation_continuous",true)
	var signature:=[payload.id,world.map_width,world.map_height,world.totals[H.LANDFORMS],world.totals[H.Atlas.GEOGRAPHY],world.totals[H.ESCARPMENTS],world.totals[H.RIDGE_RELIEF]]
	world.set_meta("surface_height_cache",{"signature":signature,"values":h})
	var art:Dictionary=owner_view.terrain_art(world.totals[H.Atlas.GEOGRAPHY],payload.biome,world.environment_enabled,world.totals[H.LANDFORMS])
	tiles=TileMapLayer.new();tiles.name="Terrain";tiles.tile_set=art.tileset;tiles.hide();add_child(tiles)
	mesh=MeshView.new();mesh.name="ProjectedStrip";mesh.map_scale=scale;mesh.map_offset=offset;add_child(mesh)
	seam=MeshView.new();seam.name="RealBoundaryFaces";add_child(seam);build_seam(offset,scale)
	for row in payload.get("anchors",[]):
		var p:=Vector2i(int(row.cell[0]),int(row.cell[1]));var tex:=texture(row.art)
		if tex==null:continue
		var s:=Sprite2D.new();s.texture=tex;s.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		var dim:=Vector2(float(row.size[0]),float(row.size[1]))*scale.x
		s.scale=dim/Vector2(tex.get_size());s.z_index=MeshView.depth(H.height(world,p),7)
		s.self_modulate=Color(1,0.76+0.24*float(row.health)/100.0,0.7+0.3*float(row.health)/100.0)
		add_child(s);decor.append({"node":s,"id":row.id,"plane":(Vector2(p)*32.0+Vector2(16,16))*scale+offset-Vector2(16,16),"lift":H.display_height(world,p)+dim.y/2.0})
	for row in payload.get("structures",[]):world.resources[row.resource.id]=row.resource
	for row in payload.get("structures",[]):
		var r:Dictionary=row.resource;var p:=world.pos(r.cell)
		if not render_region.has_point(p):continue
		var tex:=Buildings.texture(str(row.art))
		if tex==null:continue
		var n:=Node2D.new();add_child(n);var s:=Sprite2D.new();n.add_child(s);s.texture=tex;s.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		var spec:Dictionary=Buildings.TYPES[Buildings.type_of(r)];var dim:Vector2=spec.size*scale.x
		s.scale=dim/Vector2(tex.get_size());s.position.y=-dim.y*0.5-(32.0 if Buildings.upper(r) else 0.0)
		s.modulate=Color.WHITE.lerp(Color("a0a0a0"),1.0-float(r.building.hp)/float(spec.hp))
		structures.append({"node":n,"sprite":s,"resource":r,"raw":(Vector2(p)*32.0+Vector2(16,16))*scale+offset-Vector2(16,16),"support":H.display_height(world,p)})
	for row in payload.get("bodies",[]):
		var tex:Texture2D=owner_view.animator.texture(row.asset)
		if tex==null:continue
		var s:=Sprite2D.new();s.texture=tex;s.hframes=4;s.vframes=4;s.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;add_child(s)
		var at:=Vector3(float(row.at[0]),float(row.at[1]),float(row.at[2]));var local:=Vector2(at.x,at.y)
		var height:=clampf(float(row.height),12.0,96.0)*scale.x
		s.scale=Vector2.ONE*height/maxf(1.0,tex.get_height()/4.0);s.offset.y=-tex.get_height()/8.0
		if not row.alive:s.rotation=PI*0.5
		bodies.append({"node":s,"id":row.id,"direction":int(row.direction),"raw":(local+Vector2(16,16))*scale+offset-Vector2(16,16),"support":H.display_elevation(H.sample(world,local)),"height":at.z})
	for y in range(floori(float(render_region.position.y)/SECTION_SIZE),floori(float(render_region.end.y-1)/SECTION_SIZE)+1):
		for x in range(floori(float(render_region.position.x)/SECTION_SIZE),floori(float(render_region.end.x-1)/SECTION_SIZE)+1):remaining.append(Vector2i(x,y))
	return true
func texture(id:String)->Texture2D:return owner_view.texture(id)
func build_seam(offset:Vector2,scale:Vector2)->void:
	if (offset.x!=0 and offset.y!=0) or offset==Vector2.ZERO:return
	var active=owner_view.world;var vertical:=offset.x!=0
	var normal:=Vector2i(signi(int(offset.x)),signi(int(offset.y)))
	var axis:=Vector2(0,1) if vertical else Vector2(1,0)
	var edge:=Vector2(active.map_width*32 if normal.x>0 else 0,active.map_height*32 if normal.y>0 else 0)
	var start:=float(render_region.position.y)*32.0*scale.y if vertical else float(render_region.position.x)*32.0*scale.x
	var end:=float(render_region.end.y)*32.0*scale.y if vertical else float(render_region.end.x)*32.0*scale.x
	var tex:=texture("height_face_rock");if tex==null:return
	var rows:Dictionary={}
	var p:=start
	while p<end-0.01:
		var q:=minf(p+8.0,end);var a:=edge+axis*p;var b:=edge+axis*q
		var aa:=a-Vector2(16,16)-Vector2(normal)*0.001-axis*0.001
		var ab:=b-Vector2(16,16)-Vector2(normal)*0.001-axis*0.001
		var na:=(a-offset)/scale-Vector2(16,16)+Vector2(normal)*0.001-axis*0.001
		var nb:=(b-offset)/scale-Vector2(16,16)+Vector2(normal)*0.001-axis*0.001
		var h0:=H.visual_sample(active,aa);var h1:=H.visual_sample(active,ab);var h2:=H.visual_sample(world,na);var h3:=H.visual_sample(world,nb)
		var e0:=H.display_elevation(h0);var e1:=H.display_elevation(h1);var e2:=H.display_elevation(h2);var e3:=H.display_elevation(h3)
		if maxf(absf(e0-e2),absf(e1-e3))>0.01:
			var d:=normal if h0+h1>=h2+h3 else -normal
			seam.quad(rows,tex,MeshView.depth(maxf(maxf(h0,h1),maxf(h2,h3))),d,Vector2.ZERO,1,0.18,1.0,PackedVector2Array([a,b,b,a]),[maxf(e0,e2),maxf(e1,e3),minf(e1,e3),minf(e0,e2)],Rect2(0,0,8,minf(float(tex.get_height()),maxf(1.0,maxf(absf(e0-e2),absf(e1-e3))))),Color(0.72,0.69,0.65))
		p=q
	seam.upload_rows(rows,Rect2i(Vector2i(edge/32.0),Vector2i(active.map_width,active.map_height)))
func pose(yaw:float,pitch:float)->void:
	if projected_pose==Vector2(yaw,pitch):return
	projected_pose=Vector2(yaw,pitch);mesh.set_pose(yaw,pitch);seam.set_pose(yaw,pitch)
	world.set_meta("presentation_yaw",yaw);world.set_meta("presentation_pitch",pitch);world.set_meta("presentation_turn",posmod(roundi(yaw/(PI/2.0)),4))
	for row in decor:
		var pos:Vector2=row.plane.rotated(yaw);pos.y*=pitch
		row.node.position=pos+Vector2(16,16-row.lift)
	for row in structures:
		row.node.position=H.plane_project(world,row.raw)+Vector2(16,32-row.support)
		BuildingOrbit.sync(world,row.resource,row.sprite,row.node)
	for row in bodies:
		row.node.position=H.plane_project(world,row.raw)+Vector2(16,32-row.support-row.height)
		row.node.frame_coords=Vector2i(0,clampi(H.view_facing(world,row.direction)/2-1,0,3))
func advance()->bool:
	if remaining.is_empty():return true
	var k:Vector2i=remaining.pop_front();var area:=Rect2i(k*SECTION_SIZE,Vector2i.ONE*SECTION_SIZE).intersection(render_region)
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var at:=((y-render_region.position.y)*render_region.size.x+x-render_region.position.x)*5
			var spec:Array=[specs[at],specs[at+1],specs[at+2],specs[at+3]]
			Terrain.apply_material(tiles,spec);tiles.set_cell(Vector2i(x,y),spec[0],Vector2i(spec[1],0),spec[2])
			if specs[at+4]>0:waterfall_candidates[Vector2i(x,y)]=MeshView.DIRS[specs[at+4]-1]
	mesh.build_chunk(self,k)
	return remaining.is_empty()
