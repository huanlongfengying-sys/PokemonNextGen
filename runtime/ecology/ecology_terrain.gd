extends RefCounted
## Native RPG XP 48-pattern autotile quarter mapping. The world owns the
## occupancy mask; the renderer never creates or deletes a water cell.
static func water_pattern(w,p:Vector2i)->int:
	var n:bool=w.water_cells.has(w.key(p+Vector2i.UP))
	var s:bool=w.water_cells.has(w.key(p+Vector2i.DOWN))
	var e:bool=w.water_cells.has(w.key(p+Vector2i.RIGHT))
	var v:bool=w.water_cells.has(w.key(p+Vector2i.LEFT))
	var nw:bool=w.water_cells.has(w.key(p+Vector2i(-1,-1)))
	var ne:bool=w.water_cells.has(w.key(p+Vector2i(1,-1)))
	var sw:bool=w.water_cells.has(w.key(p+Vector2i(-1,1)))
	var se:bool=w.water_cells.has(w.key(p+Vector2i(1,1)))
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
