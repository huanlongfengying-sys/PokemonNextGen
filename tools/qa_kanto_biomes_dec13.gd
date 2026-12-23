extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const R=preload("res://runtime/ecology/ecology_kanto_biomes.gd")
const M=preload("res://runtime/ecology/ecology_mineral_catalog.gd")
func _initialize():call_deferred("run")
func run():
 var args:=OS.get_cmdline_user_args()
 var batch:=int(args[0]) if args.size()>0 else 0
 var count:=int(args[1]) if args.size()>1 else 1
 var failed:=0;var checked:=0
 for y in range(10):
  for x in range(9):
   var id:=A.key(Vector2i(x,y))
   if not A.PlanGeo.enabled(id) or (y*9+x)%count!=batch:continue
   var w=S.create(id,0,0)
   var errors:Array=[]
   if w==null:
    print("BIOME_ROW ",JSON.stringify({"id":id,"errors":["create"]}));failed+=1;checked+=1;continue
   var spec:Dictionary=w.get_meta("regional_climate")
   var actual:=R.summary(w);var weights:=R.weights(id);var candidates:=R.candidates(id,spec.biome)
   var matched:=0;var total:=0;var diets:Dictionary={};var water:Dictionary={};var farm:=0;var falls:=0;var sand:=0
   var H=w.Entities.Heightfield
   var base:PackedByteArray=H.grid(w)
   var roads:Dictionary=w.get_meta("planned_road_index",{})
   for p in roads:
    if not w.walkable(p):errors.append("blocked road");break
   for a in w.animals.values():
    if a.species_id=="HUMAN" or a.species_id in w.KantoTrialMap.RETIRED_SPECIES or not R.natural_families().has(a.species_id):errors.append("forbidden founder")
    total+=1;matched+=int(weights.has(a.species_id))
    if not candidates.has(a.species_id):errors.append("outside regional habitat")
    var diet:String=S.Gen.diet_kind(w.Profiles.get_profile(a));diets[diet]=int(diets.get(diet,0))+1
    if w.Profiles.aquatic_resident(a) and not w.Entities.Basins.supports(w,a,w.pos(a.cell)):errors.append("illegal water habitat")
   for r in w.resources.values():
    if r.kind=="water":
     var medium:String=r.environment.get("water_medium","fresh");water[medium]=int(water.get(medium,0))+int(r.environment.area)
    if r.kind=="ore":
     var typ:=M.type_of(r.id)
     if not typ in R.MINERALS.get(spec.biome,R.MINERALS.lowland) or M.deposit(r).item=="":errors.append("mineral mismatch")
   for yy in range(3,w.map_height-3,4):
    for xx in range(3,w.map_width-3,4):
     var p:=Vector2i(xx,yy)
     if w.water_cells.has(w.key(p)):continue
     if H.reserved_public(w,p) or H.rocky(w,p) or w.resource_at(p)!="":continue
     var soil:Dictionary=w.Entities.soil_default(w,p)
     if soil.type=="sand":sand+=1
     if soil.type=="loam" and soil.fertility>=55 and soil.moisture>=35 and not w.DIRS.any(func(d):return H.height(w,p+d)!=H.height(w,p)):farm+=1
   for cell in w.water_cells.values():
    var p:Vector2i=w.pos(cell)
    if preload("res://runtime/ecology/ecology_terrain.gd").fall_direction(w,p)!=Vector2i.ZERO:falls+=1
   if not w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells):errors.append("water conservation")
   var snap:Dictionary=w.snapshot()
   var restored=S.restore_native(id,snap)
   if restored==null:errors.append("restore")
   elif R.summary(restored)!=actual or H.grid(restored)!=base:errors.append("reload changed ecology")
   print("BIOME_ROW ",JSON.stringify({"id":id,"biome":spec.biome,"site":R.site(id),"actual":actual,"matched":matched,"total":total,"canon_families":weights.size(),"diets":diets,"water":water,"farm_sample":farm,"sand_sample":sand,"waterfalls":falls,"errors":errors}))
   checked+=1;failed+=int(not errors.is_empty())
   restored=null;w=null;snap.clear()
   await process_frame
 print("BIOME_BATCH ",JSON.stringify({"batch":batch,"regions":checked,"failed":failed}))
 quit(0 if failed==0 else 1)
