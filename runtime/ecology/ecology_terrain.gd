extends RefCounted
const Heightfield=preload("res://runtime/ecology/ecology_heightfield.gd")
## The formal TileMap and read-only regional strip renderer select the
## same source, tile and bounded material alternative from native data.
static func ground_spec(w,p:Vector2i,rocks:bool,coast:bool,live_water:bool=false)->Array:
	var x:=p.x;var y:=p.y;var tile:=0 if (x*13+y*17)%11!=0 else 1
	if w.environment_enabled:
		var patch:=sin(float(x)*0.43+sin(float(y)*0.21))+cos(float(y)*0.39)
		tile=1 if patch>1.0 or w.Entities.hash_cell(w,p,44)%29==0 else 0
	var alt:=0;var source:=0;var depth:=0
	if w.water_cells.has(w.key(p)):
		tile=water_pattern(w,p)+2
		if w.environment_enabled:
			depth=w.Entities.water_depth(w,p)
			alt=4 if live_water and w.Entities.frozen_at(w,p) else 5 if live_water and w.Entities.Basins.medium(w,p)=="fresh" and not w.Entities.potable_at(w,p) else depth
			if alt==depth and w.totals.get("world_geography_v3",false) and w.Entities.Basins.medium(w,p)=="marine":alt=20+clampi(ceili(float(w.Entities.water_column(w,p))/16.0),1,8)
	elif Heightfield.enabled(w):
		var h:=Heightfield.height(w,p)
		var west:=Heightfield.height(w,p+Vector2i.LEFT);var east:=Heightfield.height(w,p+Vector2i.RIGHT)
		var north:=Heightfield.height(w,p+Vector2i.UP);var south:=Heightfield.height(w,p+Vector2i.DOWN)
		var steep:=maxi(maxi(absi(h-west),absi(h-east)),maxi(absi(h-north),absi(h-south)))>Heightfield.MAX_WALK_RISE
		var outcrop:=sin(float(x)*0.17+sin(float(y)*0.14))+cos(float(y)*0.19)
		if h>=32 and (steep or (h>=40 and outcrop>0.35)) and rocks:source=1;tile=posmod(hash(p),4)
		elif h<=8 and coast and w.DIRS.any(func(d):return w.water_cells.has(w.key(p+d)) and w.Entities.Basins.medium(w,p+d)=="marine"):source=2
		var lighting:=clampi(roundi(float(east-west+south-north)/16.0),-2,2)
		alt=32+int(h/8)+11*(lighting+2)
	return [source,tile,alt,depth]
static func water_shade(depth:int,alt:int)->Color:
	if alt>=21 and alt<=28:return Color(1.0,1.12,1.13).lerp(Color(0.28,0.48,0.88),float(alt-21)/7.0)
	if alt==4:return Color(1.5,1.6,1.8)
	if alt==5:return Color(1.1,0.7,1.35)
	return [Color.WHITE,Color.WHITE,Color(0.86,0.95,1.0),Color(0.68,0.83,0.98)][clampi(depth,0,3)]
static func apply_material(layer:TileMapLayer,spec:Array)->void:
	var source:int=spec[0];var tile:=Vector2i(int(spec[1]),0);var alt:int=spec[2]
	if alt==0:return
	var atlas:=layer.tile_set.get_source(source) as TileSetAtlasSource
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
	var H=preload("res://runtime/ecology/ecology_heightfield.gd")
	var n:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i.UP)))
	var s:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i.DOWN)))
	var e:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i.RIGHT)))
	var v:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i.LEFT)))
	var nw:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i(-1,-1))))
	var ne:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i(1,-1))))
	var sw:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i(-1,1))))
	var se:bool=mask.has(w.key(p+H.tile_direction(w,Vector2i(1,1))))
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
