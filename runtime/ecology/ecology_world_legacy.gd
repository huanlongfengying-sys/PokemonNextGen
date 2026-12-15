extends RefCounted
## Shared receipts, finite geological inclusions and derived local settlement
## summaries. No tick, RNG consumption, additional inventory or actor owner.
const Minerals=preload("res://runtime/ecology/ecology_mineral_catalog.gd")
const Accounts=preload("res://runtime/ecology/ecology_enterprise_accounts.gd")
# Rare founders are ordinary biological individuals. One original
# habitat per species; the originating region retains its issuance record
# after departure, capture or death. Never replenish a lost legendary.
const LEGENDARY_HOME={"MEWTWO":"6,0","MEW":"2,4","ARTICUNO":"2,9","ZAPDOS":"7,2","MOLTRES":"0,2"}
const LEGENDARY_KEY="legendary_founder_v1"
const LEGENDARY_SIGHT_KEY="legendary_sighted_v1"
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const HISTORY_KEY="world_legacy_v1"
const LIMIT=256
const EXPOSED_KEY="world_ore_exposed_v1"
const EXPOSED_LIMIT=128
const EXPOSURE_RULES={
 "ambient_storm_charge":{"kinds":["ore"],"radius":3,"minerals":["quartz"],"output":"THUNDERSTONE"},
 "surface_eroded":{"kinds":["ore"],"radius":3,"minerals":[],"output":""}
}
const CACHE_BUILDER="trainer:ancient"
const CACHE_KEY="world_relic_generation_v1"
const RELICS=["GROUND09","ROCK04","GHOST05","FIRE07","ELECTIRC08","ICE06","DRAGON02","UPGRADE","DUBIOUSDISC","ELECTIRIZER","MAGMARIZER","APRIPLUM_ROYAL_SEED","APRIPLUM_CRIMSON_SEED","APRIPLUM_AMIDA_SEED","APRIPLUM_DREAM_SEED","CROSSSEED","SACREDAQUA"]
const KINDS={
 "field_site_studied":"\u5b9e\u5730\u8003\u5bdf",
 "legendary_discovered":"\u795e\u517d\u76ee\u51fb\u8bb0\u5f55",
 "trainer_credential_earned":"道馆或联盟荣誉",
 "trainer_contest_finished":"训练家切磋",
 "human_birth":"\u5bb6\u5ead\u8bde\u751f", "human_household_joined":"\u7ec4\u5efa\u5bb6\u5ead",
 "treasure_extracted":"稀有矿物出土", "fossil_revived":"古代宝可梦复原", "overlord_ascended":"地区霸主崛起",
 "overlord_fallen":"地区霸主陨落", "tribe_created":"族群成立",
 "tribe_formed":"族群成立", "tribe_leader_elected":"新领袖诞生",
 "treasure_exposed":"自然异变显露矿藏", "relic_recovered":"遗物重见天日", "rare_crop_planted":"珍稀药材播种", "tribe_split":"族群分裂", "skill_mastered":"招式传承",
 "human_settlement_project":"聚落开始建设", "settlement_trade":"聚落之间物资交换", "settlement_priority":"聚落调整建设方向", "settlement_unified":"聚落合并", "territory_victory":"领地争夺战胜利", "settlement_abandoned":"聚落消亡，留下旧址", "human_parley":"居民商谈合作", "tribe_joined":"新成员加入", "tribe_left":"成员离开", "player_built":"玩家建设",
 "human_built":"居民建设", "building_roof_collapsed":"建筑坍塌",
 "regional_transfer_in":"跨区迁入", "surface_eroded":"地形冲蚀",
 "underdog_victory":"以弱胜强", "skill_mentored":"招式师承", "tribe_leader_left":"领袖离任", "remote_territory_encounter":"边界势力交锋", "cave_territory_encounter":"洞穴领地交锋"
}
const IMPACT={
 "field_site_studied":4,
 "legendary_discovered":4,
 "trainer_credential_earned":4,
 "trainer_contest_finished":3,
 "human_birth":4,"human_household_joined":4,
 "human_parley":1,"surface_eroded":1,"player_built":1,"human_built":1,
 "tribe_joined":2,"tribe_left":2,"human_settlement_project":2,
 "regional_transfer_in":2,"remote_territory_encounter":2,"cave_territory_encounter":2,
 "overlord_ascended":4,"overlord_fallen":4,"tribe_formed":4,"tribe_split":4,
 "relic_recovered":4,"treasure_extracted":4,"fossil_revived":4,"settlement_abandoned":4,"settlement_unified":4,"territory_victory":4
}
const INCLUSIONS={
 "quartz":["THUNDERSTONE","MOONSTONE","DAWNSTONE"],
 "iron_ore":["NUGGET","HARDSTONE"],
 "basalt":["FIRESTONE","DUSKSTONE"],
 "limestone":["HELIXFOSSIL","DOMEFOSSIL","OLDAMBER"],
 "clay":["WATERSTONE","LEAFSTONE"]
}
const LABELS={"THUNDERSTONE":"雷之石","MOONSTONE":"月之石","DAWNSTONE":"觉醒之石","NUGGET":"金珠","HARDSTONE":"硬石头","FIRESTONE":"火之石","DUSKSTONE":"暗之石","HELIXFOSSIL":"贝壳化石","DOMEFOSSIL":"甲壳化石","OLDAMBER":"秘密琥珀","WATERSTONE":"水之石","LEAFSTONE":"叶之石"}
static func record(totals:Dictionary,e:Dictionary,actors:Dictionary={})->void:
 Accounts.record(totals,e)
 if not KINDS.has(e.kind):return
 var rows:Array=totals.get(HISTORY_KEY,[]).duplicate()
 var d:Dictionary=e.data
 var row:Dictionary={"minute":int(e.minute),"kind":e.kind,"uid":str(e.uid)}
 for k in ["id","item","owner","tribe","goal","resource","species","from","to","cell","surface","underground_cell","cave","lost","treasure_uid","other","offer","amount","reason"]:
  if d.has(k):row[k]=d[k]
 if e.kind=="human_birth":row.parents=d.get("parents",[]).duplicate()
 if e.kind=="human_household_joined":row.other=d.get("partner","")
 if e.kind=="trainer_credential_earned":
  for k in ["site","region","member","defeated","rank"]:row[k]=d.get(k)
 if e.kind=="trainer_contest_finished":
  row.id=d.get("session","");row.owner=d.get("winner","");row.reason=d.get("result","")
 if not row.has("cell") and valid_cell(d.get("center")) and str(d.get("cave",""))=="":row.cell=d.center.duplicate()
 if not row.has("cell") and not row.has("surface") and actors.has(e.uid):row.cell=actors[e.uid].cell.duplicate()
 if not rows.is_empty() and (rows.back()==row or int(row.minute)<int(rows.back().minute) and rows.has(row)):return
 # Keep high-impact transitions if routine activity fills the archive.
 if rows.size()>=LIMIT:
  var weakest:int=int(IMPACT.get(row.kind,3));var victim:=-1
  for i in range(rows.size()):
   var score:int=int(IMPACT.get(rows[i].kind,3))
   if score<weakest or score==weakest and victim<0:
    weakest=score;victim=i
    if weakest==1:break
  if victim<0:return
  rows.remove_at(victim)
 # A detached habitat may settle an earlier ecological death after a
 # nearby later event. Preserve actual occurrence time and stable ties.
 var index:=rows.size()
 while index>0 and int(rows[index-1].minute)>int(row.minute):index-=1
 rows.insert(index,row)
 totals[HISTORY_KEY]=rows
# Existing journals with only arrival-order inversion are losslessly
# canonicalized in memory. All rows and timestamps still face valid().
static func canonical_archive(totals:Dictionary)->Dictionary:
 var source:Variant=totals.get(HISTORY_KEY,[])
 if not source is Array:return totals
 var prior:=-1;var inverted:=false
 for row in source:
  if not row is Dictionary:return totals
  var t:Variant=row.get("minute")
  if not (t is int or t is float) or not is_finite(float(t)) or t!=floor(t):return totals
  if int(t)<prior:inverted=true
  prior=int(t)
 if not inverted:return totals
 # Godot sort is unstable. Stable insertion retains the same-minute order.
 var rows:Array=[]
 for row in source:
  var i:=rows.size()
  while i>0 and int(rows[i-1].minute)>int(row.minute):i-=1
  rows.insert(i,row)
 var result:=totals.duplicate(false);result[HISTORY_KEY]=rows
 return result
static func valid(totals:Dictionary,minute:int)->bool:
 var rows:Variant=totals.get(HISTORY_KEY,[])
 if not rows is Array or rows.size()>LIMIT:return false
 var prior:=-1
 for row in rows:
  if not row is Dictionary or not KINDS.has(row.get("kind")) or not row.get("uid") is String:return false
  var t:Variant=row.get("minute")
  if not (t is int or t is float) or not is_finite(float(t)) or t!=floor(t) or t<prior or t>minute:return false
  for k in ["cell","surface","underground_cell"]:
   if row.has(k) and not valid_cell(row[k]):return false
  for k in ["id","item","owner","tribe","goal","resource","cave","treasure_uid","other","offer","reason"]:
   if row.has(k) and not row[k] is String:return false
  if row.kind=="field_site_studied":
   if row.uid=="" or row.get("owner")!="trainer:player" or not row.has("cell") or not row.get("id","").begins_with("relic_recovered|") and not row.get("id","").begins_with("treasure_extracted|") or row.get("resource","")=="" or row.get("id","").length()>200:return false
  if row.kind=="human_birth":
   var parents:Variant=row.get("parents")
   if not parents is Array or parents.size()!=2 or not parents[0] is String or not parents[1] is String or parents[0]==parents[1] or row.uid in parents or "" in parents or row.uid=="" or row.get("species")!="HUMAN":return false
  if row.kind=="human_household_joined" and (not row.get("other") is String or row.other=="" or row.other==row.uid):return false
  if row.kind=="trainer_credential_earned":
   var A=preload("res://runtime/ecology/ecology_adventure.gd")
   if row.uid=="" or not A.identity(row.get("other")) or row.other==row.uid or not A.identity(row.get("member")) or not A.identity(row.get("defeated")) or row.member==row.defeated or not A.identity(row.get("id")) or not row.id.begins_with("spar:") or not A.Atlas.valid_id(row.get("region")) or not A.integer(row.get("rank")):return false
   var site:String=A.Atlas.Layout.site_at(A.Atlas.point(row.region))
   if site!=row.get("site") or (site!="league" and not A.GYMS.has(site)) or row.rank<1 or row.rank>(5 if site=="league" else 8):return false
  if row.kind=="trainer_contest_finished":
   if row.uid=="" or row.get("other","")=="" or row.other==row.uid or not str(row.get("id","")).begins_with("spar:") or row.get("owner","") not in ["",row.uid,row.other] or row.get("reason","") not in ["knockout","round_limit","interrupted"]:return false
   if row.owner!="" and row.reason!="knockout":return false
  prior=int(t)
 var exposed:Variant=totals.get(EXPOSED_KEY,{})
 if not exposed is Dictionary or exposed.size()>EXPOSED_LIMIT:return false
 if totals.has(CACHE_KEY) and not totals[CACHE_KEY] is bool:return false
 for id in exposed:
  if not id is String or not LABELS.has(exposed[id]):return false
 return true
static func valid_cell(cell:Variant)->bool:
 if not cell is Array or cell.size()!=2:return false
 for v in cell:
  if not (v is int or v is float) or not is_finite(float(v)) or v!=floor(v) or absf(float(v))>100000:return false
 return true
static func expose(w,e:Dictionary)->void:
 if not EXPOSURE_RULES.has(e.kind) or not valid_cell(e.data.get("cell")):return
 var at:Vector2i=w.pos(e.data.cell)
 if not w.inside(at):return
 var rows:Dictionary=w.totals.get(EXPOSED_KEY,{})
 if rows.size()>=EXPOSED_LIMIT:return
 var rule:Dictionary=EXPOSURE_RULES[e.kind]
 var found:=nearest_resource(w,at,rule.kinds,rule.radius,func(r):
  return int(r.get("stock",0))>0 and int(r.get("capacity",0))>=4 and not rows.has(r.id) and inclusion(w,r)=="" and (rule.minerals.is_empty() or Minerals.type_of(str(r.id),"","ore") in rule.minerals))
 if found.is_empty():return
 var best:Dictionary=w.resources[found.id]
 var choices:Array=INCLUSIONS[Minerals.type_of(str(best.id),"","ore")]
 var item:String=rule.output if rule.output!="" else choices[posmod(hash(str(best.id)+"|erosion"),choices.size())]
 rows[best.id]=item;w.totals[EXPOSED_KEY]=rows
 record(w.totals,{"minute":e.minute,"kind":"treasure_exposed","uid":"","data":{"cell":best.cell.duplicate(),"resource":best.id,"item":item}})
static func inclusion(w,r:Dictionary)->String:
 if r.get("kind")!="ore" or int(r.get("capacity",0))<4 or int(r.get("stock",0))<=0:return ""
 var exposed:String=w.totals.get(EXPOSED_KEY,{}).get(r.id,"")
 if exposed!="":return exposed
 var key:String=str(w.get_meta("region_id","local"))+"|"+str(r.id)
 return geological_inclusion(key,Minerals.type_of(str(r.id),"","ore"))
static func geological_inclusion(key:String,mineral:String)->String:
 # Same deterministic finite inclusion rule for surface ore and newly dug rock.
 if posmod(hash(key+"|inclusion"),100)>=6:return ""
 var choices:Array=INCLUSIONS.get(mineral,[])
 return "" if choices.is_empty() else str(choices[posmod(hash(key+"|type"),choices.size())])
# Shared indexed selection. Predicates describe eligible entities;
# visibility is optional for physical environmental transformations.
static func nearest_resource(w,at:Vector2i,kinds:Array,radius:int,accept:Callable,sight_height:float=-1.0)->Dictionary:
 var best:Dictionary={}
 var nearest:=radius+1
 for kind in kinds:
  for id in w.indexed_resource_ids(kind,at,radius):
   var r:Dictionary=w.resources.get(id,{})
   if r.is_empty() or not accept.call(r):continue
   var p:Vector2i=w.pos(r.cell);var d:int=w.distance(at,p)
   if d>=nearest:continue
   if sight_height>=0 and not w.Habitat.sight_clear(w,Vector3(at.x*32,at.y*32,16),Vector3(p.x*32,p.y*32,sight_height)):continue
   nearest=d;best={"id":id,"p":p,"distance":d,"stock":r.stock}
 return best
static func local_clue(w,at:Vector2i,radius:int=12)->Dictionary:
 return nearest_resource(w,at,["ore"],radius,func(r):return inclusion(w,r)!="",8.0)
static func nearby_history(w,at:Vector2i,radius:int=16)->Array:
 var out:Array=[]
 var rows:Array=w.totals.get(HISTORY_KEY,[])
 for i in range(rows.size()-1,-1,-1):
  var row:Dictionary=rows[i]
  var cell:Variant=row.get("cell",row.get("surface",[]))
  if not cell is Array or cell.size()!=2:continue
  var p:Vector2i=w.pos(cell)
  if not w.inside(p) or w.distance(at,p)>radius:continue
  out.append(row)
  if out.size()>=3:break
 return out
# Project existing evidence, never a hidden live UID or another ledger.
const INCIDENTS=["legendary_discovered","treasure_exposed","treasure_extracted","relic_recovered","overlord_ascended","overlord_fallen","settlement_abandoned","territory_victory","remote_territory_encounter","cave_territory_encounter"]
static func incident_rows(totals:Dictionary,minute:int,size:Vector2i,limit:int=3)->Array:
 var out:Array=[];var seen:Dictionary={}
 var rows:Array=totals.get(HISTORY_KEY,[])
 for i in range(rows.size()-1,-1,-1):
  var row:Dictionary=rows[i]
  if row.kind not in INCIDENTS or int(row.minute)>minute:continue
  var xy:Variant=row.get("surface",row.get("cell",[]))
  if not valid_cell(xy):continue
  var at:=Vector2i(int(xy[0]),int(xy[1]))
  if not Rect2i(Vector2i.ZERO,size).has_point(at):continue
  var key:=[row.kind,at]
  if seen.has(key):continue
  seen[key]=true
  out.append({"kind":row.kind,"cell":[at.x,at.y],"minute":int(row.minute),"species":str(row.get("species","")),"item":str(row.get("item",""))})
  if out.size()>=limit:break
 return out
# Research at a documented physical remnant, not at an arbitrary map pin.
# No new quest inventory or per-tick scan: invoked only from field menu.
static func study_sites(w,at:Vector2i)->Array:
 var out:Array=[]
 var rows:Array=w.totals.get(HISTORY_KEY,[])
 var done:Dictionary={}
 for row in rows:
  if row.kind=="field_site_studied" and row.get("owner","")=="trainer:player":done[row.get("id","")]=true
 for i in range(rows.size()-1,-1,-1):
  var row:Dictionary=rows[i]
  if row.kind not in ["relic_recovered","treasure_extracted"] or row.has("cave") or not valid_cell(row.get("cell")):continue
  var p:Vector2i=w.pos(row.cell)
  if not w.inside(p) or w.distance(at,p)>2:continue
  var id:String=row.get("resource",row.get("id",""))
  var r:Dictionary=w.resources.get(id,{})
  if r.is_empty() or w.pos(r.cell)!=p:continue
  if row.kind=="relic_recovered" and (r.get("building",{}).get("builder","")!=CACHE_BUILDER or not r.building.get("storage",{}).is_empty()):continue
  if row.kind=="treasure_extracted" and (r.kind!="ore" or int(r.stock)>0):continue
  if not w.Habitat.sight_clear(w,Vector3(at.x*32,at.y*32,16),Vector3(p.x*32,p.y*32,12 if row.kind=="relic_recovered" else 8)):continue
  var token:String="%s|%d|%s"%[row.kind,int(row.minute),id]
  if token.length()>200 or done.has(token):continue
  out.append({"id":token,"resource":id,"kind":row.kind,"p":p,"item":row.get("item","")})
  if out.size()>=3:break
 return out
static func camp(w,at:Vector2i,radius:int=10)->Dictionary:
 var facilities:Dictionary={}
 var count:=0
 var builders:Dictionary={}
 var capabilities:Dictionary={}
 for id in w.indexed_resource_ids("structure",at,radius):
  var r:Dictionary=w.resources.get(id,{})
  if not w.Entities.Buildings.is_building(r) or w.distance(at,w.pos(r.cell))>radius or not w.Entities.Buildings.live(w,r):continue
  count+=1
  var builder:String=r.building.get("builder","")
  if builder!="":builders[builder]=int(builders.get(builder,0))+1
  facilities[w.Entities.Buildings.type_of(r)]=true
  capabilities.merge(w.Entities.Buildings.capabilities(r),true)
 var level:=0
 for requirement in [["sleep"],["sleep","craft","storage"],["sleep","craft","storage","production"]]:
  if requirement.all(func(key):return capabilities.has(key)):level+=1
  else:break
 if level==0 and capabilities.has("heat"):level=1
 var groups:Array=[]
 for g in w.tribes.values():
  if g.get("family")!="human" or not g.has("territory") or not valid_cell(g.territory) or w.distance(at,w.pos(g.territory))>radius:continue
  groups.append({"id":g.id,"members":g.members.size(),"leader":g.leader,"goal":g.get("human_work",{}).get("goal","")})
 return {"level":level,"count":count,"facilities":facilities,"capabilities":capabilities,"builders":builders,"groups":groups}

static func relic_pool(w)->Array:
 var eligible:Array=[]
 for id in RELICS:
  if w.individual.catalog.has_record("items",id) and not "KeyItem" in w.individual.catalog.get_record("items",id).get("flags",[]):eligible.append(id)
 return eligible
static func install_relic(w,force:bool=false)->String:
 if w.totals.get(CACHE_KEY,false):return ""
 w.totals[CACHE_KEY]=true
 var region:String=str(w.get_meta("region_id","local"))
 var seed:int=hash(region+"|old-relic")
 if not force and posmod(seed,4)!=0:return ""
 var B=w.Entities.Buildings
 var eligible:Array=relic_pool(w)
 if eligible.is_empty():return ""
 var roots:Array=w.resource_kind_index.get("rock",[]).duplicate()
 roots.sort_custom(func(x,y):return hash(str(x)+str(seed))<hash(str(y)+str(seed)))
 for root in roots.slice(0,24):
  var at:Vector2i=w.pos(w.resources[root].cell)
  for radius in [2,3,4]:
   for d in w.DIRS:
    var p:Vector2i=at+d*radius
    if not w.inside(p) or w.Entities.Heightfield.reserved_public(w,p) or w.resource_at(p)!="" or not B.safe_cell(w,p,"ECO_BUILD_CHEST") or w.Caves.near_portal(w,p,2):continue
    if not w.DIRS.any(func(q):return w.walkable(p+q)):continue
    var id:String=B.placement_id(w,p,"ECO_BUILD_CHEST")
    if w.resources.has(id):continue
    var item:String=eligible[posmod(seed,eligible.size())]
    w.add_resource(id,"structure",p,1)
    w.resources[id].erase("environment")
    w.resources[id].building={"type":"ECO_BUILD_CHEST","hp":45,"open":false,"fuel_until":0,"storage":{item:1},"builder":CACHE_BUILDER,"storage_policy":{"deposit":false,"any_item":true,"receipt":"relic_recovered"}}
    w._rebuild_geometry()
    return id
 return ""
static func relic_clue(w,at:Vector2i,radius:int=12)->Dictionary:
 return nearest_resource(w,at,["structure"],radius,func(r):return w.Entities.Buildings.storage_policy(r).get("receipt","")=="relic_recovered" and not r.building.storage.is_empty(),12.0)

static func legendary_admission(w,species:String)->bool:
 if not LEGENDARY_HOME.has(species) or LEGENDARY_HOME[species]!=str(w.get_meta("region_id","")) or w.totals.has(LEGENDARY_KEY) or w.biology_pending():return false
 var probe:Dictionary={"species_id":species,"size_value":0.5}
 var capacity:Dictionary=w.RegionalGeneration.capacity_report(w,species)
 return capacity.room and float(capacity.load)+w.RegionalGeneration.ecology_weight(w,probe)<=float(capacity.capacity)

# Natural food and prey populations change after arrival. Reassess once
# per day only in the original habitat; never regenerate a recorded UID.
static func legendary_daily(w)->String:
 if w.minute%1440!=720 or w.totals.has(LEGENDARY_KEY) or str(w.get_meta("region_id","")) not in LEGENDARY_HOME.values():return ""
 return install_legendary(w,w.player_obstacle)
# A clue is an actual line-of-sight witness, not the founder's hidden
# spawn location. The original history supplies ordinary NPC rumors.
static func legendary_sighting(w,observer:Dictionary)->bool:
 if observer.is_empty() or observer.get("species_id")!="HUMAN" or not observer.alive or observer.hp<=0 or not w.visible_body(observer) or w.totals.has(LEGENDARY_SIGHT_KEY):return false
 var receipt:Dictionary=w.totals.get(LEGENDARY_KEY,{})
 if receipt.is_empty():return false
 var a:Dictionary=w.animals.get(receipt.uid,{})
 if a.is_empty() or not a.alive or not w.visible_body(a) or a.get("custody")!="wild":return false
 var here:Vector2i=w.pos(observer.cell);var there:Vector2i=w.pos(a.cell)
 if w.distance(here,there)>10:return false
 if not w.Habitat.sight_clear(w,Vector3(here.x*32,here.y*32,16),Vector3(there.x*32,there.y*32,16)):return false
 w.totals[LEGENDARY_SIGHT_KEY]={"uid":a.uid,"minute":w.minute,"observer":observer.uid}
 w.event("legendary_discovered",a.uid,{"species":a.species_id,"cell":a.cell.duplicate(),"region":str(w.get_meta("region_id","")),"other":observer.uid})
 return true
static func legendary_records_valid(s:Dictionary,region:String)->bool:
 var receipt:Variant=s.totals.get(LEGENDARY_KEY,{})
 if not receipt is Dictionary:return false
 var sight:Variant=s.totals.get(LEGENDARY_SIGHT_KEY,{})
 if not sight is Dictionary:return false
 if not sight.is_empty():
  if sight.size()!=3 or receipt.is_empty() or sight.get("uid")!=receipt.get("uid") or not sight.get("observer") is String or sight.observer=="" or sight.observer==sight.uid or not (sight.get("minute") is int or sight.get("minute") is float) or not is_finite(float(sight.minute)) or sight.minute!=floor(sight.minute) or sight.minute<0 or sight.minute>s.minute:return false
 if not receipt.is_empty():
  if receipt.size()!=2 or not LEGENDARY_HOME.has(receipt.get("species")) or LEGENDARY_HOME[receipt.species]!=region or not receipt.get("uid") is String or Atlas.uid_origin(receipt.uid)!=region:return false
  var uid:String=receipt.uid
  if int(uid.get_slice(":",2))>=int(s.next_uid):return false
  var local:Dictionary=s.animals.get(uid,s.get("population_retired",{}).get(uid,{}))
  if not local.is_empty() and local.get("species_id")!=receipt.species:return false
 var seen:Dictionary={}
 for a in s.animals.values():
  var species:String=str(a.get("species_id",""))
  if not LEGENDARY_HOME.has(species):
   if a.has("legendary_origin"):return false
   continue
  var home:String=LEGENDARY_HOME[species]
  if seen.has(species) or a.get("legendary_origin")!=home or Atlas.uid_origin(a.uid)!=home or a.get("is_egg",true) or not a.get("parents",[]).is_empty():return false
  if home==region and (receipt.get("species")!=species or receipt.get("uid")!=a.uid):return false
  seen[species]=true
 return true

static func install_legendary(w,avoid:Vector2i=Vector2i(-9999,-9999))->String:
 var region:String=str(w.get_meta("region_id",""))
 if region not in LEGENDARY_HOME.values() or w.totals.has(LEGENDARY_KEY) or w.biology_pending():return ""
 var species:String=""
 for id in LEGENDARY_HOME:
  if LEGENDARY_HOME[id]==region:species=id;break
 if not legendary_admission(w,species):return ""
 # Existing natural rock/tree cover and water only, outside public sites.
 # Bounded once-per-entry search; no per-frame legendary director.
 var sources:Array=w.resource_kind_index.get("rock",[]).duplicate()
 sources.append_array(w.resource_kind_index.get("tree",[]))
 sources.sort_custom(func(x,y):return hash(str(x)+species)<hash(str(y)+species))
 for id in sources.slice(0,48):
  var at:Vector2i=w.pos(w.resources[id].cell)
  for radius in [2,3,4,5]:
   for d in w.DIRS:
    var p:Vector2i=at+d*radius
    if not w.inside(p) or w.distance(p,avoid)<10 or not w.walkable(p) or w.resource_at(p)!="" or w.Entities.Heightfield.reserved_public(w,p) or w.Caves.near_portal(w,p,2):continue
    if not w.SpatialMotion.player_clear(w,p,p):continue
    var uid:String=w.spawn(species,p,"GENDERLESS",false,[],false,true)
    if uid== "":continue
    w.Reproduction.initialize_founder(w.animals[uid])
    w.event("legendary_settled",uid,{"species":species,"cell":w.animals[uid].cell.duplicate(),"region":region})
    return uid
 return ""
