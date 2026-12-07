extends RefCounted
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
## Staged elevation/moisture -> stock-bearing plants -> consumers, following
## the retained RimWorld GenStep_ElevationFertility/Plants/Animals architecture.
## A compatibility watershed/core remains until multiple water owners exist.
static func available(w,p:Vector2i)->bool:
 return p.x>=3 and p.y>=3 and p.x<w.map_width-3 and p.y<w.map_height-3 and not w.water_cells.has(w.key(p)) and w.resource_at(p)=="" and not w.Caves.near_portal(w,p,2)
static func cover(w,id:String,kind:String,at:Vector2i,tree:String)->void:
 w.add_resource(id,kind,at,12);w.resources[id].source=tree;w.resources[id].interactions=0;w.resources[id].last_interaction=-1
static func install(w,spec:Dictionary)->void:
 var n:=Atlas.noise(int(spec.seed)+53,0.032)
 var rng:=RandomNumberGenerator.new();rng.seed=int(spec.seed)+1129
 var columns:int=w.map_width/64
 # The protected outer three-tile band admits travel without water/solid traps.
 for sy in range(int(w.map_height/48)):
  for sx in range(columns):
   if sx==0 and sy==0:continue
   var origin:=Vector2i(sx*64,sy*48)
   var center:=origin+Vector2i(rng.randi_range(20,44),rng.randi_range(15,32))
   if rng.randi_range(0,99)>=int(spec.ponds):continue
   var rx:=float(rng.randf_range(6.0,12.0))*float(spec.water_size)
   var ry:=float(rng.randf_range(4.0,8.0))*float(spec.water_size)
   for y in range(-ceili(ry),ceili(ry)+1):
    for x in range(-ceili(rx),ceili(rx)+1):
     var q:=center+Vector2i(x,y)
     if not available(w,q) or pow(x/rx,2)+pow(y/ry,2)>1.0+0.2*n.get_noise_2d(q.x,q.y):continue
     w.water_cells[w.key(q)]=w.xy(q)
 if spec.biome=="coast":
  # The ocean is a connected coastline reaching the world's southern edge.
  # Preserve a land corridor along the north, not an artificial lake rim.
  for x in range(w.map_width):
   var shore:=roundi(float(w.map_height)*0.48+17*n.get_noise_2d(x,40))
   for y in range(shore,w.map_height):
    var q:=Vector2i(x,y)
    if w.resource_at(q)=="" and not w.Caves.near_portal(w,q,2):w.water_cells[w.key(q)]=w.xy(q)
 var water:Dictionary=w.resources["water:pond"]
 water.environment.area=w.water_cells.size();water.capacity=w.Entities.capacity(water);water.stock=water.capacity
 for sy in range(int(w.map_height/48)):
  for sx in range(columns):
   if sx==0 and sy==0:continue
   var origin:=Vector2i(sx*64,sy*48);var sector:=sy*columns+sx
   var roots:Array=[]
   var tree_limit:=clampi(roundi(float(spec.trees)*(0.7+0.6*rng.randf())),4,65)
   # Candidate lattice, shuffled by seeded RNG and ranked by local cluster noise.
   var sites:Array=[]
   for iy in range(6):
    for ix in range(9):
     var q:=origin+Vector2i(5+ix*6+rng.randi_range(-1,1),4+iy*7+rng.randi_range(-1,1))
     sites.append({"q":q,"score":n.get_noise_2d(q.x,q.y)+rng.randf()*0.55})
   sites.sort_custom(func(a,b):return a.score>b.score if a.score!=b.score else a.q.y<b.q.y or (a.q.y==b.q.y and a.q.x<b.q.x))
   for site in sites:
    if roots.size()>=tree_limit:break
    var q:Vector2i=site.q
    if not available(w,q):continue
    var id:="tree:%04d"%(sector*100+roots.size())
    w.add_resource(id,"tree",q,240);roots.append(id)
   for kind in ["flower","grass","shrub","rock"]:
    var limit:int=int(spec.flowers) if kind=="flower" else int(spec.grass) if kind=="grass" else int(spec.trees)/2 if kind=="shrub" else int(spec.rocks)
    if kind in ["grass","shrub"] and roots.is_empty():continue
    var placed:=0
    for attempt in range(limit*12):
     if placed>=limit:break
     var q:=origin+Vector2i(rng.randi_range(3,60),rng.randi_range(3,44))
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
    var mouth:Vector2i=w.Caves.free_surface(w,origin+Vector2i(14,16))
    if mouth!=w.Caves.SURFACE_NONE:
     var id:="burrow:%04d"%w.next_cave
     w.caves[id]=w.Caves.make(id,"burrow",[w.xy(mouth)]);w.next_cave+=1
 w.totals.kanto_large_map=true
 w.Entities.Basins.install(w,spec)
 w.Entities.More.install_water_producers(w,true)
static func report(w)->Dictionary:
 var counts:Dictionary={};var stocks:Dictionary={};var growth:Dictionary={};var media:Dictionary={}
 for r in w.resources.values():
  var k:String=r.kind
  counts[k]=int(counts.get(k,0))+1;stocks[k]=int(stocks.get(k,0))+int(r.stock)
  if k=="water":
   var m:String=r.environment.get("water_medium","fresh");media[m]=int(media.get(m,0))+int(r.environment.area)
  if k in ["tree","flower","grass","seed","water","shrub"]:growth[k]=int(growth.get(k,0))+w.Entities.growth_rate(w,r)
 var area:int=w.map_width*w.map_height
 return {"counts":counts,"stocks":stocks,"growth_per_tick":growth,"water_cells":w.water_cells.size(),"water_media":media,"area":area,"animals":w.animals.size(),"resource_density":snappedf(float(w.resources.size())*1000/area,0.01)}
static func diet_kind(p:Dictionary)->String:
 var diet:String=p.get("diet","")
 if diet=="fruit":return "shrub"
 if diet=="root_light":return "tree"
 if diet=="grass" and p.body=="aquatic":return "aquatic"
 return diet
# RimWorld-style weighted ecosystem admission, adapted to actual native
# body/food profiles and finite renewable stocks. This is a soft birth
# gate, never a deletion, resource grant or forced migration.
static func daily_food(w,a:Dictionary)->float:
 var p:Dictionary=w.Profiles.get_profile(a)
 return maxf(0.0,float(p.get("meal",0))*float(p.get("hunger_rate",0))*288.0/55.0*w.Profiles.Size.demand(a,p))
static func ecology_weight(w,a:Dictionary)->float:
 return 0.5+0.5*clampf(daily_food(w,a)/8.0,0.0,4.0)
static func capacity_report(w,species:String)->Dictionary:
 var id:String=w.get_meta("region_id",Atlas.ANCHOR)
 var spec:=Atlas.tile(id)
 var candidate:Dictionary={"species_id":species,"size_value":0.5}
 var p:Dictionary=w.Profiles.get_profile(candidate)
 var diet:=diet_kind(p)
 var nominal:float=400.0 if id==Atlas.ANCHOR else float(spec.get("population",48))
 var stock:=0.0;var full:=0.0;var food:=0.0;var water:=0.0
 for r in w.resources.values():
  if r.kind in ["tree","flower","seed","grass","shrub","aquatic","water"]:
   stock+=float(r.stock);full+=float(r.capacity)
  if r.kind==diet:food+=float(r.stock)*0.08+float(w.Entities.growth_rate(w,r))*24.0
  if r.kind=="water":water+=float(r.stock)*0.08+float(w.Entities.growth_rate(w,r))*24.0
 var capacity:=nominal*clampf(sqrt(stock/maxf(1.0,full)),0.0,1.0)
 var load:=0.0;var demand:=daily_food(w,candidate);var water_need:=float(p.get("thirst_rate",0.22))*288.0/12.0
 var prey:=0;var hunters:=1
 var pred:bool=diet=="" and p.get("meat_diet","")=="carnivore"
 for a in w.animals.values():
  if not a.alive or w.Trainer.contained(a):continue
  var profile:Dictionary=w.Profiles.get_profile(a)
  if a.get("custody","wild")=="wild":load+=ecology_weight(w,a)
  if diet_kind(profile)==diet:demand+=daily_food(w,a)
  water_need+=float(profile.get("thirst_rate",0.22))*288.0/12.0*w.Profiles.Size.demand(a,profile)
  if pred:
   if not a.is_egg and w.Profiles.prey_for(candidate,a):prey+=1
   if diet_kind(profile)=="" and profile.get("meat_diet","")=="carnivore" and w.Profiles.aquatic_resident(candidate)==w.Profiles.aquatic_resident(a):hunters+=1
 var supported_food:bool=diet in ["tree","flower","seed","grass","shrub","aquatic"]
 var room:bool=not p.is_empty() and load+ecology_weight(w,candidate)<=capacity and water>=water_need
 if supported_food:room=room and food>=demand
 if pred:room=room and prey>=8 and hunters*4<=prey
 return {"room":room,"load":load,"capacity":capacity,"food":food,"food_need":demand,"water":water,"water_need":water_need,"prey":prey,"hunters":hunters}
static func suitable(p:Dictionary,spec:Dictionary,stats:Dictionary)->float:
 var diet:=diet_kind(p);var aquatic:bool=p.body=="aquatic"
 # Only use existing profile physiology and habitat, never infer from type.
 if aquatic:
  var wet:=0
  for medium in p.get("water_tolerance",["fresh","marine"]):wet+=int(stats.water_media.get(medium,0))
  if wet<350:return 0.0
 if diet in ["charge","gas","life_energy"]:return 0.0 # regional source budget not yet established
 if diet!="" and int(stats.stocks.get(diet,0))<int(p.meal)*8:return 0.0
 if p.get("meat_diet","")=="carnivore" and diet=="":return 0.15
 if diet=="":return 0.0
 var score:=0.5+float(stats.counts.get(diet,0))/maxf(1.0,float(stats.area)/1000.0)/20.0
 if aquatic:score*=1.5 if spec.biome=="wetland" else 0.6
 if p.get("shelter","")=="tree":score*=1.5 if spec.biome=="forest" else 0.7
 if p.get("shelter","")=="cave":score*=1.5 if spec.biome=="highland" else 0.75
 if diet=="grass":score*=1.5 if spec.biome=="grassland" else 1.0
 return score
static func founders(w,spec:Dictionary)->bool:
 if not w.animals.is_empty() or w.totals.get("kanto_founders_installed",false):return false
 var plan:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_founder_plan.json"))
 var roots:Dictionary={}
 for row in plan.founders:
  if row.species in w.KantoTrialMap.RETIRED_SPECIES:continue
  if not roots.has(row.species):roots[row.species]=[]
  roots[row.species].append(row)
 var stats:=report(w);var rng:=RandomNumberGenerator.new();rng.seed=int(spec.seed)+3181
 var choices:Array=[];var predators:Array=[]
 for id in roots:
  var p:Dictionary=w.Profiles.FAMILY[id]
  var score:=suitable(p,spec,stats)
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
 var aquatic_limit:=mini(producers_limit,roundi(float(budget)*clampf(float(stats.water_cells)/float(stats.area)*1.1,0.0,0.48)))
 var admitted_aquatic:=0
 var food_budget:Dictionary={}
 for kind in stats.stocks:food_budget[kind]=int(stats.stocks[kind])*0.08+int(stats.growth_per_tick.get(kind,0))*24
 var trees:Array=w.resource_kind_index.get("tree",[])
 var wet:Array=w.water_cells.values()
 var land:Array=w.banks.duplicate()
 var predators_count:=0
 for entry in choices+predators:
  if w.animals.size()>=budget:break
  if weighted and founder_load>=founder_limit:break
  var p:Dictionary=entry.profile;var diet:=diet_kind(p)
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
  if w.has_meta("region_id"):count=mini(count,w.PopulationLimit.FAMILY_LIMIT)
  if p.body=="aquatic":count=mini(count,aquatic_limit-admitted_aquatic)
  var daily:=maxi(1,int(ceil(float(p.meal)*float(p.hunger_rate)*288.0/55.0)))*count
  if not pred and daily>int(food_budget.get(diet,0)):continue
  var sites:Array=[]
  if p.body=="aquatic":
   if pred:
    for a in w.animals.values():
     if w.Profiles.aquatic_resident(a) and w.Profiles.prey_for({"species_id":entry.species},a):sites.append(a.cell)
   else:
    for id in w.resource_kind_index.get("aquatic",[]):sites.append(w.resources[id].cell)
   if sites.is_empty() and not pred:sites=wet
   sites=sites.filter(func(q):return w.Entities.Basins.supports(w,{"species_id":entry.species},w.pos(q)))
  elif pred:
   # Anchor land predators to actual compatible prey populations. A water
   # bank alone is not a viable hunting habitat. Existing saved founders
   # are never relocated or regenerated by this initial admission rule.
   for a in w.animals.values():
    if not w.Profiles.aquatic_resident(a) and w.Profiles.prey_for({"species_id":entry.species},a):sites.append(a.cell)
  elif diet in ["tree","flower","seed","grass","shrub"]:
   for id in w.resource_kind_index.get(diet,[]):sites.append(w.resources[id].cell)
  if pred and sites.is_empty():continue
  if sites.is_empty():sites=land
  if sites.is_empty():continue
  var origin:Vector2i=w.pos(sites[rng.randi_range(0,sites.size()-1)]) if not sites[0] is Vector2i else Vector2i(sites[rng.randi_range(0,sites.size()-1)])
  var admitted:=0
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
      if not w.Entities.liquid_at(w,q) or not w.Entities.Basins.supports(w,{"species_id":entry.species},q):continue
     elif not w.walkable(q) or w.Caves.near_portal(w,q,2):continue
     uid=w.spawn(entry.species,q,roots[entry.species][i].gender,false,[],not pred)
     if uid!="":break
    if uid!="":break
   if uid=="":break
   admitted+=1
   if weighted:founder_load+=ecology_weight(w,w.animals[uid])
   if w.Profiles.bird(w.animals[uid]) or w.Profiles.rodent(w.animals[uid]):w.Birds.remember_tackle(w,w.animals[uid])
  if p.body=="aquatic":admitted_aquatic+=admitted
  if pred:predators_count+=admitted
  else:food_budget[diet]=int(food_budget.get(diet,0))-daily*admitted/maxi(1,count)
 if not w.totals.get("population_density_full",false):w.PopulationLimit.connect_households(w)
 w.HomeRanges.initialize(w)
 w.totals.kanto_founders_installed=true;w.totals.bird_family_installed=true;w.totals.rodent_family_installed=true
 # Complete native habitat initialization before this region can be saved.
 # Restore must not manufacture new cover or soil on every first return.
 w.Habitat.install_bird_cover(w);w._rebuild_geometry()
 return not w.animals.is_empty()
