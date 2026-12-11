extends RefCounted
const RETIRED_SPECIES=["ARTICUNO","ZAPDOS","MOLTRES","MEWTWO","MEW"]
## Opt-in 3 x 3 ecology trial landscape. The original 64 x 48 patch is
## retained at the northwest corner, including its water and resource IDs.
## All added stocks use the existing resource entity and growth ledger.

static func install(w)->void:
	if not w.kanto_test_profile or w.totals.get("kanto_large_map",false): return
	w.Entities.Heightfield.activate_fresh(w)
	if w.totals.get("natural_landforms_v2",false):
		w.Caves.anchor_mountain(w)
		var spec:Dictionary=w.get_meta("regional_climate",w.Entities.Heightfield.Atlas.tile(w.get_meta("region_id","3,3"))).duplicate()
		if not w.has_meta("regional_climate"):
			spec.merge({"trees":28,"grass":28,"flowers":44,"ponds":100,"water_size":1.0},true)
		preload("res://runtime/ecology/ecology_kanto_region_generation.gd").install(w,spec)
		w.Entities.More.install_regional(w)
		w.Entities.Next.install(w)
		w.Entities.Next.install_shells(w);w.Entities.Next.install_basic(w);return
	if w.has_meta("regional_climate"):
		preload("res://runtime/ecology/ecology_kanto_region_generation.gd").install(w,w.get_meta("regional_climate"))
		w.Entities.Next.install_shells(w);w.Entities.Next.install_basic(w);return
	# Eight neighbouring habitat patches share traversable ground. Pond shapes
	# are irregular and leave broad land corridors around every shoreline.
	for sector_y in range(int(w.map_height/48)):
		for sector_x in range(int(w.map_width/64)):
			if sector_x==0 and sector_y==0: continue
			var origin:=Vector2i(sector_x*64,sector_y*48)
			var center:=origin+Vector2i(37+((sector_y*11+sector_x*7)%13),20+((sector_x*5+sector_y*3)%9))
			for dy in range(-7,8):
				for dx in range(-9,10):
					var p:=center+Vector2i(dx,dy)
					var shape:=pow(float(dx)/9.0,2.0)+pow(float(dy)/7.0,2.0)
					if shape>1.0 or w.resource_at(p)!="" or not w.inside(p): continue
					w.water_cells[w.key(p)]=w.xy(p)
	if w.expanded_formal_kanto:
		# Keep the pre-channel biological budget. The original formal anchor
		# contained 401 sixteen-unit producer patches, including the NW core.
		w.set_meta("water_producer_budget",mini(401,w.Entities.More.count(w,"aquatic")+w.Entities.More.water_producer_sites(w,true).size()))
		preload("res://runtime/ecology/ecology_water_channels.gd").install(w)
	# The same watershed and water ledger serve all shorelines. Expanding an
	# untouched fresh stock is an initial condition, not a periodic refill.
	var water:Dictionary=w.resources["water:pond"]
	if water.has("environment"):
		water.environment.area=w.water_cells.size()
		water.capacity=w.Entities.capacity(water)
	else: water.capacity=w.water_cells.size()*10
	water.stock=water.capacity
	for sector_y in range(int(w.map_height/48)):
		for sector_x in range(int(w.map_width/64)):
			if sector_x==0 and sector_y==0: continue
			var origin:=Vector2i(sector_x*64,sector_y*48)
			var sector:=sector_y*int(w.map_width/64)+sector_x
			for i in range(28):
				var x:=5+(i%7)*8+int(w.Entities.hash_cell(w,origin+Vector2i(i,sector),71)%5)-2
				var y:=5+int(i/7)*10+int(w.Entities.hash_cell(w,origin+Vector2i(sector,i),73)%5)-2
				var p:=origin+Vector2i(x,y)
				if w.inside(p) and not w.water_cells.has(w.key(p)) and w.resource_at(p)=="":
						# Habitat's persisted child IDs use the tree's first suffix.
						var tree_id:="tree:%04d"%(sector*100+i)
						w.add_resource(tree_id,"tree",p,240)
						for kind in ["grass","shrub"]:
							var offset:=Vector2i(2,2) if kind=="grass" else Vector2i(-2,2)
							var cover:=p+offset
							if not w.inside(cover) or not w.walkable(cover) or w.resource_at(cover)!="": continue
							var cover_id:String=kind+":kanto:%d:%02d"%[sector,i]
							w.add_resource(cover_id,kind,cover,12)
							w.resources[cover_id].source=tree_id
							w.resources[cover_id].interactions=0
							w.resources[cover_id].last_interaction=-1
			for i in range(44):
				var x:=3+(i%11)*5+int(w.Entities.hash_cell(w,origin+Vector2i(i,sector),79)%3)-1
				var y:=6+int(i/11)*9+int(w.Entities.hash_cell(w,origin+Vector2i(sector,i),83)%5)-2
				var p:=origin+Vector2i(x,y)
				if w.inside(p) and not w.water_cells.has(w.key(p)) and w.resource_at(p)=="":
						w.add_resource("flower:%04d"%(sector*100+i),"flower",p,24)
	if w.caves_enabled:
		for sector_y in range(int(w.map_height/48)):
			for sector_x in range(int(w.map_width/64)):
				if sector_x==0 and sector_y==0: continue
				var origin:=Vector2i(sector_x*64,sector_y*48)
				var mouth:Vector2i=w.Caves.free_surface(w,origin+Vector2i(14,16))
				if mouth==w.Caves.SURFACE_NONE: continue
				var id:="burrow:%04d"%w.next_cave
				w.caves[id]=w.Caves.make(id,"burrow",[w.xy(mouth)])
				w.next_cave+=1
	w.totals.kanto_large_map=true
	w.Entities.More.install_water_producers(w,true)
	if w.expanded_formal_kanto and not w.Entities.Basins.upgrade_anchor(w):w.initialized=false
	if w.initialized:
		w.Entities.Next.install_shells(w);w.Entities.Next.install_basic(w)

## Formal new-world admission only. The isolated resource-only test map
## still has no founders. Never use this to replenish an existing save.
static func install_founders(w)->bool:
	if not w.kanto_test_profile or not w.initialized: return false
	if w.totals.get("kanto_founders_installed",false): return true
	if not w.animals.is_empty() or w.minute!=0: return false
	var plan:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_founder_plan.json"))
	if not plan is Dictionary or not plan.get("founders") is Array or plan.founders.is_empty(): return false
	if w.expanded_formal_kanto: return install_expanded_founders(w,plan.founders)
	if plan.founders.size()!=316: return false
	var roots:Dictionary={}
	var water:Array=w.water_cells.values()
	var land:Array=w.banks.duplicate()
	# Spread families across existing habitat patches. The actual spawn
	# owner checks native gender, body volume, terrain and occupancy.
	for row in plan.founders:
		if not w.Profiles.FAMILY.has(row.species) or row.species not in w.kanto_catalog.founder_roots: return false
		var profile:Dictionary=w.Profiles.FAMILY[row.species]
		var wet:bool=profile.body=="aquatic"
		var index:int=roots.get(row.species,0)
		var start:int=posmod(hash(row.species),water.size() if wet else land.size())
		var placed:=""
		for i in range(water.size() if wet else land.size()):
			var p:Vector2i=w.pos(water[(start+index*3+i)%water.size()]) if wet else land[(start+index*3+i)%land.size()]
			if not wet:
				p+=Vector2i(2*((index%2)*2-1),2*(int(index/2)*2-1))
				if not w.walkable(p): continue
			elif not w.Entities.liquid_at(w,p): continue
			placed=w.spawn(row.species,p,row.gender,false,[],true)
			if placed!="": break
		if placed=="":
			push_error("Founder admission failed: "+str(row.species)); return false
		roots[row.species]=index+1
		if w.Profiles.bird(w.animals[placed]) or w.Profiles.rodent(w.animals[placed]): w.Birds.remember_tackle(w,w.animals[placed])
		if index>=4: return false
	if roots.size()!=79 or not roots.values().all(func(n):return n==4) or w.animals.size()!=316: return false
	w.totals.kanto_founders_installed=true
	w.totals.bird_family_installed=true
	w.totals.rodent_family_installed=true
	return true

# Each family receives	a habitat-compatible starting home range. Anchors
# are derived from actual admitted bodies, and shared water remains open.
static func install_expanded_founders(w,rows:Array)->bool:
	var families:Dictionary={}
	var water:Array=w.water_cells.values()
	var land:Array=w.banks.duplicate()
	var sector_land:Dictionary={}; var sector_water:Dictionary={}
	var columns:int=int(w.map_width/64)
	for point in land:
		var pos:Vector2i=point if point is Vector2i else w.pos(point)
		var k:int=int(pos.y/48)*columns+int(pos.x/64)
		if not sector_land.has(k): sector_land[k]=[]
		sector_land[k].append(pos)
	for point in water:
		var pos:Vector2i=point if point is Vector2i else w.pos(point)
		var k:int=int(pos.y/48)*columns+int(pos.x/64)
		if not sector_water.has(k): sector_water[k]=[]
		sector_water[k].append(pos)
	var sectors:Array=sector_land.keys(); sectors.sort()
	var family_sites:Dictionary={}; var index:=0
	var expected:Dictionary={}; var ordered:Array=[]
	var selected_rows:Array=w.PopulationLimit.founder_rows(w,rows) if w.has_meta("region_id") and not w.totals.get("population_density_full",false) else rows
	for row in selected_rows:
		if row.species in RETIRED_SPECIES: continue
		if not w.Profiles.FAMILY.has(row.species) or row.species not in w.kanto_catalog.founder_roots: return false
		expected[row.species]=int(expected.get(row.species,0))+1
		ordered.append(row)
	# Admit prey/producer consumers before strict predators on both land
	# and water. The initial distribution must be a food web, not a uniform
	# scattering of unrelated families across 110k cells.
	ordered.sort_custom(func(a,b):
		var pa:Dictionary=w.Profiles.FAMILY[a.species]; var pb:Dictionary=w.Profiles.FAMILY[b.species]
		var ha:int=int(pa.get("meat_diet","")=="carnivore" and w.Entities.More.water_diet(w,{"species_id":a.species}).is_empty())
		var hb:int=int(pb.get("meat_diet","")=="carnivore" and w.Entities.More.water_diet(w,{"species_id":b.species}).is_empty())
		if ha!=hb: return ha<hb
		if ha==1 and pa.get("native_weight_hg",0)!=pb.get("native_weight_hg",0): return pa.get("native_weight_hg",0)<pb.get("native_weight_hg",0)
		return str(a.species)<str(b.species))
	for row in ordered:
		if row.species in RETIRED_SPECIES: continue
		if not w.Profiles.FAMILY.has(row.species) or row.species not in w.kanto_catalog.founder_roots: return false
		var profile:Dictionary=w.Profiles.FAMILY[row.species]; var wet:bool=profile.body=="aquatic"
		if not family_sites.has(row.species):
			var sector:int=sectors[(index*11)%sectors.size()]
			index+=1
			var candidates:Array=(sector_water if wet else sector_land).get(sector,[])
			if candidates.is_empty(): candidates=water if wet else land
			var start:int=posmod(hash(row.species),candidates.size())
			var anchor:Vector2i=candidates[start] if candidates[start] is Vector2i else w.pos(candidates[start])
			if wet and not w.Entities.More.water_diet(w,{"species_id":row.species}).is_empty():
				var probe:Dictionary={"species_id":row.species};var best:float=-INF
				var food_by_basin:Dictionary={};var consumers:Dictionary={}
				for id in w.resource_kind_index.get("aquatic",[]):
					var r:Dictionary=w.resources[id]
					if not w.Entities.More.water_food_compatible(w,probe,r):continue
					var basin:String=w.Entities.Basins.id_at(w,w.pos(r.cell))
					food_by_basin[basin]=float(food_by_basin.get(basin,0.0))+float(r.stock)
				for resident in w.animals.values():
					if not w.Profiles.aquatic_resident(resident):continue
					var basin:String=w.Entities.Basins.id_at(w,w.pos(resident.cell))
					consumers[basin]=int(consumers.get(basin,0))+1
				for id in w.resource_kind_index.get("aquatic",[]):
					var r:Dictionary=w.resources[id]
					if not w.Entities.More.water_food_compatible(w,probe,r):continue
					var q:Vector2i=w.pos(r.cell);var basin:String=w.Entities.Basins.id_at(w,q)
					var score:float=float(food_by_basin.get(basin,0.0))/(1.0+float(consumers.get(basin,0)))-float(w.distance(anchor,q))*0.08
					if score>best:best=score;anchor=q
			elif wet and profile.get("meat_diet","")=="carnivore":
				var probe:Dictionary={"species_id":row.species}; var best:float=-INF
				for prey in w.animals.values():
					if not w.Profiles.aquatic_resident(prey) or not w.Profiles.prey_for(probe,prey): continue
					var center:Vector2i=w.pos(prey.cell); var food:int=0; var rivals:int=0
					for resident in w.animals.values():
						if not w.Profiles.aquatic_resident(resident) or w.Entities.Basins.id_at(w,center)!=w.Entities.Basins.id_at(w,w.pos(resident.cell)) or w.distance(center,w.pos(resident.cell))>15: continue
						if w.Profiles.prey_for(probe,resident): food+=1
						if w.Profiles.get_profile(resident).get("meat_diet","")=="carnivore": rivals+=1
					var score:float=float(food)/(1.0+rivals)
					if score>best: best=score; anchor=center
				if best==-INF: w.event("founder_unmatched_food","",{"species":row.species})
			elif not wet and profile.get("meat_diet","")=="carnivore":
				var probe:Dictionary={"species_id":row.species};var sites:Array=[]
				for prey in w.animals.values():
					if w.Profiles.aquatic_resident(prey) or not w.Profiles.prey_for(probe,prey):continue
					var center:Vector2i=w.pos(prey.cell);var food:=0.0;var rivals:=0
					for resident in w.animals.values():
						if w.Profiles.aquatic_resident(resident) or w.distance(center,w.pos(resident.cell))>24:continue
						if w.Profiles.prey_for(probe,resident):food+=float(w.Meat.yield_g(w,resident))*float(w.Meat.density(resident))/1000.0
						if w.Profiles.get_profile(resident).get("meat_diet","")=="carnivore":rivals+=1
					var score:float=food/(1.0+float(rivals)*2.0)
					sites.append({"center":center,"score":score})
				sites.sort_custom(func(a,b):return a.score>b.score if a.score!=b.score else w.distance(anchor,a.center)<w.distance(anchor,b.center))
				var found:=false
				for site in sites.slice(0,8):
					var center:Vector2i=site.center
					for radius in [8,12,16]:
						for d:Vector2i in w.DIRS:
							var q:Vector2i=center+d*int(radius)
							if not w.inside(q) or not w.walkable(q):continue
							var route:Array=w.route(q,center,false)
							if route.is_empty() or route.size()>24:continue
							anchor=q;found=true;break
						if found:break
					if found:break
				if not found:w.event("founder_unmatched_food","",{"species":row.species})
			family_sites[row.species]={"center":anchor,"count":0}
		var site:Dictionary=family_sites[row.species]
		var anchor:Vector2i=site.center
		var placed:=""
		# Search rings around the shared home; preserve real body admission.
		for radius in range(0,18):
			for y in range(-radius,radius+1):
				for x in range(-radius,radius+1):
					if maxi(absi(x),absi(y))!=radius: continue
					var q:=anchor+Vector2i(x,y)
					if not w.inside(q) or (wet and not w.Entities.liquid_at(w,q)) or (not wet and not w.walkable(q)): continue
					placed=w.spawn(row.species,q,row.gender,false,[],true)
					if placed!="": break
				if placed!="": break
			if placed!="": break
		if placed=="":
			push_error("Expanded founder admission failed: "+str(row.species)); return false
		var a:Dictionary=w.animals[placed]
		w.Reproduction.initialize_founder(a)
		if w.Profiles.bird(a) or w.Profiles.rodent(a): w.Birds.remember_tackle(w,a)
		site.count=int(site.count)+1
		families[row.species]=int(families.get(row.species,0))+1
	if families.size()!=expected.size() or w.animals.size()!=ordered.size(): return false
	for id in expected:
		if families.get(id,0)!=expected[id]: return false
	if w.has_meta("region_id") and not w.totals.get("population_density_full",false):w.PopulationLimit.connect_households(w)
	w.HomeRanges.initialize(w)
	w.totals.kanto_founders_installed=true
	w.totals.bird_family_installed=true
	w.totals.rodent_family_installed=true
	return true
