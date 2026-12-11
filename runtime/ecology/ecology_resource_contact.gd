extends RefCounted
## Shared measured contact geometry. Coordinates match the terrain tile and
## existing sprite-foot projection, not the centre of the entire pond.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Entities=preload("res://runtime/ecology/ecology_entities.gd")
# Opaque dimensions of frame zero, measured from the shipped four-way atlas.
static var measured:Dictionary={}
static func dimensions(a:Dictionary,row:int)->Vector2:
	var p:Dictionary=Profiles.get_profile(a)
	if p.has("contact_bounds"):
		var dims:Array=p.contact_bounds[row]
		return Vector2(dims[0],dims[1])
	var id:String=a.species_id
	if not measured.has(id):
		var path:="res://runtime/ecology/data/"+Profiles.asset_group(id)+id+".png"
		var image:=Image.new()
		if FileAccess.file_exists(path):
			if image.load(ProjectSettings.globalize_path(path))!=OK: return Vector2.ZERO
		else:
			var encoded:=FileAccess.get_file_as_string(path.trim_suffix(".png")+".b64.txt").strip_edges()
			if encoded.is_empty() or image.load_png_from_buffer(Marshalls.base64_to_raw(encoded))!=OK: return Vector2.ZERO
		if image.get_width()%4!=0 or image.get_height()%4!=0: return Vector2.ZERO
		var frame:=Vector2i(image.get_width()/4,image.get_height()/4)
		var bounds:Array=[]
		for i in range(4): bounds.append(Vector2(image.get_region(Rect2i(Vector2i(0,i*frame.y),frame)).get_used_rect().size))
		measured[id]=bounds
	return measured[id][row]
static func mouth_offsets(a:Dictionary,water:bool)->Dictionary:
	var result:Dictionary={}
	if not Profiles.has_part(a,"mouth") or a.is_egg:return result
	var profile:Dictionary=Profiles.get_profile(a)
	for direction in [2,4,6]:
		var row:int=int(direction)/2-1
		var uv:=Body.mouth_uv(str(profile.body),row,profile)
		var dims:Vector2=dimensions(a,row)*float(profile.scale)*Profiles.Size.scale(a)
		if dims.x<=0 or dims.y<=0:continue
		var pitch:float=-0.14*(0.65 if row==0 else 1.0)
		var head_weight:=smoothstep(0.35,0.9,uv.x if row==2 else 1.0-uv.x) if row in [1,2] else 1.0
		result[direction]=Vector2((uv.x-0.5)*dims.x,(uv.y-1.0)*dims.y*(1.0+pitch*head_weight)) if water else Vector2((uv.x-0.5)*dims.x,(uv.y-1.0)*dims.y)
	return result
static func water_site(w,a:Dictionary,cell:Vector2i,water:Dictionary,resources:Dictionary={},at_minute:int=-1,query:Dictionary={})->Dictionary:
	# Preserve existing valid contact jobs. Only extend the old geometry
	# when it could not represent the actual body's shore stand.
	var offset:bool=bool(query.shore_offset) if query.has("shore_offset") else Profiles.capability(a,"shore_offset")
	var old:=_water_site(w,a,cell,water,resources,at_minute,query,offset)
	if not old.is_empty() or offset or not w.expanded_formal_kanto:return old
	return _water_site(w,a,cell,water,resources,at_minute,query,true)
static func _water_site(w,a:Dictionary,cell:Vector2i,water:Dictionary,resources:Dictionary,at_minute:int,query:Dictionary,offset:bool)->Dictionary:
	if not Profiles.has_part(a,"mouth") or a.is_egg: return {}
	var origin:=Vector2(cell)*32.0; var best:Dictionary={}; var score:=INF
	if w.get_meta("exact_bounded_supply",true) and water.has(w.key(cell)):return {}
	# Back-facing mouths cannot be seen or reached by the current atlas.
	# Choose a real side/front bank rather than extend an invented straw.
	for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
		var direction:int=4 if d.x<0 else 6 if d.x>0 else 2
		var mouth:Vector2
		if query.has("water_mouth"):
			if not query.water_mouth.has(direction):continue
			mouth=query.water_mouth[direction]
		else:
			var row:=direction/2-1
			var uv:=Body.mouth_uv(str(Profiles.get_profile(a).body),row,Profiles.get_profile(a))
			var pitch:float=-0.14*(0.65 if row==0 else 1.0)
			var head_weight:=smoothstep(0.35,0.9,uv.x if row==2 else 1.0-uv.x) if row in [1,2] else 1.0
			var dims:Vector2=dimensions(a,row)*float(Profiles.get_profile(a).scale)*Profiles.Size.scale(a)
			if dims.x<=0 or dims.y<=0: continue
			mouth=Vector2((uv.x-0.5)*dims.x,(uv.y-1.0)*dims.y*(1.0+pitch*head_weight))
		var shores:Array[Vector2i]=[cell]
		if offset:
			var ideal:=(origin+Vector2(0,16)+mouth-Vector2(d)*16.0)/32.0
			shores.clear()
			var nearest:=Vector2i(roundi(ideal.x),roundi(ideal.y))
			shores.append(nearest)
			# Inverting a half-cell rounding cannot use the same rounding
			# operation: the opposite tie may point to a different bank.
			# Enumerate only adjacent inverse candidates, then require the
			# exact forward cell and the actual fresh-water boundary.
			for x in [floori(ideal.x),ceili(ideal.x)]:
				for y in [floori(ideal.y),ceili(ideal.y)]:
					var q:=Vector2i(x,y)
					if q not in shores:shores.append(q)
		for shore in shores:
			var wet_key:String=w.key(shore+d)
			if w.get_meta("exact_bounded_supply",true) and (not water.has(wet_key) or water.has(w.key(shore))):continue
			var body:Dictionary=w.Entities.Basins.at(w,shore+d,resources)
			var quality:Dictionary=body.get("environment",{})
			var now:int=w.minute if at_minute<0 else at_minute
			if quality.get("water_medium","fresh")!="fresh" or body.is_empty() or water.has(w.key(shore)) or not water.has(wet_key) or int(quality.get("frozen",{}).get(wet_key,0))>now or int(quality.get("contaminated",{}).get(wet_key,0))>now:continue
			var edge:=Vector2(shore)*32.0+Vector2(16,16)+Vector2(d)*16.0
			var stand:=edge-Vector2(16,32)-mouth
			if Vector2i(roundi(stand.x/32.0),roundi(stand.y/32.0))!=cell or water.has(w.key(cell)):continue
			var dist:=stand.distance_squared_to(origin)
			if dist<score:score=dist;best={"stand":stand,"edge":edge,"direction":direction,"water_id":body.id}
	return best

# The food anchor uses measured pixels in the shipped 32px flower frame.
# Seed sprites are centred five pixels above the tile's foot anchor.
static func food_site(w,a:Dictionary,r:Dictionary,cell:Vector2i,query:Dictionary={})->Dictionary:
	if not Profiles.has_part(a,"mouth") or a.is_egg or r.kind not in ["flower","seed"]: return {}
	var origin:=Vector2(cell)*32.0; var root:=Vector2(w.pos(r.cell))*32.0
	var offsets:Array=[Vector2(10,10),Vector2(20,18)] if r.kind=="flower" else [Vector2(16,27)]
	var best:Dictionary={}; var score:=INF
	for offset in offsets:
		var local:Vector2=offset
		if r.kind=="flower" and r.has("environment"):
			var foot:=Vector2(16,32)
			local=foot+(local-foot)*Entities.flower_scale(r)
		var edge:Vector2=root+local
		for direction in [2,4,6]:
			var mouth:Vector2
			if query.has("food_mouth"):
				if not query.food_mouth.has(direction):continue
				mouth=query.food_mouth[direction]
			else:
				var row:int=int(direction)/2-1
				var uv:=Body.mouth_uv(str(Profiles.get_profile(a).body),row,Profiles.get_profile(a))
				var dims:Vector2=dimensions(a,row)*float(Profiles.get_profile(a).scale)*Profiles.Size.scale(a)
				if dims.x<=0 or dims.y<=0: continue
				mouth=Vector2((uv.x-0.5)*dims.x,(uv.y-1.0)*dims.y)
			var stand:=edge-Vector2(16,32)-mouth
			if Vector2i(roundi(stand.x/32.0),roundi(stand.y/32.0))!=cell: continue
			var dist:=stand.distance_squared_to(origin)
			if dist<score:
				score=dist; best={"stand":stand,"edge":edge,"direction":direction,"resource":r.id}
	return best

# Derive candidate cells from the actual mouth/food projection rather
# than a fixed 3x3 window. Large anatomy may require several cells.
# Each candidate still passes the same exact food_site and motor checks.
static func food_cells(w,a:Dictionary,r:Dictionary,query:Dictionary={})->Array[Vector2i]:
	var out:Array[Vector2i]=[]
	if r.kind not in ["seed","flower"] or a.is_egg:return out
	var mouth:Dictionary=query.get("food_mouth",{})
	if not query.has("food_mouth"):
		mouth=mouth_offsets(a,false)
		if not query.is_empty():query.food_mouth=mouth;query.food_sites={}
	var root:=Vector2(w.pos(r.cell))*32.0
	var offsets:Array=[Vector2(10,10),Vector2(20,18)] if r.kind=="flower" else [Vector2(16,27)]
	for offset in offsets:
		var local:Vector2=offset
		if r.kind=="flower" and r.has("environment"):
			var foot:=Vector2(16,32)
			local=foot+(local-foot)*Entities.flower_scale(r)
		for direction in [2,4,6]:
			if not mouth.has(direction):continue
			var stand:Vector2=root+local-Vector2(16,32)-mouth[direction]
			var q:=Vector2i(roundi(stand.x/32.0),roundi(stand.y/32.0))
			if q not in out and w.walkable(q) and not search_food_site(w,a,r,q,query).is_empty():out.append(q)
	out.sort_custom(func(x,y):return x.x<y.x if x.x!=y.x else x.y<y.y)
	return out
# The inverse of the actual shore contact equation, not a fixed 5x5
# probe. At most three candidate stands per bank, independent of size.
static func shore_stands(a:Dictionary,bank:Vector2i,mouth:Dictionary={}) -> Array[Vector2i]:
	var out:Array[Vector2i]=[]
	var offsets:=mouth_offsets(a,true) if mouth.is_empty() else mouth
	for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
		var direction:int=4 if d.x<0 else 6 if d.x>0 else 2
		if not offsets.has(direction):continue
		var displacement:Vector2=Vector2(0,-16)+Vector2(d)*16.0-offsets[direction]
		var stand:=Vector2(bank)*32.0+displacement
		var q:=Vector2i(roundi(stand.x/32.0),roundi(stand.y/32.0))
		if q not in out:out.append(q)
	return out
static func shore_margin(a:Dictionary,mouth:Dictionary={})->int:
	var margin:=0
	for q in shore_stands(a,Vector2i.ZERO,mouth):
		margin=maxi(margin,absi(q.x)+absi(q.y))
	return margin+1
static func search_water_site(w,a:Dictionary,cell:Vector2i,query:Dictionary)->Dictionary:
	if not w.get_meta("exact_search_contact_cache",true) or query.is_empty():return water_site(w,a,cell,w.water_cells)
	if not query.has("water_mouth"):
		query.water_mouth=mouth_offsets(a,true);query.water_sites={}
		if w.get_meta("exact_bounded_supply",true):query.shore_offset=Profiles.capability(a,"shore_offset")
	if not query.water_sites.has(cell):query.water_sites[cell]=water_site(w,a,cell,w.water_cells,{},-1,query)
	return query.water_sites[cell]
static func search_food_site(w,a:Dictionary,r:Dictionary,cell:Vector2i,query:Dictionary)->Dictionary:
	if not w.get_meta("exact_search_contact_cache",true) or query.is_empty():return food_site(w,a,r,cell)
	if not query.has("food_mouth"):query.food_mouth=mouth_offsets(a,false);query.food_sites={}
	var k:String=str(r.id)+":"+str(cell.x)+","+str(cell.y)
	if not query.food_sites.has(k):query.food_sites[k]=food_site(w,a,r,cell,query)
	return query.food_sites[k]
