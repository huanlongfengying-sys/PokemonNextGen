extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Berries=preload("res://runtime/ecology/ecology_berries.gd")
const Basins=preload("res://runtime/ecology/ecology_water_basins.gd")
const RiverFlow=preload("res://runtime/ecology/ecology_river_flow.gd")
const Heightfield=preload("res://runtime/ecology/ecology_heightfield.gd")
## Resource identity stays in world.resources, water mask and caves. Soil is
## a finite substrate at rooted or disturbed cells, not another inventory.
const PLANTS=["tree","grass","shrub","flower"]
const KINDS=["tree","grass","shrub","flower","water","rock","dust"]
const GOODS=["branch","wood","fruit","stone","pollen","seed"]
const MineralCatalog=preload("res://runtime/ecology/ecology_mineral_catalog.gd")
const More=preload("res://runtime/ecology/ecology_habitats049.gd")
const Next=preload("res://runtime/ecology/ecology_habitats053.gd")
const Thermal=preload("res://runtime/ecology/ecology_thermal_tracks.gd")
const SpringSoil=preload("res://runtime/ecology/ecology_spring_soil.gd")
const MAX_SLOTS:=6
const PlantGrowth=preload("res://runtime/ecology/ecology_plant_growth.gd")
const ResourceWear=preload("res://runtime/ecology/ecology_resource_wear.gd")
const Buildings=preload("res://runtime/ecology/ecology_buildings.gd")
const TREE_ART=["env_oak","env_broadleaf","env_pine"]
static var masks:Dictionary={}
static var cover_images:Dictionary={}
## Resolve the physical identity without copying its mutable owner or adding
## a second registry. Temporary bodies use the exact same native actor path.
static func physical(w,id:String)->Dictionary:
	if w.animals.has(id):
		var a:Dictionary=w.animals[id]
		if not w.visible_body(a):return {}
		return {"id":id,"kind":"body","point":w.Motor.point3(w,a),"material":w.Profiles.body_material(a),"owner":a.get("projection",{}).get("owner",id)}
	if w.resources.has(id):
		var r:Dictionary=w.resources[id];var at:Vector2i=w.pos(r.cell)
		return {"id":id,"kind":"resource","point":Vector3(at.x*32,at.y*32,0),"material":str(r.kind),"owner":id}
	if w.world_fields.has(id):
		var row:Dictionary=w.world_fields[id];var state:Dictionary=w.WorldFields.visible_state(row)
		return {"id":id,"kind":"field","point":state.point,"material":"energy","owner":row.field.owner}
	return {}
static func hash_cell(w,p:Vector2i,salt:int=0)->int:
	return posmod(p.x*73856093+p.y*19349663+posmod(w.rng.seed,65521)*83492791+salt*971,2147483629)
static func soil_default(w,p:Vector2i)->Dictionary:
	var h:=hash_cell(w,p)
	var climate:Dictionary=w.get_meta("regional_climate",{})
	if not climate.is_empty():
		if climate.get("geography",false):
			var moisture:=clampi(roundi(float(climate.moisture)*100.0)+h%17-8,4,98)
			var fertility:=clampi(int(climate.fertility)+(h/7)%21-10,4,95)
			var kind:="sand" if climate.biome in ["desert","coast","savanna"] else "clay" if climate.biome=="wetland" else "loam"
			if w.totals.get("kanto_regional_ecology_v1",false):
				var elevation:=Heightfield.height(w,p)
				var wet:=0
				for d in w.DIRS:
					if w.water_cells.has(w.key(p+d)) or w.water_cells.has(w.key(p+d*2)):wet+=1
				if climate.biome=="coast":kind="sand" if elevation<=8 and wet>0 else "loam"
				if climate.biome=="volcanic":kind="sand" if elevation>=32 else "loam"
				if climate.biome=="wetland":kind="clay" if wet>0 else "loam"
				moisture=clampi(moisture+wet*5-elevation/6,4,98)
				fertility=clampi(fertility+wet*3-elevation/5-(12 if kind=="sand" else 0),4,95)
			return {"type":kind,"moisture":moisture,"fertility":fertility,"compaction":15+h%18,"disturbed":0}
		var moisture:=clampi(roundi(30.0+60.0*float(climate.moisture))+h%21-10,15,95)
		var fertility:=clampi(int(climate.fertility)+(h/7)%21-10,10,95)
		return {"type":"clay" if climate.biome=="wetland" and h%4<2 else "sand" if climate.biome in ["highland","grassland"] and h%4<2 else "loam","moisture":moisture,"fertility":fertility,"compaction":15+h%18,"disturbed":0}
	return {"type":"loam" if h%5<3 else "clay" if h%5==3 else "sand","moisture":45+h%31,"fertility":45+(h/7)%41,"compaction":15+h%18,"disturbed":0}
static func soil_at(w,p:Vector2i)->Dictionary:
	if not w.inside(p) or w.water_cells.has(w.key(p)): return {}
	var k:String=w.key(p)
	if not w.soil.has(k):
		w.soil[k]=soil_default(w,p)
		if w.has_method("presentation_soil_added"):w.presentation_soil_added(p,k)
	return w.soil[k]
static func can_dig(w,p:Vector2i)->bool:
	if not w.environment_enabled: return true
	if not w.walkable(p) or (w.resource_at(p)!="" and w.resources.get(w.resource_at(p),{}).get("kind")!="sand"): return false
	var s:=soil_at(w,p)
	return not s.is_empty() and int(s.compaction)<85 and int(s.moisture)<90
static func disturb(w,p:Vector2i,amount:int)->void:
	if not w.environment_enabled: return
	var s:=soil_at(w,p)
	if s.is_empty(): return
	s.disturbed=mini(100,int(s.disturbed)+amount); s.compaction=maxi(0,int(s.compaction)-amount/2)
static func tree_size(r:Dictionary)->float:
	return float(r.get("environment",{}).get("size",1.0))
static func height(r:Dictionary)->float:
	return 110.0*tree_size(r)
static func width(r:Dictionary)->float:
	var id:=art(r)
	if id=="geo_tree_tropical":return height(r)*78.0/128.0
	if int(r.environment.get("art_revision",1))==1:
		return height(r)*(0.5 if id in ["env_v1_broadleaf","env_v1_pine"] else 1.0)
	if int(r.environment.get("art_revision",1))==3:
		var ratio3:float={"env3_oak":112.0/128.0,"env3_broadleaf":88.0/196.0,"env3_pine":108.0/210.0,"env3_young_oak":64.0/74.0,"env3_young_pine":32.0/74.0,"env3_ancient_oak":108.0/210.0}.get(id,1.0)
		return height(r)*ratio3
	var ratio:float={"env_oak":64.0/84.0,"env_broadleaf":88.0/196.0,"env_pine":108.0/210.0,"env_young_oak":32.0/40.0,"env_young_pine":32.0/62.0,"env_ancient_oak":112.0/128.0}.get(id,1.0)
	return height(r)*ratio
static func flower_scale(r:Dictionary)->float:
	return clampf(float(r.get("environment",{}).get("size",1.0)),0.5,1.35)
static func stage(r:Dictionary)->String:
	var e:Dictionary=r.environment
	if e.health<=0: return "枯死"
	if e.size<1.1: return "幼年"
	return "老年" if e.age>=1440*300 and e.size>=1.5 else "成年"
static func tree_slots(r:Dictionary)->int:
	if Buildings.elevated(r):return 1
	if not r.has("environment"): return 3
	var e:Dictionary=r.environment
	if e.health<=0: return 0
	if e.get("legacy_geometry",false): return 3
	return clampi(floori(float(e.size)*3.5),2,MAX_SLOTS)
static func branch_anchor(r:Dictionary,slot:int)->Vector2:
	var h:=height(r); var x:=width(r)
	var slots:Array[Vector2]=[Vector2(-0.28,0.64),Vector2(0.28,0.64),Vector2(0,0.89),Vector2(-0.27,0.80),Vector2(0.27,0.80),Vector2(0,0.48)]
	if r.get("environment",{}).get("tropical",false):slots=[Vector2(-0.20,0.79),Vector2(0.20,0.79),Vector2(0,0.93),Vector2(-0.30,0.90),Vector2(0.30,0.90),Vector2(0,0.73)]
	return Vector2(slots[clampi(slot,0,5)].x*x,slots[clampi(slot,0,5)].y*h)
static func total_load(r:Dictionary)->float:
	return 180.0*pow(tree_size(r),2.0)*maxf(0.35,float(r.environment.health)/100.0)
static func branch_load(r:Dictionary,slot:int)->float:
	if slot<0 or slot>=tree_slots(r): return 0.0
	return total_load(r)*(0.55 if slot<2 else 0.4)
static func trunk(r:Dictionary)->Vector3:
	if r.kind=="structure":return Buildings.trunk(r)
	if r.kind in Next.KINDS: return Next.trunk(r)
	if r.kind in More.SOLID: return More.trunk(r)
	if r.kind=="rock": return Vector3(10,10,10)*float(r.get("environment",{}).get("size",1.0))
	if not r.has("environment") or r.environment.get("legacy_geometry",false): return Vector3(8,8,30)
	var size:=tree_size(r)
	return Vector3(8,8,30)*Vector3(size,size,size)
static func solid(r:Dictionary)->bool:
	if r.get("kind")=="structure":return Buildings.solid(r)
	if r.get("kind") in Next.KINDS: return Next.solid(r)
	if r.get("kind") in More.SOLID: return r.stock>0
	if r.get("kind")=="tree" and r.get("environment",{}).get("natural_dead",false):return int(r.environment.products.wood)>0
	return r.get("kind") in ["tree","rock"] and (not r.has("environment") or float(r.environment.health)>0)
static func capacity_value(r:Dictionary)->float:
	if r.kind=="structure":return 1.0
	if r.kind in More.KINDS: return More.CAP[r.kind]
	if r.kind in Next.KINDS: return Next.CAP[r.kind]
	var e:Dictionary=r.environment
	match r.kind:
		"tree": return 160.0*pow(float(e.size),2.0)
		"flower": return 24.0*float(e.size)
		"water": return float(e.get("water_volume",int(e.area)*10))
		"rock": return 120.0*pow(float(e.size),2)
		"grass","shrub": return 12.0*pow(float(e.size),2)
		_: return 1.0
static func capacity(r:Dictionary)->int:
	# Stable half-integer rounding before and after JSON serialization.
	return maxi(1,roundi(snappedf(capacity_value(r),0.000000001)))
static func capacity_matches(r:Dictionary)->bool:
	var expected:=capacity(r); var stored:=int(r.capacity)
	if stored==expected: return true
	# Legacy growth accumulated binary floating error. JSON can round a
	# value just below n+0.5 to n+0.5. Admit only that old lower capacity;
	# never add stock, enlarge capacity or relax any other ledger check.
	var raw:=capacity_value(r)
	return stored>=1 and stored==expected-1 and absf(raw-(float(stored)+0.5))<=0.000000001
static func art(r:Dictionary)->String:
	if r.kind=="structure":return ""
	if r.kind=="ore":return MineralCatalog.deposit(r).art
	if r.kind=="spring" and int(r.environment.variant)==1:return "env9_hot_spring"
	if r.kind=="aquatic" and int(r.environment.variant)==2:return "env9_coral"
	if r.kind in More.KINDS: return "env9_"+r.kind
	if r.kind in Next.KINDS: return "env17_"+r.kind
	var e:Dictionary=r.environment
	match r.kind:
		"tree":
			var id:String=TREE_ART[int(e.variant)]
			if e.health<=0:
				if e.get("natural_dead",false) and int(e.products.wood)>0:return "env17_dead_tree"
				id="env_stump"
			elif e.get("tropical",false):return "geo_tree_tropical"
			elif e.size<1.1: id="env_young_pine" if int(e.variant)==2 else "env_young_oak"
			elif int(e.get("geometry_age",e.age))>=1440*300 and float(e.size)>=1.5 and int(e.variant)==0: id="env_ancient_oak"
			var revision:int=int(e.get("art_revision",1))
			return id.replace("env_","env3_") if revision==3 else id if revision==2 else id.replace("env_","env_v1_")
		"grass": return "env3_grass_low" if e.health<40 or e.trampled>=60 else "env7_grass"
		"shrub":
			var stage_id:=1 if e.health<35 or e.size<0.7 else 4 if int(e.products.fruit)>0 else 3 if e.age>=1440 else 2
			if stage_id==4:
				var band:=clampi(ceili(float(e.products.fruit)/3.0),1,3)
				return "env3_bush_"+("strawberry" if int(e.variant)==1 else "blueberry")+"_"+str(band)
			return "env3_shrub"
		"rock":
			if e.has("ridge_tile") and e.health>0: return "env4_ridge_"+str(int(e.ridge_tile))
			if e.size>=2.0 and e.health>0:return "env17_boulder"
			return "env3_rock" if int(e.variant)%2==0 else "env3_rock_alt"
		_: return ""
static func canopy_cover(r:Dictionary,body:Vector3,slot:int)->float:
	if slot<0 or slot>=tree_slots(r) or r.environment.health<=0: return 0.0
	if masks.is_empty():
		var v:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/environment039_masks.json"))
		if v is Dictionary: masks=v
		var v3:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/environment043_masks.json"))
		if v3 is Dictionary: masks.merge(v3)
		var tropical:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/geo_tree_masks.json"))
		if tropical is Dictionary:masks.merge(tropical)
	var id:=art(r)
	if not masks.has(id): return 0.0
	var mask:Dictionary=masks[id]; var anchor:=branch_anchor(r,slot)
	var hits:=0; var samples:=0
	for y in range(8):
		for x in range(8):
			var p:=Vector2(anchor.x-body.x/2.0+(x+0.5)*body.x/8.0,anchor.y+(y+0.5)*body.y/8.0)
			var px:=floori((0.5+p.x/width(r))*float(mask.width))
			var py:=floori((1.0-p.y/height(r))*float(mask.height))
			samples+=1
			if px>=0 and py>=0 and px<int(mask.width) and py<int(mask.height) and str(mask.rows[py]).substr(px,1)=="1": hits+=1
	return float(hits)/float(samples)*minf(1.0,2.0*float(r.stock)/maxf(1.0,float(r.capacity)))
static func make(w,r:Dictionary,fresh:bool)->void:
	if r.kind in Next.KINDS:
		if not r.has("environment"): Next.make(w,r)
		return
	if r.kind in More.KINDS:
		if not r.has("environment"): More.make(w,r)
		return
	if r.kind not in KINDS or r.has("environment"): return
	var p:Vector2i=w.pos(r.cell); var h:=hash_cell(w,p,1)
	var s:float=0.85+float(h%6)*0.23
	var e:Dictionary={"variant":int(h/7)%3,"age":1440*(30+roundi((s-0.85)*310.0)),"size":s,"health":100.0,"trampled":0,"products":{},"last_work":-1,"area":0,"pollen_seen":int(r.pollinated)}
	for k in GOODS: e.products[k]=0
	if r.kind=="water":
		e.size=1.0; e.area=w.water_cells.size(); e.variant=0
	elif r.kind=="rock": e.size=0.8+float(h%3)*0.4
	elif r.kind in PLANTS: soil_at(w,p)
	if r.kind=="tree" and not fresh:
		# Migration preserves existing branch anchors/occupants until the
		# entire tree is vacant; all candidate saves keep the original ID.
		e.legacy_geometry=true
		if e.legacy_geometry: e.size=maxf(e.size,1.45)
	if fresh and r.kind=="tree": e.art_revision=3
	if fresh and r.kind=="tree" and w.get_meta("regional_climate",{}).get("biome","")=="rainforest" and h%4==0:e.tropical=true
	r.environment=e
	var old:int=r.stock
	r.capacity=capacity(r)
	if not fresh and r.kind=="flower" and old>r.capacity:
		e.size=maxf(float(e.size),float(old)/24.0)
		r.capacity=capacity(r)
	r.stock=r.capacity if fresh else mini(old,int(r.capacity))
	if fresh and r.kind in PLANTS:
		e.products.branch=roundi(s*3) if r.kind in ["tree","shrub"] else 0
		e.products.fruit=roundi(s*4) if r.kind=="shrub" else 0
	if fresh and r.kind=="rock": e.products.stone=roundi(s*10)
static func install(w,fresh:bool)->void:
	if not w.environment_enabled or w.totals.get("environment039",false): return
	# The river is an upstream arm of the same watershed and debits the
	# same water stock. No duplicate pond/river drinking inventory.
	if fresh:
		var queue:Array[Vector2i]=[Vector2i(50,23)]; var prev:Dictionary={Vector2i(50,23):Vector2i(-1,-1)}; var destination:=Vector2i(-1,-1)
		while not queue.is_empty():
			var here:Vector2i=queue.pop_front()
			if here.x==w.WIDTH-2: destination=here; break
			for d in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.UP,Vector2i.LEFT]:
				var p:Vector2i=here+d
				if p.x<50 or p.x>=w.WIDTH-1 or p.y<19 or p.y>29 or prev.has(p) or w.resource_at(p)!="": continue
				prev[p]=here; queue.append(p)
		while destination.x>=50:
			w.water_cells[w.key(destination)]=w.xy(destination)
			var side:=destination+Vector2i.DOWN
			if w.resource_at(side)=="": w.water_cells[w.key(side)]=w.xy(side)
			destination=prev[destination]
		w._rebuild_geometry()
		var ids:Array=w.resources.keys(); ids.sort()
		for id in ids:
			var tree:Dictionary=w.resources[id]
			if tree.kind!="tree": continue
			for kind in ["shrub","rock"]:
				if kind=="shrub" and w.resources.has("shrub:patch:"+str(id).get_slice(":",1)): continue
				if kind=="rock" and hash_cell(w,w.pos(tree.cell))%3!=0: continue
				for d in [Vector2i(3,-1),Vector2i(-3,1),Vector2i(2,3),Vector2i(-2,-3)]:
					var p:Vector2i=w.pos(tree.cell)+d
					if kind=="rock" and (p.x<2 or p.y<2 or p.x>=w.map_width-2 or p.y>=w.map_height-2):continue
					if not w.walkable(p) or w.resource_at(p)!="" or p==w.player_obstacle or w.animals.values().any(func(a):return w.visible_body(a) and w.pos(a.cell)==p): continue
					w.add_resource(kind+":natural:"+str(id).get_slice(":",1),kind,p,1)
					if kind=="shrub": w.resources[kind+":natural:"+str(id).get_slice(":",1)].source=id
					break
	for r in w.resources.values(): make(w,r,fresh)
	w.totals.environment039=true
	w._rebuild_geometry()
static func frozen_at(w,p:Vector2i)->bool:
	var e:Dictionary=Basins.at(w,p).get("environment",{})
	return int(e.get("frozen",{}).get(w.key(p),0))>w.minute
static func install_ridges(w)->void:
	if not w.environment_enabled or not w.caves.has(w.Caves.MOUNTAIN_ID): return
	var c:Dictionary=w.caves[w.Caves.MOUNTAIN_ID]
	# A native cliff is backed by four real rock resources. Do not move
	# existing entities, seal an entrance, or retrofit an occupied save.
	var portals:Dictionary={}
	for cave in w.caves.values():
		for e in cave.portals: portals[w.key(w.pos(e.surface))]=true
	for i in range(c.portals.size()):
		var mouth:Vector2i=w.pos(c.portals[i].surface)
		for dx in [-1,0]:
			var root:=mouth+Vector2i(dx,-2)
			var cells:Array[Vector2i]=[]
			for j in range(4): cells.append(root+Vector2i(j%2,j/2))
			var clear:=true
			for p in cells:
				if not w.walkable(p) or w.resource_at(p)!="" or portals.has(w.key(p)) or p==w.player_obstacle or w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),p)<=1):
					clear=false; break
			if not clear: continue
			for j in range(4):
				var id:="rock:ridge_%d_%d"%[i,j]
				w.add_resource(id,"rock",cells[j],1)
				var r:Dictionary=w.resources[id]
				r.environment.size=1.6; r.environment.ridge_tile=j
				r.capacity=capacity(r); r.stock=r.capacity
				r.environment.products.stone=16
			break
	w._rebuild_geometry()
static func potable_at(w,p:Vector2i)->bool:
	var e:Dictionary=Basins.at(w,p).get("environment",{})
	return e.get("water_medium","fresh")=="fresh" and liquid_at(w,p) and int(e.get("contaminated",{}).get(w.key(p),0))<=w.minute and w.AmbientTransport.amount(w,p,"solute")<60
static func install_forest_patches(w)->void:
	# Only called once on fresh generation after founders and portals exist.
	# Noise decides patches, not a second resource registry or a render-only forest.
	var noise:=FastNoiseLite.new()
	noise.seed=int(posmod(w.rng.seed,2147483647)); noise.frequency=0.105
	var portals:Dictionary={}
	for c in w.caves.values():
		for e in c.portals: portals[w.key(w.pos(e.surface))]=true
	var roots:Array[Vector2i]=[]
	for r in w.resources.values():
		if r.kind=="tree": roots.append(w.pos(r.cell))
	var tree_count:=0; var cover_count:=0
	for y in range(3,w.HEIGHT-3):
		for x in range(3,w.WIDTH-3):
			var p:=Vector2i(x,y)
			var density:=noise.get_noise_2d(x,y)
			if density<0.15 or hash_cell(w,p,86)%9!=0 or not w.walkable(p) or w.resource_at(p)!="": continue
			if w.Caves.near_portal(w,p,2) or portals.has(w.key(p)) or w.DIRS.any(func(d):return portals.has(w.key(p+d)) or w.water_cells.has(w.key(p+d))): continue
			if w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),p)<3): continue
			var far:=true
			for root in roots:
				if w.distance(root,p)<5: far=false; break
			if far and tree_count<8 and density>0.32:
				# Keep open corridors around every new trunk.
				if w.DIRS.any(func(d):return not w.walkable(p+d) or w.resource_at(p+d)!=""): continue
				w.add_resource("tree:%d"%(100+tree_count),"tree",p,160)
				roots.append(p); tree_count+=1
			elif cover_count<24:
				var kind:="shrub" if hash_cell(w,p,87)%3==0 else "grass"
				var id:=kind+":forest_%d_%d"%[p.x,p.y]
				var parent:=""
				var nearest:=999999
				for root in roots:
					var distance:int=w.distance(root,p)
					if distance<nearest: nearest=distance; parent=w.resource_at(root)
				if parent=="": continue
				w.add_resource(id,kind,p,12)
				w.resources[id].source=parent; w.resources[id].interactions=0; w.resources[id].last_interaction=-1
				cover_count+=1
	w.totals.forest046_trees=tree_count; w.totals.forest046_cover=cover_count
	w.Habitat.install(w)
	w._rebuild_geometry()
static func liquid_at(w,p:Vector2i)->bool:
	return w.water_cells.has(w.key(p)) and not frozen_at(w,p)
static func repair_portal_cover(w)->int:
	# One-time formal-save layout repair, not live plant teleportation.
	# Keep each plant UID, condition and stock; never move an occupied
	# resource, an active destination or a resident/cave mouth.
	var moved:=0
	for r in w.resources.values():
		if r.kind not in ["grass","shrub","flower"]: continue
		var old:Vector2i=w.pos(r.cell)
		if not w.Caves.near_portal(w,old,2): continue
		if w.animals.values().any(func(a):return w.visible_body(a) and (w.distance(w.pos(a.cell),old)<=1 or a.get("target")==r.id or a.get("defense",{}).get("refuge")==r.id or str(a.get("rt_space",{})).contains(r.id) or str(a.get("rt_walk",{})).contains(r.id))): continue
		if w.activities.values().any(func(s):return str(s).contains(r.id)): continue
		var found:=false
		for radius in range(1,9):
			for y in range(-radius,radius+1):
				for x in range(-radius,radius+1):
					if absi(x)+absi(y)!=radius: continue
					var p:=old+Vector2i(x,y)
					if not w.walkable(p) or w.resource_at(p)!="" or w.Caves.near_portal(w,p,2) or p==w.player_obstacle: continue
					if w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),p)<=1): continue
					if r.has("environment"): soil_at(w,p)
					r.cell=w.xy(p)
					w.cell_index.erase(old); w.cell_index[p]=r.id
					w.event("portal_cover_migration","",{"resource":r.id,"from":w.xy(old),"to":r.cell.duplicate()})
					moved+=1; found=true; break
				if found: break
			if found: break
	if moved>0: w._rebuild_geometry()
	return moved
static func water_depth(w,p:Vector2i)->int:
	if not w.water_cells.has(w.key(p)): return 0
	if w.totals.get("world_geography_v3",false) and Basins.medium(w,p)=="marine":
		var column:=Heightfield.marine_column(w,p)
		return 1 if column<=8 else 2 if column<=16 else 3
	for d in w.DIRS:
		if not w.water_cells.has(w.key(p+d)): return 1
	if Heightfield.enabled(w):
		for d in w.DIRS:
			if not w.water_cells.has(w.key(p+d*2)):return 2
		return 3
	return 3 if Basins.medium(w,p)=="marine" else 2 if p.x>=50 else 3
static func water_column(w,p:Vector2i)->int:
	if not w.water_cells.has(w.key(p)):return 0
	if w.totals.get("world_geography_v3",false) and Basins.medium(w,p)=="marine":return Heightfield.marine_column(w,p)
	return 8*water_depth(w,p)
## One support query for ordinary locomotion, regional arrival and UI.
## Amphibious surface swimmers use the same ground motor at Z=0.
static func surface_swimming(w,a:Dictionary,p:Vector2i)->bool:
	return w.water_cells.has(w.key(p)) and w.Profiles.capability(a,"surface_swim") and not frozen_at(w,p) and not Buildings.water_support(w,p,w.resources)
static func surface_passable(w,a:Dictionary,p:Vector2i)->bool:
	if w.Profiles.aquatic_resident(a):return liquid_at(w,p)
	return w.walkable(p) or surface_swimming(w,a,p)
static func water_current(w,p:Vector2i)->Vector2:
	if w.expanded_formal_kanto and w.totals.get("regional_water_v2",false):return RiverFlow.velocity(w,p)
	return Vector2(8,0) if liquid_at(w,p) and Basins.medium(w,p)=="marine" else Vector2(-12,0) if liquid_at(w,p) and water_depth(w,p)>0 and p.x>=50 and (not w.totals.get("regional_water_v2",false) or Basins.at(w,p).get("environment",{}).get("legacy_aquatic_habitat",false)) else Vector2.ZERO
static func growth_rate(w,r:Dictionary,actual:bool=false)->int:
	if r.kind=="seed":return 0
	if not r.has("environment"): return 5 if r.kind=="tree" else 2 if r.kind=="flower" else 8
	var e:Dictionary=r.environment
	if r.kind=="water": return int(e.get("water_growth_rate",maxi(1,roundi(float(e.get("water_volume",int(e.area)*10))*0.007))))
	if r.kind not in PLANTS or e.health<=0 or int(e.age)<1440*2: return 0
	var s:=soil_at(w,w.pos(r.cell))
	if s.fertility<=0 or s.moisture<=0: return 0
	var factor:=float(e.health)/100.0*minf(float(s.moisture)/60.0,1.0)*PlantGrowth.nutrient_factor(float(s.fertility),20.0)
	return maxi(0,roundi((5.0*pow(float(e.size),1.5) if r.kind=="tree" else 2.0*float(e.size))*factor*(Climate.growth_factor(w) if actual else Climate.daily_growth_factor(w))))
static func free_tree(w,r:Dictionary)->bool:
	if not r.occupants.is_empty() or r.has("nest") or not r.get("extra_nests",{}).is_empty(): return false
	for a in w.animals.values():
		var job:Dictionary=a.get("rt_space",{})
		if job.get("tree","")==r.id or job.get("host","")==r.id or a.get("defense",{}).get("refuge","")==r.id or a.get("courtship",{}).get("tree","")==r.id: return false
	return true
static func free_flower(w,r:Dictionary)->bool:
	for a in w.animals.values():
		var job:Dictionary=a.get("rt_space",{})
		if job.get("resource","")==r.id or job.get("journey",{}).get("resource","")==r.id or a.get("rt_walk",{}).get("journey",{}).get("resource","")==r.id: return false
	return true
static func thaw(w)->void:
	for row in Basins.rows(w):
		var e:Dictionary=row.get("environment",{})
		for field in ["frozen","contaminated"]:
			if not e.has(field): continue
			for k in e[field].keys():
				if int(e[field][k])<=w.minute: e[field].erase(k)
			if e[field].is_empty(): e.erase(field)
	w.AmbientTransport.advance(w)
static func hourly(w)->void:
	var state:Dictionary={}
	while not advance_hourly(w,state):pass

# Ordered micro-batches retain original soil debit and plant growth order.
# Only the existing biological transaction can run these tasks.
static func advance_hourly(w,state:Dictionary)->bool:
	if not w.environment_enabled:return true
	if state.is_empty():
		state.merge({"phase":0,"ids":w.soil.keys(),"cursor":0})
	match int(state.phase):
		0:
			for i in range(32):
				if int(state.cursor)>=state.ids.size():
					state.phase=1;state.ids=[];state.cursor=0;break
				var k:Variant=state.ids[int(state.cursor)];state.cursor=int(state.cursor)+1
				soil_hourly_one(w,k)
		1:
			SpringSoil.step(w)
			Climate.freeze_hourly(w)
			state.phase=2;state.ids=w.resources.keys();state.cursor=0
		2:
			for i in range(32):
				if int(state.cursor)>=state.ids.size():
					state.phase=3;state.ids=[];state.cursor=0;break
				var id:Variant=state.ids[int(state.cursor)];state.cursor=int(state.cursor)+1
				plant_hourly_one(w,w.resources[id])
		3:
			Berries.retire_offerings(w)
			if w.minute%1440==0:germinate(w)
			Buildings.flow_hourly(w)
			state.phase=4
	return int(state.phase)>=4
static func soil_hourly_one(w,k:Variant)->void:
	var s:Dictionary=w.soil[k]
	var prior_snow:int=int(s.get("snowpack",0))
	var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
	# The temperate forest receives a finite, deterministic daily
	# precipitation pulse. No animal drinks from this external input.
	# Sandy soil still drains faster; drought remains possible.
	if w.minute%1440==0:
		var weather:=Climate.daily(w);var rain:int=weather.rain
		if weather.weather in ["snow","blizzard"]:
			var snow:=mini(100-int(s.get("snowpack",0)),rain)
			if snow>0:s.snowpack=int(s.get("snowpack",0))+snow
			w.totals.soil_snow=int(w.totals.get("soil_snow",0))+snow
		else:
			var accepted:=mini(100-int(s.moisture),rain-Buildings.rain_capture(w,p,rain))
			s.moisture=int(s.moisture)+accepted
			w.totals.soil_rain=int(w.totals.get("soil_rain",0))+accepted
	var heat:=Climate.air_temperature(w)
	if int(s.get("snowpack",0))>0 and heat>0.0:
		var melt:=mini(int(s.snowpack),mini(100-int(s.moisture),maxi(1,roundi(heat*0.3))))
		s.snowpack-=melt;s.moisture+=melt
		w.totals.soil_snow_melt=int(w.totals.get("soil_snow_melt",0))+melt
		if s.snowpack==0:s.erase("snowpack")
	if prior_snow!=int(s.get("snowpack",0)) and w.has_method("presentation_snow_changed"):w.presentation_snow_changed(str(k),s)
	if int(s.moisture)<78:
		var body:Dictionary={}
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			for span in [1,2]:
				var q:Vector2i=p+d*span
				if not liquid_at(w,q):continue
				var source:=Basins.at(w,q)
				if source.get("stock",0)>0 and source.get("environment",{}).get("water_medium","fresh")=="fresh":body=source;break
			if not body.is_empty():break
		if not body.is_empty():
			body.stock-=1; s.moisture=mini(100,int(s.moisture)+4)
			w.totals.soil_water_draw=int(w.totals.get("soil_water_draw",0))+1
			w.totals.soil_water_absorbed=int(w.totals.get("soil_water_absorbed",0))+4
	var weather:=Climate.daily(w)
	var evaporate:=1
	if heat<=0.0:evaporate=0
	elif weather.weather in ["rain","storm","snow","blizzard"] and w.minute%120==0:evaporate=0
	elif heat>28.0 and w.minute%120==0:evaporate=2
	if heat>0.0 and s.type=="sand" and w.minute%120==0:evaporate+=1
	var evaporation:int=mini(int(s.moisture),evaporate)
	var substrate:Dictionary=w.resources.get(w.resource_at(p),{})
	if substrate.get("kind")=="moss" and substrate.stock>0 and w.minute%120==0: evaporation=0
	s.moisture=int(s.moisture)-evaporation
	w.totals.soil_evaporation=int(w.totals.get("soil_evaporation",0))+evaporation
	s.compaction=maxi(0,int(s.compaction)-1)
	var recovery:=1
	if int(s.disturbed)>0 and not w.resource_kind_index.get("structure",[]).is_empty():
		for d in w.DIRS:
			if Buildings.TYPES.get(Buildings.type_of(Buildings.layer_at(w,p+d,2)),{}).get("retaining",false):recovery=2;break
	s.disturbed=maxi(0,int(s.disturbed)-recovery)
	# Mineral renewal comes from actual waste, carrion and substrate
	# flows. Rain replenishes water only; it cannot create fertility.
static func plant_hourly_one(w,r:Dictionary)->void:
	if r.kind=="berry":Berries.loose_hourly(w,r);return
	if r.kind=="seed":
		if r.stock<=0:r.seed_hours=0;return
		var ground:=soil_at(w,w.pos(r.cell))
		if not ground.is_empty() and ground.moisture>=35 and ground.fertility>=35 and ground.compaction<=60:
			r.seed_hours=mini(48,int(r.get("seed_hours",0))+1)
		return
	if not r.has("environment") or r.kind not in PLANTS: return
	var e:Dictionary=r.environment; var s:=soil_at(w,w.pos(r.cell))
	if r.kind=="tree" and not e.has("geometry_age"): e.geometry_age=int(e.age)
	e.age+=60
	if r.kind=="tree" and e.health<=0:
		if w.minute%1440==0 and int(e.products.wood)>0 and int(s.get("fertility",100))<100:
			e.products.wood-=1;s.fertility+=1
			w.totals.dead_wood_decayed=int(w.totals.get("dead_wood_decayed",0))+1
			if e.products.wood==0 and e.get("natural_dead",false):refresh_resource_geometry(w,r)
		return
	if w.minute%1440==0 and r.kind in ["tree","shrub","grass","flower"] and e.health>0 and s.fertility<25:
		var center:Vector2i=w.pos(r.cell);var need:=mini(3,25-int(s.fertility));var radius:=2 if r.kind in ["tree","shrub"] else 1
		for dy in range(-radius,radius+1):
			for dx in range(-radius,radius+1):
				if need<=0 or absi(dx)+absi(dy)>radius or dx==0 and dy==0:continue
				var donor:Dictionary=w.soil.get(w.key(center+Vector2i(dx,dy)),{})
				if donor.is_empty() or int(donor.get("fertility",0))<=30 or int(donor.get("moisture",0))<20:continue
				var moved:=mini(need,mini(2,int(donor.fertility)-30))
				donor.fertility-=moved;s.fertility+=moved;need-=moved
				w.totals.root_soil_transfer=int(w.totals.get("root_soil_transfer",0))+moved
	if int(s.moisture)>20 and int(s.fertility)>15:
		e.health=minf(100.0,float(e.health)+1.0)
		if w.minute%1440==0 and r.kind in ["tree","shrub","flower"]: s.fertility=maxi(0,int(s.fertility)-1)
	elif r.kind!="tree" or free_tree(w,r):
		e.health=maxf(0.0,float(e.health)-0.25)
	if r.kind=="grass": e.trampled=maxi(0,int(e.trampled)-8)
	if e.health<=0:
		if r.kind=="tree":
			w.totals.leaf_lost=int(w.totals.get("leaf_lost",0))+int(r.stock); e.products.wood+=roundi(20*pow(float(e.size),2.0))
			e.natural_dead=true;e.erase("legacy_geometry");refresh_resource_geometry(w,r)
		elif int(r.stock)>0:
			var loss:String={"grass":"grass_lost","flower":"nectar_lost","shrub":"shrub_lost"}[r.kind]
			w.totals[loss]=int(w.totals.get(loss,0))+int(r.stock)
		r.stock=0
		return
	if w.minute%1440==0 and e.health>=65 and s.moisture>=30 and s.fertility>=20:
		if r.kind=="tree" and free_tree(w,r):
			e.erase("legacy_geometry")
			e.art_revision=3
			e.geometry_age=int(e.age)
			e.size=minf(2.0,snappedf(float(e.size)+0.005,0.000000001))
			r.capacity=capacity(r)
		elif r.kind in ["grass","shrub","flower"] and (r.kind!="flower" or free_flower(w,r)):
			var rate:float={"grass":0.06,"shrub":0.025,"flower":0.08}[r.kind]
			e.size=minf(2.0,snappedf(float(e.size)+rate*minf(1.0,float(s.moisture)/60.0)*PlantGrowth.nutrient_factor(float(s.fertility),20.0),0.000000001))
			r.capacity=capacity(r)
	if e.health<45: return
	if r.kind in ["tree","shrub"] and w.minute%1440==0 and s.moisture>=30:
		e.products.branch=mini(roundi(float(e.size)*6),int(e.products.branch)+1)
	if Berries.is_plant(r):Berries.hourly(w,r,s)
	elif (r.kind=="shrub" or r.kind=="tree" and int(e.variant)==0) and e.age>=1440*7 and s.moisture>=30 and s.fertility>=10:
		var cap:=roundi(float(e.size)*8)
		# Uneaten ordinary fruit also disperses its own seed. One real
		# fruit is lost to propagation and at least one remains for food.
		# It goes through the same finite seed pile and 48-hour germination.
		if w.minute%1440==0 and int(e.products.fruit)>=2 and int(e.products.seed)<12:
			e.products.fruit-=1;e.products.seed+=1
			w.totals.fruit_dispersed=int(w.totals.get("fruit_dispersed",0))+1
			w.event("ordinary_fruit_dispersed","",{"resource":r.id,"amount":1,"cell":r.cell.duplicate()})
		if int(e.products.fruit)<cap:
			e.fruit_hours=mini(72,int(e.get("fruit_hours",0))+1)
			if e.fruit_hours>=72:
				var produced:=mini(cap-int(e.products.fruit),maxi(1,roundi(float(e.size)*2)))
				e.products.fruit+=produced;e.fruit_hours=0
				w.totals.fruit_growth=int(w.totals.get("fruit_growth",0))+produced
				s.fertility=maxi(0,int(s.fertility)-1)
				w.event("fruit_ripened","",{"resource":r.id,"amount":produced})
	if r.kind=="flower":
		var visits:=maxi(0,int(r.pollinated)-int(e.pollen_seen))
		e.pollen_seen=int(r.pollinated)
		e.products.pollen=mini(12,int(e.products.pollen)+1)
		if e.age>=1440*2:e.products.seed=mini(12,int(e.products.seed)+visits)
	if r.kind in ["flower","tree","shrub"] and e.age>=1440*2 and e.health>=60:disperse_seed(w,r)
static func disperse_seed(w,r:Dictionary)->void:
	var e:Dictionary=r.environment
	if e.products.seed<=0:return
	var seed_id:String="seed:"+str(r.id).get_slice(":",1) if r.kind=="flower" else "seed:fruit:"+r.id
	if not w.resources.has(seed_id) and w.minute%1440==0:
		for d in [Vector2i(1,2),Vector2i(-1,2),Vector2i(2,-1),Vector2i(-2,-1)]:
			var q:Vector2i=w.pos(r.cell)+d
			if Heightfield.reserved_public(w,q) or not w.walkable(q) or w.resource_at(q)!="" or w.water_cells.has(w.key(q)) or q==w.player_obstacle or w.Caves.near_portal(w,q,2) or w.animals.values().any(func(a):return w.visible_body(a) and w.pos(a.cell)==q):continue
			w.add_resource(seed_id,"seed",q,30)
			w.resources[seed_id].stock=0
			w.resources[seed_id].seed_parent=r.id
			break
	if not w.resources.has(seed_id):return
	var pile:Dictionary=w.resources[seed_id]
	if pile.kind!="seed" or pile.stock>=pile.capacity:return
	if pile.stock==0:pile.seed_hours=0
	e.products.seed-=1;pile.stock+=1
	w.totals.seed_growth=int(w.totals.get("seed_growth",0))+1
	w.totals.seed_dispersed=int(w.totals.get("seed_dispersed",0))+1
static func germinate(w)->void:
	# Actual mature seeds, available space, water and fertility bound
	# propagation; not a shared arbitrary four-seed regional quota.
	var parents:Array=w.resource_kind_index.get("seed",[]).duplicate() if w.kanto_test_profile else w.resources.keys()
	parents.sort()
	var occupied:Dictionary={}
	for a in w.animals.values():
		if w.visible_body(a):occupied[w.pos(a.cell)]=true
	var cave_margin:Dictionary={}
	for c in w.caves.values():
		for portal in c.portals:
			var at:Vector2i=w.pos(portal.surface)
			for y in range(-2,3):
				for x in range(-2+absi(y),3-absi(y)):cave_margin[at+Vector2i(x,y)]=true
	for id in parents:
		var r:Dictionary=w.resources.get(id,{})
		if r.get("kind")!="seed" or r.stock<=0 or int(r.get("seed_hours",0))<48:continue
		var source_id:String=r.get("seed_parent","flower:"+str(r.id).get_slice(":",1))
		var source:Dictionary=w.resources.get(source_id,{})
		if source.get("kind") not in ["flower","tree","shrub"] or not source.has("environment"):continue
		var child_kind:String=source.kind
		if child_kind=="shrub" and w.resources.get(source.get("source",""),{}).get("kind")!="tree":continue
		for d in [Vector2i(2,0),Vector2i(0,2),Vector2i(-2,0),Vector2i(0,-2)]:
			var p:Vector2i=w.pos(r.cell)+d
			if Heightfield.reserved_public(w,p) or not w.walkable(p) or w.resource_at(p)!="" or p==w.player_obstacle or occupied.has(p) or cave_margin.has(p): continue
			var s:=soil_at(w,p)
			if s.moisture<35 or s.fertility<35 or s.compaction>60: continue
			var child:=child_kind+":grown_%d_%d"%[p.x,p.y]
			if w.resources.has(child): continue
			w.add_resource(child,child_kind,p,12)
			var n:Dictionary=w.resources[child]
			n.environment.age=0; n.environment.size=0.5; n.environment.variant=source.environment.variant; n.environment.health=60.0
			for k in GOODS:n.environment.products[k]=0
			if child_kind=="tree":n.environment.geometry_age=0
			if child_kind=="shrub":n.source=source.source
			if Berries.is_plant(source):Berries.plant_metadata(n,Berries.id_of(source))
			n.capacity=capacity(n); n.stock=0
			if child_kind=="tree":refresh_resource_geometry(w,n)
			r.stock-=1;r.seed_hours=0;s.fertility-=3
			w.totals.seed_germinated=int(w.totals.get("seed_germinated",0))+1
			var counter:String=child_kind+"_germinated"
			w.totals[counter]=int(w.totals.get(counter,0))+1
			w.event("plant_germinated","",{"parent":id,"resource":child,"cell":w.xy(p)})
			break
static func step(w,a:Dictionary)->void:
	if not w.environment_enabled or a.has("underground") or a.attached!="" or w.Profiles.airborne(a): return
	Next.step(w,a)
	var r:Dictionary=w.resources.get(w.resource_at(w.pos(a.cell)),{})
	if r.get("kind")!="grass" or not r.has("environment"): return
	r.environment.trampled=mini(100,int(r.environment.trampled)+8)
	var s:=soil_at(w,w.pos(a.cell)); s.compaction=mini(100,int(s.compaction)+1)
static func cover(r:Dictionary)->float:
	if not r.has("environment"): return 1.0
	var e:Dictionary=r.environment
	return maxf(0.0,float(e.health)/100.0*(1.0-float(e.trampled)/120.0))*float(e.size)*minf(1.0,float(r.stock)/maxf(1.0,float(r.capacity))*2.0)
static func cover_image(r:Dictionary)->Image:
	if Berries.is_plant(r):return Berries.tree_image(r)
	var id:=art(r)
	if not cover_images.has(id):
		var path:="res://runtime/ecology/data/"+id+".png"
		var im:Image
		if FileAccess.file_exists(path):
			var raw:=Image.new()
			if raw.load_png_from_buffer(FileAccess.get_file_as_bytes(path))==OK:im=raw
		if im==null and ResourceLoader.exists(path):
			var tex:=load(path) as Texture2D
			if tex!=null: im=tex.get_image()
		cover_images[id]=im
	return cover_images[id]
static func cover_geometry(r:Dictionary)->Vector2:
	if r.kind in More.COVER: return More.geometry(r)
	if r.kind in Next.COVER: return Next.geometry(r)
	var factor:=cover(r)
	if r.kind=="grass":
		var h:=clampf(32.0*factor,10.0,48.0)
		if art(r)=="env3_grass_low": h=minf(h,20.0)
		var im:=cover_image(r)
		if im==null or im.is_empty(): return Vector2.ZERO
		h=minf(h,32.0*float(im.get_height())/float(im.get_width()))
		return Vector2(h*float(im.get_width())/float(im.get_height()),h)
	if r.kind=="shrub":
		var h:=clampf(34.0*factor,15.0,60.0)
		var im:=cover_image(r)
		return Vector2(h*float(im.get_width())/float(im.get_height()),h) if im!=null and not im.is_empty() else Vector2.ZERO
	return Vector2.ZERO
static func cover_fraction(r:Dictionary,body:Vector2)->float:
	if r.stock<=0 or cover(r)<=0.0: return 0.0
	var size:=cover_geometry(r)
	if body.x<=0 or body.y<=0 or body.x>size.x or body.y>size.y: return 0.0
	var im:=cover_image(r)
	if im==null or im.is_empty(): return 0.0
	# Same bottom-center root as the sprite; measure actual opaque pixels
	# over the projected body rather than granting cover through transparent air.
	var samples:=0.0
	for y in range(12):
		for x in range(12):
			var uv:=Vector2(0.5+((x+0.5)/12.0-0.5)*body.x/size.x,1.0-(y+0.5)/12.0*body.y/size.y)
			var px:=clampi(floori(uv.x*im.get_width()),0,im.get_width()-1)
			var py:=clampi(floori(uv.y*im.get_height()),0,im.get_height()-1)
			samples+=im.get_pixel(px,py).a
	return samples/144.0
static func graze_contact(w,a:Dictionary,r:Dictionary,point:Vector2)->bool:
	if r.kind!="grass" or not w.Profiles.capability(a,"grazes") or r.stock<=0 or r.get("environment",{}).get("health",0)<15:return false
	var dest:=Vector2(w.pos(r.cell))*32.0
	var reach:=maxf(10.0,maxf(float(w.SpatialMotion.volume(a).x),float(w.SpatialMotion.volume(a).y))+12.0)
	return point.distance_to(dest)<=reach and w.Habitat.sight_clear(w,Vector3(point.x,point.y,8),Vector3(dest.x,dest.y,3))
static func reachable(w,a:Dictionary,r:Dictionary)->bool:
	return w.animals.has(a.uid) and is_same(w.animals[a.uid],a) and w.Profiles.mobile(a) and not a.has("rt_space") and not a.has("rt_walk") and not a.has("rt_air") and not w.Profiles.airborne(a) and w.duel_of(a.uid)=="" and w.resources.has(r.id) and is_same(w.resources[r.id],r) and (a.attached==r.id or (a.attached=="" and w.distance(w.pos(a.cell),w.pos(r.cell))<=1))
# Same resource identity and cell: let the world/ledger invalidate its
# existing physical index rather than rebuilding unrelated topology.
static func refresh_resource_geometry(w,r:Dictionary)->void:
	if w.has_method("refresh_resource_geometry"):w.refresh_resource_geometry(r)
	else:w._rebuild_geometry()
static func finish_break(w,r:Dictionary)->void:
	var e:Dictionary=r.environment
	if e.health>0:return
	if r.kind=="rock":
		e.products.stone+=int(r.stock)/10;r.stock=0;refresh_resource_geometry(w,r)
	elif r.kind=="tree":
		e.products.wood+=roundi(20*pow(float(e.size),2));w.totals.leaf_lost=int(w.totals.get("leaf_lost",0))+int(r.stock);r.stock=0
		e.erase("legacy_geometry");refresh_resource_geometry(w,r)
static func work(w,a:Dictionary,r:Dictionary,action:String)->bool:
	if r.get("kind")=="structure":return action=="gnaw" and Buildings.gnaw(w,a,r)
	if not w.environment_enabled or not r.has("environment") or not reachable(w,a,r) or a.energy<8 or (action=="gnaw" and (a.hunger>65 or a.thirst>65)) or r.environment.last_work==w.minute: return false
	var e:Dictionary=r.environment
	if e.health<=0: return false
	match action:
		"graze":
			if r.kind!="grass" or w.Profiles.grass_nutrition(a)<=0.0 or e.health<15 or r.stock<=0 or a.attached!="" or not graze_contact(w,a,r,w.Motor.point(a)): return false
			var amount:int=w.SpecialFood.ordinary_debit(w,a,r,"grass")
			if amount<=0:return false
			# Same canonical paid presentation event as tree feeding. The
			# grass ledger and nutrition credit above remain the sole owners.
			w.event("eat_leaf",a.uid,{"resource":r.id,"amount":amount,"source_kind":"grass"})
		"gnaw":
			if r.kind not in ["rock","tree","shrub"] or not w.Profiles.rodent(a): return false
			# Wear, not a fabricated new battle move. Rock toughness and
			# current health gate material release.
			if r.kind=="tree" and not free_tree(w,r): return false
			if r.kind=="rock" and w.animals.values().any(func(p):return p.get("rt_space",{}).get("host","")==r.id): return false
			if a.has("underground") or a.attached!="" or w.Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)>0.01: return false
			if r.kind=="shrub" and w.Defense.claimed(w,r.id,a.uid): return false
			if ResourceWear.damage(e,2.0 if r.kind=="rock" else 1.0)<=0.0: return false
			a.activity="rodent_nibble"
			if r.kind in ["tree","rock"] and e.health<=0:finish_break(w,r)
			if r.kind=="shrub" and e.health<=0:
				w.totals.shrub_lost=int(w.totals.get("shrub_lost",0))+int(r.stock); r.stock=0
		"fruit":
			if Berries.is_plant(r):return Berries.harvest_for(w,a,r)
			if r.kind not in ["tree","shrub"] or w.Profiles.get_profile(a).diet!="seed" or e.products.fruit<=0: return false
			var amount:int=w.SpecialFood.ordinary_debit(w,a,r,"fruit")
			if amount<=0:return false
			w.event("eat_seed",a.uid,{"resource":r.id,"amount":amount,"source_kind":"fruit","variant":int(e.get("variant",0))})
		_: return false
	e.last_work=w.minute; NutritionSize.pay_energy(a,maxf(0,float(a.energy)-0.5))
	w.event("environment_work",a.uid,{"resource":r.id,"action":action,"health":e.health})
	return true
static func opportunistic(w,a:Dictionary)->bool:
	if More.opportunistic(w,a): return true
	if Next.opportunistic(w,a): return true
	if not w.environment_enabled or a.hunger>=40 or a.thirst>=45 or a.energy<50 or w.minute%60!=0: return false
	for p in [w.pos(a.cell),w.pos(a.cell)+Vector2i.LEFT,w.pos(a.cell)+Vector2i.RIGHT,w.pos(a.cell)+Vector2i.UP,w.pos(a.cell)+Vector2i.DOWN]:
		var r:Dictionary=w.resources.get(w.resource_at(p),{})
		if r.get("kind")=="grass" and r.has("environment") and a.hunger>=20 and work(w,a,r,"graze"): return true
		if r.get("kind") in ["tree","shrub"] and r.has("environment") and a.hunger>=20 and work(w,a,r,"fruit"): return true
		if r.get("kind")=="rock" and r.has("environment") and work(w,a,r,"gnaw"): return true
		if r.get("kind")=="structure" and w.Profiles.rodent(a) and work(w,a,r,"gnaw"):return true
	return false
static func snow_valid(w,soil:Dictionary,totals:Dictionary)->bool:
	var collected:Variant=totals.get("soil_snow",0);var melted:Variant=totals.get("soil_snow_melt",0)
	if not w.Combat.integral(collected) or not w.Combat.integral(melted) or collected<0 or melted<0 or melted>collected:return false
	var remain:=0
	for s in soil.values():remain+=int(s.get("snowpack",0))
	return remain==int(collected)-int(melted)
static func valid(w,rs:Dictionary,soil:Variant,enabled:bool,now:int,installed:bool=false,water:Dictionary={})->bool:
	if not soil is Dictionary or soil.size()>w.map_width*w.map_height: return false
	if not enabled and not soil.is_empty(): return false
	# A genuine pre-environment save has neither soil nor entity state.
	# Never silently migrate a partially stripped installed snapshot.
	if not installed and not soil.is_empty(): return false
	var occupied_cells:Dictionary={}
	if installed:
		for k in water:
			var raw:Variant=water[k]
			if not raw is Array or raw.size()!=2 or not w.Combat.integral(raw[0]) or not w.Combat.integral(raw[1]): return false
			var p:=Vector2i(int(raw[0]),int(raw[1]))
			if not w.inside(p) or w.key(p)!=k: return false
	for k in soil:
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		var s:Variant=soil[k]
		if w.key(p)!=k or not w.inside(p) or not s is Dictionary or s.get("type") not in ["loam","clay","sand"]: return false
		for f in ["moisture","fertility","compaction","disturbed"]:
			if not w.Combat.integral(s.get(f)) or s[f]<0 or s[f]>100: return false
		if s.has("snowpack") and (not w.Combat.integral(s.snowpack) or s.snowpack<=0 or s.snowpack>100):return false
		if s.has("growth_nutrient_debt") and (not w.Combat.integral(s.growth_nutrient_debt) or s.growth_nutrient_debt<0 or s.growth_nutrient_debt>=20): return false
	for r in rs.values():
		if not Berries.loose_valid(w,r,rs,now) or not Berries.plant_valid(w,r):return false
		if installed and r.kind not in ["water","leaf"]:
			var k:String=w.key(w.pos(r.cell))
			var bridge:bool=Buildings.water_cross(Buildings.type_of(r))
			if water.has(k) and r.kind not in ["aquatic","floating","driftwood","berry"] and not bridge:return false
			if bridge:
				var p:Vector2i=w.pos(r.cell)
				if not water.has(k) or (not Buildings.TYPES[Buildings.type_of(r)].get("public_span",false) and not w.DIRS.any(func(d):return w.inside(p+d) and not water.has(w.key(p+d)))):return false
			var layers:Dictionary=occupied_cells.get(k,{})
			var l:int=4 if Buildings.upper(r) else Buildings.layer(Buildings.type_of(r)) if Buildings.is_building(r) else 3
			var planter:=Buildings.type_of(Buildings.layer_from(rs,w.pos(r.cell),1))=="ECO_BUILD_PLANTER"
			var crop:Dictionary=rs.get("shrub:berry_%d_%d"%[w.pos(r.cell).x,w.pos(r.cell).y],{})
			var coexist:bool=planter and Berries.is_plant(crop) and ((l==3 and r.id==crop.id and layers.size()==1 and layers.has(1)) or (l==1 and Buildings.type_of(r)=="ECO_BUILD_PLANTER" and layers.size()==1 and layers.has(3)))
			if layers.has(l) or ((l==3 and not layers.is_empty()) or layers.has(3)) and not coexist:return false
			layers[l]=true;occupied_cells[k]=layers
		if r.kind=="structure":
			if not enabled or not installed or not Buildings.valid(w,r,now):return false
			if Buildings.upper(r) and Buildings.base_type(Buildings.elevated_at(w.pos(r.cell),rs))!="ECO_BUILD_PLATFORM":return false
			var spec:Dictionary=Buildings.TYPES[Buildings.type_of(r)]
			if (spec.get("roof_cover",false) or spec.has("shade") or spec.get("span_support",false)) and not Buildings.roof_supported(w,w.pos(r.cell),rs):return false
			continue
		if r.has("building"):return false
		if r.has("seed_parent") and (r.kind!="seed" or not r.seed_parent is String or rs.get(r.seed_parent,{}).get("kind") not in ["flower","tree","shrub"]):return false
		if r.has("seed_hours") and (r.kind!="seed" or not w.Combat.integral(r.seed_hours) or r.seed_hours<0 or r.seed_hours>48):return false
		if not r.has("environment"):
			if installed and enabled and (r.kind in KINDS or r.kind in More.KINDS or r.kind in Next.KINDS): return false
			continue
		if not enabled or not installed or (r.kind not in KINDS and r.kind not in More.KINDS and r.kind not in Next.KINDS): return false
		var e:Variant=r.environment
		if not Thermal.track_valid(w,r,now): return false
		if not e is Dictionary or not w.Combat.integral(e.get("variant")) or e.variant<0 or e.variant>2 or not w.Vitals.bounded(e.get("size"),0.5,2.0) or not w.Vitals.bounded(e.get("health"),0,100) or not w.Combat.integral(e.get("age")) or e.age<0 or not w.Combat.integral(e.get("trampled")) or e.trampled<0 or e.trampled>100 or not w.Combat.integral(e.get("last_work")) or e.last_work>now or e.last_work< -1: return false
		if e.has("fruit_hours") and (r.kind not in ["tree","shrub"] or not w.Combat.integral(e.fruit_hours) or e.fruit_hours<0 or e.fruit_hours>72):return false
		if e.has("biomass_credit") and (r.kind not in PLANTS or not w.Combat.integral(e.biomass_credit) or e.biomass_credit<0 or e.biomass_credit>=6):return false
		if not e.get("products") is Dictionary or e.products.size()!=GOODS.size(): return false
		for k in GOODS:
			if not w.Combat.integral(e.products.get(k)) or e.products[k]<0 or e.products[k]>1000: return false
		if r.kind=="tree" and r.occupants.size()>tree_slots(r): return false
		if e.has("art_revision") and (r.kind!="tree" or not w.Combat.integral(e.art_revision) or int(e.art_revision) not in [1,2,3]): return false
		if e.has("tropical") and (r.kind!="tree" or e.tropical!=true):return false
		if e.has("geometry_age") and (r.kind!="tree" or not w.Combat.integral(e.geometry_age) or int(e.geometry_age)<0 or int(e.geometry_age)>int(e.age)): return false
		if e.has("natural_dead") and (r.kind!="tree" or e.natural_dead!=true or e.health>0):return false
		if e.has("ridge_tile") and (r.kind!="rock" or not w.Combat.integral(e.ridge_tile) or int(e.ridge_tile) not in range(4) or not is_equal_approx(float(e.size),1.6)): return false
		if not w.Combat.integral(e.get("area")) or e.area<0 or e.area>w.map_width*w.map_height or not w.Combat.integral(e.get("pollen_seen")) or e.pollen_seen<0 or e.pollen_seen>r.pollinated: return false
		if e.has("water_volume") and (r.kind!="water" or not e.has("basin_cells") or e.get("water_medium")!="fresh" or not w.Combat.integral(e.water_volume) or int(e.water_volume)%10!=0 or e.water_volume<e.area or e.water_volume>=int(e.area)*10):return false
		if e.has("water_growth_rate") and (r.kind!="water" or not e.has("basin_cells") or e.get("water_medium")!="fresh" or not w.Combat.integral(e.water_growth_rate) or e.water_growth_rate<1 or e.water_growth_rate>maxi(1,int(e.get("water_volume",int(e.area)*10))/10)):return false
		if not w.Combat.integral(r.get("capacity")) or not w.Combat.integral(r.get("stock")) or not capacity_matches(r) or r.stock<0 or r.stock>r.capacity: return false
		if r.kind=="water" and not e.has("basin_cells") and int(e.area)!=water.size(): return false
		for field in ["frozen","contaminated"]:
			if not e.has(field): continue
			if r.kind!="water" or not e[field] is Dictionary or e[field].size()>water.size(): return false
			for k in e[field]:
				if not water.has(k) or not w.Combat.integral(e[field][k]) or e[field][k]<0 or e[field][k]>now+120: return false
		if r.kind in PLANTS and not soil.has(w.key(w.pos(r.cell))): return false
		if r.kind in PLANTS and water.has(w.key(w.pos(r.cell))): return false
	return true
