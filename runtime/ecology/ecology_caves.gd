extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const RiverLife=preload("res://runtime/ecology/ecology_cave_river_life.gd")
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## Persistent underground geometry. Actors remain in world.animals; surface
## cell is their actual entrance anchor, underground.cell is their local cell.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Floors=preload("res://runtime/ecology/ecology_kanto_floors.gd")
const MOUNTAIN_MAP:=290003
const MOUNTAIN_ID:="cave:mountain:01"
const LOCAL_MOUNTAIN_MAP:=290100
# Dedicated reversible map namespace for region-local persistent burrows.
const BURROW_MAP_BASE:=300000000
const BURROW_MAP_LIMIT:=900000000
static func map_cave(id:int)->String:
	if id>BURROW_MAP_BASE and id<BURROW_MAP_LIMIT:return "burrow:%04d"%(id-BURROW_MAP_BASE)
	if id>=Floors.MAP_BASE and id<Floors.MAP_BASE+96:return Floors.id_for(id-Floors.MAP_BASE)
	if id==MOUNTAIN_MAP:return MOUNTAIN_ID
	return "cave:mountain:local_%02d"%(id-LOCAL_MOUNTAIN_MAP) if id>=LOCAL_MOUNTAIN_MAP and id<LOCAL_MOUNTAIN_MAP+96 else ""
static func cave_map(id:String)->int:
	if id.begins_with("burrow:"):
		var n:=id.trim_prefix("burrow:")
		if not n.is_valid_int() or int(n)<=0 or int(n)>=BURROW_MAP_LIMIT-BURROW_MAP_BASE:return -1
		var m:=BURROW_MAP_BASE+int(n)
		return m if map_cave(m)==id else -1
	if id.begins_with("interior:"):return Floors.map_id(id)
	if id==MOUNTAIN_ID:return MOUNTAIN_MAP
	if not id.begins_with("cave:mountain:local_"):return -1
	var n:=id.trim_prefix("cave:mountain:local_")
	if not n.is_valid_int() or int(n)<0 or int(n)>=96:return -1
	var m:=LOCAL_MOUNTAIN_MAP+int(n)
	return m if map_cave(m)==id else -1
const DIRS=[Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]
const MAX_CAVES:=24
static func capacity(w)->int:
	return w.map_width*w.map_height if w.expanded_formal_kanto else MAX_CAVES
const MAX_TILES:=512
const MOUNTAIN_SIZE:=Vector2i(48,36)
const MOUNTAIN_CHUNK:=16
const ROCK_UNITS:=24
static func tile_limit(c:Dictionary)->int:
	# The mountain has a sparse, expandable geological rectangle, not a
	# gameplay floor-count ceiling. This bound is only its current geometry.
	if c.kind in ["mountain","burrow"]:
		var size:=pos(c.size)
		return (size.x-2)*(size.y-2)
	return MAX_TILES
static func mountain_dimensions(c:Dictionary)->bool:
	var size:=pos(c.size)
	return size.x>=MOUNTAIN_SIZE.x and size.y>=MOUNTAIN_SIZE.y and (size.x-MOUNTAIN_SIZE.x)%MOUNTAIN_CHUNK==0 and (size.y-MOUNTAIN_SIZE.y)%MOUNTAIN_CHUNK==0
static func origin(c:Dictionary)->Vector2i:return pos(c.get("origin",[0,0]))
static func bounds(c:Dictionary)->Rect2i:return Rect2i(origin(c),pos(c.size))
static func extend_geology(c:Dictionary,target:Vector2i)->void:
	# Stable signed coordinates: no shifting actors, portals, history, or caches.
	var lo:=origin(c);var hi:=lo+pos(c.size)
	while target.x<=lo.x:lo.x-=MOUNTAIN_CHUNK
	while target.y<=lo.y:lo.y-=MOUNTAIN_CHUNK
	while target.x>=hi.x-1:hi.x+=MOUNTAIN_CHUNK
	while target.y>=hi.y-1:hi.y+=MOUNTAIN_CHUNK
	c.origin=xy(lo);c.size=xy(hi-lo)
static func burrow_dimensions(c:Dictionary)->bool:
	var size:=pos(c.size)
	return size.x>=17 and size.y>=13 and (size.x-17)%MOUNTAIN_CHUNK==0 and (size.y-13)%MOUNTAIN_CHUNK==0
static func valid_origin(c:Dictionary)->bool:
	if not coord(c.get("origin",[0,0])):return false
	var o:=origin(c);var size:=pos(c.size);var base:=MOUNTAIN_SIZE if c.kind=="mountain" else Vector2i(17,13)
	if o==Vector2i.ZERO:return true
	return c.kind in ["mountain","burrow"] and o.x<=0 and o.y<=0 and o.x%MOUNTAIN_CHUNK==0 and o.y%MOUNTAIN_CHUNK==0 and o.x+size.x>=base.x and o.y+size.y>=base.y
static func daylight(w)->bool:return Climate.daylight(w)
static func day_roost(a:Dictionary)->bool:return Profiles.capability(a,"day_roost")
const CACHE_LIFE:=1440
const SURFACE_NONE:=Vector2i(-1,-1)
static func xy(p:Vector2i)->Array: return [p.x,p.y]
static func pos(v:Array)->Vector2i: return Vector2i(int(v[0]),int(v[1]))
static func key(p:Vector2i)->String: return "%d,%d"%[p.x,p.y]
static func point(k:String)->Vector2i: return Vector2i(int(k.get_slice(",",0)),int(k.get_slice(",",1)))
static func integral(v:Variant)->bool: return (v is int or v is float) and is_finite(float(v)) and float(v)==floorf(float(v))
static func coord(v:Variant)->bool: return v is Array and v.size()==2 and integral(v[0]) and integral(v[1])
static func inside(c:Dictionary,p:Vector2i)->bool:
	return bounds(c).has_point(p)
static func tile(c:Dictionary,p:Vector2i)->Dictionary:
	return c.tiles.get(key(p),{})
static func carve(c:Dictionary,p:Vector2i,room:String,width:int)->void:
	if bounds(c).grow(-1).has_point(p):
		c.tiles[key(p)]={"room":room,"width":width,"stability":100}
static func dug_room(p:Vector2i)->String:
	if Rect2i(3,7,4,4).has_point(p): return "rest"
	if Rect2i(10,7,5,4).has_point(p): return "nursery"
	if Rect2i(6,2,5,3).has_point(p): return "storage"
	return "passage"
static func room(c:Dictionary,r:Rect2i,name:String,width:int)->void:
	for y in range(r.position.y,r.end.y):
		for x in range(r.position.x,r.end.x): carve(c,Vector2i(x,y),name,width)
static func corridor(c:Dictionary,a:Vector2i,b:Vector2i,width:int)->void:
	var p:=a
	carve(c,p,"passage",width)
	while p.x!=b.x:
		p.x+=signi(b.x-p.x); carve(c,p,"passage",width)
	while p.y!=b.y:
		p.y+=signi(b.y-p.y); carve(c,p,"passage",width)
static func make(id:String,kind:String,surface:Array,owner:String="")->Dictionary:
	var mountain:=kind=="mountain"
	var c:Dictionary={"id":id,"kind":kind,"size":[26,20] if mountain else [17,13],"tiles":{},"portals":[],"owner":owner,"cache":[],"excavated":0,"created":0,"last_used":0,"dig":{}}
	if mountain:
		room(c,Rect2i(3,11,8,6),"hall",112)
		room(c,Rect2i(14,10,8,7),"chamber",112)
		room(c,Rect2i(7,3,11,5),"chamber",112)
		room(c,Rect2i(20,4,4,4),"alcove",96)
		corridor(c,Vector2i(7,16),Vector2i(7,18),96)
		corridor(c,Vector2i(10,13),Vector2i(14,13),96)
		corridor(c,Vector2i(17,10),Vector2i(17,7),96)
		corridor(c,Vector2i(17,5),Vector2i(20,5),96)
		corridor(c,Vector2i(23,5),Vector2i(24,3),96)
		c.portals.append({"surface":surface[0],"inside":[7,18],"width":96,"open":true})
		if surface.size()>1: c.portals.append({"surface":surface[1],"inside":[24,3],"width":96,"open":true})
	else:
		# The underground nursery is actual floor geometry, not a hiding flag.
		room(c,Rect2i(3,7,4,4),"rest",52)
		room(c,Rect2i(10,7,5,4),"nursery",52)
		room(c,Rect2i(6,2,5,3),"storage",52)
		corridor(c,Vector2i(2,11),Vector2i(4,10),36)
		corridor(c,Vector2i(6,8),Vector2i(10,8),36)
		corridor(c,Vector2i(8,8),Vector2i(8,4),36)
		corridor(c,Vector2i(14,7),Vector2i(15,2),36)
		c.portals.append({"surface":surface[0],"inside":[2,11],"width":36,"open":true})
		if surface.size()>1: c.portals.append({"surface":surface[1],"inside":[15,2],"width":36,"open":true})
	return c
static func soften_room_edges(c:Dictionary)->void:
	# Only generated, unoccupied caves. Remove some actual convex room
	# corners, never passages, entrances or the last path between rooms.
	var keys:Array=c.tiles.keys(); keys.sort()
	var changed:=0
	for k in keys:
		var t:Dictionary=c.tiles[k]
		if t.room=="passage" or posmod(hash(c.id+":"+str(k)),3)==0: continue
		var p:=point(k)
		var neighbours:Array[Vector2i]=[]
		for d in DIRS:
			if not tile(c,p+d).is_empty(): neighbours.append(d)
		if neighbours.size()!=2 or neighbours[0]+neighbours[1]==Vector2i.ZERO: continue
		var protected:=false
		for e in c.portals:
			if p.distance_to(pos(e.inside))<=1.0: protected=true
		if protected: continue
		c.tiles.erase(k)
		var from:=pos(c.portals[0].inside)
		var connected:=true
		for other in c.tiles:
			if path(c,from,point(other),1.0).is_empty(): connected=false; break
		if not connected: c.tiles[k]=t
		else: changed+=1
		if changed>=8: break
static func portal_at(w,p:Vector2i,large_only:bool=false)->Dictionary:
	for c in w.caves.values():
		if c.kind=="interior" and (not large_only or c.interior.level!=2):continue
		if large_only and c.kind not in ["mountain","interior"]: continue
		for i in range(c.portals.size()):
			if not c.portals[i].get("aquatic",false) and pos(c.portals[i].surface)==p and c.portals[i].open: return {"cave":c.id,"index":i}
	return {}
static func near_portal(w,p:Vector2i,radius:int=2)->bool:
	for c in w.caves.values():
		for e in c.portals:
			if not e.get("aquatic",false) and w.distance(p,pos(e.surface))<=radius: return true
	return false
static func clear_surface(w,p:Vector2i)->bool:
	if not w.environment_enabled: return true
	if near_portal(w,p,2): return false
	if w.expanded_formal_kanto and w.regional_resource_enabled and w.exact_topology_query_enabled:
		return not w.static_resource_near(p,2,["tree","grass","shrub","flower"]+w.Entities.More.KINDS+w.Entities.Next.KINDS.filter(func(k):return k!="sand"))
	if w.expanded_formal_kanto and w.regional_resource_enabled:
		for kind in ["tree","grass","shrub","flower"]+w.Entities.More.KINDS+w.Entities.Next.KINDS:
			if kind=="sand": continue
			for id in w.indexed_resource_ids(kind,p,2):
				if w.distance(p,w.pos(w.resources[id].cell))<=2: return false
		return true
	for r in w.resources.values():
		if (r.kind in ["tree","grass","shrub","flower"] or r.kind in w.Entities.More.KINDS or (r.kind in w.Entities.Next.KINDS and r.kind!="sand")) and w.distance(p,w.pos(r.cell))<=2: return false
	return true
static func free_surface(w,center:Vector2i)->Vector2i:
	for radius in range(0,10):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if absi(x)+absi(y)!=radius: continue
				var p:=center+Vector2i(x,y)
				if p.x<2 or p.y<2 or p.x>=w.map_width-2 or p.y>=w.map_height-2: continue
				if not w.walkable(p) or not w.Entities.can_dig(w,p) or w.resource_at(p)!="" or not portal_at(w,p).is_empty() or p==w.player_obstacle: continue
				if not clear_surface(w,p) or w.Entities.Heightfield.public_margin(w,p,2): continue
				if w.animals.values().any(func(a):return w.visible_body(a) and w.pos(a.cell)==p): continue
				return p
	return SURFACE_NONE
static func repair_legacy_mouths(w)->int:
	# Offline migration only: preserve mature trees and all underground
	# rooms, cache, owner and portal indices. Never move a mouth referenced
	# by an underground resident, player, or currently approaching body.
	var moved:=0
	for c in w.caves.values():
		if c.kind in ["hollow","interior"]: continue
		for i in range(c.portals.size()):
			var e:Dictionary=c.portals[i]
			var old:=pos(e.surface)
			if not w.resources.values().any(func(r):return r.kind in ["tree","grass","shrub","flower"] and w.distance(w.pos(r.cell),old)<=2): continue
			if w.player_obstacle==old: continue
			var busy:=false
			for a in w.animals.values():
				var u:Dictionary=a.get("underground",{})
				if u.get("cave")==c.id and int(u.get("entry",-1))==i: busy=true; break
				if not w.visible_body(a): continue
				if w.distance(w.pos(a.cell),old)<=1: busy=true; break
				var walk:Dictionary=a.get("rt_walk",{})
				var space:Dictionary=a.get("rt_space",{})
				if walk.get("cell")==e.surface or walk.get("goal")==e.surface or space.get("cell")==e.surface or space.get("journey",{}).get("goal")==e.surface: busy=true; break
			if busy: continue
			var replacement:=free_surface(w,old)
			if replacement==SURFACE_NONE: continue
			e.surface=xy(replacement)
			w.event("legacy_mouth_migration","",{"cave":c.id,"portal":i,"from":xy(old),"to":e.surface.duplicate()})
			moved+=1
	return moved
static func install(w)->bool:
	if not w.caves_enabled or not w.caves.is_empty(): return true
	var first:=free_surface(w,Vector2i(18,5))
	if first==SURFACE_NONE: return false
	w.caves[MOUNTAIN_ID]=make(MOUNTAIN_ID,"mountain",[xy(first)])
	var second:=free_surface(w,Vector2i(38,5))
	if second!=SURFACE_NONE: w.caves[MOUNTAIN_ID]=make(MOUNTAIN_ID,"mountain",[xy(first),xy(second)])
	# Existing abandoned burrow, not credited to any creature's digging.
	var hole:=free_surface(w,Vector2i(13,15))
	if hole!=SURFACE_NONE:
		var id:="burrow:0001"
		w.caves[id]=make(id,"burrow",[xy(hole)])
		var escape:=free_surface(w,hole+Vector2i(5,2))
		if escape!=SURFACE_NONE: w.caves[id]=make(id,"burrow",[xy(hole),xy(escape)])
		w.next_cave=2
	if w.environment_enabled:
		for c in w.caves.values(): soften_room_edges(c)
	return true
static func required_width(a:Dictionary)->float:
	var v:=Body.collision_volume(a)
	return maxf(v.x,v.y)*2.0
static func residence(a:Dictionary)->bool:
	return a.get("custody","wild")=="wild" and Profiles.get_profile(a).get("shelter","")=="cave" and Profiles.biological_mobile(a) and not a.is_egg
static func permanent_resident(a:Dictionary,c:Dictionary)->bool:
	return residence(a) or (c.kind=="burrow" and c.owner==a.uid and Profiles.get_profile(a).get("shelter","")=="burrow" and Profiles.biological_mobile(a))
static func mountain_sites(w,area:Rect2i)->Array:
	var out:Array=[]
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var p:=Vector2i(x,y)
			if w.Entities.Heightfield.mountain_face(w,p):out.append(p)
	return out
static func anchor_mountain(w)->void:
	if not w.totals.get("natural_landforms_v2",false) or w.minute!=0 or not w.animals.is_empty() or not w.caves.has(MOUNTAIN_ID):return
	var cave:Dictionary=w.caves[MOUNTAIN_ID]
	var original:=pos(cave.portals[0].surface)
	var area:=Rect2i(5,5,w.map_width-10,w.map_height-10)
	var sites:=mountain_sites(w,area)
	sites.sort_custom(func(a,b):return a.distance_squared_to(original)<b.distance_squared_to(original) if a.distance_squared_to(original)!=b.distance_squared_to(original) else a.y<b.y or (a.y==b.y and a.x<b.x))
	var chosen:Array=[]
	for p:Vector2i in sites:
		if not w.walkable(p) or not w.walkable(p+Vector2i.DOWN) or w.resource_at(p)!="" or w.resource_at(p+Vector2i.DOWN)!="" or near_portal(w,p,4):continue
		if chosen.is_empty():chosen.append(xy(p))
		elif w.distance(p,pos(chosen[0]))>=15 and w.distance(p,pos(chosen[0]))<=26:
			chosen.append(xy(p));break
	if not chosen.is_empty():
		w.caves[MOUNTAIN_ID]=make(MOUNTAIN_ID,"mountain",chosen)
		soften_room_edges(w.caves[MOUNTAIN_ID])
static func widen_mountain(w)->void:
	# Preserve the old mountain, including its exact player map and
	# existing residents. Create separate legal mountain mouths across
	# the landscape, not a relocation of an occupied legacy portal.
	if not w.expanded_formal_kanto or not w.caves_enabled:return
	if w.totals.get("mountain_homes_v1",false):
		for c in w.caves.values():
			if c.kind=="mountain":enlarge(c)
		return
	var cols:=ceili(float(w.map_width)/96.0);var rows:=ceili(float(w.map_height)/72.0)
	var rng:=RandomNumberGenerator.new();rng.seed=hash(str(w.rng.seed)+":"+str(w.get_meta("region_id","3,3"))+":mountain-homes-v1")
	var probe:Dictionary={"uid":"__mountain_geometry_probe","species_id":"ONIX","is_egg":false,"size_value":1.0,"alive":true,"attached":""}
	var added:=0
	for sy in range(rows):
		for sx in range(cols):
			if w.caves.size()>=capacity(w):break
			var id:="cave:mountain:local_%02d"%(sy*cols+sx)
			if w.caves.has(id):continue
			var lo:=Vector2i(sx*96+5,sy*72+5)
			var hi:=Vector2i(mini((sx+1)*96-6,w.map_width-5),mini((sy+1)*72-6,w.map_height-5))
			if lo.x>hi.x or lo.y>hi.y:continue
			if w.totals.get("natural_landforms_v2",false) and w.caves.get(MOUNTAIN_ID,{}).get("portals",[]).any(func(e):return Rect2i(Vector2i(sx*96,sy*72),Vector2i(96,72)).has_point(pos(e.surface))):continue
			var sites:Array=[]
			if w.totals.get("natural_landforms_v2",false):
				sites=mountain_sites(w,Rect2i(lo,hi-lo+Vector2i.ONE))
				sites.sort_custom(func(a,b):return w.Entities.hash_cell(w,a,251)<w.Entities.hash_cell(w,b,251))
			else:
				for attempt in range(180):sites.append(Vector2i(rng.randi_range(lo.x,hi.x),rng.randi_range(lo.y,hi.y)))
			for p:Vector2i in sites:
				if not w.walkable(p) or w.resource_at(p)!="" or near_portal(w,p,10 if w.totals.get("natural_landforms_v2",false) else 5) or p==w.player_obstacle:continue
				if w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),p)<=4):continue
				var at:=Vector3(p.x*32.0,p.y*32.0,0.0)
				if not w.SpatialMotion.solid_clear(w,probe,at,at):continue
				var exits:=0
				for d in DIRS:
					var q:Vector2i=p+d
					if not w.walkable(q):continue
					var dest:=Vector3(q.x*32.0,q.y*32.0,0.0)
					if w.SpatialMotion.solid_clear(w,probe,at,dest):exits+=1
				if exits<2:continue
				var c:=make(id,"mountain",[xy(p)])
				c.created=w.minute;c.last_used=w.minute
				widen_gallery(c);w.caves[id]=c;added+=1
				break
	w.geometry_shape_cache.erase(probe.uid)
	w.totals.mountain_homes_v1=true;w.totals.mountain_homes_added=added
	for c in w.caves.values():
		if c.kind=="mountain":enlarge(c)
static func enlarge(c:Dictionary)->void:
	if c.get("mountain_expansion_v2",false):return
	# New geology outside the previous rectangle; old portal coordinates,
	# existing occupied floor, materials and inventories remain untouched.
	c.size=xy(MOUNTAIN_SIZE)
	var start:=Vector2i(17,15)
	var nearest:=Vector2i(-1,-1);var dist:=INF
	for k in c.tiles:
		var q:=point(k)
		if q.distance_squared_to(start)<dist:dist=q.distance_squared_to(start);nearest=q
	if nearest==Vector2i(-1,-1):return
	var centers:Array[Vector2i]=[]
	for x in range(nearest.x,35):centers.append(Vector2i(x,nearest.y))
	for y in range(mini(nearest.y,24),maxi(nearest.y,24)+1):centers.append(Vector2i(34,y))
	for p in centers:
		for y in range(-2,3):
			for x in range(-2,3):
				var q:=p+Vector2i(x,y)
				if tile(c,q).is_empty():carve(c,q,"passage",160)
				elif int(c.tiles[key(q)].width)<160:c.tiles[key(q)].width=160
	for y in range(18,32):
		for x in range(27,44):
			var q:=Vector2i(x,y)
			if tile(c,q).is_empty():carve(c,q,"chamber",160)
	c.mountain_expansion_v2=true
	c.mineral_generated=0;c.mineral_consumed=0
static func widen_gallery(c:Dictionary)->void:
	# The mountain's 160px galleries fit the largest Onix percentile.
	if c.get("large_gallery_v1",false):return
	var route:Array[Vector2i]=[]
	for x in range(7,18):route.append(Vector2i(x,15))
	for y in range(5,16):route.append(Vector2i(17,y))
	for x in range(17,22):route.append(Vector2i(x,5))
	# Widen actual floor, not only the metadata of a one-tile passage.
	for p in route:
		for y in range(-2,3):
			for x in range(-2,3):
				var q:=p+Vector2i(x,y)
				if not inside(c,q):continue
				var t:Dictionary=tile(c,q)
				if t.is_empty():carve(c,q,"passage",160)
				else:t.width=160
	for i in range(c.portals.size()):
		var e:Dictionary=c.portals[i]
		var p:=Vector2i(7,15) if i==0 else Vector2i(21,5)
		e.inside=xy(p);e.width=160
	c.large_gallery_v1=true
static func seek_home(w,a:Dictionary)->bool:
	var roost:=day_roost(a) and daylight(w)
	var mineral:bool=Profiles.get_profile(a).get("diet","")=="mineral"
	if not w.caves_enabled or not residence(a) or a.hunger>=(65 if roost or mineral else 30) or a.thirst>=(70 if roost else 40) or a.energy<12 or a.attached!="" or w.Defense.active(a) or w.duel_of(a.uid)!="" or a.has("bird_hunt") or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty():return false
	var here:Vector2i=w.pos(a.cell);var width:=required_width(a);var choices:Array=[]
	for c in w.caves.values():
		if c.kind!="mountain":continue
		for i in range(c.portals.size()):
			var e:Dictionary=c.portals[i];var p:=pos(e.surface)
			if e.get("aquatic",false) or not e.open or width>float(e.width) or occupied(w,c.id,pos(e.inside),a.uid):continue
			if w.distance(here,p)>128:continue
			choices.append({"cave":c.id,"index":i,"p":p,"distance":w.distance(here,p)})
	choices.sort_custom(func(x,y):return x.distance<y.distance)
	for choice in choices.slice(0,6):
		if not w.SpatialMotion.landing_clear(w,a,choice.p):continue
		if here==choice.p:
			if enter(w,a,choice.cave,choice.index):return true
			if w.SpatialMotion.airborne(a) or a.has("rt_position"):
				w.SpatialMotion.arrive(w,a,here)
				if a.has("rt_space") or a.has("rt_walk") or a.has("rt_air"):return true
		else:
			w.approach(a,{"id":"","goal":choice.p},"fly" if Profiles.flies(a) else "crawl")
			if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.pos(a.cell)!=here:return true
	return false
static func local_cell(p:Vector2)->Vector2i:
	return Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
static func combat_ready(a:Dictionary,invitation:bool=true)->bool:
	if not a.has("underground") or not Profiles.biological_mobile(a) or a.underground.has("motion") or a.underground.has("point_goal") or not a.alive or a.hp<=0 or a.attached!="": return false
	# Non-invitation is the existing realtime active-body check, shared by
	# cave hostile bouts. Do not impose the rodent-social spar preference on
	# legitimate human or wild cave fighters; all attacks still pay stamina.
	if not invitation:return a.energy>=5 and a.hunger<95 and a.thirst<95 and a.sleep_pressure<98
	if a.underground.has("local_point") or a.status!="NONE" or not Profiles.rodent(a) or a.hunger>=45 or a.thirst>=55 or a.energy<15:return false
	if invitation: return a.energy>=65 and a.hunger<30 and a.thirst<38 and a.get("rodent_nursery","")=="" and not a.has("cave_food") and a.sleep_pressure<65 and a.stress<65 and a.activity=="rest"
	return true

static func hostile_space(w,ids:Array)->String:
	# Read-only native floor, volume, motion and line-of-sight admission for
	# the shared Group owner. No fake cave duel or extra battle state is made.
	if ids.size()<2 or ids.size()>8:return ""
	var cave_id:String="";var seen:Dictionary={}
	for uid in ids:
		if not uid is String or seen.has(uid) or not w.animals.has(uid) or w.duel_of(uid)!="":return ""
		seen[uid]=true
		var a:Dictionary=w.animals[uid]
		var here:String=str(a.get("underground",{}).get("cave",""))
		if here=="" or (cave_id!="" and cave_id!=here) or not w.caves.has(here) or a.underground.has("local_point") or not combat_ready(a,false) or not w.Defense.grounded(a) or not w.Realtime.supported(a):return ""
		if not floor_clear(w.caves[here],a,Motor.point(a)) or not Motor.clear(w,a,Motor.point(a),Motor.point(a)):return ""
		cave_id=here
	for i in range(ids.size()):
		var a:Dictionary=w.animals[ids[i]]
		for j in range(i+1,ids.size()):
			var b:Dictionary=w.animals[ids[j]]
			if not combat_visible(w,a,b):return ""
	return cave_id
static func floor_clear(c:Dictionary,a:Dictionary,p:Vector2)->bool:
	var v:=Body.collision_volume(a)
	if not fits(c,local_cell(p),required_width(a)): return false
	var lo:=local_cell(p-Vector2(v.x,v.y)+Vector2(0.02,0.02))
	var hi:=local_cell(p+Vector2(v.x,v.y)-Vector2(0.02,0.02))
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			if tile(c,Vector2i(x,y)).is_empty() or not river_passable(c,a,Vector2i(x,y)): return false
	return true
static func combat_clear(w,a:Dictionary,from:Vector2,to:Vector2)->bool:
	if not a.has("underground") or not from.is_finite() or not to.is_finite(): return false
	var c:Dictionary=w.caves.get(a.underground.cave,{})
	if c.is_empty(): return false
	var span:=Body.collision_volume(a)
	var steps:=maxi(1,ceili(from.distance_to(to)/2.0))
	for i in range(1,steps+1):
		var p:=from.lerp(to,float(i)/steps)
		if not floor_clear(c,a,p): return false
		if w.cave_player.get("cave","")==c.id and not native_player_present(w,c.id):
			for field in ["cell","previous"]:
				if not w.cave_player.has(field): continue
				var delta:Vector2=(p-Vector2(pos(w.cave_player[field]))*32.0).abs()
				if delta.x<span.x+15.99 and delta.y<span.y+15.99: return false
		for b in w.animals.values():
			if b.uid==a.uid or b.get("underground",{}).get("cave","")!=c.id or (not b.alive and b.get("corpse_until",-1)<=w.minute): continue
			var q:=Motor.point(b)
			if b.underground.has("motion"):
				q=render_point(b)-Vector2(16,32)
			var delta:Vector2=(p-q).abs()
			var ext:=span+Body.collision_volume(b)
			if local_cell(p)==pos(b.underground.cell) or (delta.x<ext.x-0.002 and delta.y<ext.y-0.002): return false
	return true
static func combat_move(w,a:Dictionary,destination:Vector2,forced:bool=false,pay_motion:bool=true)->bool:
	if not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or not a.alive or a.is_egg or (not forced and a.hp<=0) or a.underground.has("motion"): return false
	var origin:=Motor.point(a); var p:=Motor.unpack(Motor.pack(destination))
	if origin.distance_to(p)>Motor.TEST_MAX_PX*Motor.DT+0.001 or not combat_clear(w,a,origin,p): return false
	var old:Vector2i=pos(a.underground.cell)
	a.underground.cell=xy(local_cell(p)); a.underground.local_point=Motor.pack(p)
	if p.distance_to(Vector2(local_cell(p))*32.0)<0.0005: a.underground.erase("local_point")
	if pay_motion and not forced:
		NutritionSize.pay_energy(a,snappedf(maxf(0.0,float(a.energy)-origin.distance_to(p)/32.0*0.16*w.movement_energy_factor()*w.HumanNPC.boots_factor(w,a)),0.000001))
		if old!=local_cell(p):w.HumanNPC.boots_step(w,a)
	return true
static func combat_visible(w,a:Dictionary,b:Dictionary)->bool:
	if not a.has("underground") or not b.has("underground") or a.underground.cave!=b.underground.cave or not b.alive or b.hp<=0: return false
	var c:Dictionary=w.caves[a.underground.cave]; var p:=Motor.point(a); var q:=Motor.point(b)
	if p.distance_to(q)>192.0: return false
	var n:=maxi(1,ceili(p.distance_to(q)/4.0))
	for i in range(n+1):
		if tile(c,local_cell(p.lerp(q,float(i)/n))).is_empty(): return false
	return true
static func start_spar(w,a:Dictionary,b:Dictionary)->bool:
	if not w.realtime_combat_enabled or not w.continuous_ground_enabled or not combat_ready(a) or not combat_ready(b) or a.uid==b.uid or a.species_id!=b.species_id or not combat_visible(w,a,b): return false
	if w.duel_of(a.uid)!="" or w.duel_of(b.uid)!="" or w.minute<int(a.get("spar_retry",0)) or w.minute<int(b.get("spar_retry",0)): return false
	if not w.Realtime.supported(a) or not w.Realtime.supported(b) or not w.Realtime.Stamina.available(a,"TACKLE") or not w.Realtime.Stamina.available(b,"TACKLE"): return false
	if not w.Combat.Traits.willing(a,b,"social") or not w.Combat.Traits.willing(b,a,"social"): return false
	var c:Dictionary=w.caves[a.underground.cave]
	if not w.Combat.legal_spacing(a,b,pos(b.underground.cell)-pos(a.underground.cell),true): return false
	if not floor_clear(c,a,Motor.point(a)) or not floor_clear(c,b,Motor.point(b)) or not combat_clear(w,a,Motor.point(a),Motor.point(a)) or not combat_clear(w,b,Motor.point(b),Motor.point(b)): return false
	if tile(c,pos(a.underground.cell)).room in ["nursery","passage","storage"] or tile(c,pos(b.underground.cell)).room in ["nursery","passage","storage"]: return false
	if not w.admit_combat([a.uid,b.uid]):return false
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	var s:Dictionary={"id":id,"ids":[a.uid,b.uid],"slots":[a.underground.cell.duplicate(),b.underground.cell.duplicate()],"phase":"assemble","started":w.minute,"turn":0,"first":a.uid,"last_action":-1,"physical_spacing":true,"cave":c.id,"stages":{a.uid:{"def":0,"speed":0},b.uid:{"def":0,"speed":0}}}
	w.duels[id]=s
	w.duel_members_valid=false
	a.erase("burrow_pair"); b.erase("burrow_pair")
	w.Realtime.begin(w,s)
	w.event("cave_spar_started",a.uid,{"partner":b.uid,"cave":c.id,"session":id})
	return true
static func fits(c:Dictionary,p:Vector2i,width:float)->bool:
	var t:=tile(c,p)
	return not t.is_empty() and int(t.stability)>0 and float(t.width)+0.001>=width
static func cave_records(w,id:String="")->Array:
	var records:Array=w.animals.values()
	if "habitat_groups" in w:
		if id=="":records.append_array(w.habitat_records.values())
		else:
			for group_key in w.habitat_groups:
				if not str(group_key).begins_with("cave:"+id+":"):continue
				for uid in w.habitat_groups[group_key].ids:records.append(w.habitat_records[uid])
			for uid in w.habitat_pending_wake:
				var a:Dictionary=w.habitat_records.get(uid,{})
				if a.get("underground",{}).get("cave","")==id:records.append(a)
	if "detailed_records" in w:records.append_array(w.detailed_records.values())
	return records
static func occupied(w,id:String,p:Vector2i,except:String="",player:bool=true)->bool:
	if player and not native_player_present(w,id) and w.cave_player.get("cave","")==id and (pos(w.cave_player.cell)==p or pos(w.cave_player.get("previous",[-1,-1]))==p): return true
	for a in cave_records(w,id):
		if a.uid==except or not a.alive and int(a.get("corpse_until",-1))<=w.minute: continue
		var u:Dictionary=a.get("underground",{})
		if u.get("cave","")!=id: continue
		if pos(u.cell)==p or (u.has("motion") and pos(u.motion.to)==p): return true
	return false
static func native_player_present(w,id:String)->bool:
	var uid:String=w.get_meta("native_player_uid","")
	return uid!="" and w.animals.get(uid,{}).get("underground",{}).get("cave","")==id
static func path(c:Dictionary,from:Vector2i,to:Vector2i,width:float,blocked:Dictionary={})->Array:
	if not fits(c,from,width) or not fits(c,to,width) or blocked.has(key(to)): return []
	if from==to: return [xy(from)]
	var queue:Array[Vector2i]=[from]; var parent:Dictionary={key(from):""}; var i:=0
	while i<queue.size():
		var p:Vector2i=queue[i]; i+=1
		for d in DIRS:
			var q:=p+Vector2i(d); var k:=key(q)
			if parent.has(k) or blocked.has(k) or not fits(c,q,width): continue
			parent[k]=key(p); queue.append(q)
			if q==to:
				var result:Array=[xy(q)]; var back:String=parent[k]
				while back!="":
					result.push_front(xy(point(back))); back=parent[back]
				return result
	return []
static func actor_path(w,c:Dictionary,a:Dictionary,from:Vector2i,to:Vector2i)->Array:
	var walls:=blocked(w,c.id,a.uid)
	if c.has("river"):
		if Profiles.aquatic_resident(a):
			for k in c.tiles:
				if not river_passable(c,a,point(k)):walls[k]=true
		else:
			for k in c.river.cells:
				if not river_passable(c,a,point(k)):walls[k]=true
	if (not residence(a) and not Profiles.aquatic_resident(a)) or c.kind!="mountain" or required_width(a)<=32.0:
		return path(c,from,to,required_width(a),walls)
	# Existing BFS with an eroded floor mask for this actual body extent.
	for k in c.tiles:
		var q:=point(k)
		if not floor_clear(c,a,Vector2(q)*32.0):walls[k]=true
	# Also reserve other residents' physical body extents, not just centers.
	var own:=Body.collision_volume(a)
	for b in cave_records(w,c.id):
		if b.uid==a.uid or b.get("underground",{}).get("cave","")!=c.id or (not b.alive and b.get("corpse_until",-1)<=w.minute):continue
		var ext:=own+Body.collision_volume(b)
		var centers:Array=[pos(b.underground.cell)]
		if b.underground.has("motion"):centers.append(pos(b.underground.motion.to))
		for center in centers:
			for y in range(-ceili(ext.y/32.0),ceili(ext.y/32.0)+1):
				for x in range(-ceili(ext.x/32.0),ceili(ext.x/32.0)+1):
					if absf(x*32.0)<ext.x-0.002 and absf(y*32.0)<ext.y-0.002:walls[key(center+Vector2i(x,y))]=true
	return path(c,from,to,required_width(a),walls)

# Boss arenas are selected from REAL cave tiles and the existing original
# locomotion mask. Scaled body geometry is evaluated only in a read-only
# probe; SpecialBattle alone owns the eventual battle form and activation.
const BOSS_ARENA_SCALES=[3.0,2.5,2.0,1.5]
const TERA_BOSS_ARENA_SCALES=[1.0]
const BOSS_ARENA_SEARCH_LIMIT:=96
static func boss_arena(w,c:Dictionary,guardian:Dictionary,hero:Dictionary,anchor:Vector2i,scales:Array=BOSS_ARENA_SCALES)->Dictionary:
	if c.get("kind","")!="mountain" or c.get("portals",[]).is_empty() or not w.animals.has(guardian.get("uid","")) or not hero.get("underground",{}).get("cave","")==c.id:return {}
	var entrance:Vector2i=pos(c.portals[0].inside)
	var mover:Dictionary=guardian.duplicate(true)
	mover.erase("rt_position");mover.erase("rt_walk");mover.erase("rt_space")
	mover.erase("dynamax_scale")
	mover.underground={"cave":c.id,"cell":xy(entrance),"entry":0,"since":w.minute}
	if not fits(c,entrance,required_width(mover)):return {}
	var reachable:Dictionary=connected_tiles(c,entrance,required_width(mover))
	var obstacles:Dictionary=blocked(w,c.id,guardian.uid)
	var cells:Array=[]
	for k in reachable:
		var p:Vector2i=point(k)
		if tile(c,p).get("room","") not in ["hall","chamber","gallery","passage"] or p.distance_to(entrance)<3.0 or obstacles.has(k):continue
		cells.append(p)
	cells.sort_custom(func(a,b):return a.distance_squared_to(anchor)<b.distance_squared_to(anchor) if a.distance_squared_to(anchor)!=b.distance_squared_to(anchor) else key(a)<key(b))
	var hero_from:Vector2i=pos(hero.underground.cell)
	for site:Vector2i in cells.slice(0,BOSS_ARENA_SEARCH_LIMIT):
		var travel:Array=actor_path(w,c,mover,entrance,site)
		if travel.size()<2:continue
		var boss_center:Vector2=Vector2(site)*32.0
		for wanted:float in scales:
			if wanted<1.0 or wanted>3.0:continue
			var enlarged:Dictionary=mover.duplicate(true)
			enlarged.underground.cell=xy(site)
			if wanted>1.0:enlarged.dynamax_scale=wanted
			if not fits(c,site,required_width(enlarged)) or not floor_clear(c,enlarged,boss_center) or not combat_clear(w,enlarged,boss_center,boss_center):continue
			for d:Vector2i in [Vector2i(3,0),Vector2i(-3,0),Vector2i(0,3),Vector2i(0,-3),Vector2i(2,1),Vector2i(-2,1),Vector2i(1,2),Vector2i(1,-2),Vector2i(4,0),Vector2i(-4,0)]:
				var stands:Vector2i=site+d
				if stands==hero_from or not fits(c,stands,required_width(hero)) or occupied(w,c.id,stands,hero.uid):continue
				var near:Dictionary=hero.duplicate(true);near.underground.cell=xy(stands);near.underground.erase("local_point")
				if not floor_clear(c,near,Vector2(stands)*32.0) or not combat_visible(w,near,enlarged):continue
				var distance:Vector2=(Vector2(stands-site)*32.0).abs()
				var ext:Vector3=Body.collision_volume(near)+Body.collision_volume(enlarged)
				if distance.x<ext.x-0.002 and distance.y<ext.y-0.002:continue
				var hero_route:Array=actor_path(w,c,hero,hero_from,stands)
				if hero_route.is_empty():continue
				return {"cave":c.id,"guardian":guardian.uid,"start":xy(entrance),"site":xy(site),"player_site":xy(stands),"route":travel,"player_route":hero_route,"scale":wanted}
	return {}

static func boss_arena_step(w,c:Dictionary,guardian:Dictionary,arena:Dictionary)->String:
	# Actual world UID must already have ENTERED the cave through its real
	# portal. Never teleport to an arena or write an actor's cell directly.
	if arena.get("cave","")!=c.id or arena.get("guardian","")!=guardian.get("uid","") or not coord(arena.get("site",null)) or not guardian.has("underground") or guardian.underground.get("cave","")!=c.id or not guardian.alive or guardian.hp<=0 or w.duel_of(guardian.uid)!="":return "not_admitted"
	var u:Dictionary=guardian.underground
	if u.has("motion") or u.has("point_goal") or u.has("local_point"):return "moving"
	var target:Vector2i=pos(arena.site)
	if pos(u.cell)==target:
		var projection:Dictionary=guardian.duplicate(true)
		if float(arena.get("scale",1.0))>1.0:projection.dynamax_scale=float(arena.scale)
		else:projection.erase("dynamax_scale")
		return "arrived" if floor_clear(c,projection,Vector2(target)*32.0) and combat_clear(w,projection,Vector2(target)*32.0,Vector2(target)*32.0) else "space_changed"
	if actor_path(w,c,guardian,pos(u.cell),target).size()<2:return "route_blocked"
	request_move(w,guardian,target)
	if u.has("motion"):
		w.event("cave_boss_arena_move",guardian.uid,{"cave":c.id,"from":u.cell.duplicate(),"to":arena.site.duplicate(),"scale_probe":float(arena.get("scale",1.0))})
		return "moving"
	return "route_blocked"
## A connectivity check needs reachability, not a reconstructed path to
## every tile. Same neighbours and width gates as path(), one BFS.
static func connected_tiles(c:Dictionary,from:Vector2i,width:float)->Dictionary:
	var seen:Dictionary={}
	if not fits(c,from,width):return seen
	var queue:Array[Vector2i]=[from];seen[key(from)]=true
	var i:=0
	while i<queue.size():
		var p:Vector2i=queue[i];i+=1
		for d in DIRS:
			var q:=p+Vector2i(d);var k:=key(q)
			if seen.has(k) or not fits(c,q,width):continue
			seen[k]=true;queue.append(q)
	return seen
static func blocked(w,id:String,uid:String)->Dictionary:
	var out:Dictionary={}
	for a in cave_records(w,id):
		if a.uid==uid or not a.alive and int(a.get("corpse_until",-1))<=w.minute: continue
		var u:Dictionary=a.get("underground",{})
		if u.get("cave","")!=id: continue
		out[key(pos(u.cell))]=true
		if u.has("motion"): out[key(pos(u.motion.to))]=true
	if w.cave_player.get("cave","")==id and not native_player_present(w,id):
		out[key(pos(w.cave_player.cell))]=true
		if w.cave_player.has("previous"): out[key(pos(w.cave_player.previous))]=true
	return out
static func surface_ready(w,a:Dictionary)->bool:
	return Profiles.mobile(a) and (not Profiles.flies(a) or Profiles.digs(a) or residence(a)) and w.Defense.grounded(a) and not a.has("rt_position") and w.duel_of(a.uid)=="" and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty() and not w.Tribes.on_duty(w,a.uid) and not a.has("caught_by")
static func needs_exit(w,a:Dictionary)->bool:
	# A dependent nursery resident needs its carrier to enter, not an exit
	# reservation. Once independent or in severe need it retains priority.
	if w.Rodents.dependent(a) or a.is_egg or not a.alive or a.hp<=0:return false
	if day_roost(a):return (a.thirst>=75 or a.hunger>=70) if daylight(w) else (a.hunger>=20 or a.thirst>=40 or a.energy>=70 and a.sleep_pressure<35)
	return a.thirst>=48 or a.hunger>=38
static func outgoing_waits(w,c:Dictionary,uid:String)->bool:
	for other in cave_records(w,c.id):
		if other.uid!=uid and not Profiles.aquatic_resident(other) and other.get("underground",{}).get("cave","")==c.id and needs_exit(w,other): return true
	return false
static func yield_surface_mouth(w,a:Dictionary)->bool:
	if not w.caves_enabled or Profiles.aquatic_resident(a) or not surface_ready(w,a): return false
	var here:Vector2i=w.pos(a.cell)
	for other in w.animals.values():
		if not other.has("underground"): continue
		if not needs_exit(w,other): continue
		var u:Dictionary=other.get("underground",{})
		var c:Dictionary=w.caves.get(u.get("cave",""),{})
		if c.is_empty(): continue
		for e in c.portals:
			if e.get("aquatic",false) or not e.open or pos(u.cell)!=pos(e.inside): continue
			var mouth:=pos(e.surface)
			if here!=mouth and (not w.spatial_motion_enabled or not w.SpatialMotion.overlaps(a,w.Motor.point3(w,a),other,Vector3(mouth.x*32.0,mouth.y*32.0,0.0))): continue
			for d in w.DIRS:
				var dest:Vector2i=here+d
				if dest==mouth or not w.walkable(dest) or not w.SpatialMotion.landing_clear(w,a,dest): continue
				if w.SpatialMotion.overlaps(a,Vector3(dest.x*32.0,dest.y*32.0,0.0),other,Vector3(mouth.x*32.0,mouth.y*32.0,0.0)): continue
				w.approach(a,{"id":"","goal":dest},"crawl")
				if w.pos(a.cell)!=here or a.has("rt_walk"):
					w.event("cave_mouth_yield",a.uid,{"cave":c.id,"waiting":other.uid,"goal":w.xy(dest)})
					return true
	return false
static func enter(w,a:Dictionary,id:String,index:int)->bool:
	if a.has("body_shape"): return false
	if not w.caves_enabled or not w.caves.has(id) or not surface_ready(w,a) or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a): return false
	var c:Dictionary=w.caves[id]
	if c.kind=="interior" and (not a.get("player_avatar",false) or c.interior.level!=2 or w.Entities.Buildings.type_of(w.Entities.Buildings.layer_at(w,pos(c.portals[0].surface),2))!=Floors.STAIR):return false
	if index<0 or index>=c.portals.size(): return false
	if not Profiles.aquatic_resident(a) and c.portals.filter(func(e):return not e.get("aquatic",false)).size()==1 and outgoing_waits(w,c,a.uid) and not w.Defense.active(a): return false
	var e:Dictionary=c.portals[index]
	var p:=pos(e.inside); var width:=required_width(a)
	if e.get("aquatic",false)!=Profiles.aquatic_resident(a):return false
	if e.get("aquatic",false) and not RiverLife.entry_ok(w,c,a,index):return false
	if not e.open or pos(a.cell)!=pos(e.surface) or width>float(e.width) or not fits(c,p,width) or occupied(w,id,p,a.uid): return false
	if residence(a) and c.kind=="mountain" and c.get("large_gallery_v1",false):
		if not floor_clear(c,a,Vector2(p)*32.0):return false
		for b in cave_records(w,id):
			if b.uid==a.uid or b.get("underground",{}).get("cave","")!=id or not b.alive:continue
			var ext:=Body.collision_volume(a)+Body.collision_volume(b)
			var delta:Vector2=(Vector2(p-pos(b.underground.cell))*32.0).abs()
			if delta.x<ext.x-0.002 and delta.y<ext.y-0.002:return false
	if Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)>0.01: return false
	w.Defense.clear(w,a,"cave_entered"); w.SpatialMotion.release(a)
	a.underground={"cave":id,"cell":e.inside.duplicate(),"entry":index,"since":w.minute,"intent":"shelter"}
	a.activity="rest"; a.target=""; c.last_used=w.minute
	var expedition:Dictionary=c.get("expedition",{})
	# Only a previously issued interior guardian with its actual arena
	# may resume it after native re-entry. Historical surface-only chiefs
	# do not silently switch venues.
	if expedition.get("guardian","")==a.uid and expedition.get("boss_venue","")=="surface" and expedition.get("boss_result","")=="" and expedition.get("boss_cave_arena_failure","")=="guardian_left" and index==0 and not expedition.get("boss_cave_arena",{}).is_empty():
		expedition.boss_venue="interior";expedition.boss_arena_arrived=false
		w.event("cave_expedition_guardian_returned",a.uid,{"cave":id,"portal":index})
	e.scent_at=w.minute
	w.event("cave_entered",a.uid,{"cave":id,"portal":index,"cell":e.inside.duplicate()})
	return true
static func leave(w,a:Dictionary,index:int)->bool:
	var u:Dictionary=a.get("underground",{})
	if u.is_empty() or u.has("motion") or u.has("point_goal") or (u.has("local_point") and not a.get("player_avatar",false)) or w.duel_of(a.uid)!="" or not a.alive or a.hp<=0: return false
	var c:Dictionary=w.caves[u.cave]
	if c.kind=="interior" and c.interior.level!=2:return false
	if index<0 or index>=c.portals.size(): return false
	var e:Dictionary=c.portals[index]; var surface:=pos(e.surface)
	if e.get("aquatic",false)!=Profiles.aquatic_resident(a):return false
	var legal:bool=w.Entities.liquid_at(w,surface) and w.Entities.Basins.supports(w,a,surface) if e.get("aquatic",false) else w.walkable(surface)
	if not e.open or pos(u.cell)!=pos(e.inside) or required_width(a)>float(e.width) or not legal or surface==w.player_obstacle: return false
	# Validate on the actual surface, not using the stale entrance anchor.
	var probe:=a.duplicate(true); probe.erase("underground"); probe.cell=e.surface.duplicate()
	if w.spatial_motion_enabled and not w.SpatialMotion.landing_clear(w,probe,surface): return false
	if w.ground_blockers(a.uid).has(w.key(surface)): return false
	var expedition:Dictionary=c.get("expedition",{})
	if expedition.get("guardian","")==a.uid and expedition.get("boss_venue","surface")=="interior":
		# The actual guardian may leave for food/water. The encounter follows
		# this same UID to the surface, not an unreachable empty arena.
		expedition.boss_arena_arrived=false;expedition.boss_venue="surface"
		expedition.boss_cave_arena_failure="guardian_left"
		w.event("cave_expedition_guardian_surface",a.uid,{"cave":c.id,"portal":index,"cell":e.surface.duplicate()})
	a.cell=e.surface.duplicate(); a.erase("underground"); a.activity="swim" if e.get("aquatic",false) else "crawl"
	a.erase("burrow_pair")
	if Profiles.digs(a): a.burrow_retry=w.minute+30
	e.scent_at=w.minute
	w.event("cave_exited",a.uid,{"cave":c.id,"portal":index,"cell":a.cell.duplicate()})
	return true
static func request_move(w,a:Dictionary,goal:Vector2i)->bool:
	var u:Dictionary=a.get("underground",{})
	if u.is_empty() or u.has("motion") or u.has("point_goal") or w.duel_of(a.uid)!="" or not a.alive or a.hp<=0: return false
	if u.has("local_point"):
		if a.get("player_avatar",false):request_point(w,a,Vector2(pos(u.cell))*32.0)
		return false
	var c:Dictionary=w.caves[u.cave]
	var route:=actor_path(w,c,a,pos(u.cell),goal)
	if route.size()<2: return route.size()==1
	var to:Vector2i=pos(route[1]); var d:=to-pos(u.cell)
	a.direction=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
	a.activity="swim" if Profiles.aquatic_resident(a) else "crawl"
	if w.continuous_ground_enabled:
		u.motion={"to":xy(to),"goal":xy(goal),"progress":0.0};w.note_motion_change(a.uid)
	else: finish_move(w,a,to)
	return false
static func request_point(w,a:Dictionary,destination:Vector2)->bool:
	var u:Dictionary=a.get("underground",{})
	if u.is_empty() or not a.get("player_avatar",false) or u.has("motion") or u.has("point_goal") or w.duel_of(a.uid)!="" or not Profiles.biological_mobile(a):return false
	var from:=Motor.point(a);var delta:=destination-from
	if not destination.is_finite() or delta.length()<0.001 or delta.length()>24.01 or not combat_clear(w,a,from,destination) or not w.admit_motion(a,false):return false
	u.point_goal=Motor.pack(destination);w.note_motion_change(a.uid)
	w.Realtime.face(a,delta);a.activity="swim" if Profiles.aquatic_resident(a) else "crawl"
	return true
static func finish_move(w,a:Dictionary,to:Vector2i)->void:
	a.underground.cell=xy(to); a.underground.erase("motion"); NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-0.16*w.movement_energy_factor()*w.HumanNPC.boots_factor(w,a)))
	w.HumanNPC.boots_step(w,a)
	w.totals.steps+=1
	w.event("cave_step",a.uid,{"cave":a.underground.cave,"cell":a.underground.cell.duplicate()})
	w.Tribes.Strategy.finish_cave_withdraw(w,a,to)
static func lod_eligible(w,a:Dictionary)->bool:
	var u:Dictionary=a.get("underground",{})
	return int(w.get_meta("lod_motion_stride",1))==6 and w.expanded_formal_kanto and not u.is_empty() and u.has("motion") and not u.has("local_point") and u.cave!=str(w.get_meta("lod_cave_focus","")) and a.alive and a.hp>0 and not a.is_egg and a.get("custody","wild")=="wild" and not a.has("trainer_id") and str(a.get("nickname",""))=="" and not a.has("quest_id") and not a.has("material_carry") and not a.has("cave_food") and not w.Defense.active(a) and w.duel_of(a.uid)=="" and w.world_fields.is_empty() and w.field_runners.is_empty() and w.rampage_ids.is_empty()
static func advance(w,a:Dictionary)->void:
	var u:Dictionary=a.get("underground",{})
	if w.duel_of(a.uid)!="": return
	if u.has("point_goal"):
		if not Profiles.biological_mobile(a):u.erase("point_goal");return
		var from:=Motor.point(a);var dest:=Motor.unpack(u.point_goal);var old:=pos(u.cell)
		var speed:=Motor.speed(float(w.individual.stats(a).SPEED),Motor.TEST_MAX_PX,0.6*lerpf(0.5,1.0,float(a.energy)/100.0))
		if not combat_move(w,a,from.move_toward(dest,speed*Motor.DT)):u.erase("point_goal");return
		if old!=pos(u.cell):
			w.totals.steps+=1;w.event("cave_step",a.uid,{"cave":u.cave,"cell":u.cell.duplicate()})
		if Motor.point(a).distance_to(dest)<0.001:u.erase("point_goal")
		return
	if u.has("local_point"):
		if a.get("player_avatar",false) and w.get_meta("direct_control_uid","")==a.uid:return
		if a.alive and a.hp>0:
			var p:=Motor.point(a); var dest:=Vector2(pos(u.cell))*32.0
			combat_move(w,a,p.move_toward(dest,60.0*Motor.DT),false)
		return
	if not u.has("motion"): return
	if not a.alive or a.hp<=0: u.erase("motion"); return
	var steps:=1
	if lod_eligible(w,a):
		steps=int(u.motion.get("lod_wait",0))+1
		if steps<6:
			u.motion.lod_wait=steps;w.lod_motion_waits+=1;return
		w.lod_motion_updates+=1
	u.motion.erase("lod_wait")
	var to:=pos(u.motion.to); var c:Dictionary=w.caves[u.cave]
	if not fits(c,to,required_width(a)) or not river_passable(c,a,to) or occupied(w,c.id,to,a.uid):
		u.erase("motion"); return
	var speed:=Motor.speed(float(w.individual.stats(a).SPEED),Motor.TEST_MAX_PX,0.6*lerpf(0.5,1.0,float(a.energy)/100.0))*(0.8 if a.has("material_carry") else 1.0)
	# A reserved adjacent edge is the only coarse movement unit. Advance
	# its real paid progress, never jump across the cave or through walls.
	var increment:=snappedf(speed*Motor.DT/32.0,0.000001)
	u.motion.progress=minf(1.0,snappedf(float(u.motion.progress)+(speed*Motor.DT/32.0 if steps==1 else increment*steps),0.000001))
	if u.motion.progress>=1.0:
		var goal:=pos(u.motion.get("goal",u.motion.to))
		finish_move(w,a,to)
		if goal!=to: request_move(w,a,goal)
static func render_point(a:Dictionary)->Vector2:
	var u:Dictionary=a.underground
	var p:=Motor.point(a)
	if u.has("motion"): p=p.lerp(Vector2(pos(u.motion.to))*32.0,float(u.motion.progress))
	return p+Vector2(16,32)
static func try_refuge(w,a:Dictionary,threat:Vector2i)->bool:
	if not w.caves_enabled or not Profiles.capability(a,"cave_refuge") or a.hunger>=70 or a.thirst>=75 or a.energy<12 or a.attached!="": return false
	var here:Vector2i=w.pos(a.cell); var choice:Dictionary={}; var best:=5
	for c in w.caves.values():
		if c.kind=="interior":continue
		for i in range(c.portals.size()):
			var e:Dictionary=c.portals[i]; var p:=pos(e.surface)
			if e.get("aquatic",false) or not e.open or required_width(a)>float(e.width) or occupied(w,c.id,pos(e.inside),a.uid) or w.distance(threat,p)<2: continue
			var distance:int=w.distance(here,p)
			if distance>=best or (here!=p and w.route(here,p,false,w.ground_blockers(a.uid)).is_empty()): continue
			best=distance; choice={"id":c.id,"index":i,"goal":p}
	if choice.is_empty(): return false
	if here==choice.goal and enter(w,a,choice.id,choice.index): return true
	w.approach(a,{"id":"","goal":choice.goal},"crawl")
	return true
static func update_expedition_guard(w,a:Dictionary,c:Dictionary)->String:
	var e:Dictionary=c.get("expedition",{})
	if e.get("boss_venue","surface")!="interior" or e.get("guardian","")!=a.uid or e.get("boss_result","")!="" or a.get("custody","wild")!="wild":return "inactive"
	if not a.alive or a.hp<=0 or w.duel_of(a.uid)!="":return "inactive"
	var arena:Dictionary=e.get("boss_cave_arena",{})
	if arena.is_empty():return "unavailable"
	if a.get("underground",{}).get("cave","")!=c.id:
		e.boss_arena_arrived=false;e.boss_cave_arena_failure="guardian_left"
		return "guardian_left"
	# Real needs retain priority. The expedition does not make wild bodies
	# immortal, force a return through a wall, or waive movement energy.
	if needs_exit(w,a) or a.hunger>=25 or a.thirst>=35 or a.energy<15 or a.sleep_pressure>=65:
		e.boss_arena_arrived=false
		return "needs"
	var status:=boss_arena_step(w,c,a,arena)
	if status=="arrived":
		if not e.get("boss_arena_arrived",false):
			e.boss_arena_arrived=true
			w.event("cave_expedition_boss_arena_arrived",a.uid,{"cave":c.id,"cell":a.underground.cell.duplicate(),"scale_probe":arena.scale})
		e.boss_cave_arena_failure=""
	else:
		e.boss_arena_arrived=false
		if status in ["route_blocked","space_changed"]:e.boss_cave_arena_failure=status
	return status

static func tick_actor(w,a:Dictionary)->void:
	var u:Dictionary=a.underground; var c:Dictionary=w.caves[u.cave]
	if a.is_egg:
		a.egg_steps=w.individual.remaining_egg_steps(a)
		if a.stage_age>=w.Reproduction.incubation(a):
			var adult:=a.duplicate(true); adult.is_egg=false
			if fits(c,pos(u.cell),required_width(adult)) and (not Profiles.aquatic_resident(adult) or RiverLife.egg_site(w,c,adult,pos(u.cell))) and w.individual.hatch(a):
				a.stage_age=0; a.activity="hatch"; a.hunger=30; w.totals.hatches+=1
				if Profiles.rodent(a): a.rodent_feeds=0; a.rodent_nursery=c.id
				w.event("hatch",a.uid,{"cave":c.id})
		return
	a.hunger=minf(100.0,float(a.hunger)+Profiles.Size.hunger_step(Profiles.get_profile(a)))
	a.thirst=minf(100.0,float(a.thirst)+0.22*w.need_factor()); a.energy=maxf(0.0,float(a.energy)-0.24*w.basal_energy_factor(a))
	if a.hunger>=95 or a.thirst>=95: Vitals.harm(w,a,0.4)
	if Profiles.rodent(a):
		var span:=Profiles.adult_lifespan_minutes(a)
		if float(a.age)>span*0.85: Vitals.harm(w,a,0.1+0.6*clampf((float(a.age)-span*0.85)/(span*0.15),0,1))
	if a.hp<=0:
		u.erase("motion"); a.activity="rest"; Vitals.ko_tick(w,a); return
	if u.has("motion") or u.has("local_point") or w.duel_of(a.uid)!="": return
	if w.get_meta("direct_control_uid","")==a.uid:
		if a.activity in ["rest","sleep"] and a.hunger<90 and a.thirst<90:
			if a.has("human_equipment"):w.HumanNPC.rest_here(w,a,a.activity=="sleep")
			else:Vitals.restore_energy(a,1.5 if a.activity=="sleep" else 0.8,a.activity=="sleep")
		return
	if a.species_id=="HUMAN":
		# Bag/resource actions execute only after the biological transaction.
		w.human_ready_ids[a.uid]=true;a.activity="observe";a.target="";return
	if Profiles.aquatic_resident(a):
		if river_depth(c,pos(u.cell))<=0:Vitals.harm(w,a,5.0)
		if a.thirst>=35 and river_take(w,a,c):return
		if RiverLife.eat(w,c,a):return
		if a.hunger<40 and RiverLife.native_pair(w,c,a):return
		if a.hunger>=55 or river_depth(c,pos(u.cell))<=0:
			for row in RiverLife.exit_rows(w,c,a):
				if row.route.size()==1:
					if leave(w,a,row.index):return
				else:request_move(w,a,pos(row.route.back()));return
		a.activity="rest";Vitals.restore_energy(a,0.45);return
	var cohort_pool:Dictionary=w.RemoteCohorts.cave_pool(w,a,c)
	if not cohort_pool.is_empty():w.remote_cohort_actor_ticks+=1
	# Real biology owns guarding after arrival, not the player's movement
	# or render frame. Use the same native path and paid movement.
	var expedition_status:=update_expedition_guard(w,a,c)
	if expedition_status=="arrived":
		a.activity="rest";Vitals.restore_energy(a,0.5)
		return
	if expedition_status=="moving":return
	if w.minute%15==0 and a.entertainment<65 and combat_ready(a):
		for b in w.animals.values():
			if b.entertainment<75 and start_spar(w,a,b): return
	# A resident at the only mouth must yield to hungry/thirsty occupants.
	# Never leave a newborn or injured body blocking a passage indefinitely
	# by sending healthy arrivals into a full, unfinished burrow.
	if not Profiles.aquatic_resident(a) and c.portals.filter(func(e):return not e.get("aquatic",false)).size()==1 and outgoing_waits(w,c,a.uid) and not a.is_egg:
		var mouth:=pos(c.portals[0].inside)
		if pos(u.cell)==mouth and leave(w,a,0): return
		if not needs_exit(w,a):
			var route:=path(c,pos(u.cell),mouth,required_width(a),blocked(w,c.id,a.uid))
			if not route.is_empty():
				request_move(w,a,mouth); return
	if w.RemoteCohorts.cave_seep(w,a,c,cohort_pool):return
	if w.kanto_test_profile and a.hunger>=25 and w.Meat.forage_cave(w,a,c): return
	if w.Entities.Next.underground_roots(w,a,c): return
	if Profiles.rodent(a) and w.Rodents.underground_tick(w,a,c): return
	if c.kind=="mountain" and c.get("mountain_expansion_v2",false) and w.expanded_formal_kanto:
		if a.thirst<48 and a.hunger>=25 and Profiles.get_profile(a).get("diet","")=="mineral":
			for b in cave_records(w,c.id):
				if b.get("underground",{}).get("cave","")!=c.id or w.Meat.material_stock(b)<=0 or b.body_remains.kind not in ["metal","stone"]:continue
				if w.distance(pos(u.cell),pos(b.underground.cell))>1:continue
				var mineral:="iron_ore" if b.body_remains.kind=="metal" else "basalt"
				var n:=mini(w.Meat.material_stock(b),Profiles.Size.food_meal(a,float(w.SpecialFood.MINERALS[mineral].nutrition),Profiles.get_profile(a)))
				if w.Meat.material_debit(w,a,b,n):NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-1.5));return
			if w.RemoteCohorts.cave_mineral(w,a,c,cohort_pool):return
		if a.thirst<40 and a.hunger<35 and a.energy>=65 and a.sleep_pressure<55 and can_dig(a) and (c.dig.get("uid","")==a.uid or w.optional_due(a,30)) and mountain_dig(w,a,c):return
	if not Profiles.rodent(a) and can_dig(a) and not needs_exit(w,a) and (permanent_resident(a,c) or w.minute-int(u.since)<60) and a.sleep_pressure<65 and w.Rodents.build(w,a,c): return
	var here:=pos(u.cell); var width:=required_width(a)
	# Needs can interrupt the shelter. No hidden free meals or teleport exit.
	if needs_exit(w,a) or (Profiles.rodent(a) and (not w.Rodents.child_for(w,a).is_empty() or a.get("rodent_visit",{}).get("cave",c.id)!=c.id)) or (not permanent_resident(a,c) and w.minute-int(u.since)>=60):
		if a.hunger>=45 and eat_cache(w,a): return
		var best:Array=[]; var index:=-1
		for i in range(c.portals.size()):
			var e:Dictionary=c.portals[i]
			if e.get("aquatic",false) or not e.open or float(e.width)<width or w.player_obstacle==pos(e.surface) or w.ground_blockers(a.uid).has(w.key(pos(e.surface))): continue
			var r:=actor_path(w,c,a,here,pos(e.inside))
			if not r.is_empty() and (best.is_empty() or r.size()<best.size()): best=r; index=i
		if index>=0:
			if here==pos(c.portals[index].inside): leave(w,a,index)
			else: request_move(w,a,pos(c.portals[index].inside))
			return
	else:
		var best:Array=[]
		var room_candidates:Array=[]
		for k in c.tiles:
			var t:Dictionary=c.tiles[k]
			if t.room not in ["rest","nursery","alcove"]+(["hall","chamber"] if residence(a) else []): continue
			if residence(a) and not floor_clear(c,a,Vector2(point(k))*32.0):continue
			if residence(a) and c.portals.any(func(e):return point(k).distance_to(pos(e.inside))<3.0):continue
			room_candidates.append(point(k))
		room_candidates.sort_custom(func(x,y):return x.distance_squared_to(here)<y.distance_squared_to(here))
		for q in room_candidates:
			var r:=actor_path(w,c,a,here,q)
			if not r.is_empty():
				best=r
				break
		if best.size()>1: request_move(w,a,pos(best.back())); return
	a.activity="sleep" if a.sleep_pressure>35 or Climate.rest_window(w,a) else "rest"
	Vitals.restore_energy(a,1.5 if a.activity=="sleep" else 0.5,a.activity=="sleep")
static func can_dig(a:Dictionary)->bool:
	return Profiles.digs(a) and Profiles.biological_mobile(a)
static func wall_contact(c:Dictionary,a:Dictionary,stand:Vector2i,target:Vector2i)->bool:
	var d:=target-stand
	if d==Vector2i.ZERO or d.x!=0 and d.y!=0:return false
	var ext:=Body.collision_volume(a)
	var reach:=ceili((ext.x if d.x!=0 else ext.y)/32.0+0.5)
	if absi(d.x)+absi(d.y)>maxi(1,reach):return false
	if not inside(c,target) or not tile(c,target).is_empty():return false
	if c.kind=="hollow" and not bounds(c).grow(-1).has_point(target):return false
	var step:=Vector2i(signi(d.x),signi(d.y));var p:=stand+step
	while p!=target:
		if tile(c,p).is_empty():return false
		p+=step
	return floor_clear(c,a,Vector2(stand)*32.0)
static func mountain_dig(w,a:Dictionary,c:Dictionary)->bool:
	if not can_dig(a) or a.energy<12 or a.thirst>=48:return false
	var here:=pos(a.underground.cell)
	if not c.dig.is_empty():
		if c.dig.uid!=a.uid:
			var worker:Dictionary=w.animals.get(c.dig.uid,{})
			if worker.get("underground",{}).get("cave","")==c.id and w.minute-int(c.dig.last)<=30:return false
			c.dig={}
		else:
			var target:=pos(c.dig.cell)
			if wall_contact(c,a,here,target):return excavate(w,a,c.id,target)
			for k in c.tiles:
				var q:=point(k)
				if wall_contact(c,a,q,target) and not actor_path(w,c,a,here,q).is_empty():
					request_move(w,a,q);return a.underground.has("motion")
			c.dig={}
	var sites:Array=[]
	for k in c.tiles:
		var p:=point(k)
		if p.distance_to(here)>12 or not floor_clear(c,a,Vector2(p)*32.0):continue
		for d in DIRS:
			for span in range(1,5):
				var q:Vector2i=p+d*span
				if not tile(c,q).is_empty():continue
				if wall_contact(c,a,p,q):sites.append({"stand":p,"target":q,"score":p.distance_squared_to(here)})
				break
	sites.sort_custom(func(x,y):return x.score<y.score)
	for s in sites.slice(0,12):
		if s.stand==here:return excavate(w,a,c.id,s.target)
		if not actor_path(w,c,a,here,s.stand).is_empty():
			request_move(w,a,s.stand);return a.underground.has("motion")
	return false
static func mineral_forage(w,a:Dictionary,c:Dictionary,shared_tiles:Variant=null)->bool:
	var here:=pos(a.underground.cell)
	var choices:Array=[]
	for k in c.tiles if shared_tiles==null else shared_tiles:
		var t:Dictionary=c.tiles.get(k,{})
		if int(t.get("mineral",0))<=0:continue
		var q:=point(k)
		# Rubble can be reached from the neighboring tunnel even when the
		# huge animal cannot yet fit inside the newly excavated tile.
		var ext:=Body.collision_volume(a)
		var delta:Vector2=(Vector2(q-here)*32.0).abs()
		if delta.x<=ext.x+32 and delta.y<=ext.y+32 and (q==here or not path(c,here,q,1.0).is_empty()):
			return w.SpecialFood.mineral_cave_debit(w,a,c,k)>0
		choices.append(q)
	choices.sort_custom(func(x,y):return x.distance_squared_to(here)<y.distance_squared_to(here))
	for q in choices.slice(0,6):
		for d in DIRS:
			var stand:Vector2i=q+d
			if not actor_path(w,c,a,here,stand).is_empty():
				request_move(w,a,stand)
				if a.underground.has("motion"):return true
	return mountain_dig(w,a,c) if a.energy>=18 and a.hunger<90 else false
static func mining_tool(w,a:Dictionary)->Dictionary:
	if a.get("species_id","")!="HUMAN" or not a.get("player_avatar",false) or not is_same(w.animals.get(a.get("uid",""),{}),a):return {}
	return w.HumanNPC.E.work(w,a.get("human_equipment",{}),"stone",w.Trainer.PLAYER)

static func excavate(w,a:Dictionary,id:String,target:Vector2i)->bool:
	# A qualified future burrower must stand beside a solid soil cell and
	# pay real work on separate biological ticks. No remote room creation.
	var tool:=mining_tool(w,a) if a.get("player_avatar",false) else {}
	var manual:bool=not tool.is_empty()
	if (not can_dig(a) and not manual) or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or w.duel_of(a.uid)!="" or not w.caves.has(id) or a.get("underground",{}).get("cave","")!=id or a.underground.has("motion") or a.underground.has("local_point") or a.underground.has("point_goal") or a.energy<12 or a.hunger>=90 or a.thirst>=65: return false
	var c:Dictionary=w.caves[id]; var here:=pos(a.underground.cell)
	var mountain:bool=c.kind=="mountain" and c.get("mountain_expansion_v2",false)
	var growing:bool=w.expanded_formal_kanto and c.kind in ["mountain","burrow"]
	if (not mountain and (c.kind!="burrow" or a.hunger>=65 or (c.owner!="" and c.owner!=a.uid) or here.distance_to(target)!=1.0)) or (mountain and not wall_contact(c,a,here,target)) or not inside(c,target) or (not growing and not bounds(c).grow(-1).has_point(target)) or c.tiles.has(key(target)): return false
	if manual and (not mountain or not a.alive or a.hp<=0 or w.biology_pending() or here.distance_to(target)!=1.0):return false
	var job:Dictionary=c.dig
	if manual and not job.is_empty() and (job.uid!=a.uid or pos(job.cell)!=target):
		var worker:Dictionary=w.animals.get(job.uid,{})
		if worker.get("underground",{}).get("cave","")==id and w.minute-int(job.last)<=30:return false
		c.dig={};job=c.dig
	if job.is_empty(): c.dig={"uid":a.uid,"cell":xy(target),"work":0,"last":-1}; job=c.dig
	if job.uid!=a.uid or pos(job.cell)!=target or int(job.last)==w.minute or manual and int(job.last)>=0 and w.minute-int(job.last)<5: return false
	var paid:Dictionary={}
	var prior:int=int(job.work)
	job.labor_minutes=int(job.get("labor_minutes",prior))+5
	# Native learned DIG improves work rate, not the amount of earth created.
	# Same 12 SP per complete tile, no second work ledger or teleport.
	if not manual and w.realtime_combat_enabled and prior<=20 and here.distance_to(target)==1.0 and Motor.point(a).distance_to(Vector2(here)*32.0)<0.01 and a.moves.any(func(m):return m.id=="DIG"):
		paid=Stamina.spend(a,"DIG")
	if manual:
		var gain:int=mini(30-prior,10 if float(tool.work_damage)>=2.0 else 5)
		var cost:float=2.0*float(w.SpecialFood.MINERALS[w.SpecialFood.mineral_type(key(target),c.id)].hardness)/5.0*float(tool.work_cost)*float(gain)/5.0
		job.work+=gain
		NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-cost))
		w.HumanNPC.E.damage(w,a.human_equipment,tool.id,1,w.Trainer.PLAYER)
		w.event("cave_tool_excavation",a.uid,{"cave":id,"cell":xy(target),"stand":xy(here),"item":tool.id,"work_before":prior,"work_after":int(job.work),"energy":cost})
	elif paid.is_empty():
		var cost:=2.0
		if mountain:cost*=float(w.SpecialFood.MINERALS[w.SpecialFood.mineral_type(key(target),c.id)].hardness)/5.0
		job.work+=5; NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-cost))
	else:
		job.work+=10
		var proof:Dictionary={"move":"DIG","cave":id,"cell":xy(target),"stand":xy(here),"work_before":prior,"work_after":int(job.work)}
		proof.merge(paid); w.event("skill_excavation",a.uid,proof)
	job.last=w.minute; w.Entities.disturb(w,pos(c.portals[0].surface),1); a.activity="burrow_dig"
	if job.work>=30:
		if growing:extend_geology(c,target)
		carve(c,target,"passage" if mountain else dug_room(target),160 if mountain else maxi(int(c.portals[0].width),ceili(required_width(a)))); c.excavated+=1; c.dig={}
		if mountain:
			c.tiles[key(target)].mineral=ROCK_UNITS
			c.mineral_generated=int(c.get("mineral_generated",0))+ROCK_UNITS
		w.event("burrow_excavated",a.uid,{"cave":id,"cell":xy(target),"minutes":int(job.labor_minutes),"work":30})
	return true
static func valid_excavation(e:Dictionary,actors:Dictionary)->bool:
	var d:Dictionary=e.data
	if not actors.has(e.uid) or d.get("move")!="DIG" or not d.get("cave") is String or (not d.cave.begins_with("burrow:") and cave_map(d.cave)<0) or not coord(d.get("cell")) or not coord(d.get("stand")) or pos(d.cell).distance_to(pos(d.stand))!=1.0 or not Stamina.valid_cost(d,"DIG"): return false
	return integral(d.get("work_before")) and integral(d.get("work_after")) and int(d.work_before) in [0,5,10,15,20] and d.work_after==d.work_before+10
static func local_body(w,a:Dictionary,c:Dictionary)->bool:
	return a.get("alive",false) and not a.get("is_egg",false) and a.get("hp",0)>0 and is_same(w.animals.get(a.get("uid",""),{}),a) and not c.is_empty() and is_same(w.caves.get(c.id,{}),c) and a.get("underground",{}).get("cave","")==c.id
static func deposit(w,a:Dictionary)->bool:
	var u:Dictionary=a.get("underground",{}); var pack:Dictionary=a.get("cave_food",{})
	if u.is_empty() or u.has("motion") or u.has("point_goal") or pack.is_empty() or pack.kind!="seed" or pack.has("child") or int(pack.expires)<=w.minute: return false
	var c:Dictionary=w.caves.get(u.cave,{})
	if not local_body(w,a,c):return false
	if tile(c,pos(u.cell)).get("room")!="storage" or c.cache.size()>=20: return false
	c.cache.append(pack.duplicate(true)); a.erase("cave_food")
	w.event("burrow_food_stored",a.uid,{"cave":c.id,"kind":pack.kind,"amount":pack.amount})
	return true
static func collect_supply(w,a:Dictionary,target:Dictionary,child:String="")->bool:
	if not can_dig(a) or not Profiles.mobile(a) or not w.Defense.grounded(a) or a.has("cave_food") or a.has("material_carry") or not w.resources.has(target.get("id")) or w.duel_of(a.uid)!="": return false
	var r:Dictionary=w.resources[target.id]; var kind:String=r.kind
	if kind not in ["seed","water"] or int(r.stock)<1 or (kind=="water" and child==""): return false
	if child!="" and (not w.animals.has(child) or a.uid not in w.animals[child].parents or not w.Rodents.dependent(w.animals[child])): return false
	var goal:Vector2i=target.goal
	if goal not in w.resource_cells(a,r,false): return false
	var site:Dictionary={}
	if w.continuous_space_enabled:
		site=Motor.Contact.water_site(w,a,goal,w.water_cells) if kind=="water" else Motor.Contact.food_site(w,a,r,goal)
		if site.is_empty() or (kind=="water" and site.get("water_id","")!=r.id): return false
		if w.pos(a.cell)!=goal or Motor.point(a).distance_to(site.stand)>=0.01:
			if w.approach(a,target,"crawl"):
				if kind=="water": Motor.queue_drink(w,a,site)
				else: Motor.queue_food(w,a,site)
			return true
		a.direction=int(site.direction)
	elif w.pos(a.cell)!=goal:
		w.approach(a,target,"crawl"); return true
	var amount:int=mini(int(r.stock),3 if child!="" else 1)
	r.stock-=amount; a.cave_food={"kind":kind,"amount":amount,"expires":w.minute+(120 if kind=="water" else CACHE_LIFE)}
	if child!="": a.cave_food.child=child
	var ledger:String="cave_"+kind+"_collected"
	w.totals[ledger]=int(w.totals.get(ledger,0))+amount
	a.activity="leaf_pick"
	w.event("burrow_food_collected",a.uid,{"source":r.id,"kind":kind,"amount":amount,"child":child})
	return true
static func collect_seed(w,a:Dictionary,r:Dictionary)->bool:
	if not w.resources.has(r.get("id")) or not is_same(w.resources[r.id],r) or r.kind!="seed" or pos(a.cell)!=pos(r.cell): return false
	return collect_supply(w,a,{"id":r.id,"goal":w.pos(r.cell)})
static func consume_supply(w,a:Dictionary,pack:Dictionary)->void:
	var amount:int=pack.amount
	if pack.kind=="seed": w.Birds.eat_seed(w,a,amount)
	else:
		w.SpecialFood.water_intake(w,a,amount)
	var ledger:String="cave_"+str(pack.kind)+"_eaten"
	w.totals[ledger]=int(w.totals.get(ledger,0))+amount
	w.event("eat_seed" if pack.kind=="seed" else "drink",a.uid,{"amount":amount,"kind":pack.kind,"cave":a.get("underground",{}).get("cave",""),"carried":true})
static func eat_cache(w,a:Dictionary)->bool:
	var u:Dictionary=a.get("underground",{})
	if u.is_empty() or u.has("motion") or u.has("point_goal") or a.hunger<=0 or Profiles.get_profile(a).diet!="seed": return false
	var c:Dictionary=w.caves.get(u.cave,{})
	if not local_body(w,a,c):return false
	if tile(c,pos(u.cell)).get("room")!="storage": return false
	for i in range(c.cache.size()):
		var pack:Dictionary=c.cache[i]
		if pack.kind!="seed" or int(pack.expires)<=w.minute: continue
		c.cache.remove_at(i); consume_supply(w,a,pack)
		w.event("burrow_food_eaten",a.uid,{"cave":c.id,"amount":pack.amount}); return true
	return false
# Underground basin geometry lives in the same cave coordinate system.
# Its stock is part of the existing regional water conservation ledger.
# Install only on wet geology, extending unused rock, never replacing
# a resident's existing floor or portal.
static func river_install(w,c:Dictionary)->bool:
	if c.has("river"):return true
	if c.kind!="mountain" or not c.get("mountain_expansion_v2",false):return false
	var source:Dictionary=w.resources.get(c.get("seep_source",""),{})
	if source.get("kind")!="water" or source.environment.get("water_medium","")!="fresh":return false
	var y:=25
	if tile(c,Vector2i(43,y)).is_empty():return false
	# Stable, per-cave natural gallery outline, bend and pool. The source
	# seed does not consume the ecological reproduction RNG.
	var seed:=posmod(hash(c.id+":"+str(w.get_meta("region_id",""))+":river"),997)
	var length:=16+seed%5
	var direction:=1 if seed%2==0 else -1
	var bed:Dictionary={};var gallery:Dictionary={};var center:=26
	for x in range(44,44+length):
		if x>46 and x%3==seed%3:
			center=clampi(center+direction,22,28);direction=-direction if center in [22,28] or x%2==0 else direction
		for yy in range(center,center+2):
			bed[key(Vector2i(x,yy))]=1
		if x>=44+length-5:
			for yy in range(center-1,center+3):
				if x==44+length-1 and yy in [center-1,center+2]:continue
				bed[key(Vector2i(x,yy))]=2 if yy in [center,center+1] else 1
	for k in bed:
		var q:=point(k)
		for yy in range(-2,3):
			for xx in range(-1,2):
				var f:=q+Vector2i(xx,yy)
				if f.x>=44:gallery[key(f)]=true
	for yy in range(24,27):gallery[key(Vector2i(44,yy))]=true
	for k in gallery:
		if not tile(c,point(k)).is_empty():return false
	for k in gallery:extend_geology(c,point(k))
	var banks:Array=[]
	for k in gallery:
		var q:=point(k);carve(c,q,"chamber",160)
		if not bed.has(k) and DIRS.any(func(d):return bed.has(key(q+d))):banks.append(k)
	banks.sort_custom(func(x,y):return point(x).x<point(y).x if point(x).x!=point(y).x else point(x).y<point(y).y)
	# Prefer a second genuine neighboring fresh basin for the resurgence.
	# Where the watershed has just one basin, circulation returns to it.
	var outlet:String=source.id;var mouth:=pos(c.portals[0].surface);var farthest:=-1
	for dx in range(-16,17):
		for dy in range(-16,17):
			if absi(dx)+absi(dy)>16:continue
			var q:=mouth+Vector2i(dx,dy)
			if not w.Entities.liquid_at(w,q):continue
			var body:Dictionary=w.Entities.Basins.at(w,q)
			if body.is_empty() or body.id==source.id or body.environment.get("water_medium","")!="fresh":continue
			var d:=absi(dx)+absi(dy)
			if d>farthest:farthest=d;outlet=body.id
	c.river={"source":source.id,"outlet":outlet,"cells":bed,"banks":banks,"stock":0,"last":-1}
	w.event("cave_river_opened","",{"cave":c.id,"source":source.id,"cells":bed.size()})
	return true

static func river_capacity(c:Dictionary)->int:
	var total:=0
	for depth in c.get("river",{}).get("cells",{}).values():total+=int(depth)*10
	return total

static func river_depth(c:Dictionary,p:Vector2i)->int:
	var r:Dictionary=c.get("river",{})
	return int(r.get("cells",{}).get(key(p),0)) if int(r.get("stock",0))>0 else 0

static func river_passable(c:Dictionary,a:Dictionary,p:Vector2i)->bool:
	var depth:int=river_depth(c,p)
	if Profiles.aquatic_resident(a):return depth>0 and "fresh" in Profiles.get_profile(a).get("water_tolerance",["fresh","marine"]) and Profiles.swim_depth(a)>=depth
	return depth<2 or Profiles.swim_depth(a)>=depth or Profiles.flies(a)

static func river_flow(w,c:Dictionary)->void:
	if not river_install(w,c):return
	var r:Dictionary=c.river
	if int(r.last)==w.minute:return
	r.last=w.minute;r.last_in=0;r.last_out=0
	var source:Dictionary=w.resources.get(r.source,{})
	var outlet:Dictionary=w.resources.get(r.outlet,{})
	if source.get("kind")!="water" or outlet.get("kind")!="water":return
	var frozen:Dictionary=source.environment.get("frozen",{})
	if not frozen.is_empty() and not source.environment.get("basin_cells",[]).any(func(k):return int(frozen.get(k,0))<=w.minute):return
	# Finite through-flow: return downstream water before drawing upstream.
	# No additional water_growth receipt; this is a transfer, not creation.
	var out:=mini(RiverLife.OUTFLOW_LIMIT,mini(int(r.stock),int(outlet.capacity)-int(outlet.stock)))
	if out>0:r.stock-=out;outlet.stock+=out
	var n:=mini(RiverLife.INFLOW_LIMIT,mini(int(source.stock),river_capacity(c)-int(r.stock)))
	if n>0:source.stock-=n;r.stock+=n
	r.last_in=n;r.last_out=out
	if n>0 or out>0:w.event("cave_river_flow","",{"cave":c.id,"source":r.source,"outlet":r.outlet,"in":n,"out":out,"stock":r.stock})

static func river_take(w,a:Dictionary,c:Dictionary,max_units:int=-1)->bool:
	if not local_body(w,a,c) or a.thirst<35 or a.underground.has("motion") or a.underground.has("point_goal") or not river_bank(c,a):return false
	var r:Dictionary=c.get("river",{})
	var n:=mini(int(r.get("stock",0)),maxi(1,ceili(float(a.thirst)*Profiles.Size.demand(a,Profiles.get_profile(a))/12.0)))
	if max_units>=0:n=mini(n,max_units)
	if n<=0:return false
	r.stock-=n
	w.totals.cave_water_collected=int(w.totals.get("cave_water_collected",0))+n
	consume_supply(w,a,{"kind":"water","amount":n})
	w.event("cave_river_drink",a.uid,{"cave":c.id,"amount":n})
	return true

static func river_bank(c:Dictionary,a:Dictionary)->bool:
	var p:=pos(a.underground.cell)
	return river_depth(c,p)>0 or c.get("river",{}).get("banks",[]).has(key(p))

static func river_drink(w,a:Dictionary,c:Dictionary)->bool:
	if a.thirst<35 or int(c.get("river",{}).get("stock",0))<=0:return false
	if river_bank(c,a):return river_take(w,a,c)
	var here:=pos(a.underground.cell);var choices:Array=c.river.banks.duplicate()
	choices.sort_custom(func(x,y):return point(x).distance_squared_to(here)<point(y).distance_squared_to(here))
	for k in choices.slice(0,6):
		var q:=point(k)
		if actor_path(w,c,a,here,q).is_empty():continue
		request_move(w,a,q);return a.underground.has("motion") or pos(a.underground.cell)!=here
	return false

static func seep(w,c:Dictionary)->void:
	if not w.expanded_formal_kanto or c.kind!="mountain" or not c.get("mountain_expansion_v2",false):return
	if int(c.get("seep_stock",0))>=12 or int(c.get("seep_at",-60))/60==int(w.minute)/60:return
	var source:Dictionary={}
	var mouth:=pos(c.portals[0].surface)
	# Find the actual neighboring fresh basin, not an arbitrary distant pond.
	var source_id:String=c.get("seep_source","")
	if source_id!="":source=w.resources.get(source_id,{})
	else:
		if int(c.get("seep_scan_at",-1440))+1440>w.minute:return
		c.seep_scan_at=w.minute
		for radius in range(1,17):
			if not source.is_empty():break
			for dx in range(-radius,radius+1):
				var dy:=radius-absi(dx)
				for sign_y in [-1,1]:
					var q:=mouth+Vector2i(dx,dy*sign_y)
					if not w.Entities.liquid_at(w,q):continue
					var r:Dictionary=w.Entities.Basins.at(w,q)
					if r.get("environment",{}).get("water_medium","fresh")=="fresh" and not r.is_empty():source=r;break
				if not source.is_empty():break
		if not source.is_empty():c.seep_source=source.id
	if source.get("kind","")!="water" or source.get("environment",{}).get("water_medium","fresh")!="fresh" or source.stock<=0:return
	var n:=mini(2,mini(int(source.stock),12-int(c.get("seep_stock",0))))
	c.seep_at=w.minute
	source.stock-=n;c.seep_stock=int(c.get("seep_stock",0))+n
	w.totals.cave_water_collected=int(w.totals.get("cave_water_collected",0))+n
	w.event("cave_seep","",{"cave":c.id,"source":source.id,"amount":n})
static func seep_drink(w,a:Dictionary,c:Dictionary)->bool:
	if int(c.get("seep_stock",0))<=0:return river_drink(w,a,c)
	if a.thirst<35:return false
	if river_bank(c,a) and int(c.get("river",{}).get("stock",0))>0:return river_take(w,a,c)
	var here:=pos(a.underground.cell);var at:=pos(c.portals[0].inside)
	if here.distance_to(at)>1.0:
		var route:=actor_path(w,c,a,here,at)
		if route.is_empty():return false
		request_move(w,a,at);return a.underground.has("motion")
	return seep_take(w,a,c)>0
static func seep_take(w,a:Dictionary,c:Dictionary,max_units:int=-1)->int:
	if not local_body(w,a,c) or a.thirst<35 or a.underground.has("motion") or a.underground.has("point_goal") or pos(a.underground.cell).distance_to(pos(c.portals[0].inside))>1.0:return 0
	var n:=mini(int(c.get("seep_stock",0)),maxi(1,ceili(float(a.thirst)*Profiles.Size.demand(a,Profiles.get_profile(a))/12.0)))
	if max_units>=0:n=mini(n,max_units)
	if n<=0:return 0
	c.seep_stock-=n;consume_supply(w,a,{"kind":"water","amount":n})
	return n

static func native_party_water(w,hero:Dictionary,c:Dictionary)->Dictionary:
	# One physical source, one conservation ledger: any present controlled
	# companion drinks from the SAME regional freshwater as the human.
	# Stored/far-away Pokémon cannot remotely drain a cave aquifer.
	if not local_body(w,hero,c) or not hero.get("player_avatar",false) or hero.underground.has("motion") or hero.underground.has("point_goal") or w.duel_of(hero.uid)!="":return {}
	var home:Vector2i=pos(hero.underground.cell)
	var at_seep:bool=home.distance_to(pos(c.portals[0].inside))<=1.0 and int(c.get("seep_stock",0))>0
	var at_river:bool=river_bank(c,hero) and int(c.get("river",{}).get("stock",0))>0
	if not at_seep and not at_river:return {}
	var present:Array=[hero]
	# Only the canonical player party, not the entire distant cave ecology.
	for uid in w.Trainer.team(w,w.Trainer.PLAYER):
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or uid==hero.uid or not w.Trainer.owned(a,w.Trainer.PLAYER) or a.get("underground",{}).get("cave","")!=c.id or a.has("containment") or a.get("attached","")!="" or not local_body(w,a,c) or pos(a.underground.cell).distance_to(home)>2.0:continue
		present.append(a)
	var consumed:Dictionary={}
	var river_receivers:Array=[];var seep_receivers:Array=[]
	for a in present:
		if a.thirst<35 or a.underground.has("motion") or a.underground.has("point_goal") or w.duel_of(a.uid)!="":continue
		if at_river and river_bank(c,a):river_receivers.append(a)
		elif at_seep and pos(a.underground.cell).distance_to(pos(c.portals[0].inside))<=1.0:seep_receivers.append(a)
	# Split scarce real units among nearby party, instead of the first actor
	# drinking the entire finite seep and starving companions of a turn.
	for recipients in [river_receivers,seep_receivers]:
		if recipients.is_empty():continue
		var river:bool=recipients==river_receivers
		var left:int=int(c.river.stock) if river else int(c.get("seep_stock",0))
		for i in range(recipients.size()):
			if left<=0:break
			var a:Dictionary=recipients[i]
			var share:int=ceili(float(left)/float(recipients.size()-i))
			var amount:int=0
			if river:
				var before:int=int(c.river.stock)
				if river_take(w,a,c,share):amount=before-int(c.river.stock)
			else:amount=seep_take(w,a,c,share)
			if amount>0:consumed[a.uid]=amount
			left-=amount
	if not consumed.is_empty():w.event("cave_native_party_water",hero.uid,{"cave":c.id,"cell":xy(home),"units":consumed.duplicate(true),"source":"river" if at_river else "seep"})
	return consumed
# Reuse the authoritative cave graph. No actor relocation, no erased
# minerals or water, and no invalidated reserved motion. Storm rockfall
# affects exposed passages close to a mouth or an existing river bank.
static func weather_passages(w,c:Dictionary,storm:bool)->void:
	if c.kind=="interior":return
	var mountain:bool=c.kind=="mountain"
	if mountain and not storm:return
	var residents:Array=[]
	var loaded:=false
	var portals:Dictionary={}
	for e in c.portals:portals[key(pos(e.inside))]=true
	var river:Dictionary=c.get("river",{})
	var banks:Array=river.get("banks",[])
	for k in c.tiles.keys():
		var t:Dictionary=c.tiles[k]
		var p:=point(k)
		if mountain:
			if t.room!="passage" or portals.has(k) or river.get("cells",{}).has(k) or k in banks or int(t.get("mineral",0))>0:continue
			if not c.portals.any(func(e):return pos(e.inside).distance_to(p)<=4.0) and not DIRS.any(func(d):return river.get("cells",{}).has(key(p+d))):continue
		t.stability=maxi(1,int(t.stability)-(4 if storm else 1))
		if t.stability>1 or t.room!="passage" or portals.has(k) or river.get("cells",{}).has(k) or k in banks or int(t.get("mineral",0))>0:continue
		if not loaded:
			for a in cave_records(w,c.id):
				if a.get("underground",{}).get("cave","")==c.id:residents.append(a)
			loaded=true
		if occupied(w,c.id,p) or residents.any(func(a):return a.alive and (a.underground.has("motion") or a.underground.has("point_goal"))):continue
		# Preserve excavation jobs adjacent to this rock and cached food.
		if c.get("dig",{}).has("cell") and pos(c.dig.cell).distance_to(p)<=1.0:continue
		# Keep the whole floor connected and preserve actual width access.
		var old:Dictionary=t;c.tiles.erase(k)
		var open_portals:Array=c.portals.filter(func(e):return e.open)
		var connected:bool=not open_portals.is_empty() and connected_tiles(c,pos(open_portals[0].inside),1.0).size()==c.tiles.size()
		for a in residents:
			if not connected:break
			if not a.alive:continue
			var width:=required_width(a)
			var walls:Dictionary={}
			if mountain and width>32.0:
				for cell_key in c.tiles:
					if not floor_clear(c,a,Vector2(point(cell_key))*32.0):walls[cell_key]=true
			elif c.has("river"):
				for cell_key in c.tiles:
					if not river_passable(c,a,point(cell_key)):walls[cell_key]=true
			if walls.has(key(pos(a.underground.cell))) or not open_portals.any(func(e):return float(e.width)>=width and bool(e.get("aquatic",false))==Profiles.aquatic_resident(a) and not path(c,pos(a.underground.cell),pos(e.inside),width,walls).is_empty()):connected=false
		if not connected:c.tiles[k]=old;continue
		w.event("cave_rockfall" if mountain else "burrow_collapse","",{"cave":c.id,"cell":xy(p),"weather":"storm" if storm else "weathering"})
		# Bound work per cave per day for the mountain; the existing small
		# burrow weathering still evaluates all excavated cells.
		if mountain:break
static func decay(w)->void:
	for c in w.caves.values():
		if c.kind=="interior":continue
		if c.has("cohort_care") and "habitat_records" in w and w.animals.has(c.cohort_care.child):c.erase("cohort_care")
		if w.minute%60==0:
			seep(w,c);river_flow(w,c);RiverLife.hourly(w,c)
		if c.kind in ["burrow","hollow"] and c.owner!="" and (not w.animals.get(c.owner,w.habitat_records.get(c.owner,{}) if "habitat_records" in w else {}).get("alive",false) or w.minute-int(c.last_used)>4320):
			w.event("burrow_abandoned",c.owner,{"cave":c.id}); c.owner=""; c.dig={}
		if w.minute%1440==0 and w.minute>int(c.created):
			weather_passages(w,c,Climate.daily(w).weather=="storm")
		for i in range(c.cache.size()-1,-1,-1):
			if int(c.cache[i].expires)>w.minute: continue
			w.totals.cave_seed_lost=int(w.totals.get("cave_seed_lost",0))+int(c.cache[i].amount); c.cache.remove_at(i)
	for a in w.animals.values():
		var pack:Dictionary=a.get("cave_food",{})
		if not pack.is_empty() and (not a.alive or int(pack.expires)<=w.minute):
			var ledger:String="cave_"+str(pack.kind)+"_lost"
			w.totals[ledger]=int(w.totals.get(ledger,0))+int(pack.amount); a.erase("cave_food")
static func valid_pack(pack:Variant,now:int)->bool:
	return pack is Dictionary and pack.get("kind") in ["seed","water"] and integral(pack.get("amount")) and pack.amount>=1 and pack.amount<=3 and integral(pack.get("expires")) and pack.expires>=0 and pack.expires<=now+(120 if pack.kind=="water" else CACHE_LIFE)
static func invalid_world(w,reason:String)->bool:
	if "--restore-diagnostics" in OS.get_cmdline_user_args():print("CAVE_RESTORE_REJECT ",w.get_meta("region_id","local")," ",reason)
	return false
static func valid_world(w,cs:Variant,actors:Dictionary,rs:Dictionary,water:Dictionary,now:int,next:int,totals:Dictionary)->bool:
	if not cs is Dictionary or cs.size()>capacity(w) or next<1: return invalid_world(w,"cave_world:1433")
	var anchors:Dictionary={}; var occupied_cells:Dictionary={}; var stock:=0; var carried_water:=0
	var river_food_in:=0;var river_food_eaten:=0
	var tree_cells:Dictionary={}
	for r in rs.values():
		if r.kind=="tree":tree_cells[key(pos(r.cell))]=true
	for id in cs:
		var c:Variant=cs[id]
		if not c is Dictionary or c.get("id")!=id or c.get("kind") not in ["mountain","burrow","hollow","interior"] or not coord(c.get("size")) or not c.get("tiles") is Dictionary or c.tiles.is_empty() or not valid_origin(c) or c.tiles.size()>tile_limit(c) or not c.get("portals") is Array or c.portals.is_empty() or c.portals.size()>4: return invalid_world(w,"cave_world:1441")
		if c.has("expedition") and (not load("res://runtime/ecology/ecology_cave_expeditions.gd").valid(c) or int(c.expedition.started)>now or int(c.expedition.finished)>now):return invalid_world(w,"cave_world:1442")
		if c.kind=="mountain" and (cave_map(id)<0 or (not mountain_dimensions(c) if c.get("mountain_expansion_v2",false) else pos(c.size)!=Vector2i(26,20))) or c.kind=="burrow" and (not str(id).begins_with("burrow:") or not burrow_dimensions(c) or not str(id).get_slice(":",1).is_valid_int() or int(str(id).get_slice(":",1))>=next): return invalid_world(w,"cave_world:1443")
		if c.kind=="interior" and not Floors.valid_floor(w,c,cs,totals):return invalid_world(w,"cave_world:1444")
		if c.kind=="hollow":
			var site:Dictionary=rs.get(c.get("site",""),{}); var host:Dictionary=rs.get(c.get("host",""),{})
			if site.get("kind")!="hollow" or site.get("cave")!=id or site.get("host")!=c.get("host") or host.get("kind")!="tree" or pos(c.size)!=Vector2i(8,7) or c.portals.size()!=2 or c.portals[0].get("surface")!=site.cell: return invalid_world(w,"cave_world:1447")
			if c.portals.any(func(e):return not coord(e.get("surface")) or w.distance(pos(e.surface),pos(host.cell))!=1): return invalid_world(w,"cave_world:1448")
		if not c.get("owner") is String or (c.owner!="" and not actors.has(c.owner)) or not integral(c.get("excavated")) or c.excavated<0 or not integral(c.get("created")) or c.created<0 or c.created>now or not integral(c.get("last_used")) or c.last_used<0 or c.last_used>now: return invalid_world(w,"cave_world:1449")
		if not c.get("dig") is Dictionary or not c.get("cache") is Array or c.cache.size()>20: return invalid_world(w,"cave_world:1450")
		if c.has("river"):
			var rv:Variant=c.river
			if c.kind!="mountain" or not rv is Dictionary or not rv.get("cells") is Dictionary or rv.cells.is_empty() or not rv.get("banks") is Array or rv.banks.is_empty() or not integral(rv.get("stock")) or rv.stock<0 or not integral(rv.get("last")) or rv.last< -1 or rv.last>now:return invalid_world(w,"cave_world:1453")
			for field in ["source","outlet"]:
				var body:Dictionary=rs.get(rv.get(field,""),{})
				if body.get("kind")!="water" or body.get("environment",{}).get("water_medium","")!="fresh":return invalid_world(w,"cave_world:1456")
			for k in rv.cells:
				if not c.tiles.has(k) or not integral(rv.cells[k]) or int(rv.cells[k]) not in [1,2]:return invalid_world(w,"cave_world:1458")
			for k in rv.banks:
				if not c.tiles.has(k) or rv.cells.has(k) or not DIRS.any(func(d):return rv.cells.has(key(point(k)+d))):return invalid_world(w,"cave_world:1460")
			if rv.stock>river_capacity(c):return invalid_world(w,"cave_world:1461")
			var seen:Dictionary={};var queue:Array=[rv.cells.keys()[0]];seen[queue[0]]=true
			var i:=0
			while i<queue.size():
				var at:=point(queue[i]);i+=1
				for d in DIRS:
					var k:=key(at+d)
					if rv.cells.has(k) and not seen.has(k):seen[k]=true;queue.append(k)
			if seen.size()!=rv.cells.size() or not RiverLife.valid(w,c,rs,now):return invalid_world(w,"cave_world:1469")
			river_food_in+=int(rv.get("food_imported",0));river_food_eaten+=int(rv.get("food_eaten",0))
		if not w.Materials.valid_store(w,c): return invalid_world(w,"cave_world:1471")
		if c.has("cohort_care"):
			var job:Variant=c.cohort_care
			if not job is Dictionary or not actors.has(job.get("child")) or job.get("kind") not in ["seed","water"] or not job.get("source") is String or not c.tiles.has(job.source) or not integral(job.get("required")) or not integral(job.get("work")) or int(job.required)<10 or int(job.required)%5!=0 or int(job.work)<5 or int(job.work)%5!=0 or int(job.work)>=int(job.required):return invalid_world(w,"cave_world:1474")
		for pack in c.cache:
			if not valid_pack(pack,now) or pack.kind!="seed": return invalid_world(w,"cave_world:1476")
			stock+=int(pack.amount)
		var seep_stock:Variant=c.get("seep_stock",0)
		if c.has("seep_at") and (not integral(c.seep_at) or c.seep_at<0 or c.seep_at>now):return invalid_world(w,"cave_world:1479")
		if not integral(seep_stock) or seep_stock<0 or seep_stock>12:return invalid_world(w,"cave_world:1480")
		if c.has("seep_source"):
			var source:Dictionary=rs.get(c.seep_source,{})
			if c.kind!="mountain" or source.get("kind")!="water" or source.get("environment",{}).get("water_medium","fresh")!="fresh":return invalid_world(w,"cave_world:1483")
		elif seep_stock>0:return invalid_world(w,"cave_world:1484")
		carried_water+=int(seep_stock)
		var mineral_left:=0
		for k in c.tiles:
			if not k is String or k!=key(point(k)) or not inside(c,point(k)): return invalid_world(w,"cave_world:1488")
			var t:Variant=c.tiles[k]
			if not t is Dictionary or t.get("room") not in ["passage","hall","chamber","alcove","rest","nursery","storage"] or not integral(t.get("width")) or t.width<12 or t.width>160 or not integral(t.get("stability")) or t.stability<1 or t.stability>100: return invalid_world(w,"cave_world:1490")
			if t.has("mineral"):
				if c.kind!="mountain" or not c.get("mountain_expansion_v2",false) or not integral(t.mineral) or t.mineral<0 or t.mineral>ROCK_UNITS:return invalid_world(w,"cave_world:1492")
				mineral_left+=int(t.mineral)
		if c.get("mountain_expansion_v2",false):
			if not mountain_dimensions(c) or not integral(c.get("mineral_generated")) or not integral(c.get("mineral_consumed")) or c.mineral_consumed<0 or c.mineral_generated<0 or c.mineral_generated>int(c.excavated)*ROCK_UNITS or c.mineral_generated!=mineral_left+c.mineral_consumed:return invalid_world(w,"cave_world:1495")
		var open_cells:Array=[]
		for e in c.portals:
			if not e is Dictionary or not coord(e.get("surface")) or not coord(e.get("inside")) or not integral(e.get("width")) or e.width<12 or e.width>160 or not e.get("open") is bool or not w.inside(pos(e.surface)) or not fits(c,pos(e.inside),float(e.width)): return invalid_world(w,"cave_world:1498")
			var k:=key(pos(e.surface))
			if water.has(k)!=bool(e.get("aquatic",false)):return invalid_world(w,"cave_world:1500")
			var anchor_owner:String=c.interior.mark if c.kind=="interior" else str(id)
			if anchors.has(k) and anchors[k]!=anchor_owner:return invalid_world(w,"cave_world:1502")
			if e.get("aquatic",false) and not c.has("river"):return invalid_world(w,"cave_world:1503")
			if e.has("scent_at") and (not integral(e.scent_at) or e.scent_at<0 or e.scent_at>now): return invalid_world(w,"cave_world:1504")
			if tree_cells.has(k):return invalid_world(w,"cave_world:1505")
			anchors[k]=anchor_owner
			if e.open: open_cells.append(e.inside)
		if open_cells.is_empty(): return invalid_world(w,"cave_world:1508")
		var reachable:=connected_tiles(c,pos(open_cells[0]),1.0)
		for k in c.tiles:
			if not reachable.has(k):return invalid_world(w,"cave_world:1511")
		if not c.dig.is_empty():
			var d:Dictionary=c.dig
			if not actors.has(d.get("uid")) or (not Profiles.digs(actors[d.uid]) and not (c.kind=="mountain" and actors[d.uid].get("species_id","")=="HUMAN" and actors[d.uid].get("player_avatar",false))) or not coord(d.get("cell")) or not inside(c,pos(d.cell)) or c.tiles.has(key(pos(d.cell))) or not integral(d.get("work")) or int(d.work) not in [0,5,10,15,20,25] or not integral(d.get("last")) or d.last>now: return invalid_world(w,"cave_world:1514")
			if d.has("labor_minutes") and (not integral(d.labor_minutes) or int(d.labor_minutes)%5!=0 or d.labor_minutes<ceili(float(d.work)/10.0)*5 or d.labor_minutes>d.work): return invalid_world(w,"cave_world:1515")
	for a in actors.values():
		if a.has("rodent_scent"):
			if not Profiles.rodent(a) or not a.rodent_scent is Array or a.rodent_scent.size()>13: return invalid_world(w,"cave_world:1518")
			var previous:=-1
			for mark in a.rodent_scent:
				if not mark is Dictionary or not coord(mark.get("cell")) or not w.inside(pos(mark.cell)) or not integral(mark.get("minute")) or mark.minute<previous or mark.minute>now: return invalid_world(w,"cave_world:1521")
				previous=int(mark.minute)
		if a.has("rodent_visit_retry") and (not Profiles.rodent(a) or not integral(a.rodent_visit_retry) or a.rodent_visit_retry<0 or a.rodent_visit_retry>now+180): return invalid_world(w,"cave_world:1523")
		if a.has("rodent_visit"):
			var v:Variant=a.rodent_visit
			if not Profiles.rodent(a) or not v is Dictionary or not actors.has(v.get("partner")) or v.partner==a.uid or not cs.has(v.get("cave")) or not integral(v.get("until")) or v.until<0 or v.until>now+240: return invalid_world(w,"cave_world:1526")
			var b:Dictionary=actors[v.partner]
			if not Profiles.rodent(b) or b.gender==a.gender or b.get("rodent_visit",{}).get("partner","")!=a.uid or b.rodent_visit.cave!=v.cave or b.rodent_visit.until!=v.until: return invalid_world(w,"cave_world:1528")
		if a.has("burrow_retry") and (not Profiles.digs(a) or not integral(a.burrow_retry) or a.burrow_retry<0 or a.burrow_retry>now+30): return invalid_world(w,"cave_world:1529")
		if a.has("rodent_feeds") and (not Profiles.rodent(a) or not integral(a.rodent_feeds) or a.rodent_feeds<0): return invalid_world(w,"cave_world:1530")
		if a.has("rodent_nursery") and (not Profiles.rodent(a) or not cs.has(a.rodent_nursery) or a.parents.size()!=2): return invalid_world(w,"cave_world:1531")
		if a.has("burrow_home") and (not Profiles.digs(a) or not a.burrow_home is String or not cs.has(a.burrow_home) or cs[a.burrow_home].kind not in ["burrow","hollow"]): return invalid_world(w,"cave_world:1532")
		if a.has("burrow_pair"):
			var pair:Variant=a.burrow_pair
			if not Profiles.rodent(a) or not pair is Dictionary or not actors.has(pair.get("partner")) or pair.partner==a.uid or not integral(pair.get("minutes")) or int(pair.minutes) not in [5,10,15] or not integral(pair.get("last")) or pair.last<0 or pair.last>now: return invalid_world(w,"cave_world:1535")
		for field in ["surface_dig","exit_dig"]:
			if not a.has(field): continue
			var job:Variant=a[field]
			if not Profiles.digs(a) or not job is Dictionary or not integral(job.get("work")) or int(job.work) not in [0,5,10,15,20,25] or not integral(job.get("last")) or job.last< -1 or job.last>now: return invalid_world(w,"cave_world:1539")
			if field=="surface_dig" and (not coord(job.get("cell")) or not w.inside(pos(job.cell))): return invalid_world(w,"cave_world:1540")
		if a.has("cave_food"):
			if not valid_pack(a.cave_food,now): return invalid_world(w,"cave_world:1542")
			if a.cave_food.has("child") and (not actors.has(a.cave_food.child) or a.uid not in actors[a.cave_food.child].parents): return invalid_world(w,"cave_world:1543")
			if a.cave_food.kind=="seed": stock+=int(a.cave_food.amount)
			else: carried_water+=int(a.cave_food.amount)
		if not a.has("underground"): continue
		var u:Variant=a.underground
		if not u is Dictionary or not cs.has(u.get("cave")) or not coord(u.get("cell")) or not integral(u.get("entry")) or not integral(u.get("since")) or u.since<0 or u.since>now or u.get("intent")!="shelter" or a.attached!="" or a.has("rt_space") or a.has("rt_air") or a.has("rt_walk") or a.has("rt_position") or a.get("space_airborne",false) or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty(): return invalid_world(w,"cave_world:1548")
		var c:Dictionary=cs[u.cave]; var width:=required_width(a)
		if c.kind=="interior" and not a.get("player_avatar",false):return invalid_world(w,"cave_world:1550")
		if u.entry<0 or u.entry>=c.portals.size() or pos(a.cell)!=pos(c.portals[int(u.entry)].surface) or not fits(c,pos(u.cell),width): return invalid_world(w,"cave_world:1551")
		if bool(c.portals[int(u.entry)].get("aquatic",false))!=Profiles.aquatic_resident(a) or not river_passable(c,a,pos(u.cell)):return invalid_world(w,"cave_world:1552")
		if u.has("local_point"):
			if u.has("motion") or not Motor.valid_pair(u.local_point,float(maxi(pos(c.size).x,pos(c.size).y)*32)) or local_cell(Motor.unpack(u.local_point))!=pos(u.cell) or not floor_clear(c,a,Motor.unpack(u.local_point)): return invalid_world(w,"cave_world:1554")
		if u.has("point_goal"):
			if not a.get("player_avatar",false) or not a.alive or a.hp<=0 or u.has("motion") or not Motor.valid_pair(u.point_goal,float(maxi(pos(c.size).x,pos(c.size).y)*32)) or Motor.point(a).distance_to(Motor.unpack(u.point_goal))>24.01 or not floor_clear(c,a,Motor.unpack(u.point_goal)):return invalid_world(w,"cave_world:1556")
		if a.alive or int(a.get("corpse_until",-1))>now:
			var k:String=u.cave+":"+key(pos(u.cell))
			if occupied_cells.has(k): return invalid_world(w,"cave_world:1559")
			occupied_cells[k]=true
		if u.has("motion"):
			var m:Variant=u.motion
			if not a.alive or a.hp<=0 or not m is Dictionary or not coord(m.get("to")) or pos(u.cell).distance_to(pos(m.to))!=1.0 or not fits(c,pos(m.to),width) or not river_passable(c,a,pos(m.to)) or not Vitals.bounded(m.get("progress"),0,0.999999): return invalid_world(w,"cave_world:1563")
			if not Motor.valid_lod_wait(m,6):return invalid_world(w,"cave_world:1564")
			if m.has("goal") and (not coord(m.goal) or path(c,pos(m.to),pos(m.goal),width).is_empty()): return invalid_world(w,"cave_world:1565")
			var k:String=u.cave+":"+key(pos(m.to))
			if occupied_cells.has(k): return invalid_world(w,"cave_world:1567")
			occupied_cells[k]=true
		var exit_exists:=false
		for e in c.portals:
			if e.open and bool(e.get("aquatic",false))==Profiles.aquatic_resident(a) and float(e.width)>=width and not path(c,pos(u.cell),pos(e.inside),width).is_empty(): exit_exists=true
		if not exit_exists: return invalid_world(w,"cave_world:1572")
	if not integral(totals.get("cave_river_food_imported",0)) or not integral(totals.get("cave_river_food_eaten",0)) or river_food_in!=int(totals.get("cave_river_food_imported",0)) or river_food_eaten!=int(totals.get("cave_river_food_eaten",0)) or river_food_in>int(totals.get("habitat049_aquatic_converted",0)):return invalid_world(w,"cave_world:1573")
	for field in ["cave_seed_collected","cave_seed_eaten","cave_seed_lost","cave_water_collected","cave_water_eaten","cave_water_lost"]:
		if not integral(totals.get(field,0)) or totals.get(field,0)<0: return invalid_world(w,"cave_world:1575")
	return int(totals.get("cave_seed_collected",0))==stock+int(totals.get("cave_seed_eaten",0))+int(totals.get("cave_seed_lost",0)) and int(totals.get("cave_water_collected",0))==carried_water+int(totals.get("cave_water_eaten",0))+int(totals.get("cave_water_lost",0))
