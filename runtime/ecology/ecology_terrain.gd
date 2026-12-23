extends RefCounted
const Heightfield=preload("res://runtime/ecology/ecology_heightfield.gd")
const PALETTES=["forest","rainforest","grassland","desert","wetland","snow","volcanic"]
const PALETTE_SOURCE:=10
const ROAD_SOURCE:=17
static func palette_name(biome:String)->String:
	return {"rainforest":"rainforest","taiga":"rainforest","grassland":"grassland","savanna":"grassland","desert":"desert","wetland":"wetland","snow":"snow","tundra":"snow","volcanic":"volcanic"}.get(biome,"forest")
## Identical global coordinates select identical existing ground art even
## on opposite sides of a seam. Region interiors keep their own palette.
static func palette_at(w,q:Vector2)->int:
	var cache:Dictionary=w.get_meta("terrain_palette_context",{})
	if cache.is_empty():
		cache={"noise_x":Heightfield.Atlas.noise(Heightfield.Atlas.SEED+38611,18.0),"noise_y":Heightfield.Atlas.noise(Heightfield.Atlas.SEED+38629,18.0),"regions":{}}
		w.set_meta("terrain_palette_context",cache)
	var base:=Vector2i(q.floor());var f:=q-Vector2(base)
	var weight:=Vector2(smoothstep(0.32,0.68,f.x),smoothstep(0.32,0.68,f.y))
	var noise:=Vector2(clampf(0.5+float(cache.noise_x.get_noise_2dv(q)),0.001,0.999),clampf(0.5+float(cache.noise_y.get_noise_2dv(q)),0.001,0.999))
	var id:=Heightfield.Atlas.key(base+Vector2i(int(noise.x<weight.x),int(noise.y<weight.y)))
	if not cache.regions.has(id):cache.regions[id]=palette_name(str(Heightfield.Atlas.tile(id,Heightfield.Atlas.SEED,true,w.totals.get(Heightfield.Atlas.PlanGeo.VERSION,false)).get("biome","forest")))
	return PALETTE_SOURCE+PALETTES.find(cache.regions[id])
static func transition_palette(w,p:Vector2i,read:Dictionary={})->int:
	var size:Vector2i=read.get("size",Vector2i(w.map_width,w.map_height))
	var origin:Vector2=read.origin if not read.is_empty() else Vector2(Heightfield.Atlas.point(w.get_meta("region_id",Heightfield.Atlas.ANCHOR)))
	var q:=origin+Vector2(float(p.x)/maxi(1,size.x-1)-0.5,float(p.y)/maxi(1,size.y-1)-0.5)
	var f:=q-origin
	var edge:=maxf(absf(f.x),absf(f.y))
	if edge<0.32:return 0
	var palette:=palette_at(w,q)
	var cache:Dictionary=w.get_meta("terrain_palette_context")
	var threshold:=clampf(0.5+float(cache.noise_x.get_noise_2dv(q+Vector2(0.37,0.81))),0.001,0.999)
	return palette if threshold<smoothstep(0.32,0.49,edge) else 0
## The formal TileMap and read-only regional strip renderer select the
## same source, tile and bounded material alternative from native data.
static func ground_read(w,coast:bool)->Dictionary:
	# One synchronous bulk pass. The sparse water owner supplies shore
	# membership directly; no dry cell needs to query its water neighbours.
	# Nothing is retained between passes or added to the saved world.
	var wet:Dictionary={};var shore:Dictionary={}
	var second:bool=w.totals.get("kanto_regional_ecology_v1",false)
	for cell in w.water_cells.values():
		var p:Vector2i=w.pos(cell);wet[p]=true
		if coast and w.Entities.Basins.medium(w,p)=="marine":
			for d:Vector2i in w.DIRS:
				shore[p-d]=true
				if second:shore[p-d*2]=true
	return {"wet":wet,"shore":shore,"size":Vector2i(w.map_width,w.map_height),"origin":Vector2(Heightfield.Atlas.point(w.get_meta("region_id",Heightfield.Atlas.ANCHOR)))}
static func reusable_dry(w,p:Vector2i,q:Vector4i,base:PackedByteArray,read:Dictionary,coast:bool)->bool:
	# Caller proves unchanged static inputs and height neighborhood.
	# Live water and roads can invalidate even an otherwise identical row.
	if q.x<0 or (q.x==0 and q.y>=2) or read.wet.has(p):return false
	var road:bool=w.totals.get(Heightfield.Atlas.PlanGeo.VERSION,false) and w.get_meta("planned_road_index",{}).has(p)
	if road or q.x==ROAD_SOURCE:return road and q.x==ROAD_SOURCE
	var h:int=base[p.y*w.map_width+p.x] if not base.is_empty() else 0
	return (coast and h<=8 and read.shore.has(p))==(q.x==2)
static func ground_spec(w,p:Vector2i,rocks:bool,coast:bool,live_water:bool=false,base:PackedByteArray=PackedByteArray(),edits:Dictionary={},read:Dictionary={})->Array:
	if (read.wet.has(p) if not read.is_empty() else w.water_cells.has(w.key(p))):return water_spec(w,p,live_water,w.environment_enabled)
	var x:=p.x;var y:=p.y;var tile:=0 if (x*13+y*17)%11!=0 else 1
	if w.environment_enabled:
		var patch:=sin(float(x)*0.43+sin(float(y)*0.21))+cos(float(y)*0.39)
		tile=1 if patch>1.0 or w.Entities.hash_cell(w,p,44)%29==0 else 0
	var alt:=0;var source:=0;var depth:=0
	if Heightfield.enabled(w):
		if base.is_empty():base=Heightfield.base_grid(w);edits=w.totals.get("surface_height_edits",{})
		var width:int=w.map_width
		var h:int;var west:int;var east:int;var north:int;var south:int
		if edits.is_empty() and x>0 and y>0 and x+1<width and y+1<w.map_height:
			var i:=y*width+x
			h=base[i];west=base[i-1];east=base[i+1];north=base[i-width];south=base[i+width]
		else:
			h=Heightfield.read_height(w,p,base,edits)
			west=Heightfield.read_height(w,p+Vector2i.LEFT,base,edits);east=Heightfield.read_height(w,p+Vector2i.RIGHT,base,edits)
			north=Heightfield.read_height(w,p+Vector2i.UP,base,edits);south=Heightfield.read_height(w,p+Vector2i.DOWN,base,edits)
		var steep:=maxi(maxi(absi(h-west),absi(h-east)),maxi(absi(h-north),absi(h-south)))>Heightfield.MAX_WALK_RISE
		var outcrop:=sin(float(x)*0.17+sin(float(y)*0.14))+cos(float(y)*0.19)
		if h>=32 and (steep or (h>=40 and outcrop>0.35)) and rocks:source=1;tile=posmod(hash(p),4)
		elif h<=8 and coast:
			if not read.is_empty():
				if read.shore.has(p):source=2
			elif w.DIRS.any(func(d):return w.water_cells.has(w.key(p+d)) and w.Entities.Basins.medium(w,p+d)=="marine"):source=2
			elif w.totals.get("kanto_regional_ecology_v1",false):
				for d in w.DIRS:
					if w.water_cells.has(w.key(p+d*2)) and w.Entities.Basins.medium(w,p+d*2)=="marine":source=2;break
		var lighting:=clampi(roundi(float(east-west+south-north)/16.0),-2,2)
		alt=32+int(h/8)+11*(lighting+2)
	if w.totals.get(Heightfield.Atlas.PlanGeo.VERSION,false) and w.get_meta("planned_road_index",{}).has(p):
		source=ROAD_SOURCE;tile=0
	elif source==0 and tile<2 and w.environment_enabled and w.expanded_formal_kanto:source=transition_palette(w,p,read)
	return [source,tile,alt,depth]
# Active map, detached preview and material refresh use the same water rule.
static func water_spec(w,p:Vector2i,live:bool=true,detailed:bool=true)->Array:
	var tile:=water_pattern(w,p)+2
	if not detailed:return [0,tile,0,0]
	var medium:String=w.Entities.Basins.medium(w,p)
	var marine:bool=w.totals.get("world_geography_v3",false) and medium=="marine"
	# Marine depth and colour are projections of the same physical column.
	# Read that immutable value once, not once per projection.
	var column:int=w.Entities.water_column(w,p) if marine else 0
	var depth:int=(0 if column==0 else 1 if column<=8 else 2 if column<=16 else 3) if marine else w.Entities.water_depth(w,p)
	var alt:=4 if live and w.Entities.frozen_at(w,p) else 5 if live and medium=="fresh" and not w.Entities.potable_at(w,p) else depth
	if alt==depth and marine:alt=20+clampi(ceili(float(column)/16.0),1,8)
	return [0,tile,alt,depth]
static func fall_direction(w,p:Vector2i)->Vector2i:
	var h:=Heightfield.height(w,p)
	if h<=Heightfield.MAX_WALK_RISE or not w.Entities.liquid_at(w,p):return Vector2i.ZERO
	var d:=Heightfield.down(w,p)
	return d if d!=Vector2i.ZERO and w.inside(p+d) and h-Heightfield.height(w,p+d)>Heightfield.MAX_WALK_RISE else Vector2i.ZERO
static func water_shade(depth:int,alt:int)->Color:
	if alt>=21 and alt<=28:return Color(1.0,1.12,1.13).lerp(Color(0.28,0.48,0.88),float(alt-21)/7.0)
	if alt==4:return Color(1.5,1.6,1.8)
	if alt==5:return Color(1.1,0.7,1.35)
	return [Color.WHITE,Color.WHITE,Color(0.86,0.95,1.0),Color(0.68,0.83,0.98)][clampi(depth,0,3)]
static func apply_material(tileset:TileSet,spec:Array)->void:
	var source:int=spec[0];var tile:=Vector2i(int(spec[1]),0);var alt:int=spec[2]
	if alt==0:return
	var atlas:=tileset.get_source(source) as TileSetAtlasSource
	if atlas.has_alternative_tile(tile,alt):return
	atlas.create_alternative_tile(tile,alt)
	var shade:=Color.WHITE
	if alt<32:shade=water_shade(int(spec[3]),alt)
	else:
		var h:=posmod(alt-32,11)*8;var lighting:=int((alt-32)/11)-2
		var tone:=lerpf(0.84,1.12,float(h)/80.0)*(1.0+0.075*float(lighting))
		shade=Color(tone,tone,tone)*Color(0.88,0.86,0.83) if source==1 else Color(tone,tone,tone)
	atlas.get_tile_data(tile,alt).modulate=shade
## Native RPG XP 48-pattern autotile quarter mapping. The world owns the
## occupancy mask; the renderer never creates or deletes a water cell.
static func water_pattern(w,p:Vector2i)->int:return mask_pattern(w,w.water_cells,p)
static func mask_pattern(w,mask:Dictionary,p:Vector2i)->int:
	# One orientation for the entire eight-neighbour autotile stencil.
	# Diagonals are the sums of the same cardinal basis vectors.
	var turn:int=0 if Heightfield.continuous_view(w) else -Heightfield.view_turn(w)
	var up:=Vector2i(Heightfield.rotate_plane(Vector2.UP,turn))
	var right:=Vector2i(Heightfield.rotate_plane(Vector2.RIGHT,turn))
	var n:bool=mask.has(w.key(p+up))
	var s:bool=mask.has(w.key(p-up))
	var e:bool=mask.has(w.key(p+right))
	var v:bool=mask.has(w.key(p-right))
	var nw:bool=mask.has(w.key(p+up-right))
	var ne:bool=mask.has(w.key(p+up+right))
	var sw:bool=mask.has(w.key(p-up-right))
	var se:bool=mask.has(w.key(p-up+right))
	var cardinal:=int(n)+int(s)*2+int(e)*4+int(v)*8
	match cardinal:
		15: return int(not nw)+2*int(not ne)+4*int(not se)+8*int(not sw)
		7: return 16+int(not ne)+2*int(not se)
		14: return 20+int(not se)+2*int(not sw)
		11: return 24+int(not sw)+2*int(not nw)
		13: return 28+int(not nw)+2*int(not ne)
		3: return 32
		12: return 33
		6: return 34+int(not se)
		10: return 36+int(not sw)
		9: return 38+int(not nw)
		5: return 40+int(not ne)
		2: return 42
		4: return 43
		1: return 44
		8: return 45
		_: return 46
static func atlas(grass:Image,grass2:Image,water:Image,patterns:Array)->TileSet:
	var count:=maxi(1,water.get_width()/96)
	var image:=Image.create_empty((patterns.size()+2)*32,count*32,false,Image.FORMAT_RGBA8)
	image.blit_rect(grass,Rect2i(0,0,32,32),Vector2i.ZERO)
	image.blit_rect(grass2,Rect2i(0,0,32,32),Vector2i(32,0))
	for frame in range(count):
		for pattern in range(patterns.size()):
			var base:=Vector2i((pattern+2)*32,frame*32)
			image.blit_rect(grass,Rect2i(0,0,32,32),base)
			for i in range(4):
				var k:=int(patterns[pattern][i])-1
				var rect:=Rect2i(frame*96+k%6*16,floori(k/6.0)*16,16,16)
				image.blend_rect(water,rect,base+Vector2i(i%2*16,floori(i/2.0)*16))
	var ts:=TileSet.new(); ts.tile_size=Vector2i(32,32)
	var source:=TileSetAtlasSource.new(); source.texture=ImageTexture.create_from_image(image); source.texture_region_size=Vector2i(32,32); ts.add_source(source,0)
	for i in range(patterns.size()+2):
		var coord:=Vector2i(i,0); source.create_tile(coord)
		if i<2 or count<=1: continue
		source.set_tile_animation_columns(coord,1)
		source.set_tile_animation_frames_count(coord,count)
		for f in range(count): source.set_tile_animation_frame_duration(coord,f,0.18)
	return ts

# Reuse the native RPGXP quarter indices on the untouched snow source.
# No painted pixels, and no alternate simulation map.
static func snow_atlas(source_image:Image,patterns:Array)->TileSet:
	var image:=Image.create_empty(patterns.size()*32,32,false,Image.FORMAT_RGBA8)
	for pattern in range(patterns.size()):
		for i in range(4):
			var k:=int(patterns[pattern][i])-1
			var rect:=Rect2i(k%6*16,floori(k/6.0)*16,16,16)
			image.blit_rect(source_image,rect,Vector2i(pattern*32+i%2*16,floori(i/2.0)*16))
	var ts:=TileSet.new();ts.tile_size=Vector2i(32,32)
	var source:=TileSetAtlasSource.new();source.texture=ImageTexture.create_from_image(image);source.texture_region_size=Vector2i(32,32)
	ts.add_source(source,0)
	for i in range(patterns.size()):
		var coord:=Vector2i(i,0);source.create_tile(coord)
		for alt in [1,2]:
			source.create_alternative_tile(coord,alt)
			source.get_tile_data(coord,alt).modulate=Color(1,1,1,0.48 if alt==1 else 0.78)
	return ts
