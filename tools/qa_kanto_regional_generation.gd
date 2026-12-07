extends SceneTree
const A=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const G=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
var checks:=0
var failed:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failed.append(label);print("REGION_FAIL ",label)
func model(id:String)->W:
 var w:W=preload("res://runtime/ecology/ecology_regional_world.gd").new();w.configure_kanto_test_profile(true)
 w.formal_predation_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true
 w.bird_family_enabled=true;w.caves_enabled=true;w.environment_enabled=true;w.rodent_family_enabled=true
 w.set_meta("regional_climate",A.tile(id))
 var dimensions:=A.dimensions(id);w.map_width=dimensions.x;w.map_height=dimensions.y
 return w
func create(id:String)->W:
 var w:=model(id);w.setup(int(A.tile(id).seed));w.next_uid=A.ordinal(id)*A.UID_BLOCK+1
 if not w.initialized or not G.founders(w,A.tile(id)):return null
 return w
func run()->void:
 var biomes:Dictionary={}
 for y in range(A.HEIGHT):
  for x in range(A.WIDTH):
   var id:=A.key(Vector2i(x,y));var s:=A.tile(id)
   ck(A.valid_id(id) and s==A.tile(id) and s.moisture>=0.17 and s.moisture<=0.9,"deterministic atlas "+id)
   if id!=A.ANCHOR and not biomes.has(s.biome):biomes[s.biome]=id
   for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
    var next:=A.neighbor(id,d)
    ck(next=="" or A.neighbor(next,-d)==id,"reciprocal adjacency "+id+str(d))
 print("REGION_BIOMES ",biomes)
 ck(biomes.size()>=4,"biome diversity")
 var metrics:Dictionary={}
 for biome in biomes:
  var id:String=biomes[biome]
  var w:=create(id)
  ck(w!=null,"actual region generation "+biome)
  if w==null:continue
  var report:=G.report(w);metrics[biome]=report
  var spec:=A.tile(id)
  print("REGION_METRIC ",biome," id=",id," spec=",spec," metrics=",report," species=",w.animals.values().map(func(a):return a.species_id))
  ck(w.animals.size()>0 and w.animals.size()<=int(spec.population),"bounded founder admission "+biome)
  ck(A.valid_namespace(id,w.snapshot()),"unique UID namespace "+biome)
  var water_capacity:=0
  for row in w.Entities.Basins.rows(w):water_capacity+=int(row.capacity)
  ck(water_capacity==w.water_cells.size()*10 and w.Entities.Basins.valid(w,w.resources,w.water_cells,true),"water ledger equals terrain "+biome)
  for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
   if biome=="coast" and d==Vector2i.UP:continue
   if biome=="coast" and d.x!=0:continue
   ck(A.boundary_entry(w,d,0.5).x>=0,"reachable edge "+biome+str(d))
  ck(report.animals*1000.0/report.area>=0.7 and report.animals*1000.0/report.area<=3.5,"bounded population density "+biome)
  ck(report.resource_density>=15 and report.resource_density<=130,"bounded resource density "+biome)
  ck(w.animals.values().all(func(a):return not w.Profiles.aquatic_resident(a) or w.Entities.liquid_at(w,w.pos(a.cell))),"aquatic initial placement "+biome)
  var predators:=0
  for a in w.animals.values():
   var profile:Dictionary=w.Profiles.get_profile(a)
   if profile.get("meat_diet","")!="carnivore" or G.diet_kind(profile)!="":continue
   predators+=1
   var local:=w.animals.values().any(func(b):return w.Profiles.aquatic_resident(a)==w.Profiles.aquatic_resident(b) and w.Profiles.prey_for(a,b) and w.distance(w.pos(a.cell),w.pos(b.cell))<=12)
   ck(local,"initial compatible prey habitat "+biome+" "+a.uid)
  print("REGION_PREDATORS ",biome," ",predators)
  var copy:=model(id);ck(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native JSON restore "+biome)
  copy=null
  w=null
 if metrics.has("forest") and metrics.has("grassland"):
  ck(metrics.forest.counts.tree>metrics.grassland.counts.tree and metrics.grassland.counts.grass>metrics.forest.counts.grass,"forest/grassland actual resource contrast")
 if metrics.has("wetland") and metrics.has("highland"):
  ck(metrics.wetland.water_cells>metrics.highland.water_cells and metrics.highland.counts.rock>metrics.wetland.counts.rock,"wetland/highland actual terrain contrast")
 print("REGIONAL_GENERATION_QA ",checks," failed=",failed)
 quit(0 if failed.is_empty() else 1)
