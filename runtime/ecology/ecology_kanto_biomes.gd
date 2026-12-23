extends RefCounted
const A=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const VERSION="kanto_regional_ecology_v1"
const DATA="res://runtime/ecology/data/kanto_regional_encounters.json"
const PLACES={"pallet":["pallet-town","kanto-route-1"],"viridian":["viridian-city","kanto-route-2","kanto-route-22"],"pewter":["kanto-route-3"],"moon":["mt-moon"],"cerulean":["cerulean-city","kanto-route-24","kanto-route-25"],"cape":["kanto-route-25"],"victory":["kanto-victory-road-2","kanto-route-23"],"forest":["viridian-forest"],"power":["kanto-power-plant","kanto-route-10"],"rock":["rock-tunnel"],"saffron":["kanto-route-5","kanto-route-6","kanto-route-7","kanto-route-8"],"lavender":["pokemon-tower","kanto-route-8"],"celadon":["celadon-city","kanto-route-7","kanto-route-16"],"vermilion":["vermilion-city","kanto-route-11","digletts-cave"],"cycle":["kanto-route-16","kanto-route-17","kanto-route-18"],"safari":["kanto-safari-zone"],"wetland":["kanto-route-12","kanto-route-13"],"fuchsia":["fuchsia-city","kanto-route-15"],"cinnabar":["cinnabar-island","pokemon-mansion"],"seafoam":["seafoam-islands"],"sea":["kanto-sea-route-19","kanto-sea-route-20"],"r21":["kanto-sea-route-21"],"league":["kanto-route-23"],"upland":["kanto-route-22","kanto-route-23"]}
const BIOME_NAMES={"forest":"温带密林","highland":"岩石山谷","grassland":"开阔草甸","wetland":"河岸湿地","lowland":"疏林平原","coast":"海岸沙滩","ocean":"南部海域","volcanic":"火山岩地"}
const HINTS={"forest":"林木、菌类、树果","highland":"石英、铁矿、山地植物","grassland":"草籽、花蜜、适耕土","wetland":"水生资源、芦苇、黏土","lowland":"肥沃壤土、树果","coast":"贝壳、海产、沙滩","ocean":"海洋鱼群、水生植物","volcanic":"玄武岩、矿石"}
const MINERALS={"highland":["quartz","iron_ore","limestone","quartz"],"volcanic":["basalt","basalt","iron_ore"],"wetland":["clay","clay","limestone"],"coast":["limestone","clay","quartz"],"forest":["limestone","clay","quartz"],"grassland":["clay","limestone"],"lowland":["clay","limestone","iron_ore"]}
const BERRY_GROUP=["forest","highland","grassland","wetland","lowland","coast","volcanic"]
const COMMON=["ORANBERRY","PECHABERRY","CHERIBERRY"]
const SPECIAL={"forest":["SITRUSBERRY","LUMBERRY"],"highland":["RAWSTBERRY","ASPEARBERRY"],"grassland":["PERSIMBERRY","LEPPABERRY"],"wetland":["CHESTOBERRY","NANABBERRY"],"lowland":["PINAPBERRY","RAZZBERRY"],"coast":["PASSHOBERRY","WACANBERRY"],"volcanic":["OCCABERRY","FIGYBERRY"]}
# Adjacent natural habitats can exchange ordinary species. These ecological
# supplements are design choices, not official encounter-table entries.
const COMMON_HABITAT={
 "forest":["CATERPIE","WEEDLE","PIDGEY","RATTATA","PIKACHU","ODDISH","BELLSPROUT","PARAS","VENONAT","SPEAROW","EKANS","MANKEY"],
 "highland":["GEODUDE","ONIX","ZUBAT","MACHOP","SANDSHREW","DIGLETT","RATTATA","SPEAROW","PARAS","MANKEY"],
 "grassland":["PIDGEY","RATTATA","SPEAROW","NIDORANfE","NIDORANmA","ODDISH","BELLSPROUT","MANKEY","EKANS","DODUO","SANDSHREW","PONYTA"],
 "wetland":["POLIWAG","PSYDUCK","SLOWPOKE","MAGIKARP","GOLDEEN","ODDISH","BELLSPROUT","VENONAT","PIDGEY","RATTATA","EKANS","KRABBY","SPEAROW"],
 "lowland":["PIDGEY","RATTATA","MEOWTH","ODDISH","BELLSPROUT","CATERPIE","WEEDLE","SPEAROW","EKANS","MANKEY","DROWZEE","NIDORANfE","NIDORANmA","PSYDUCK"],
 "coast":["MAGIKARP","TENTACOOL","HORSEA","SHELLDER","KRABBY","STARYU","PSYDUCK","SLOWPOKE","PIDGEY","RATTATA","SPEAROW"],
 "ocean":["MAGIKARP","TENTACOOL","HORSEA","SHELLDER","KRABBY","STARYU","SEEL"],
 "volcanic":["GEODUDE","ONIX","ZUBAT","MAGMAR","GROWLITHE","VULPIX","PONYTA","RATTATA","MAGIKARP","TENTACOOL","HORSEA","KRABBY"]}
static var data:Dictionary={}
static var natural:Dictionary={}
static var weight_cache:Dictionary={}
static func encounters()->Dictionary:
 if data.is_empty():
  var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(DATA))
  if raw is Dictionary:data=raw.get("locations",{})
 return data
static func site(id:String)->String:return A.Layout.site_at(A.point(id))
static func weights(id:String)->Dictionary:
 if weight_cache.has(id):return weight_cache[id]
 var key:=site(id)
 var sources:Array=PLACES.get(key,[]).duplicate()
 if key.begins_with("r") and key.substr(1).is_valid_int():sources.append("kanto-route-"+str(int(key.substr(1))))
 if id=="6,0":sources=["cerulean-cave"]
 if sources.is_empty():return {}
 var table:=encounters();var out:Dictionary={}
 for name in sources:
  for sp in table.get(name,{}):
   out[sp]=maxi(int(out.get(sp,0)),int(table[name][sp]))
 weight_cache[id]=out
 return out
static func natural_families()->Dictionary:
 if natural.is_empty():
  for row in encounters().values():
   for sp in row:natural[sp]=true
 return natural
static func candidates(id:String,biome:String)->Dictionary:
 var local:=weights(id);var out:Dictionary={}
 for sp in COMMON_HABITAT.get(biome,COMMON_HABITAT.lowland):out[sp]=0.65
 for d in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
  var peer:=A.neighbor(id,d)
  if not A.Layout.BOUNDS.has_point(A.point(peer)):continue
  var peer_biome:String=A.Layout.SITES[site(peer)].biome
  if peer_biome!=biome:continue
  if site(id) in ["seafoam","cinnabar","sea"] and site(peer) not in ["seafoam","cinnabar","sea","r21"]:continue
  for sp in weights(peer):
   if not out.has(sp):out[sp]=0.42
 for sp in local:out[sp]=2.5+sqrt(float(local[sp]))*0.65
 var allowed:=natural_families()
 for sp in out.keys():
  if not allowed.has(sp):out.erase(sp)
 return out
static func preference(sp:String,local:Dictionary)->float:
 return float(local.get(sp,0.0)) if not local.is_empty() else 1.0
static func berries(biome:String,all:Array,apricorns:bool=false)->Array:
 if biome=="ocean":return []
 var group:=maxi(0,BERRY_GROUP.find(biome))
 var result:Array=[]
 for i in range(all.size()):
  var id:String=all[i]
  if i%BERRY_GROUP.size()==group or (not apricorns and (id in COMMON or id in SPECIAL.get(biome,[]))):result.append(id)
 return result
static func mineral(biome:String,p:Vector2i)->String:
 var choices:Array=MINERALS.get(biome,MINERALS.lowland)
 return choices[posmod(hash(p),choices.size())]
static func abundance(biome:String,kind:String)->float:
 if kind=="ore":return {"highland":1.0,"volcanic":1.0,"wetland":0.4,"coast":0.35,"forest":0.45,"grassland":0.3,"lowland":0.45,"ocean":0.0}.get(biome,1.0)
 if kind in ["reed","spring"]:return 1.0 if biome=="wetland" else 0.65
 return 1.0
static func summary(w)->Dictionary:
 var counts:Dictionary={};var berries_:Dictionary={};var ores:Dictionary={};var species:Dictionary={}
 for r in w.resources.values():
  counts[r.kind]=int(counts.get(r.kind,0))+1
  if r.kind=="shrub" and w.Entities.Berries.is_plant(r):
   var id:String=w.Entities.Berries.id_of(r);berries_[id]=int(berries_.get(id,0))+1
  if r.kind=="ore":
   var typ:String=preload("res://runtime/ecology/ecology_mineral_catalog.gd").type_of(r.id)
   ores[typ]=int(ores.get(typ,0))+r.stock
 var residents:Array=w.animals.values()
 if "habitat_records" in w:residents.append_array(w.habitat_records.values())
 if "detailed_records" in w:residents.append_array(w.detailed_records.values())
 for a in residents:
  if a.alive and not a.get("player_avatar",false) and not a.get("is_egg",false) and str(a.get("trainer_id",""))=="":species[a.species_id]=int(species.get(a.species_id,0))+1
 return {"counts":counts,"berries":berries_,"ores":ores,"species":species}
