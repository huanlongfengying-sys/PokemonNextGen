extends RefCounted
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const More=preload("res://runtime/ecology/ecology_habitats049.gd")
const Regional=preload("res://runtime/ecology/ecology_kanto_biomes.gd")
## Staged elevation/moisture -> stock-bearing plants -> consumers, following
## the retained RimWorld GenStep_ElevationFertility/Plants/Animals architecture.
## A compatibility watershed/core remains until multiple water owners exist.
static func available(w,p:Vector2i)->bool:
 return p.x>=3 and p.y>=3 and p.x<w.map_width-3 and p.y<w.map_height-3 and not w.water_cells.has(w.key(p)) and w.resource_at(p)=="" and not w.Caves.near_portal(w,p,2) and not w.Entities.Heightfield.reserved_public(w,p)
static func cover(w,id:String,kind:String,at:Vector2i,tree:String)->void:
 w.add_resource(id,kind,at,12);w.resources[id].source=tree;w.resources[id].interactions=0;w.resources[id].last_interaction=-1
## One site score for every producer. Density follows broad correlated
## patches, local substrate and water, not independent per-sector dice.
static func habitat_score(w,p:Vector2i,kind:String,n:FastNoiseLite,spec:Dictionary,roots:Array=[])->float:
 var h:float=w.Entities.Heightfield.height(w,p)
 var canopy:=n.get_noise_2d(p.x,p.y)
 var moisture:=float(spec.moisture)+0.24*n.get_noise_2d(p.x+173,p.y-89)-h/240.0
 var nearest:=9999.0
 for id in roots:nearest=minf(nearest,p.distance_to(w.pos(w.resources[id].cell)))
 var edge:=0
 for d:Vector2i in w.DIRS:
  if w.water_cells.has(w.key(p+d)):edge+=1
 match kind:
  "tree":return canopy*1.7+moisture-h/70.0
  "shrub":return canopy*0.6+moisture-absf(nearest-4.0)/12.0
  "grass":return -canopy*0.9+moisture+minf(nearest,12.0)/24.0
  "flower":return -canopy*0.65+moisture+minf(nearest,12.0)/30.0
  "rock":return h/25.0+absf(canopy)*0.4-moisture*0.4
  "water":return -h/12.0+moisture+edge*0.15
  "burrow":return -h/40.0+canopy*0.4-absf(moisture-0.45)
 return canopy+moisture
## Unified geographic pass for virgin regions. The water mask and height
## grid sample identical world coordinates at every shared border.
## The only material owners are the existing native resources and basins.
static func install_geography_terrain(w,spec:Dictionary,n:FastNoiseLite,rng:RandomNumberGenerator,build_navigation:bool=true)->bool:
 var region:String=spec.id
 var size:=Vector2i(w.map_width,w.map_height)
 var height:PackedByteArray=w.Entities.Heightfield.base_grid(w)
 var sea:=0
 var cached:Dictionary=w.get_meta("surface_height_cache",{})
 if cached.has("sea_cells"):
  for i:int in cached.sea_cells:
   var p:=Vector2i(i%size.x,i/size.x);w.water_cells[w.key(p)]=w.xy(p);sea+=1
 else:
  var f:=Atlas.fields()
  for y in range(size.y):
   for x in range(size.x):
    var p:=Vector2i(x,y)
    if Atlas.continent(Atlas.world_point(region,p,size),f)<Atlas.SEA_LEVEL:
     w.water_cells[w.key(p)]=w.xy(p);sea+=1
 if spec.get(Atlas.PlanGeo.VERSION,false):
  for i:int in cached.get("river_cells",[]):
   var p:=Vector2i(i%size.x,int(i/size.x));w.water_cells[w.key(p)]=w.xy(p)
 # Inland rainfall makes depressions; desert/snow get sparse water, not
 # a copy of the temperate pond. Don't overwrite the continuous shoreline.
 if sea<size.x*size.y*0.94:
  for sy in range(ceili(float(size.y)/48.0)):
   for sx in range(ceili(float(size.x)/64.0)):
    if rng.randi_range(0,99)>=int(spec.ponds):continue
    var center:=Vector2i(-1,-1);var best:float=-INF
    for attempt in range(40):
     var p:=Vector2i(sx*64+rng.randi_range(10,53),sy*48+rng.randi_range(9,38))
     if not available(w,p):continue
     var h:int=height[p.y*size.x+p.x]
     if h>=32:continue
     var score:float=-h+8.0*n.get_noise_2d(p.x,p.y)
     if score>best:best=score;center=p
    if center.x<0:continue
    var rx:=maxf(3.0,rng.randf_range(6.0,12.0)*float(spec.water_size))
    var ry:=maxf(2.0,rng.randf_range(4.0,8.0)*float(spec.water_size))
    for y in range(-ceili(ry),ceili(ry)+1):
     for x in range(-ceili(rx),ceili(rx)+1):
      var p:=center+Vector2i(x,y)
      if not available(w,p) or pow(x/rx,2)+pow(y/ry,2)>1.0+0.18*n.get_noise_2d(p.x,p.y):continue
      if height[p.y*size.x+p.x]>height[center.y*size.x+center.x]+8:continue
      w.water_cells[w.key(p)]=w.xy(p)
 if w.water_cells.is_empty():
  # A small natural oasis/depression is the scarce freshwater source.
  var center:=Vector2i(8,8);var best:=255
  for y in range(8,size.y-8):
   for x in range(8,size.x-8):
    if int(height[y*size.x+x])<best:best=int(height[y*size.x+x]);center=Vector2i(x,y)
  for y in range(-2,3):
   for x in range(-3,4):
    if x*x+y*y<=10:
     var p:=center+Vector2i(x,y);w.water_cells[w.key(p)]=w.xy(p)
 var anchor:Array=w.water_cells.values()[0]
 w.resources["water:pond"]={"id":"water:pond","kind":"water","cell":anchor.duplicate(),"stock":w.water_cells.size()*10,"capacity":w.water_cells.size()*10,"pollinated":0,"occupants":[]}
 w.Entities.make(w,w.resources["water:pond"],true)
 w.totals.environment039=true
 w.totals.leaf_litter_growth=0;w.totals.leaf_litter_decay=0
 # At this stage the only resource is water, which is not a primary
 # collision cell. Read-only terrain captures need no navigation grid.
 if build_navigation:w._rebuild_geometry()
 if sea==0 and not spec.get(Atlas.PlanGeo.VERSION,false):preload("res://runtime/ecology/ecology_water_channels.gd").install(w)
 if not w.water_cells.has(w.key(w.pos(w.resources["water:pond"].cell))):w.resources["water:pond"].cell=w.water_cells.values()[0].duplicate()
 if not w.Entities.Basins.install(w,spec,build_navigation):return false
 return true
static func install_geography(w,spec:Dictionary)->bool:
 var size:=Vector2i(w.map_width,w.map_height)
 var n:=Atlas.noise(int(spec.seed)+53,0.032)
 var rng:=RandomNumberGenerator.new();rng.seed=int(spec.seed)+1129
 if not install_geography_terrain(w,spec,n,rng):return false
 # Mountain faces use actual relief; flat plains and ocean need no cave.
 w.Caves.widen_mountain(w)
 if spec.get(Atlas.PlanGeo.VERSION,false):
  w.totals[Regional.VERSION]=true
  preload("res://runtime/ecology/ecology_kanto_transport.gd").install(w)
  preload("res://runtime/ecology/ecology_kanto_parcels.gd").install(w)
  preload("res://runtime/ecology/ecology_kanto_urban.gd").install(w)
 var kinds:=["tree","grass","shrub","flower","rock"]
 for sy in range(ceili(float(size.y)/48.0)):
  for sx in range(ceili(float(size.x)/64.0)):
   var origin:=Vector2i(sx*64,sy*48)
   var sector:=sy*ceili(float(size.x)/64.0)+sx
   var density:=clampf(1.0+n.get_noise_2d(origin.x+32,origin.y+24)*0.9,0.45,1.6)
   var roots:Array=[]
   for kind in kinds:
    var base:int=int(spec.trees)/3 if kind=="shrub" else int(spec.get("trees" if kind=="tree" else "flowers" if kind=="flower" else "rocks" if kind=="rock" else "grass",0))
    var limit:=roundi(float(base)*(density if kind in ["tree","shrub"] else 1.0))
    if limit<=0:continue
    var sites:Array=[]
    for attempt in range(limit*6):
     var p:=origin+Vector2i(rng.randi_range(3,60),rng.randi_range(3,44))
     if not available(w,p) or (kind!="rock" and w.Entities.Heightfield.rocky(w,p)):continue
     sites.append({"q":p,"score":habitat_score(w,p,kind,n,spec,roots)+rng.randf()*0.15})
    sites.sort_custom(func(a,b):return a.score>b.score)
    var placed:=0
    for site in sites:
     if placed>=limit:break
     var p:Vector2i=site.q
     if not available(w,p):continue
     if kind=="tree":
      var spacing:=2 if spec.biome in ["rainforest","taiga"] else 4
      if roots.any(func(id):return w.distance(w.pos(w.resources[id].cell),p)<spacing):continue
     var id:="%s:geo_%d_%d"%[kind,sector,placed]
     w.add_resource(id,kind,p,240 if kind=="tree" else 120 if kind=="rock" else 24 if kind=="flower" else 12)
     if kind=="tree":
      roots.append(id)
      if spec.biome=="taiga":w.resources[id].environment.variant=2
      elif spec.biome=="rainforest":w.resources[id].environment.variant=0
     elif kind in ["grass","shrub"]:
      w.resources[id].source="";w.resources[id].interactions=0;w.resources[id].last_interaction=-1
     placed+=1
   if spec.biome!="ocean" and w.caves_enabled and int(spec.grass)>8:
    var p:Vector2i=w.Caves.free_surface(w,origin+Vector2i(14,16))
    if p!=w.Caves.SURFACE_NONE and not w.Entities.Heightfield.rocky(w,p):
     var id:="burrow:%04d"%w.next_cave;w.caves[id]=w.Caves.make(id,"burrow",[w.xy(p)]);w.next_cave+=1
 w.totals.kanto_large_map=true
 w.totals.habitats049=true
 w._rebuild_geometry()
 w.Entities.More.install_water_producers(w,true)
 w.Entities.More.install_regional(w)
 w.Entities.Next.install(w);w.Entities.Next.install_shells(w);w.Entities.Next.install_basic(w)
 var seeds:Array=w.Birds.install_seed_resources(w)
 w.totals.seed_initial=seeds.size()*w.Birds.SEED_CAPACITY
 w.Habitat.install(w);w._rebuild_geometry()
 # Snow is a real initial precipitation stock on already-materialized
 # ground, not a separate full-world snow grid or perpetual white overlay.
 if spec.biome=="snow":
  for s in w.soil.values():
   s.snowpack=36;w.totals.soil_snow=int(w.totals.get("soil_snow",0))+36
 w.Entities.Berries.install(w)
 return w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells)
static func install(w,spec:Dictionary)->void:
 var n:=Atlas.noise(int(spec.seed)+53,0.032)
 var rng:=RandomNumberGenerator.new();rng.seed=int(spec.seed)+1129
 var columns:int=w.map_width/64
 var modern:bool=w.totals.get("natural_landforms_v2",false)
 # The protected outer three-tile band admits travel without water/solid traps.
 for sy in range(int(w.map_height/48)):
  for sx in range(columns):
   if sx==0 and sy==0:continue
   var origin:=Vector2i(sx*64,sy*48)
   var center:=origin+Vector2i(rng.randi_range(20,44),rng.randi_range(15,32))
   if rng.randi_range(0,99)>=int(spec.ponds):continue
   if modern:
    var best:float=-INF
    for attempt in range(32):
     var candidate:=origin+Vector2i(rng.randi_range(10,53),rng.randi_range(9,38))
     if not available(w,candidate):continue
     var score:=habitat_score(w,candidate,"water",n,spec)
     for d:Vector2i in w.DIRS:score-=float(w.Entities.Heightfield.height(w,candidate+d*5))/60.0
     if score>best:best=score;center=candidate
   var rx:=float(rng.randf_range(6.0,12.0))*float(spec.water_size)
   var ry:=float(rng.randf_range(4.0,8.0))*float(spec.water_size)
   for y in range(-ceili(ry),ceili(ry)+1):
    for x in range(-ceili(rx),ceili(rx)+1):
     var q:=center+Vector2i(x,y)
     if not available(w,q) or pow(x/rx,2)+pow(y/ry,2)>1.0+0.2*n.get_noise_2d(q.x,q.y):continue
     if modern and (w.Entities.Heightfield.rocky(w,q) or w.Entities.Heightfield.height(w,q)>w.Entities.Heightfield.height(w,center)+8):continue
     w.water_cells[w.key(q)]=w.xy(q)
 if spec.biome=="coast":
  # The ocean is a connected coastline reaching the world's southern edge.
  # Preserve a land corridor along the north, not an artificial lake rim.
  for x in range(w.map_width):
   var shore:=roundi(float(w.map_height)*0.48+17*n.get_noise_2d(x,40))
   for y in range(shore,w.map_height):
    var q:=Vector2i(x,y)
    if w.resource_at(q)=="" and not w.Caves.near_portal(w,q,2) and (not modern or not w.Entities.Heightfield.rocky(w,q)):w.water_cells[w.key(q)]=w.xy(q)
 if w.expanded_formal_kanto:
  var budget:int=w.Entities.More.count(w,"aquatic")+w.Entities.More.water_producer_sites(w,true).size()
  w.set_meta("water_producer_budget",mini(401,budget) if not w.has_meta("regional_climate") else budget)
  preload("res://runtime/ecology/ecology_water_channels.gd").install(w)
 var water:Dictionary=w.resources["water:pond"]
 water.environment.area=w.water_cells.size();water.capacity=w.Entities.capacity(water);water.stock=water.capacity
 if modern:
  w._rebuild_geometry()
  w.Caves.widen_mountain(w)
 for sy in range(int(w.map_height/48)):
  for sx in range(columns):
   if sx==0 and sy==0:continue
   var origin:=Vector2i(sx*64,sy*48);var sector:=sy*columns+sx
   var roots:Array=[]
   var density:float=clampf(1.0+n.get_noise_2d(origin.x+32,origin.y+24)*0.95,0.35,1.65) if modern else 0.7+0.6*rng.randf()
   var tree_limit:=clampi(roundi(float(spec.trees)*density),4,65)
   # Candidate lattice, shuffled by seeded RNG and ranked by local cluster noise.
   var sites:Array=[]
   for iy in range(6):
    for ix in range(9):
     var q:=origin+Vector2i(5+ix*6+rng.randi_range(-1,1),4+iy*7+rng.randi_range(-1,1))
     sites.append({"q":q,"score":habitat_score(w,q,"tree",n,spec)+rng.randf()*0.18 if modern else n.get_noise_2d(q.x,q.y)+rng.randf()*0.55})
   sites.sort_custom(func(a,b):return a.score>b.score if a.score!=b.score else a.q.y<b.q.y or (a.q.y==b.q.y and a.q.x<b.q.x))
   for site in sites:
    if roots.size()>=tree_limit:break
    var q:Vector2i=site.q
    if not available(w,q) or (modern and w.Entities.Heightfield.rocky(w,q)):continue
    var id:="tree:%04d"%(sector*100+roots.size())
    w.add_resource(id,"tree",q,240);roots.append(id)
   for kind in ["flower","grass","shrub","rock"]:
    var limit:int=int(spec.flowers) if kind=="flower" else int(spec.grass) if kind=="grass" else int(spec.trees)/2 if kind=="shrub" else int(spec.rocks)
    if modern:
     limit=clampi(roundi(float(limit)*(density if kind=="shrub" else 1.45-0.45*density if kind in ["flower","grass"] else 1.0)),1,99)
    if kind in ["grass","shrub"] and roots.is_empty():continue
    var placed:=0
    var candidates:Array=[]
    for attempt in range(limit*8):
     var candidate:=origin+Vector2i(rng.randi_range(3,60),rng.randi_range(3,44))
     if modern and not available(w,candidate):continue
     if modern and kind!="rock" and w.Entities.Heightfield.rocky(w,candidate):continue
     candidates.append({"q":candidate,"score":habitat_score(w,candidate,kind,n,spec,roots)+rng.randf()*0.18 if modern else -float(attempt)})
    candidates.sort_custom(func(a,b):return a.score>b.score if a.score!=b.score else a.q.y<b.q.y or (a.q.y==b.q.y and a.q.x<b.q.x))
    for site in candidates:
     if placed>=limit:break
     var q:Vector2i=site.q
     if not available(w,q):continue
     if kind=="rock" and w.DIRS.any(func(d):return not available(w,q+d)):continue
     if kind in ["grass","shrub"]:
      var tree:String=roots[0];var dist:=INF
      for id in roots:
       var d:=float(q.distance_squared_to(w.pos(w.resources[id].cell)))
       if d<dist:dist=d;tree=id
      # Existing vegetation ownership contract requires a real tree source.
      cover(w,kind+":kanto:%d:%02d"%[sector,placed],kind,q,tree)
     else:
      w.add_resource(kind+":%04d"%(sector*100+placed),kind,q,24 if kind=="flower" else 120)
     placed+=1
   if w.caves_enabled:
    var burrow_site:=origin+Vector2i(14,16)
    if modern:
     var best:float=-INF
     for attempt in range(12):
      var q:=origin+Vector2i(rng.randi_range(8,55),rng.randi_range(8,39))
      if w.Entities.Heightfield.rocky(w,q) or not available(w,q):continue
      var score:=habitat_score(w,q,"burrow",n,spec)
      if score>best:best=score;burrow_site=q
    var mouth:Vector2i=w.Caves.free_surface(w,burrow_site)
    if mouth!=w.Caves.SURFACE_NONE:
     var id:="burrow:%04d"%w.next_cave
     w.caves[id]=w.Caves.make(id,"burrow",[w.xy(mouth)]);w.next_cave+=1
 w.totals.kanto_large_map=true
 if not w.has_meta("regional_climate") and w.expanded_formal_kanto:
  if not w.Entities.Basins.upgrade_anchor(w):w.initialized=false
 elif not w.Entities.Basins.install(w,spec):w.initialized=false
 w.Entities.More.install_water_producers(w,true)
static func report(w)->Dictionary:
 var counts:Dictionary={};var stocks:Dictionary={};var growth:Dictionary={};var media:Dictionary={}
 for r in w.resources.values():
  var k:String=r.kind
  counts[k]=int(counts.get(k,0))+1;stocks[k]=int(stocks.get(k,0))+int(r.stock)
  var fruit:=ripe_fruit(r)
  if fruit>0:
   counts["fruit"]=int(counts.get("fruit",0))+1;stocks["fruit"]=int(stocks.get("fruit",0))+fruit
  if k=="water":
   var m:String=r.environment.get("water_medium","fresh");media[m]=int(media.get(m,0))+int(r.environment.area)
  if k in ["tree","flower","grass","seed","water","shrub"]:growth[k]=float(growth.get(k,0))+float(w.Entities.growth_rate(w,r))/(6.0 if k in ["tree","flower","grass","shrub"] else 1.0)
  if k in ["ore","rock"]:
   var n:int=w.Materials.source_stock(w,r,"stone")
   if n>0:counts["mineral"]=int(counts.get("mineral",0))+1;stocks["mineral"]=int(stocks.get("mineral",0))+n
 # Credit actual local wall contacts, not unbounded unopened geology.
 for c in w.caves.values():
  if c.kind!="mountain":continue
  var reserve:=0
  var frontier:Dictionary={}
  for k in c.tiles:
   reserve+=int(c.tiles[k].get("mineral",0))
   for d in w.Caves.DIRS:
    var q:Vector2i=w.Caves.point(k)+d
    if w.Caves.inside(c,q) and w.Caves.tile(c,q).is_empty():frontier[w.Caves.key(q)]=true
  stocks["mineral"]=int(stocks.get("mineral",0))+reserve+frontier.size()*w.Caves.ROCK_UNITS
  counts["mineral"]=int(counts.get("mineral",0))+1
 var area:int=w.map_width*w.map_height
 return {"counts":counts,"stocks":stocks,"growth_per_tick":growth,"water_cells":w.water_cells.size(),"water_media":media,"area":area,"animals":w.animals.size(),"resource_density":snappedf(float(w.resources.size())*1000/area,0.01)}
static func diet_kind(p:Dictionary)->String:
 var diet:String=p.get("diet","")
 if diet=="fruit":return "shrub"
 if diet=="root_light":return "tree"
 if not More.water_diet_for_profile(p).is_empty():return "aquatic"
 return diet
# RimWorld-style weighted ecosystem admission, adapted to actual native
# body/food profiles and finite renewable stocks. This is a soft birth
# gate, never a deletion, resource grant or forced migration.
static func daily_food(w,a:Dictionary)->float:
 var p:Dictionary=w.Profiles.get_profile(a)
 var diet:=actual_diet(w,a)
 var unit:float={"tree":3.0,"grass":3.0,"aquatic":4.0,"fruit":16.0,"mineral":w.SpecialFood.MINERAL_NUTRITION}.get(diet,8.0)
 return w.Profiles.Size.daily_food(a,p,unit) if float(p.get("hunger_rate",0))>0 else 0.0
static func actual_diet(w,a:Dictionary)->String:
 return "aquatic" if not w.Entities.More.water_diet(w,a).is_empty() else nutrition_kind(w.Profiles.get_profile(a))
const WATER_FOODS=["plant","algae","plankton","benthos"]
static func food_mask(types:Array)->int:
 var mask:=0
 for i in range(4):
  if WATER_FOODS[i] in types:mask|=1<<i
 return mask
static func water_diet_budget_ok(supply:Array,demands:Dictionary)->bool:
 # Hall's condition for four interchangeable finite food stocks. Every
 # subset of foods must cover consumers restricted to that subset.
 for subset in range(1,16):
  var available:=0.0;var required:=0.0
  for i in range(4):
   if subset&(1<<i):available+=float(supply[i])
  for mask in demands:
   if (int(mask)&subset)==int(mask):required+=float(demands[mask])
  if required>available+0.0001:return false
 return true
## Resource competition acts on reproductive success, not a population
## cap. Existing eggs represent future consumers, not current intake.
## Compare the adult-equivalent demand over the species' recruitment
## period with the finite compatible food reserve. No food is reserved
## or debited and existing animals are never exempt from competition.
static func water_reproductive_factor(w,child:String,at:Vector2i,clutch:float,days:float)->float:
 var candidate:Dictionary={"species_id":child,"size_value":0.5}
 var mask:=food_mask(More.water_diet(w,candidate))
 if mask==0:return 1.0
 var basin:String=w.Entities.Basins.id_at(w,at)
 if basin=="" or not w.Entities.liquid_at(w,at):return 0.0
 var budget:=water_local_budget(w,candidate,at,true,clutch)
 var ratio:=1.0
 for subset in range(1,16):
  if (subset&mask)!=mask:continue
  var available:=0.0;var required:=0.0
  for i in range(4):
   if subset&(1<<i):available+=float(budget.supply[i])
  for m in budget.demands:
   if (int(m)&subset)==int(m):required+=float(budget.demands[m])*maxf(1.0,days)
  if required>0.0:ratio=minf(ratio,available/required)
 return clampf(ratio*ratio,0.0,1.0)
# Carrying capacity always sees both canonical ownership registries.
# This is an occasional demographic admission query, not a live AI tick.
static func resident_records(w)->Array:
 var records:Array=w.animals.values()
 if "habitat_records" in w:records.append_array(w.habitat_records.values())
 if "detailed_records" in w:records.append_array(w.detailed_records.values())
 return records

static func water_local_budget(w,candidate:Dictionary,at:Vector2i,projected:bool=false,additions:float=1.0)->Dictionary:
 var basin:String=w.Entities.Basins.id_at(w,at)
 var supply:Array=[0.0,0.0,0.0,0.0];var demands:Dictionary={}
 var mask:=food_mask(w.Entities.More.water_diet(w,candidate))
 if basin=="" or not w.Entities.liquid_at(w,at) or not w.Entities.Basins.supports(w,candidate,at):return {"room":false,"basin":basin,"supply":supply,"demands":demands}
 for id in w.resource_kind_index.get("aquatic",[]):
  var r:Dictionary=w.resources[id];var q:Vector2i=w.pos(r.cell)
  if not w.Entities.liquid_at(w,q) or w.Entities.Basins.id_at(w,q)!=basin:continue
  var i:int=WATER_FOODS.find(w.Entities.More.water_food_kind(w,r))
  if i>=0:supply[i]+=float(r.stock)*More.water_food_value(WATER_FOODS[i])/4.0
 for a in resident_records(w):
  if not a.alive or w.Trainer.contained(a) or not w.Profiles.aquatic_resident(a) or w.Entities.Basins.id_at(w,w.pos(a.cell))!=basin:continue
  var m:=food_mask(w.Entities.More.water_diet(w,a))
  if m:
   var consumer:Dictionary={"species_id":a.species_id,"size_value":a.get("size_value",0.5)} if projected else a
   demands[m]=float(demands.get(m,0.0))+daily_food(w,consumer)
 if mask:demands[mask]=float(demands.get(mask,0.0))+daily_food(w,candidate)*additions
 return {"room":water_diet_budget_ok(supply,demands),"basin":basin,"supply":supply,"demands":demands}
static func nutrition_kind(p:Dictionary)->String:
 # Habitat proxies are not food. A fruit eater cannot consume shrub cover.
 return "fruit" if p.get("diet","")=="fruit" else diet_kind(p)
static func ripe_fruit(r:Dictionary)->int:
 if r.kind not in ["tree","shrub"]:return 0
 var e:Dictionary=r.get("environment",{})
 return maxi(0,int(e.get("products",{}).get("fruit",0))) if float(e.get("health",0))>0 else 0
static func founder_food_available(budget:Dictionary,diet:String)->float:
 var direct:float=budget.get(diet,0.0)
 return direct+float(budget.get("fruit",0.0))*10.0/8.0 if diet=="seed" else direct
static func reserve_founder_food(budget:Dictionary,diet:String,amount:float)->void:
 var direct:float=budget.get(diet,0.0)
 budget[diet]=maxf(0.0,direct-amount)
 if diet=="seed":budget["fruit"]=maxf(0.0,float(budget.get("fruit",0.0))-maxf(0.0,amount-direct)*8.0/10.0)
static func ecology_weight(w,a:Dictionary)->float:
 return 0.25 if a.get("is_egg",false) else 0.75+0.25*clampf(daily_food(w,a)/100.0,0.0,4.0)
static func water_group(w,a:Dictionary,legacy_fresh:bool)->String:
 if not w.Profiles.aquatic_resident(a):return "fresh"
 var media:Array=w.Profiles.get_profile(a).get("water_tolerance",["fresh","marine"])
 var fresh:bool="fresh" in media or legacy_fresh
 var marine:bool="marine" in media
 if fresh and marine:return "flexible"
 return "marine" if marine else "fresh"
static func daily_water(w,a:Dictionary)->float:
 var p:Dictionary=w.Profiles.get_profile(a)
 return float(p.get("thirst_rate",0.22))*288.0/12.0*w.Profiles.Size.demand(a,p)
static func water_budget_ok(supply:Dictionary,need:Dictionary)->bool:
 return supply.fresh>=need.fresh and supply.marine>=need.marine and supply.fresh+supply.marine>=need.fresh+need.marine+need.flexible
# Shared nutritional flow in units of food_satiation numerator. A
# grass/leaf/fruit surplus can be shared, but never counted twice.
const LAND_FOOD=["tree","grass","seed","flower","fruit"]
const LAND_VALUES=[3.0,2.0,8.0,8.0,10.0]
static func land_food_mask(w,a:Dictionary)->int:
 var diet:=actual_diet(w,a)
 var idx:=LAND_FOOD.find(diet)
 if idx<0:return 0
 var mask:=1<<idx
 # Normal grazers may use leaf or grass for reproduction. Lower-value
 # emergency grass for seed specialists is for survival, not more births.
 if diet=="tree" and w.Profiles.grass_nutrition(a)>0.0:mask|=2
 mask|=16 # fruit is edible by the ordinary land diets
 return mask
static func land_food_deficit(supply:Array,demand:Dictionary)->float:
 var deficit:=0.0
 for subset in range(1,32):
  var available:=0.0;var required:=0.0
  for j in range(5):
   if subset&(1<<j):available+=float(supply[j])
  for mask in demand:
   if (int(mask)&subset)==int(mask):required+=float(demand[mask])
  deficit=maxf(deficit,required-available)
 return deficit
static func land_daily_energy(w,a:Dictionary)->float:
 return w.Profiles.Size.daily_food(a,w.Profiles.get_profile(a),1.0) if float(w.Profiles.get_profile(a).get("hunger_rate",0))>0 else 0.0
static func fruit_meal_limit(w,a:Dictionary)->float:
 # A whole berry is consumed, even when most of its nutrition exceeds
 # the eater's remaining hunger. Do not value it as divisible biomass.
 return w.Profiles.Size.MEAL_HUNGER*w.Profiles.Size.food_demand(a,w.Profiles.get_profile(a))/w.Profiles.Size.FOOD_UNIT_FACTOR
static func fruit_energy(w,units:Dictionary,meal_limit:float)->float:
 var berries:Dictionary=w.Entities.Berries.rows()
 var total:=0.0
 for bid in units:
  var value:=10.0 if bid=="" else float(berries[bid].nutrition)
  total+=float(units[bid])*minf(value,meal_limit)
 return total
# Fruit-only consumers cannot live on leaf/grass/nectar. Reserve their
# actual food units first, at each individual meal cap. Applying the
# smallest insect's meal cap to every fruit eaten by a large animal
# discarded real calories even when the insect ate leaves instead.
# Fractional units here represent the existing daily renewable budget.
static func allocate_land_food(w,sources:Dictionary,demand:Dictionary,fruit_only:Array,other_cap:float)->Dictionary:
 var units:Dictionary=sources.fruit_units.duplicate()
 var types:Array=units.keys()
 var berries:Dictionary=w.Entities.Berries.rows()
 var nutrition:Dictionary={}
 for id in types:nutrition[id]=10.0 if id=="" else float(berries[id].nutrition)
 types.sort_custom(func(x,y):return nutrition[x]>nutrition[y] if nutrition[x]!=nutrition[y] else str(x)<str(y))
 var consumers:Array=fruit_only.duplicate()
 consumers.sort_custom(func(x,y):return x.cap>y.cap if x.cap!=y.cap else x.energy>y.energy)
 var unmet:=0.0
 for row in consumers:
  var left:float=row.energy
  for id in types:
   if left<=0.000001:break
   var gain:float=minf(float(nutrition[id]),float(row.cap))
   if gain<=0.0:continue
   var used:float=minf(float(units[id]),left/gain)
   units[id]=float(units[id])-used;left-=used*gain
  unmet+=maxf(0.0,left)
 var other:Dictionary=demand.duplicate()
 other.erase(16)
 var supply:Array=sources.land.duplicate()
 supply[4]=fruit_energy(w,units,other_cap)
 # Missing mandatory fruit is an actual deficit; remaining fruit is
 # credited once only, at the conservative other-consumer meal cap.
 return {"deficit":unmet+land_food_deficit(supply,other),"supply":supply,"fruit_only_deficit":unmet}
# Match the real prey records to independent four-prey reserve slots.
# Predators with disjoint natural diets do not compete for the same
# individuals. All overlap is conserved, with no extra spawn or food.
static func prey_slot(choices:Dictionary,slots:Dictionary,slot:String,seen:Dictionary)->bool:
 var hunter:String=slot.get_slice("|",0)
 for uid in choices.get(hunter,[]):
  if seen.has(uid):continue
  seen[uid]=true
  var prior:String=slots.get(uid,"")
  if prior=="" or prey_slot(choices,slots,prior,seen):
   slots[uid]=slot;return true
 return false
static func predator_reserve(w,candidate:Dictionary,records:Array,local:bool,basin:String)->Dictionary:
 var prey_rows:Array=[];var competitors:Array=[]
 for a in records:
  if not a.alive or a.is_egg or w.Trainer.contained(a) or a.get("custody","wild")!="wild":continue
  if local and (not w.Profiles.aquatic_resident(a) or w.Entities.Basins.id_at(w,w.pos(a.cell))!=basin):continue
  prey_rows.append(a)
  if actual_diet(w,a)=="" and w.Profiles.get_profile(a).get("meat_diet","")=="carnivore" and w.Profiles.aquatic_resident(candidate)==w.Profiles.aquatic_resident(a):competitors.append(a)
 var choices:Dictionary={"candidate":[]}
 for a in prey_rows:
  if w.Profiles.prey_for(candidate,a):choices.candidate.append(a.uid)
 for h in competitors:
  var ids:Array=[]
  for a in prey_rows:
   if w.Profiles.prey_for(h,a):ids.append(a.uid)
  if not ids.is_empty():choices[h.uid]=ids
 # Include the entire connected food niche, including competitors
 # sharing an alternative prey indirectly. Unrelated niches stay independent.
 var linked:Dictionary={"candidate":choices.candidate}
 var reachable:Dictionary={}
 for uid in choices.candidate:reachable[uid]=true
 var changed:=true
 while changed:
  changed=false
  for id in choices:
   if linked.has(id):continue
   if choices[id].any(func(uid):return reachable.has(uid)):
    linked[id]=choices[id]
    for uid in choices[id]:reachable[uid]=true
    changed=true
 choices=linked
 var order:Array=choices.keys()
 order.sort_custom(func(x,y):return choices[x].size()<choices[y].size() if choices[x].size()!=choices[y].size() else str(x)<str(y))
 var slots:Dictionary={};var filled:=0
 for id in order:
  for n in range(4):
   if prey_slot(choices,slots,str(id)+"|"+str(n),{}):filled+=1
 return {"room":choices.candidate.size()>=8 and filled==choices.size()*4,"prey":choices.candidate.size(),"hunters":choices.size(),"assigned":filled,"required":choices.size()*4}
const RESERVE_DAYS:=14.0
static func begin_capacity_scope(w)->void:
 w.set_meta("capacity_scope",true);w.remove_meta("capacity_sources")
static func invalidate_capacity_sources(w)->void:
 w.remove_meta("capacity_sources")
static func end_capacity_scope(w)->void:
 w.remove_meta("capacity_sources");w.remove_meta("capacity_scope")
static func capacity_sources(w)->Dictionary:
 if w.get_meta("capacity_scope",false) and w.has_meta("capacity_sources"):return w.get_meta("capacity_sources")
 var out:Dictionary={"stock":0.0,"full":0.0,"food":{},"reserve":{},"water":{"fresh":0.0,"marine":0.0},"legacy_fresh":false,"real":false,"land":[0.0,0.0,0.0,0.0,0.0],"fruit_units":{},"fruit_stock":0.0,"fruit_reserve":0.0,"seed_supply":0.0,"seed_reserve":0.0,"mineral":0.0}
 var horizon:=RESERVE_DAYS
 var berry_cache:Dictionary={}
 for r in w.resources.values():
  var kind:String=r.kind
  var stock:float=r.stock
  var renewal:float=0.0
  if kind in ["tree","flower","seed","grass","shrub","aquatic","water"]:
   out.stock+=stock;out.full+=float(r.capacity)
   renewal=float(w.Entities.growth_rate(w,r))*24.0/(6.0 if kind in ["tree","flower","grass","shrub"] else 1.0) if kind=="water" or not r.has("environment") or r.environment.has("age") else 0.0
   out.food[kind]=float(out.food.get(kind,0.0))+stock*0.20+renewal
   out.reserve[kind]=float(out.reserve.get(kind,0.0))+stock/horizon+renewal
  if kind=="seed":
   out.seed_supply+=stock*0.20;out.seed_reserve+=stock/horizon
  if kind=="water":
   var e:Dictionary=r.get("environment",{})
   var medium:String=e.get("water_medium","fresh")
   if out.water.has(medium):out.water[medium]+=stock*0.20+renewal
   if medium=="fresh" and e.get("legacy_aquatic_habitat",false):out.legacy_fresh=true
  if kind in ["ore","rock"]:out.mineral+=float(w.Materials.source_stock(w,r,"stone"))
  if r.has("cell"):
   out.real=true
   var j:=LAND_FOOD.find(kind)
   if j>=0 and j!=4:
    # The intake owner rejects unhealthy plants. Retained biomass on a
    # dead/dormant patch is not a food reserve for new offspring.
    var health:float=r.get("environment",{}).get("health",100.0)
    if health>0.0 and (kind!="grass" or health>=15.0):
     var funded:=renewal
     if kind in ["tree","grass","flower"] and r.has("environment"):
      var soil:Dictionary=w.soil.get(w.key(w.pos(r.cell)),{})
      funded=minf(funded,maxf(0.0,float(soil.get("fertility",0))*20.0-float(soil.get("growth_nutrient_debt",0)))/horizon)
     out.land[j]+=(stock/horizon+funded)*float(LAND_VALUES[j])
  if kind not in ["tree","shrub","berry"]:continue
  var bid:String=w.Entities.Berries.id_of(r)
  if not berry_cache.has(bid):
   var known:bool=w.Entities.Berries.known(bid)
   berry_cache[bid]={"known":known,"edible":not known or w.Entities.Berries.wild_food(bid),"row":w.Entities.Berries.rows()[bid] if known else {}}
  var info:Dictionary=berry_cache[bid]
  if not info.edible:continue
  var ripe:=ripe_fruit(r)
  if kind=="berry" and info.known:ripe=int(stock)
  var fruit_growth:=0.0
  if r.has("cell") and kind in ["tree","shrub"]:
   var e:Dictionary=r.get("environment",{});var soil:Dictionary=w.soil.get(w.key(w.pos(r.cell)),{})
   if e.get("health",0)>=45 and soil.get("fertility",0)>=10 and soil.get("moisture",0)>=30:
    if info.known and w.Entities.Berries.is_plant(r):
     var berry:Dictionary=info.row
     var mass_cost:=maxf(1.0/3.0,float(berry.get("fruit_mass_g",0.0))/1000.0)
     # A seedling needs four stages, but a fully harvested ordinary
     # plant really returns to stage two. Account for the remaining
     # first cycle and later regrowth over the same reserve horizon.
     # Actual ripeness, soil funding and moisture remain hard limits.
     var stage_hours:float=berry.stage_hours
     var first:float=maxf(0.0,4.0*stage_hours-float(e.get("berry_progress",0)))
     if ripe>0:first=2.0*stage_hours
     var future:float=horizon*24.0
     var cycles:=0.0
     if future>=first:
      cycles=1.0+floor(maxf(0.0,future-first)/maxf(1.0,2.0*stage_hours))
     fruit_growth=minf(float(berry.yield_min)*cycles/horizon,maxf(0.0,float(soil.fertility)-10.0)/(horizon*mass_cost))
    elif int(e.get("age",0))>=10080 and (kind=="shrub" or int(e.get("variant",-1))==0):
     fruit_growth=minf(maxf(1.0,float(e.get("size",1.0))*2.0)/3.0,float(soil.fertility)/horizon)
  out.fruit_stock+=float(ripe)*0.20;out.fruit_reserve+=float(ripe)/horizon+fruit_growth
  if r.has("cell"):
   var key:String=bid if info.known else ""
   out.fruit_units[key]=float(out.fruit_units.get(key,0.0))+float(ripe)/horizon+fruit_growth
 if w.get_meta("capacity_scope",false):w.set_meta("capacity_sources",out)
 return out
static func capacity_report(w,species:String,at:Vector2i=Vector2i(-1,-1))->Dictionary:
 var id:String=w.get_meta("region_id",Atlas.ANCHOR)
 var spec:Dictionary=w.get_meta("regional_climate",{})
 if spec.is_empty() and id!=Atlas.ANCHOR:spec=Atlas.tile(id)
 var candidate:Dictionary={"species_id":species,"size_value":0.5}
 var p:Dictionary=w.Profiles.get_profile(candidate)
 var diet:=actual_diet(w,candidate)
 var local:bool=at.x>=0 and w.Profiles.aquatic_resident(candidate)
 var basin:String=w.Entities.Basins.id_at(w,at) if local else ""
 var nominal:float=400.0 if id==Atlas.ANCHOR else minf(400.0,maxf(96.0,float(spec.get("population",48))*3.0))
 var horizon:=RESERVE_DAYS
 var sources:=capacity_sources(w)
 var stock:float=sources.stock;var full:float=sources.full
 var food:float=sources.food.get(diet,0.0);var reserve_food:float=sources.reserve.get(diet,0.0)
 var water_supply:Dictionary=sources.water.duplicate();var legacy_fresh:bool=sources.legacy_fresh
 var seed_supply:float=sources.seed_supply;var fruit_supply:float=sources.fruit_stock
 var seed_reserve:float=sources.seed_reserve;var fruit_reserve:float=sources.fruit_reserve
 var real_resources:bool=sources.real
 var land_mask:=land_food_mask(w,candidate)
 var land_supply:Array=sources.land.duplicate() if land_mask>0 else [0.0,0.0,0.0,0.0,0.0]
 var land_demand:Dictionary={}
 var fruit_unit_cap:float=INF
 var fruit_only:Array=[]
 var records:=resident_records(w)
 var specialist_stock:float=sources.mineral if diet=="mineral" else 0.0
 var capacity:=nominal*clampf(sqrt(stock/maxf(1.0,full)),0.0,1.0)
 var load:=0.0;var demand:=daily_food(w,candidate)
 var water_needs:Dictionary={"fresh":0.0,"marine":0.0,"flexible":0.0}
 water_needs[water_group(w,candidate,legacy_fresh)]+=daily_water(w,candidate)
 var prey:=0;var hunters:=1
 var seed_demand:=0.0;var fruit_demand:=0.0
 var pred:bool=diet=="" and p.get("meat_diet","")=="carnivore"
 for a in records:
  if not a.alive:
   if diet=="mineral" and a.get("body_remains",{}).get("kind","") in ["metal","stone"]:specialist_stock+=float(w.Meat.material_stock(a))
   continue
  if w.Trainer.contained(a):continue
  if land_mask>0:
   var m:=land_food_mask(w,a)
   if m>0:
    var daily:=land_daily_energy(w,a)
    land_demand[m]=float(land_demand.get(m,0.0))+daily
    if daily>0.0:
     if m==16:fruit_only.append({"energy":daily,"cap":fruit_meal_limit(w,a)})
     else:fruit_unit_cap=minf(fruit_unit_cap,fruit_meal_limit(w,a))
  if diet=="life_energy" and not a.is_egg and w.Profiles.get_profile(a).get("diet","")!="life_energy" and a.get("activity","")=="sleep":specialist_stock+=maxf(0.0,float(a.get("energy",0))-20.0)
  var profile:Dictionary=w.Profiles.get_profile(a)
  if a.get("custody","wild")=="wild":load+=ecology_weight(w,a)
  var actor_diet:=actual_diet(w,a)
  if actor_diet==diet:demand+=daily_food(w,a)
  if diet in ["seed","fruit"]:
   if actor_diet=="seed":seed_demand+=daily_food(w,a)
   elif actor_diet=="fruit":fruit_demand+=daily_food(w,a)
  water_needs[water_group(w,a,legacy_fresh)]+=daily_water(w,a)
  if pred and (not local or (w.Profiles.aquatic_resident(a) and w.Entities.Basins.id_at(w,w.pos(a.cell))==basin)):
   if not a.is_egg and w.Profiles.prey_for(candidate,a):prey+=1
   if actor_diet=="" and profile.get("meat_diet","")=="carnivore" and w.Profiles.aquatic_resident(candidate)==w.Profiles.aquatic_resident(a):hunters+=1
 # Seed and fruit specialists share the same finite ripe fruit. Reserve
 # the other diet's unmet intake before crediting it to this candidate.
 if diet=="seed":
  food=seed_supply+maxf(0.0,fruit_supply-fruit_demand)*10.0/8.0
  reserve_food=seed_reserve+maxf(0.0,fruit_reserve-fruit_demand)*10.0/8.0
 elif diet=="fruit":
  food=maxf(0.0,fruit_supply-maxf(0.0,seed_demand-seed_supply)*8.0/10.0)
  reserve_food=maxf(0.0,fruit_reserve-maxf(0.0,seed_demand-seed_reserve)*8.0/10.0)
 var supported_food:bool=diet in ["tree","flower","seed","grass","shrub","aquatic","fruit"]
 var shared_ok:=true;var before_deficit:=0.0;var after_deficit:=0.0
 if land_mask>0 and real_resources:
  # Conservative common valuation for competing residents, fixed for
  # the before/after comparison. A large candidate cannot magically
  # increase the existing region's nutritional supply.
  var before:=allocate_land_food(w,sources,land_demand,fruit_only,fruit_unit_cap)
  before_deficit=before.deficit
  var candidate_energy:=land_daily_energy(w,candidate)
  land_demand[land_mask]=float(land_demand.get(land_mask,0.0))+candidate_energy
  if land_mask==16:fruit_only.append({"energy":candidate_energy,"cap":fruit_meal_limit(w,candidate)})
  else:fruit_unit_cap=minf(fruit_unit_cap,fruit_meal_limit(w,candidate))
  var after:=allocate_land_food(w,sources,land_demand,fruit_only,fruit_unit_cap)
  after_deficit=after.deficit;land_supply=after.supply
  # Only reject an additional consumer when its admission worsens the
  # existing shortage. An unrelated deficient niche is not a global cap.
  shared_ok=after_deficit<=before_deficit+0.0001
 if real_resources and diet=="mineral":
  for c in w.caves.values():
   for tile in c.tiles.values():specialist_stock+=float(tile.get("mineral",0))
 if real_resources and diet in ["gas","waste"]:
  for soil in w.soil.values():specialist_stock+=float(soil.get("waste_units",0))/1000.0
 if real_resources and diet in ["charge","gas"]:
  for node in w.ambient_energy:
   if diet=="charge" and "|" not in str(node) or diet=="gas" and str(node).begins_with("air|"):
    specialist_stock+=float(w.AmbientTransport.node_amount(w,node,"charge" if diet=="charge" else "solute"))/8.0
 var specialist_ok:=true
 if real_resources and diet in ["mineral","charge","gas","waste","life_energy"]:
  specialist_ok=specialist_stock/horizon>=demand
 var water_ok:=water_budget_ok(water_supply,water_needs)
 var room:bool=not p.is_empty() and water_ok and (not real_resources or stock>0.0)
 var local_budget:Dictionary=water_local_budget(w,candidate,at) if local else {}
 if local:room=room and local_budget.room
 if supported_food and not local:room=room and (shared_ok if real_resources and land_mask>0 else (reserve_food if real_resources else food)>=demand)
 room=room and specialist_ok
 var predator_budget:Dictionary={}
 if pred:
  if real_resources:
   predator_budget=predator_reserve(w,candidate,records,local,basin)
   prey=int(predator_budget.prey);hunters=int(predator_budget.hunters)
   room=room and predator_budget.room
  else:room=room and prey>=8 and hunters*4<=prey
 return {"predator_budget":predator_budget,"room":room,"load":load,"capacity":capacity,"food":food,"food_need":demand,"water":water_supply.fresh+water_supply.marine,"water_need":water_needs.fresh+water_needs.marine+water_needs.flexible,"water_supply":water_supply,"water_needs":water_needs,"water_ok":water_ok,"prey":prey,"hunters":hunters,"local_water_food":local_budget,"sustainable_food":reserve_food,"reserve_days":horizon,"resource_admission":real_resources,"shared_food_ok":shared_ok,"shared_food_deficit_before":before_deficit,"shared_food_deficit_after":after_deficit,"land_supply":land_supply,"specialist_ok":specialist_ok,"specialist_stock":specialist_stock}
static func suitable(p:Dictionary,spec:Dictionary,stats:Dictionary)->float:
 var diet:=nutrition_kind(p);var aquatic:bool=p.body=="aquatic"
 # Only use existing profile physiology and habitat, never infer from type.
 if aquatic:
  var wet:=0
  for medium in p.get("water_tolerance",["fresh","marine"]):wet+=int(stats.water_media.get(medium,0))
  if wet<350:return 0.0
 if diet in ["charge","gas","life_energy"]:return 0.0 # regional source budget not yet established
 if diet!="" and founder_food_available(stats.stocks,diet)<float(p.meal)*8.0:return 0.0
 if p.get("meat_diet","")=="carnivore" and diet=="":return 0.15
 if diet=="":return 0.0
 var score:=0.5+float(stats.counts.get(diet,0))/maxf(1.0,float(stats.area)/1000.0)/20.0
 if aquatic:score*=1.5 if spec.biome in ["wetland","ocean","coast"] else 0.6
 if p.get("shelter","")=="tree":score*=1.5 if spec.biome in ["forest","rainforest","taiga"] else 0.7
 if p.get("shelter","")=="cave":score*=1.5 if spec.biome=="highland" else 0.75
 if diet=="grass":score*=1.5 if spec.biome in ["grassland","savanna"] else 1.0
 return score
# Build one finite per-basin food ledger during initial admission. No
# per-frame owner, no saved duplicate inventory. The same food masks as
# native reproduction prevent generalists from double-counting prey stocks.
static func founder_water_sources(w)->Dictionary:
 var out:Dictionary={}
 for rid in w.resource_kind_index.get("aquatic",[]):
  var r:Dictionary=w.resources[rid];var q:Vector2i=w.pos(r.cell)
  var basin:String=w.Entities.Basins.id_at(w,q)
  var kind:=More.water_food_kind(w,r);var idx:=WATER_FOODS.find(kind)
  if basin=="" or idx<0 or not w.Entities.liquid_at(w,q):continue
  if not out.has(basin):out[basin]={"supply":[0.0,0.0,0.0,0.0],"demand":{},"sites":[[],[],[],[]],"primary":[0.0,0.0]}
  var row:Dictionary=out[basin]
  row.supply[idx]+=float(r.stock)/RESERVE_DAYS*More.water_food_value(kind)/4.0
  row.sites[idx].append(r.cell)
  if idx<2:
   if w.Entities.Basins.medium(w,q)=="marine":row.primary[idx]+=8.0
   else:
    for d in w.DIRS:
     var bank:Vector2i=q+d
     if w.walkable(bank):
      var soil:Dictionary=w.soil.get(w.key(bank),w.Entities.soil_default(w,bank))
      row.primary[idx]+=minf(8.0,float(soil.get("fertility",0))/RESERVE_DAYS);break
 for basin in out:
  var row:Dictionary=out[basin]
  var r:Dictionary=w.resources[basin]
  var renewable:float=row.primary[0]+row.primary[1]
  if r.environment.get("water_medium","")=="marine":renewable=minf(renewable,float(More.marine_daily_input(int(r.environment.area))))
  # Half of primary production remains uncommitted; secondary niches
  # receive at most half of the committed primary biomass at 2:1 loss.
  var secondary:float=renewable*0.25 if not row.sites[2].is_empty() or not row.sites[3].is_empty() else 0.0
  if renewable>0.0:
   for i in range(2):row.supply[i]+=(renewable*0.5-secondary)*row.primary[i]/maxf(1.0,float(row.primary[0]+row.primary[1]))
  var consumers:int=row.sites[2].size()+row.sites[3].size()
  if consumers>0:
   for i in range(2,4):row.supply[i]+=secondary*0.5*row.sites[i].size()/consumers*More.water_food_value(WATER_FOODS[i])/4.0
 return out
static func founders(w,spec:Dictionary)->bool:
 if not w.animals.is_empty() or w.totals.get("kanto_founders_installed",false):return false
 var plan:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_founder_plan.json"))
 var roots:Dictionary={}
 for row in plan.founders:
  if row.species in w.KantoTrialMap.RETIRED_SPECIES:continue
  if not roots.has(row.species):roots[row.species]=[]
  roots[row.species].append(row)
 var stats:=report(w);var rng:=RandomNumberGenerator.new();rng.seed=int(spec.seed)+3181
 var regional:bool=w.totals.get(Regional.VERSION,false)
 var water_sources:Dictionary=founder_water_sources(w) if regional else {}
 var land_sources:Dictionary=capacity_sources(w) if regional else {}
 var land_demand:Dictionary={}
 var land_supply:Array=land_sources.get("land",[]).duplicate()
 var fruit_cap:=INF
 var local:Dictionary=Regional.candidates(spec.id,spec.biome) if w.totals.get(Regional.VERSION,false) else {}
 var choices:Array=[];var predators:Array=[]
 for id in roots:
  if w.totals.get(Regional.VERSION,false) and not Regional.natural_families().has(id):continue
  var p:Dictionary=w.Profiles.FAMILY[id]
  var score:=suitable(p,spec,stats)*Regional.preference(id,local)
  if regional:
   # Native physiology, not the old fixed meal*8 stock threshold.
   var diet:=nutrition_kind(p)
   var probe:Dictionary={"species_id":id,"size_value":0.5}
   if diet=="aquatic" and not water_sources.is_empty():
    score=Regional.preference(id,local)
   elif land_food_mask(w,probe)>0 and not land_supply.is_empty():
    score=Regional.preference(id,local)*(0.5+float(stats.counts.get(diet,0))/maxf(1.0,float(stats.area))/0.02)
   if score>0 and p.body=="aquatic" and not p.get("water_tolerance",["fresh","marine"]).any(func(m):return int(stats.water_media.get(m,0))>0):score=0
  if score<=0:continue
  var row:Dictionary={"species":id,"score":score*(0.4+rng.randf()*1.6),"profile":p}
  if p.get("meat_diet","")=="carnivore" and diet_kind(p)=="":predators.append(row)
  else:choices.append(row)
 choices.sort_custom(func(a,b):return (a.profile.body=="aquatic") if a.profile.body!=b.profile.body and (a.profile.body=="aquatic" or b.profile.body=="aquatic") else a.score>b.score)
 predators.sort_custom(func(a,b):return a.score>b.score)
 var budget:int=spec.population
 var weighted:bool=not Atlas.legacy_id(str(w.get_meta("region_id",Atlas.ANCHOR)))
 var founder_load:=0.0
 var founder_limit:=float(budget)*0.90
 var producers_limit:=floori(float(budget)*0.82)
 var aquatic_limit:=mini(producers_limit,roundi(float(budget)*clampf(float(stats.water_cells)/float(stats.area)*1.1,0.0,1.0 if spec.get("geography",false) else 0.48)))
 var admitted_aquatic:=0
 var food_budget:Dictionary={}
 for kind in stats.stocks:food_budget[kind]=int(stats.stocks[kind])*0.08+int(stats.growth_per_tick.get(kind,0))*24
 # The old seed budget ignored all renewable offshore biomass, making
 # pure ocean a monoculture even with hundreds of productive patches.
 # Credit at most half of the actual daily nutrient-input bound, further
 # limited by the existing primary producers' hourly growth capacity.
 if spec.get("geography",false) and int(stats.water_media.get("marine",0))>0:
  var potential:=0
  var producers:=0
  for row in w.Entities.Basins.rows(w):
   if row.environment.get("water_medium")=="marine":potential+=More.marine_daily_input(int(row.environment.area))
  for rid in w.resource_kind_index.get("aquatic",[]):
   var r:Dictionary=w.resources[rid]
   if w.Entities.Basins.medium(w,w.pos(r.cell))=="marine" and More.water_food_kind(w,r) in ["plant","algae"]:producers+=1
  food_budget.aquatic=maxf(float(food_budget.get("aquatic",0)),float(mini(potential,producers*8))*0.5)
 var trees:Array=w.resource_kind_index.get("tree",[])
 var wet:Array=w.water_cells.values()
 var land:Array=w.banks.duplicate()
 var predators_count:=0
 for entry in choices+predators:
  if w.animals.size()>=budget:break
  if weighted and founder_load>=founder_limit:break
  var p:Dictionary=entry.profile;var diet:=nutrition_kind(p)
  if not w.PopulationLimit.room(w,entry.species):continue
  var pred:bool=p.get("meat_diet","")=="carnivore" and diet==""
  if not pred and w.animals.size()>=producers_limit:continue
  if p.body=="aquatic" and admitted_aquatic>=aquatic_limit:continue
  if pred:
   var prey_count:=0
   for a in w.animals.values():
    if w.Profiles.aquatic_resident(a)!=(p.body=="aquatic"):continue
    if w.Profiles.prey_for({"species_id":entry.species},a):prey_count+=1
   if prey_count<8 or predators_count*5>=w.animals.size():continue
  var count:=mini(2 if p.get("social_mode","")=="solitary" or pred else 4,(budget if pred else producers_limit)-w.animals.size())
  if w.has_meta("region_id"):count=mini(count,w.PopulationLimit.founder_slots(w,entry.species))
  if count<=0:continue
  if p.body=="aquatic":count=mini(count,aquatic_limit-admitted_aquatic)
  var daily:=maxi(1,ceili(daily_food(w,{"species_id":entry.species,"size_value":0.5})))*count
  var probe:Dictionary={"species_id":entry.species,"size_value":0.5}
  var lm:int=land_food_mask(w,probe) if regional else 0
  var wm:int=food_mask(More.water_diet_for_profile(p)) if regional else 0
  var next_land:Dictionary={}
  var next_cap:=fruit_cap
  if lm>0:
   next_cap=minf(fruit_cap,fruit_meal_limit(w,probe))
   land_supply[4]=fruit_energy(w,land_sources.fruit_units,next_cap)
   next_land=land_demand.duplicate()
   next_land[lm]=float(next_land.get(lm,0.0))+land_daily_energy(w,probe)*count
   if land_food_deficit(land_supply,next_land)>0.0001:continue
  elif wm==0 and not pred and daily>founder_food_available(food_budget,diet):continue
  var sites:Array=[]
  var selected_basin:=""
  if wm>0:
   var best_capacity:=-INF
   for basin in water_sources:
    var row:Dictionary=water_sources[basin]
    var candidates:Array=[]
    for i in range(4):
     if wm&(1<<i):candidates.append_array(row.sites[i])
    if candidates.is_empty() or not w.Entities.Basins.supports(w,probe,w.pos(candidates[0])):continue
    var demand:Dictionary=row.demand.duplicate()
    demand[wm]=float(demand.get(wm,0.0))+daily
    if not water_diet_budget_ok(row.supply,demand):continue
    var spare:=0.0
    for i in range(4):
     if wm&(1<<i):spare+=float(row.supply[i])
    spare-=float(row.demand.get(wm,0.0))
    if spare>best_capacity:best_capacity=spare;selected_basin=basin;sites=candidates
   if selected_basin=="":continue
  if p.body=="aquatic" and wm==0:
   if pred:
    for a in w.animals.values():
     if w.Profiles.aquatic_resident(a) and w.Profiles.prey_for({"species_id":entry.species},a):sites.append(a.cell)
   else:
    for id in w.resource_kind_index.get("aquatic",[]):
     var r:Dictionary=w.resources[id]
     if More.water_food_kind(w,r) in More.water_diet_for_profile(p):sites.append(r.cell)
   if sites.is_empty() and not pred:sites=wet
   sites=sites.filter(func(q):return w.Entities.Basins.supports(w,{"species_id":entry.species},w.pos(q)))
  elif wm==0 and pred:
   # Anchor land predators to actual compatible prey populations. A water
   # bank alone is not a viable hunting habitat. Existing saved founders
   # are never relocated or regenerated by this initial admission rule.
   for a in w.animals.values():
    if not w.Profiles.aquatic_resident(a) and w.Profiles.prey_for({"species_id":entry.species},a):sites.append(a.cell)
  elif diet in ["tree","flower","seed","grass","shrub"]:
   for id in w.resource_kind_index.get(diet,[]):sites.append(w.resources[id].cell)
  elif diet=="mineral":
   for c in w.caves.values():
    if c.kind=="mountain":
     for e in c.portals:sites.append(e.surface)
  if diet in ["seed","fruit"] and not pred:
   for kind in ["tree","shrub"]:
    for id in w.resource_kind_index.get(kind,[]):
     if ripe_fruit(w.resources[id])>0:sites.append(w.resources[id].cell)
  if pred and sites.is_empty():continue
  if sites.is_empty():sites=land
  if sites.is_empty():continue
  var origin:Vector2i=w.pos(sites[rng.randi_range(0,sites.size()-1)]) if not sites[0] is Vector2i else Vector2i(sites[rng.randi_range(0,sites.size()-1)])
  if spec.get("geography",false) and p.body=="aquatic" and not pred:
   # Select a food-rich basin neighborhood rather than cluster all
   # founders around a random edge. This is a once-per-generation query.
   var best:float=-INF
   for attempt in range(mini(32,sites.size())):
    var q:Vector2i=w.pos(sites[rng.randi_range(0,sites.size()-1)])
    var local_food:=0.0
    for rid in w.indexed_resource_ids("aquatic",q,14):
     var r:Dictionary=w.resources[rid]
     if w.Entities.Basins.id_at(w,w.pos(r.cell))==w.Entities.Basins.id_at(w,q) and More.water_food_kind(w,r) in More.water_diet_for_profile(p):local_food+=float(r.stock)
    var separation:=24.0
    for a in w.animals.values():
     if w.Profiles.aquatic_resident(a):separation=minf(separation,float(w.distance(q,w.pos(a.cell))))
    var score:=local_food*(0.35+0.65*separation/24.0)
    if score>best:best=score;origin=q
  var admitted:=0
  var pair_plan:Array=w.PopulationLimit.founder_rows(w,roots[entry.species])
  for i in range(count):
   if weighted and founder_load>=founder_limit:break
   if weighted and not pred and founder_load>=founder_limit*0.82:break
   var uid:=""
   # Solitary hunters start at different compatible prey sites, without
   # forcing contact or promising a kill. Physical collision remains native.
   var habitat_origin:Vector2i=w.pos(sites[rng.randi_range(0,sites.size()-1)]) if pred else origin
   for radius in range(3 if pred else 1,12):
    for j in range(radius*4):
     var q:=habitat_origin+Vector2i(rng.randi_range(-radius,radius),rng.randi_range(-radius,radius))
     if pred and (w.distance(habitat_origin,q)<3 or w.distance(habitat_origin,q)>12):continue
     if p.body=="aquatic":
      if not w.Entities.liquid_at(w,q) or not w.Entities.Basins.supports(w,probe,q) or (selected_basin!="" and w.Entities.Basins.id_at(w,q)!=selected_basin):continue
     elif not w.walkable(q) or w.Caves.near_portal(w,q,2):continue
     uid=w.spawn(entry.species,q,pair_plan[i].gender if i<pair_plan.size() else roots[entry.species][i].gender,false,[],not pred)
     if uid!="":break
    if uid!="":break
   if uid=="":break
   admitted+=1
   w.Reproduction.initialize_founder(w.animals[uid])
   w.Realtime.Items.initialize_wild_item(w,w.animals[uid])
   if weighted:founder_load+=ecology_weight(w,w.animals[uid])
   if w.Profiles.bird(w.animals[uid]) or w.Profiles.rodent(w.animals[uid]):w.Birds.remember_tackle(w,w.animals[uid])
  if p.body=="aquatic":admitted_aquatic+=admitted
  if pred:predators_count+=admitted
  elif wm>0 and selected_basin!="":
   var demand:Dictionary=water_sources[selected_basin].demand
   demand[wm]=float(demand.get(wm,0.0))+float(daily)*admitted/maxi(1,count)
  elif lm>0 and admitted>0:
   fruit_cap=next_cap
   land_demand[lm]=float(land_demand.get(lm,0.0))+land_daily_energy(w,probe)*admitted
  else:reserve_founder_food(food_budget,diet,float(daily)*admitted/maxi(1,count))
 if not w.totals.get("population_density_full",false):w.PopulationLimit.connect_households(w)
 w.HomeRanges.initialize(w)
 w.totals.kanto_founders_installed=true;w.totals.bird_family_installed=true;w.totals.rodent_family_installed=true
 # Complete native habitat initialization before this region can be saved.
 # Restore must not manufacture new cover or soil on every first return.
 w.Habitat.install_bird_cover(w);w._rebuild_geometry()
 return not w.animals.is_empty()
